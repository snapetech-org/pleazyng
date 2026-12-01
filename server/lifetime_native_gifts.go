package main

import (
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"log"
	"net/http"
	"strings"
	"time"

	bolt "go.etcd.io/bbolt"
)

const nativeGiftSKU = "pleazyng_lifetime_gift"

var (
	nativeGiftPending    = []byte("native-gift-pending")
	errNativeGiftPending = errors.New("store payment pending")
	errNativeGiftRevoked = errors.New("store payment revoked")
	nativeGiftWork       = []byte("native-gift-work")
	nativeGiftReceipts   = []byte("native-gift-receipts")
)

type nativeGiftPayment struct {
	order, receipt, buyer      string
	revoked, consumed, pending bool
}

type nativeGiftProvider interface {
	giftPayment(context.Context, string, bool) (nativeGiftPayment, error)
	completeGift(context.Context, string) error
}

func nativeWorkKey(id string, due time.Time) []byte {
	key := make([]byte, 8, 8+len(id))
	binary.BigEndian.PutUint64(key, uint64(due.Unix()))
	return append(key, id...)
}

func saveNativeGift(tx *bolt.Tx, order webGiftOrder, due time.Time) error {
	queue := tx.Bucket(nativeGiftWork)
	if !order.NextCheck.IsZero() {
		if err := queue.Delete(nativeWorkKey(order.ID, order.NextCheck)); err != nil {
			return err
		}
	}
	if !due.IsZero() {
		if err := queue.Put(nativeWorkKey(order.ID, due), nil); err != nil {
			return err
		}
	}
	order.NextCheck = due
	return saveWebGift(tx, order)
}

func (g *webGiftService) nativeOrder(w http.ResponseWriter, r *http.Request) {
	store := r.URL.Query().Get("store")
	if !g.nativeSales[store] {
		http.NotFound(w, r)
		return
	}
	a := g.accounts
	digest, buyer, err := a.session(r)
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	var input struct{ Email, Confirm string }
	if !requireJSON(w, r) || !decodeLGPaymentwallJSON(w, r, &input) {
		return
	}
	email := strings.TrimSpace(input.Email)
	if !webGiftEmailValid(email) || email != strings.TrimSpace(input.Confirm) {
		http.Error(w, "Confirm the recipient email", http.StatusBadRequest)
		return
	}
	now := a.now().UTC()
	if !a.userRate.allow("gift-order:"+buyer.ID, now) || !g.checkoutGlobal.allow("native", now) {
		markRateLimit(w, "Too many gift requests", time.Minute)
		return
	}
	order := webGiftOrder{ID: lifetimeID(), Email: email, Nonce: lifetimeID(), Store: store, Buyer: buyer.ID, Created: now, Live: g.live}
	err = a.db.Update(func(tx *bolt.Tx) error {
		if _, _, err := a.authenticated(tx, digest); err != nil {
			return err
		}
		pending := tx.Bucket(nativeGiftPending)
		cursor := pending.Cursor()
		count := 0
		for key, _ := cursor.First(); key != nil; key, _ = cursor.Next() {
			count++
			if count >= 2000 {
				return errWebGiftBusy
			}
		}
		if err := pending.Put([]byte(order.ID), nil); err != nil {
			return err
		}
		return saveNativeGift(tx, order, now.Add(30*24*time.Hour))
	})
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	lifetimeReply(w, map[string]string{"order": order.ID, "buyer": lifetimeDigest(buyer.ID)})
}

