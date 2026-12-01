package main

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"regexp"
	"strconv"
	"strings"
)

var samsungGiftInvoiceID = regexp.MustCompile(`^[A-Za-z0-9_-]{1,128}$`)

type samsungGiftProvider struct {
	store *lifetimeSamsung
	sku   string
}

type samsungGiftInvoice struct {
	ID        string `json:"InvoiceID"`
	Product   string `json:"ItemID"`
	Type      int    `json:"ItemType"`
	Cancelled *bool  `json:"CancelStatus"`
	Applied   *bool  `json:"AppliedStatus"`
}

func samsungGiftReceipt(country, order, invoice string) string {
	return country + ":" + order + ":" + invoice
}

func parseSamsungGiftReceipt(receipt string) (country, order, invoice string, ok bool) {
	country, rest, _ := strings.Cut(receipt, ":")
	order, invoice, ok = strings.Cut(rest, ":")
	return country, order, invoice, ok && lifetimeSamsungCountry.MatchString(country) &&
		webGiftOrderID.MatchString(order) && samsungGiftInvoiceID.MatchString(invoice)
}

func (p *samsungGiftProvider) call(ctx context.Context, action string, body map[string]string, output any) error {
	data, err := json.Marshal(body)
	if err != nil {
		return errLifetimeProvider
	}
	request, err := http.NewRequestWithContext(ctx, http.MethodPost,
		"https://checkoutapi.samsungcheckout.com/openapi/invoice/"+action, bytes.NewReader(data))
	if err != nil {
		return errLifetimeProvider
	}
	request.Header.Set("Content-Type", "application/json")
	request.Header.Set("Accept", "application/json")
	if status, err := lifetimeRequest(p.store.client, request, output); err != nil || status != http.StatusOK {
		return errLifetimeProvider
	}
	return nil
}

func (p *samsungGiftProvider) invoicePayment(i samsungGiftInvoice, country, order string) (nativeGiftPayment, error) {
	if i.Product != p.sku || i.Type != 1 || i.Cancelled == nil || i.Applied == nil ||
		!samsungGiftInvoiceID.MatchString(i.ID) {
		return nativeGiftPayment{}, errLifetimeProof
	}
	return nativeGiftPayment{order: order, receipt: samsungGiftReceipt(country, order, i.ID),
		context: country, consumed: *i.Applied, revoked: *i.Cancelled}, nil
}

func (p *samsungGiftProvider) lookup(ctx context.Context, country, order, invoice string) (nativeGiftPayment, error) {
	const itemType = "2" // Query all items. A gift invoice must report type 1.
	var matching []samsungGiftInvoice
	for page := 1; page <= 5; page++ {
		pageNumber := strconv.Itoa(page)
		body := map[string]string{"AppID": p.store.appID, "CustomID": order, "CountryCode": country,
			"ItemType": itemType, "PageNumber": pageNumber,
			"CheckValue": p.store.checkValue(p.store.appID + order + country + itemType + pageNumber)}
		var result struct {
			Code     string               `json:"CPStatus"`
			Page     string               `json:"CPResult"`
			Invoices []samsungGiftInvoice `json:"InvoiceDetails"`
		}
		if err := p.call(ctx, "list", body, &result); err != nil || result.Code != "100000" || len(result.Invoices) > 100 {
			return nativeGiftPayment{}, errLifetimeProvider
		}
		for _, item := range result.Invoices {
			if item.ID == invoice && invoice != "" {
				return p.invoicePayment(item, country, order)
			}
			if invoice == "" && item.Product == p.sku {
				matching = append(matching, item)
			}
		}
		if result.Page == "EOF" {
			return singleGiftPayment(matching, func(i samsungGiftInvoice) (nativeGiftPayment, error) {
				return p.invoicePayment(i, country, order)
			})
		}
		if result.Page != "hasNext:TRUE" {
			return nativeGiftPayment{}, errLifetimeProvider
		}
	}
	return nativeGiftPayment{}, errLifetimeProvider
}

func (p *samsungGiftProvider) giftPayment(ctx context.Context, receipt string, live bool) (nativeGiftPayment, error) {
	country, order, invoice, ok := parseSamsungGiftReceipt(receipt)
	if !ok || !live {
		return nativeGiftPayment{}, errLifetimeProof
	}
	return p.lookup(ctx, country, order, invoice)
}

func (p *samsungGiftProvider) discoverGift(ctx context.Context, order webGiftOrder) (nativeGiftPayment, error) {
	if !order.Live || !lifetimeSamsungCountry.MatchString(order.StoreContext) {
		return nativeGiftPayment{}, errLifetimeProof
	}
	return p.lookup(ctx, order.StoreContext, order.ID, "")
}

func (p *samsungGiftProvider) completeGift(ctx context.Context, receipt string) error {
	country, order, invoice, ok := parseSamsungGiftReceipt(receipt)
	if !ok {
		return errLifetimeProof
	}
	var result struct {
		Code string `json:"CPStatus"`
	}
	body := map[string]string{"AppID": p.store.appID, "CustomID": order, "CountryCode": country, "InvoiceID": invoice}
	if err := p.call(ctx, "apply", body, &result); err == nil && result.Code == "100000" {
		return nil
	}
	return errLifetimeProvider
}
