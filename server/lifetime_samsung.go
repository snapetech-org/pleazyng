package main

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"net/http"
	"regexp"
	"strconv"
	"strings"
)

var lifetimeSamsungCountry = regexp.MustCompile(`^[A-Z]{2}$`)

type lifetimeSamsung struct {
	client                        *http.Client
	appID, securityKey, productID string
}

func (s *lifetimeSamsung) checkValue(data string) string {
	mac := hmac.New(sha256.New, []byte(s.securityKey))
	_, _ = mac.Write([]byte(data))
	return base64.StdEncoding.EncodeToString(mac.Sum(nil))
}

func (s *lifetimeSamsung) verify(ctx context.Context, p lifetimeProof, _ string, _ bool) (lifetimeVerified, error) {
	country, customer, ok := strings.Cut(p.Aux, ":")
	if !ok || !lifetimeSamsungCountry.MatchString(country) || !validLifetimeOpaqueProof(customer) ||
		!validLifetimeOpaqueProof(p.Receipt) {
		return lifetimeVerified{}, errLifetimeProof
	}
	for page := 1; page <= 20; page++ {
		pageNumber := strconv.Itoa(page)
		const itemType = "1" // Non-consumable and limited-period products.
		body, err := json.Marshal(map[string]string{
			"AppID": s.appID, "CustomID": customer, "CountryCode": country,
			"ItemType": itemType, "PageNumber": pageNumber,
			"CheckValue": s.checkValue(s.appID + customer + country + itemType + pageNumber),
		})
		if err != nil {
			return lifetimeVerified{}, errLifetimeProvider
		}
		request, err := http.NewRequestWithContext(ctx, http.MethodPost,
			"https://checkoutapi.samsungcheckout.com/openapi/invoice/list", bytes.NewReader(body))
		if err != nil {
			return lifetimeVerified{}, errLifetimeProvider
		}
		request.Header.Set("Content-Type", "application/json")
		request.Header.Set("Accept", "application/json")
		var result struct {
			Code     string `json:"CPStatus"`
			Page     string `json:"CPResult"`
			Invoices []struct {
				Invoice   string `json:"InvoiceID"`
				Product   string `json:"ItemID"`
				Type      int    `json:"ItemType"`
				Cancelled *bool  `json:"CancelStatus"`
			} `json:"InvoiceDetails"`
		}
		status, err := lifetimeRequest(s.client, request, &result)
		if err != nil || status != http.StatusOK || result.Code != "100000" || len(result.Invoices) > 100 {
			return lifetimeVerified{}, errLifetimeProvider
		}
		for _, invoice := range result.Invoices {
			if invoice.Invoice != p.Receipt {
				continue
			}
			if invoice.Product != s.productID || invoice.Type != 2 {
				return lifetimeVerified{}, errLifetimeProof
			}
			if invoice.Cancelled == nil {
				return lifetimeVerified{}, errLifetimeProvider
			}
			return lifetimeVerified{invoice.Invoice, !*invoice.Cancelled, p}, nil
		}
		if result.Page == "EOF" {
			return lifetimeVerified{}, errLifetimeProof
		}
		if result.Page != "hasNext:TRUE" {
			return lifetimeVerified{}, errLifetimeProvider
		}
	}
	return lifetimeVerified{}, errLifetimeProvider
}
