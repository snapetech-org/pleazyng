package main

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"testing"
	"time"
)

type lifetimeRoundTrip func(*http.Request) (*http.Response, error)

func (f lifetimeRoundTrip) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

func lifetimeTestResponse(body string, status int) (*http.Response, error) {
	return &http.Response{StatusCode: status, Body: io.NopCloser(strings.NewReader(body))}, nil
}

func TestLifetimePlayPurchaseVerification(t *testing.T) {
	const receipt = "submitted-purchase-token"
	proof := lifetimeProof{Store: "play", Receipt: receipt}
	for _, test := range []struct {
		name, state, item, consumption, extra string
		want                                  bool
	}{
		{"valid", "PURCHASED", lgPaymentwallProductSKU, "CONSUMPTION_STATE_YET_TO_BE_CONSUMED", "", true},
		{"pending", "PENDING", lgPaymentwallProductSKU, "CONSUMPTION_STATE_YET_TO_BE_CONSUMED", "", false},
		{"refund", "CANCELLED", lgPaymentwallProductSKU, "CONSUMPTION_STATE_YET_TO_BE_CONSUMED", "", false},
		{"consumed", "PURCHASED", lgPaymentwallProductSKU, "CONSUMPTION_STATE_CONSUMED", "", false},
		{"different product", "PURCHASED", "another_sku", "CONSUMPTION_STATE_YET_TO_BE_CONSUMED", "", false},
		{"test receipt", "PURCHASED", lgPaymentwallProductSKU, "CONSUMPTION_STATE_YET_TO_BE_CONSUMED", `,"testPurchaseContext":{}`, false},
	} {
		t.Run(test.name, func(t *testing.T) {
			client := &http.Client{Transport: lifetimeRoundTrip(func(r *http.Request) (*http.Response, error) {
				if r.URL.Host != "androidpublisher.googleapis.com" || !strings.HasSuffix(r.URL.Path, "/applications/"+lifetimeBundle+"/purchases/productsv2/tokens/"+receipt) ||
					r.Header.Get("Authorization") != "Bearer mock-access-token" {
					t.Fatalf("unexpected request to Play")
				}
				return lifetimeTestResponse(`{"purchaseStateContext":{"purchaseState":"`+test.state+`"},"productLineItem":[{"productId":"`+test.item+
					`","productOfferDetails":{"consumptionState":"`+test.consumption+`"}}]`+test.extra+`}`, 200)
			})}
			verifier := lifetimePlay{client: client, token: "mock-access-token", expires: time.Now().Add(time.Hour)}
			result, err := verifier.verify(context.Background(), proof, "account", true)
			if result.owned != test.want || (test.want && (err != nil || result.id != receipt)) {
				t.Fatalf("owned=%v, err=%v", result.owned, err)
			}
		})
	}
}

func TestLifetimeSamsungInvoiceChecksProductAndRefund(t *testing.T) {
	const receipt = "samsung-invoice-001"
	const customer = "samsung-customer-001"
	state := "false"
	verifier := lifetimeSamsung{appID: "123456", securityKey: "test-security-key", productID: "lifetime-sku"}
	verifier.client = &http.Client{Transport: lifetimeRoundTrip(func(r *http.Request) (*http.Response, error) {
		var body map[string]string
		if r.URL.Host != "checkoutapi.samsungcheckout.com" || r.URL.Path != "/openapi/invoice/list" ||
			json.NewDecoder(r.Body).Decode(&body) != nil || body["CustomID"] != customer ||
			body["CheckValue"] != verifier.checkValue("123456"+customer+"CA11") {
			t.Fatalf("unexpected Samsung request")
		}
		return lifetimeTestResponse(`{"CPStatus":"100000","CPResult":"EOF","InvoiceDetails":[{"InvoiceID":"`+
			receipt+`","ItemID":"lifetime-sku","ItemType":2,"CancelStatus":`+state+`}]}`, 200)
	})}
	proof := lifetimeProof{Store: "samsung", Receipt: receipt, Aux: "CA:" + customer}
	verified, err := verifier.verify(context.Background(), proof, "account", true)
	if err != nil || !verified.owned {
		t.Fatalf("eligible purchase rejected")
	}
	state = "true"
	refunded, err := verifier.verify(context.Background(), proof, "account", false)
	if err != nil || refunded.owned {
		t.Fatalf("refunded purchase still owned")
	}
}

func TestLifetimeAmazonReceiptChecksCancellation(t *testing.T) {
	const receipt = "amazon-receipt-001"
	proof := lifetimeProof{Store: "amazon", Receipt: receipt, Aux: "amazon-customer-001"}
	cancelled := "null"
	verifier := lifetimeAmazon{secret: "example-shared-secret"}
	verifier.client = &http.Client{Transport: lifetimeRoundTrip(func(r *http.Request) (*http.Response, error) {
		if r.URL.Host != "appstore-sdk.amazon.com" || !strings.HasSuffix(r.URL.Path, "/user/"+proof.Aux+"/receiptId/"+receipt) {
			t.Fatalf("unexpected Amazon request")
		}
		return lifetimeTestResponse(`{"productId":"pleazyng_lifetime_unlock","receiptId":"`+receipt+`","productType":"ENTITLED","testTransaction":false,"cancelDate":`+cancelled+`}`, 200)
	})}
	for _, test := range []struct {
		state string
		owned bool
	}{{"null", true}, {"123", false}} {
		cancelled = test.state
		result, err := verifier.verify(context.Background(), proof, "account", true)
		if err != nil || result.owned != test.owned {
			t.Fatalf("owned=%v, err=%v", result.owned, err)
		}
	}
}
