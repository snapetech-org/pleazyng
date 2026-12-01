package main

import (
	"context"
	"errors"
	"io"
	"net/http"
	"strings"
	"time"

	bolt "go.etcd.io/bbolt"
)

type paymentwallGiftProvider struct {
	handler *lgPaymentwallHandler
	sku     string
}

func paymentwallGiftUID(order string) string { return strings.ReplaceAll(order, "-", "") }

func paymentwallGiftOrder(uid string) string {
	if !lgPaymentwallUIDPattern.MatchString(uid) {
		return ""
	}
	return uid[:8] + "-" + uid[8:12] + "-" + uid[12:16] + "-" + uid[16:20] + "-" + uid[20:]
}

func (p *paymentwallGiftProvider) payment(payment lgPaymentwallPayment, ref string) (nativeGiftPayment, error) {
	order := paymentwallGiftOrder(payment.UID)
	if order == "" || !lgPaymentwallReferencePattern.MatchString(ref) || payment.ProductID != p.sku ||
		payment.ID != ref || payment.Object != "payment" || payment.Amount != "2.99" ||
		payment.Currency != lgPaymentwallCurrency || payment.Refunded == nil {
		return nativeGiftPayment{}, errLifetimeProof
	}
	if !*payment.Refunded && payment.Risk != "approved" {
		return nativeGiftPayment{}, errNativeGiftPending
	}
	return nativeGiftPayment{order: order, receipt: ref, consumed: true, revoked: *payment.Refunded}, nil
}

func (p *paymentwallGiftProvider) giftPayment(ctx context.Context, receipt string, live bool) (nativeGiftPayment, error) {
	if !live || !lgPaymentwallReferencePattern.MatchString(receipt) {
		return nativeGiftPayment{}, errLifetimeProof
	}
	payment, found, err := p.handler.statusAPI.queryByReference(ctx, receipt)
	if err != nil || !found {
		return nativeGiftPayment{}, errLifetimeProvider
	}
	return p.payment(payment, receipt)
}

func (p *paymentwallGiftProvider) discoverGift(ctx context.Context, order webGiftOrder) (nativeGiftPayment, error) {
	if !order.Live {
		return nativeGiftPayment{}, errLifetimeProof
	}
	payments, err := p.handler.statusAPI.queryByUIDAndProduct(ctx, paymentwallGiftUID(order.ID), p.sku)
	if err != nil {
		return nativeGiftPayment{}, errLifetimeProvider
	}
	return singleGiftPayment(payments, func(item lgPaymentwallPayment) (nativeGiftPayment, error) {
		return p.payment(item, item.ID)
	})
}

func (p *paymentwallGiftProvider) completeGift(context.Context, string) error { return nil }

func (p *paymentwallGiftProvider) serveCheckout(w http.ResponseWriter, r *http.Request) {
	h := p.handler
	g := h.gifts
	w.Header().Set("Cache-Control", "no-store")
	id := r.PathValue("order")
	if g == nil || !g.nativeSales["lg"] || !webGiftOrderID.MatchString(id) ||
		rejectLGPaymentwallOrigin(w, r, h.config.allowedOrigins) {
		http.NotFound(w, r)
		return
	}
	if _, ok := h.admit(w, r, "gift-checkout", id); !ok {
		return
	}
	var order webGiftOrder
	err := g.accounts.db.View(func(tx *bolt.Tx) error {
		var err error
		order, err = readWebGift(tx, id)
		return err
	})
	if err != nil || order.Store != "lg" || !order.Live || order.Paid || order.Revoked ||
		!order.Created.Add(30*time.Minute).After(g.accounts.now()) {
		http.Error(w, "Gift checkout expired", http.StatusGone)
		return
	}
	h.writeCheckout(w, paymentwallGiftUID(id), p.sku, true, false)
}

func (h *lgPaymentwallHandler) isGiftSKU(sku string) bool {
	if h.gifts == nil {
		return false
	}
	p, ok := h.gifts.native["lg"].(*paymentwallGiftProvider)
	return ok && p.sku == sku
}

// The existing ingress has already verified Paymentwall's IP and signature.
func (h *lgPaymentwallHandler) serveGiftPingback(w http.ResponseWriter, r *http.Request, uid, ref string, event int) {
	g := h.gifts
	id := paymentwallGiftOrder(uid)
	var order webGiftOrder
	err := g.accounts.db.View(func(tx *bolt.Tx) error {
		var err error
		order, err = readWebGift(tx, id)
		return err
	})
	if errors.Is(err, errWebGiftUnavailable) || (err == nil && (order.Store != "lg" || !order.Live)) {
		_, _ = io.WriteString(w, "OK")
		return
	}
	if err == nil {
		switch event {
		case 0, 201:
			var payment nativeGiftPayment
			payment, err = g.native["lg"].giftPayment(r.Context(), ref, g.live)
			if err == nil && payment.order != id {
				err = errLifetimeProof
			}
			if err == nil {
				err = g.acceptNativePayment(r.Context(), "lg", "", payment)
			}
		case 2, 202, 203, 220:
			if order.Receipt == "" || order.Receipt == ref {
				err = g.revoke(id, ref)
			}
		}
	}
	if err != nil && !errors.Is(err, errNativeGiftRevoked) {
		http.Error(w, "Gift payment status is unavailable", http.StatusServiceUnavailable)
		return
	}
	_, _ = io.WriteString(w, "OK")
}
