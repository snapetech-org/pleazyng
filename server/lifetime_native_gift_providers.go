package main

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"
)

func (a *lifetimeApple) giftPayment(ctx context.Context, receipt string, live bool) (nativeGiftPayment, error) {
	if !appleTransactionID.MatchString(receipt) {
		return nativeGiftPayment{}, errLifetimeProof
	}
	host, environment := "https://api.storekit-sandbox.apple.com", "Sandbox"
	if live {
		host, environment = "https://api.storekit.apple.com", "Production"
	}
	tx, err := a.transaction(ctx, host, receipt)
	if err != nil {
		return nativeGiftPayment{}, err
	}
	if tx.BundleID != lifetimeBundle || tx.ProductID != nativeGiftSKU || tx.TransactionID != receipt ||
		tx.Environment != environment || tx.Type != "Consumable" || tx.Owner != "PURCHASED" || tx.Quantity != 1 {
		return nativeGiftPayment{}, errLifetimeProof
	}
	return nativeGiftPayment{
		order: strings.ToLower(tx.AccountToken), receipt: receipt, consumed: true, revoked: tx.RevocationDate != 0,
	}, nil
}

// StoreKit finishes the transaction on the buyer's device after fulfillment.
func (a *lifetimeApple) completeGift(context.Context, string) error { return nil }

func (p *lifetimePlay) giftPayment(ctx context.Context, receipt string, live bool) (nativeGiftPayment, error) {
	if !validLifetimeOpaqueProof(receipt) {
		return nativeGiftPayment{}, errLifetimeProof
	}
	token, err := p.accessToken(ctx)
	if err != nil {
		return nativeGiftPayment{}, err
	}
	endpoint := "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/" + lifetimeBundle +
		"/purchases/productsv2/tokens/" + url.PathEscape(receipt)
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return nativeGiftPayment{}, errLifetimeProvider
	}
	request.Header.Set("Authorization", "Bearer "+token)
	var result struct {
		Buyer string    `json:"obfuscatedExternalAccountId"`
		Order string    `json:"obfuscatedExternalProfileId"`
		Test  *struct{} `json:"testPurchaseContext"`
		State struct {
			Value string `json:"purchaseState"`
		} `json:"purchaseStateContext"`
		Items []struct {
			Product string `json:"productId"`
			Offer   struct {
				Consumption string `json:"consumptionState"`
				Quantity    int    `json:"quantity"`
				Remaining   int    `json:"refundableQuantity"`
			} `json:"productOfferDetails"`
		} `json:"productLineItem"`
	}
	status, err := lifetimeRequest(p.client, request, &result)
	if status == http.StatusNotFound || status == http.StatusGone {
		return nativeGiftPayment{}, errLifetimeProof
	}
	if err != nil || status != http.StatusOK {
		return nativeGiftPayment{}, errLifetimeProvider
	}
	if (result.Test == nil) != live || len(result.Items) != 1 || result.Items[0].Product != nativeGiftSKU {
		return nativeGiftPayment{}, errLifetimeProof
	}
	offer := result.Items[0].Offer
	if result.State.Value == "PENDING" && offer.Quantity == 1 {
		return nativeGiftPayment{order: result.Order, buyer: result.Buyer, receipt: receipt, pending: true}, nil
	}
	if offer.Quantity != 1 || (result.State.Value != "PURCHASED" && result.State.Value != "CANCELLED") ||
		(offer.Consumption != "CONSUMPTION_STATE_CONSUMED" && offer.Consumption != "CONSUMPTION_STATE_YET_TO_BE_CONSUMED") {
		return nativeGiftPayment{}, errLifetimeProof
	}
	return nativeGiftPayment{order: result.Order, buyer: result.Buyer, receipt: receipt,
		consumed: offer.Consumption == "CONSUMPTION_STATE_CONSUMED",
		revoked:  result.State.Value == "CANCELLED" || offer.Remaining == 0,
	}, nil
}