func (g *webGiftService) nativePurchase(w http.ResponseWriter, r *http.Request) {
	store := r.URL.Query().Get("store")
	provider := g.native[store]
	if provider == nil {
		http.NotFound(w, r)
		return
	}
	a := g.accounts
	_, buyer, err := a.session(r)
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	var input struct{ Receipt string }
	if !requireJSON(w, r) || !decodeLGPaymentwallJSON(w, r, &input) {
		return
	}
	if !a.userRate.allow("gift-purchase:"+buyer.ID, a.now()) || !a.takeVerifier() {
		markRateLimit(w, "Too many billing requests", time.Second)
		return
	}
	defer a.releaseVerifier()
	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()
	payment, err := provider.giftPayment(ctx, input.Receipt, g.live)
	if err == nil {
		err = g.acceptNativePayment(ctx, store, buyer.ID, payment)
	}
	switch {
	case errors.Is(err, errNativeGiftPending):
		lifetimeReply(w, map[string]bool{"pending": true})
		return
	case errors.Is(err, errNativeGiftRevoked):
		lifetimeReply(w, map[string]bool{"revoked": true})
		return
	}
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// Bind the verified transaction to the server-reserved recipient. Persist it
// before acknowledging Play, so a crash between consume and mail can recover.
func (g *webGiftService) acceptNativePayment(ctx context.Context, store, buyer string, p nativeGiftPayment) error {
	if !webGiftOrderID.MatchString(p.order) || p.receipt == "" {
		return errLifetimeProof
	}
	var ready bool
	err := g.accounts.db.Update(func(tx *bolt.Tx) error {
		order, err := readWebGift(tx, p.order)
		if errors.Is(err, errWebGiftUnavailable) {
			return errLifetimeProof
		}
		if err != nil {
			return err
		}
		if order.Store != store || order.Live != g.live || (buyer != "" && order.Buyer != buyer) ||
			(store == "play" && p.buyer != lifetimeDigest(order.Buyer)) ||
			(order.Receipt != "" && order.Receipt != p.receipt) {
			return errLifetimeProof
		}
		if order.Revoked {
			return errNativeGiftRevoked
		}
		index := tx.Bucket(nativeGiftReceipts)
		key := []byte(store + ":" + lifetimeDigest(p.receipt))
		if existing := index.Get(key); existing != nil && string(existing) != order.ID {
			return errLifetimeProof
		}

		if order.Paid || p.revoked {
			ready = true
			return nil
		}
		if order.Receipt == "" {
			order.Receipt = p.receipt
			if err := index.Put(key, []byte(order.ID)); err != nil {
				return err
			}
			if err := tx.Bucket(nativeGiftPending).Delete([]byte(order.ID)); err != nil {
				return err
			}
			return saveNativeGift(tx, order, g.accounts.now().Add(time.Minute))
		}
		return nil
	})
	if err != nil {
		return err
	}
	if p.revoked {
		if err := g.revoke(p.order, p.receipt); err != nil {
			return err
		}
		return errNativeGiftRevoked
	}
	if ready {
		return nil
	}
	if p.pending {
		return errNativeGiftPending
	}
	if !p.consumed {
		if err := g.native[store].completeGift(ctx, p.receipt); err != nil {
			return err
		}
	}
	return g.accounts.db.Update(func(tx *bolt.Tx) error {
		order, err := readWebGift(tx, p.order)
		if err != nil {
			return err
		}
		if order.Revoked {
			return errNativeGiftRevoked
		}
		if order.Paid {
			return nil
		}
		order.Paid, order.Payment = true, p.receipt
		order.NextMail = g.accounts.now().UTC()
		if err := tx.Bucket(webGiftMail).Put([]byte(order.ID), nil); err != nil {
			return err
		}
		return saveNativeGift(tx, order, g.accounts.now().Add(6*time.Hour))
	})
}

func (g *webGiftService) processNativeWork(ctx context.Context) {
	var ids []string
	now := g.accounts.now()
	_ = g.accounts.db.View(func(tx *bolt.Tx) error {
		cursor := tx.Bucket(nativeGiftWork).Cursor()
		for key, _ := cursor.First(); key != nil && len(ids) < 4; key, _ = cursor.Next() {
			if binary.BigEndian.Uint64(key[:8]) > uint64(now.Unix()) {
				break
			}
			ids = append(ids, string(key[8:]))
		}
		return nil
	})
	for _, id := range ids {
		if ctx.Err() != nil {
			return
		}
		g.checkNativeGift(ctx, id, now)
	}
}

func (g *webGiftService) checkNativeGift(ctx context.Context, id string, now time.Time) {
	var order webGiftOrder
	var check bool
	err := g.accounts.db.Update(func(tx *bolt.Tx) error {
		var err error
		order, err = readWebGift(tx, id)
		if err != nil || order.NextCheck.IsZero() || order.NextCheck.After(now) {
			return err
		}
		if order.Revoked {
			return saveNativeGift(tx, order, time.Time{})
		}
		if order.Store == "" || order.Live != g.live || g.native[order.Store] == nil {
			return saveNativeGift(tx, order, now.Add(24*time.Hour))
		}
		if order.Receipt == "" {
			if err := tx.Bucket(nativeGiftPending).Delete([]byte(id)); err != nil {
				return err
			}
			if err := tx.Bucket(nativeGiftWork).Delete(nativeWorkKey(order.ID, order.NextCheck)); err != nil {
				return err
			}
			return tx.Bucket(webGiftOrders).Delete([]byte(id))
		}
		delay := 6 * time.Hour
		if !order.Paid {
			delay = 5 * time.Minute
		}
		check = true
		return saveNativeGift(tx, order, now.Add(delay))
	})
	if err != nil || !check {
		return
	}
	ctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	payment, err := g.native[order.Store].giftPayment(ctx, order.Receipt, order.Live)
	if err == nil && payment.order == id {
		_ = g.acceptNativePayment(ctx, order.Store, order.Buyer, payment)
	}
}

type giftVoidCursor struct {
	End, PageEnd time.Time
	Page         string
}

var giftPlayVoidCursor = []byte("play-voided-cursor")

func (g *webGiftService) checkPlayGiftVoids(ctx context.Context) {
	play, ok := g.native["play"].(*lifetimePlay)
	if !ok {
		return
	}
	var last, current giftVoidCursor
	now := g.accounts.now()
	_ = g.accounts.db.View(func(tx *bolt.Tx) error {
		encoded := tx.Bucket(nativeGiftReceipts).Get(giftPlayVoidCursor)
		if encoded != nil {
			_ = json.Unmarshal(encoded, &last)
		}
		return nil
	})
	if last.Page == "" || now.Sub(last.PageEnd) > time.Hour {
		current.End = last.End
		current.PageEnd = now.Add(-2 * time.Minute)
		if current.PageEnd.Sub(last.End) < 15*time.Minute {
			return
		}
	} else {
		current = last
	}
	start := last.End.Add(-time.Hour)
	if limit := now.Add(-29 * 24 * time.Hour); start.Before(limit) {
		start = limit
	}
	ctx, cancel := context.WithTimeout(ctx, 8*time.Second)
	defer cancel()
	result, err := play.giftVoids(ctx, start, current.PageEnd, current.Page)
	if err != nil {
		log.Print("billing: Play gift refund scan unavailable")
		return
	}
	for _, record := range result.Purchases {
		if !validLifetimeOpaqueProof(record.Token) {
			continue
		}
		var id string
		_ = g.accounts.db.View(func(tx *bolt.Tx) error {
			id = string(tx.Bucket(nativeGiftReceipts).Get([]byte("play:" + lifetimeDigest(record.Token))))
			return nil
		})
		if id != "" && g.revoke(id, record.Token) != nil {
			return
		}
	}
	current.Page = result.Page.Next
	if current.Page == "" {
		current.End, current.PageEnd = current.PageEnd, time.Time{}
	}
	blob, err := json.Marshal(current)
	if err == nil {
		_ = g.accounts.db.Update(func(tx *bolt.Tx) error {
			return tx.Bucket(nativeGiftReceipts).Put(giftPlayVoidCursor, blob)
		})
	}
}
