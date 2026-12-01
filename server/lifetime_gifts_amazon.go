package main

import (
	"context"
	"encoding/base64"
	"errors"
	"net/http"
	"strings"
	"time"

	bolt "go.etcd.io/bbolt"
)

var errAmazonGiftGone = errors.New("verified Amazon gift invalidated")

// Amazon's purchase API carries a SKU rather than an app order reference.
// The server checks the reserved buyer, time window, and globally unique
// verified receipt. The app keeps at most one open order per buyer.
func (a *lifetimeAmazon) giftPayment(ctx context.Context, envelope string, live bool) (nativeGiftPayment, error) {
	fields := strings.Split(envelope, ".")
	if len(fields) != 3 || !webGiftOrderID.MatchString(fields[0]) {
		return nativeGiftPayment{}, errLifetimeProof
	}
	user, userErr := base64.RawURLEncoding.DecodeString(fields[1])
	receipt, receiptErr := base64.RawURLEncoding.DecodeString(fields[2])
	if userErr != nil || receiptErr != nil || base64.RawURLEncoding.EncodeToString(user) != fields[1] ||
		base64.RawURLEncoding.EncodeToString(receipt) != fields[2] {
		return nativeGiftPayment{}, errLifetimeProof
	}
	proof := lifetimeProof{Store: "amazon", Receipt: string(receipt), Aux: string(user)}
	body, status, err := a.lookup(ctx, proof)
	if status == http.StatusGone {
		return nativeGiftPayment{}, errAmazonGiftGone
	}
	if errors.Is(err, errLifetimeProof) || status == http.StatusBadRequest || status == http.StatusNotFound {
		return nativeGiftPayment{}, errLifetimeProof
	}
	if err != nil || status != http.StatusOK {
		return nativeGiftPayment{}, errLifetimeProvider
	}
	if body.SKU != nativeGiftSKU || body.Type != "CONSUMABLE" || body.Receipt != proof.Receipt ||
		body.Test == live || body.Purchased <= 0 || (body.Quantity != nil && *body.Quantity != 1) {
		return nativeGiftPayment{}, errLifetimeProof
	}
	return nativeGiftPayment{order: fields[0], receipt: envelope, key: proof.Receipt, consumed: true,
		revoked: body.Cancelled != nil, purchased: time.UnixMilli(body.Purchased)}, nil
}

// Fire OS sends notifyFulfillment only after the server commits delivery.
func (a *lifetimeAmazon) completeGift(context.Context, string) error { return nil }

// Amazon can replay an older unacknowledged receipt during the next checkout.
// Resume its original reservation instead of assigning it to a newer recipient.
func (g *webGiftService) resolveAmazonGift(payment *nativeGiftPayment, buyer string) error {
	return g.accounts.db.View(func(tx *bolt.Tx) error {
		index := tx.Bucket(nativeGiftReceipts)
		id := string(index.Get([]byte("amazon:" + lifetimeDigest(payment.key))))
		if id == "" || id == payment.order {
			return nil
		}
		previous, err := readWebGift(tx, id)
		if err != nil || previous.Buyer != buyer || previous.Store != "amazon" || previous.Live != g.live {
			return errLifetimeProof
		}
		payment.order, payment.receipt = previous.ID, previous.Receipt
		return nil
	})
}