func (p *lifetimePlay) completeGift(ctx context.Context, receipt string) error {
	token, err := p.accessToken(ctx)
	if err != nil {
		return err
	}
	endpoint := "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/" + lifetimeBundle +
		"/purchases/products/" + nativeGiftSKU + "/tokens/" + url.PathEscape(receipt) + ":consume"
	request, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, nil)
	if err != nil {
		return errLifetimeProvider
	}
	request.Header.Set("Authorization", "Bearer "+token)
	status, err := lifetimeRequest(p.client, request, nil)
	if err != nil || (status != http.StatusOK && status != http.StatusNoContent) {
		return errLifetimeProvider
	}
	return nil
}

func decodeGiftNotification(w http.ResponseWriter, r *http.Request, value any) bool {
	decoder := json.NewDecoder(http.MaxBytesReader(w, r.Body, 64<<10))
	if decoder.Decode(value) != nil || decoder.Decode(new(any)) != io.EOF {
		http.Error(w, "Invalid notification", http.StatusBadRequest)
		return false
	}
	return true
}

func (g *webGiftService) appleGiftNotification(w http.ResponseWriter, r *http.Request) {
	ip, err := g.accounts.clientIPs.resolve(r)
	if err != nil || !g.accounts.requestRate.allow("apple-gift:"+ip, g.accounts.now()) ||
		!g.webhookGlobal.allow("apple", g.accounts.now()) {
		markRateLimit(w, "Too many gift notifications", time.Second)
		return
	}
	var input struct {
		Signed string `json:"signedPayload"`
	}
	if !requireJSON(w, r) || !decodeGiftNotification(w, r, &input) {
		return
	}
	var event struct {
		Type string `json:"notificationType"`
		Data struct {
			Bundle            string `json:"bundleId"`
			Environment       string `json:"environment"`
			SignedTransaction string `json:"signedTransactionInfo"`
		} `json:"data"`
	}
	if err := lifetimeAppleSigned(input.Signed, &event); err != nil {
		http.Error(w, "Invalid notification", http.StatusBadRequest)
		return
	}
	environment := "Sandbox"
	if g.live {
		environment = "Production"
	}
	if event.Data.Bundle != lifetimeBundle || event.Data.Environment != environment ||
		(event.Type != "ONE_TIME_CHARGE" && event.Type != "REFUND" && event.Type != "REVOKE") {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	tx, err := lifetimeAppleJWS(event.Data.SignedTransaction)
	if err != nil {
		http.Error(w, "Invalid transaction", http.StatusBadRequest)
		return
	}
	if tx.BundleID != lifetimeBundle || tx.Environment != environment || tx.ProductID != nativeGiftSKU ||
		!webGiftOrderID.MatchString(strings.ToLower(tx.AccountToken)) {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	if !g.accounts.takeVerifier() {
		markRateLimit(w, "Too many billing requests", time.Second)
		return
	}
	defer g.accounts.releaseVerifier()
	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()
	payment, err := g.native["apple"].giftPayment(ctx, tx.TransactionID, g.live)
	if err == nil {
		err = g.acceptNativePayment(ctx, "apple", "", payment)
	}
	if err != nil && err != errLifetimeProof && err != errNativeGiftRevoked {
		lifetimeStatus(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

type playGiftVoids struct {
	Page struct {
		Next string `json:"nextPageToken"`
	} `json:"tokenPagination"`
	Purchases []struct {
		Token string `json:"purchaseToken"`
	} `json:"voidedPurchases"`
}

func (p *lifetimePlay) giftVoids(ctx context.Context, start, end time.Time, page string) (playGiftVoids, error) {
	token, err := p.accessToken(ctx)
	if err != nil {
		return playGiftVoids{}, err
	}
	query := url.Values{
		"startTime":                         {strconv.FormatInt(start.UnixMilli(), 10)},
		"endTime":                           {strconv.FormatInt(end.UnixMilli(), 10)},
		"maxResults":                        {"200"},
		"includeQuantityBasedPartialRefund": {"true"},
	}
	if page != "" {
		query.Set("token", page)
	}
	endpoint := "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/" + lifetimeBundle +
		"/purchases/voidedpurchases?" + query.Encode()
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return playGiftVoids{}, errLifetimeProvider
	}
	request.Header.Set("Authorization", "Bearer "+token)
	var result playGiftVoids
	if status, err := lifetimeRequest(p.client, request, &result); err != nil || status != http.StatusOK {
		return playGiftVoids{}, errLifetimeProvider
	}
	return result, nil
}
