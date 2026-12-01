package main

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/http"
	"net/mail"
	"os"
	"regexp"
	"slices"
	"strings"
	"time"

	bolt "go.etcd.io/bbolt"
)

const giftOrigin = "https://billing.pleazyng.app"
const giftAmount = 299

var (
	webGiftOrders         = []byte("web-gift-orders")
	webGiftMail           = []byte("web-gift-mail")
	webGiftPending        = []byte("web-gift-pending")
	webGiftOrderID        = regexp.MustCompile(`^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$`)
	errWebGiftUnavailable = errors.New("gift is unavailable")
)

type webGiftOrder struct {
	ID, Email, Nonce, Session, Payment, ClaimedHandle, ClaimedID string
	Store, Buyer, Receipt, StoreContext                          string
	Created, NextMail, NextCheck                                 time.Time
	Paid, Revoked, Live                                          bool
	MailAttempts                                                 int
}

type giftCheckout interface {
	create(context.Context, string) (stripeGiftSession, error)
	session(context.Context, string) (stripeGiftSession, error)
	charge(context.Context, string) (stripeGiftCharge, error)
	paymentIntent(context.Context, string) (stripeGiftIntent, error)
}

type webGiftService struct {
	accounts                                  *lifetimeAccounts
	native                                    map[string]nativeGiftProvider
	nativeSales                               map[string]bool
	windowsGiftCheckout                       bool
	checkout                                  giftCheckout
	send                                      func(context.Context, string, string, string) error
	signingKey                                []byte
	webhookKey                                string
	stores                                    []string
	live, sells                               bool
	checkoutIP, checkoutGlobal, webhookGlobal *lgPaymentwallRateGate
}

func webGiftsFromEnv(a *lifetimeAccounts, providers map[string]nativeGiftProvider) (*webGiftService, error) {
	if !envEnabled("LIFETIME_WEB_GIFTS_ENABLED") {
		return nil, nil
	}
	stores := strings.Fields(os.Getenv("LIFETIME_WEB_GIFT_STORES"))
	if len(stores) == 0 {
		return nil, errors.New("configure LIFETIME_WEB_GIFT_STORES")
	}
	for _, store := range stores {
		if !slices.Contains(a.destinations, store) {
			return nil, errors.New("web gift store is not enabled for accounts")
		}
	}
	stripeKey, err := billingSecret("LIFETIME_GIFT_STRIPE_KEY")
	if err != nil {
		return nil, err
	}
	webhook, err := billingSecret("LIFETIME_GIFT_STRIPE_WEBHOOK")
	if err != nil {
		return nil, err
	}
	mailKey, err := billingSecret("LIFETIME_GIFT_RESEND_KEY")
	if err != nil {
		return nil, err
	}
	rawSign, err := billingSecret("LIFETIME_GIFT_LINK_KEY")
	if err != nil {
		return nil, err
	}
	signKey, err := hex.DecodeString(rawSign)
	from := strings.TrimSpace(os.Getenv("LIFETIME_GIFT_FROM_EMAIL"))
	live := envEnabled("LIFETIME_WEB_GIFTS_LIVE")
	mode := "test"
	if live {
		mode = "live"
	}
	if err != nil || len(signKey) != 32 || !strings.HasPrefix(mailKey, "re_") || !webGiftEmailValid(from) {
		return nil, errors.New("invalid web gift credentials, mode or sender")
	}
	client := newBillingProviderClient(5 * time.Second)
	s := newWebGiftService(a, signKey, webhook, stores)
	s.sells = envEnabled("LIFETIME_WEB_GIFT_CHECKOUT_ENABLED")
	if s.sells || stripeKey != "" || webhook != "" {
		if !strings.HasPrefix(webhook, "whsec_") ||
			(!strings.HasPrefix(stripeKey, "rk_"+mode+"_") && !strings.HasPrefix(stripeKey, "sk_"+mode+"_")) {
			return nil, errors.New("invalid Stripe gift credentials or mode")
		}
		s.checkout = &stripeGiftClient{client: client, key: stripeKey, tax: envEnabled("LIFETIME_GIFT_STRIPE_TAX")}
	}
	s.native, s.nativeSales = make(map[string]nativeGiftProvider), make(map[string]bool)
	for _, store := range strings.Fields(os.Getenv("LIFETIME_NATIVE_GIFT_STORES")) {
		if store == "microsoft" && slices.Contains(stores, store) && s.checkout != nil {
			s.windowsGiftCheckout = true
			continue
		}
		if !slices.Contains(stores, store) || providers[store] == nil {
			return nil, errors.New("native gift store requires a configured verifier and qualified gift destination")
		}
		s.native[store] = providers[store]
	}
	for _, store := range strings.Fields(os.Getenv("LIFETIME_NATIVE_GIFT_SALES")) {
		if !s.processesNativeGifts(store) {
			return nil, errors.New("native gift sales require native gift processing")
		}
		if store == "roku" && live && !envEnabled("LIFETIME_ROKU_GIFT_CERTIFIED") {
			return nil, errors.New("Roku gift sales require explicit production certification")
		}
		if (store == "lg" || store == "samsung") && !live {
			return nil, errors.New("LG and Samsung gift sales require a live provider project")
		}
		s.nativeSales[store] = true
	}
	s.send = giftResend(client, mailKey, from)
	s.live = live
	return s, nil
}

func newWebGiftService(a *lifetimeAccounts, key []byte, webhook string, stores []string) *webGiftService {
	return &webGiftService{accounts: a, signingKey: key, webhookKey: webhook, stores: stores,
		checkoutIP:     newLGPaymentwallRateGate(5, time.Minute, 4096),
		checkoutGlobal: newLGPaymentwallRateGate(30, time.Minute, 1),
		webhookGlobal:  newLGPaymentwallRateGate(120, time.Minute, 1)}
}

func webGiftEmailValid(value string) bool {
	if value == "" || len(value) > 254 || strings.ContainsAny(value, "\r\n\t ") {
		return false
	}
	addr, err := mail.ParseAddress(value)
	return err == nil && addr.Name == "" && addr.Address == value && strings.Contains(value, "@")
}

func readWebGift(tx *bolt.Tx, id string) (webGiftOrder, error) {
	var order webGiftOrder
	raw := tx.Bucket(webGiftOrders).Get([]byte(id))
	if raw == nil {
		return order, errWebGiftUnavailable
	}
	return order, json.Unmarshal(raw, &order)
}

func saveWebGift(tx *bolt.Tx, order webGiftOrder) error {
	value, err := json.Marshal(order)
	if err != nil {
		return err
	}
	return tx.Bucket(webGiftOrders).Put([]byte(order.ID), value)
}

func constantGiftOperator(r *http.Request, secret string) bool {
	return secret != "" && subtle.ConstantTimeCompare([]byte(secret), []byte(lifetimeBearer(r))) == 1
}

func (g *webGiftService) allowGrant(r *http.Request, count int) bool {
	return g != nil && g.live && count > 0 && slices.Contains(g.stores, r.URL.Query().Get("store"))
}

func (g *webGiftService) makeOrder(ctx context.Context, email string) (string, error) {
	_, checkout, err := g.makeStripeGiftOrder(ctx, email, "")
	return checkout, err
}

func (g *webGiftService) makeStripeGiftOrder(ctx context.Context, email, buyer string) (string, string, error) {
	now := g.accounts.now()
	order := webGiftOrder{ID: lifetimeID(), Email: email, Nonce: lifetimeID(), Created: now.UTC(), Live: g.live, Buyer: buyer}
	err := g.accounts.db.Update(func(tx *bolt.Tx) error {
		pending := tx.Bucket(webGiftPending)
		cursor := pending.Cursor()
		key, _ := cursor.First()
		for count := 0; key != nil; count++ {
			if count >= 2000 {
				return errWebGiftBusy
			}
			key, _ = cursor.Next()
		}
		if err := saveWebGift(tx, order); err != nil {
			return err
		}
		return tx.Bucket(webGiftPending).Put([]byte(order.ID), nil)
	})
	if err != nil {
		return "", "", err
	}
	session, err := g.checkout.create(ctx, order.ID)
	if err != nil {
		return "", "", err
	}
	if !stripeGiftSessionID.MatchString(session.ID) || session.Live != g.live || !stripeGiftURL(session.URL) {
		return "", "", errLifetimeProvider
	}
	if err = g.accounts.db.Update(func(tx *bolt.Tx) error {
		current, err := readWebGift(tx, order.ID)
		if err != nil {
			return err
		}
		if current.Revoked || current.Session != "" {
			return errWebGiftUnavailable
		}
		current.Session = session.ID
		if buyer != "" {
			if err := tx.Bucket(nativeGiftLatest).Put([]byte(buyer+":microsoft"), []byte(order.ID)); err != nil {
				return err
			}
		}
		return saveWebGift(tx, current)
	}); err != nil {
		return "", "", err
	}
	return order.ID, session.URL, nil
}

func (g *webGiftService) markPaid(session stripeGiftSession) error {
	return g.accounts.db.Update(func(tx *bolt.Tx) error {
		order, err := readWebGift(tx, session.Reference)
		if errors.Is(err, errWebGiftUnavailable) {
			return nil
		}
		if err != nil {
			return err
		}
		if order.Store != "" || order.Session != session.ID || order.Live != session.Live {
			return errLifetimeProof
		}
		if order.Revoked || order.Paid {
			return nil
		}
		order.Paid, order.Payment = true, session.Payment
		order.NextMail = g.accounts.now().UTC()
		if err := tx.Bucket(webGiftMail).Put([]byte(order.ID), nil); err != nil {
			return err
		}
		if err := tx.Bucket(webGiftPending).Delete([]byte(order.ID)); err != nil {
			return err
		}
		return saveWebGift(tx, order)
	})
}

// Refunds and chargebacks win against duplicate or out-of-order fulfillment.
func (g *webGiftService) revoke(orderID, payment string) error {
	return g.accounts.db.Update(func(tx *bolt.Tx) error {
		order, err := readWebGift(tx, orderID)
		if errors.Is(err, errWebGiftUnavailable) {
			return nil
		}
		if err != nil {
			return err
		}
		if order.Revoked || order.Live != g.live {
			return nil
		}
		if order.Payment != "" && order.Payment != payment {
			return errLifetimeProof
		}
		if order.ClaimedID != "" && order.Live {
			user, err := lifetimeLoad(tx, order.ClaimedHandle)
			if err != nil && !errors.Is(err, errLifetimeUnauthorized) {
				return err
			}
			if err == nil && user.ID == order.ClaimedID && user.WebGiftCount > 0 {
				user.WebGiftCount--
				if err := lifetimeSave(tx, order.ClaimedHandle, user); err != nil {
					return err
				}
			}
		}
		order.Revoked = true
		order.Email, order.Nonce = "", ""
		if err := tx.Bucket(webGiftMail).Delete([]byte(order.ID)); err != nil {
			return err
		}
		if err := tx.Bucket(webGiftPending).Delete([]byte(order.ID)); err != nil {
			return err
		}
		if order.Store != "" {
			if err := tx.Bucket(nativeGiftPending).Delete([]byte(order.ID)); err != nil {
				return err
			}
			return saveNativeGift(tx, order, time.Time{})
		}
		return saveWebGift(tx, order)
	})
}

func (g *webGiftService) token(order webGiftOrder) string {
	mac := hmac.New(sha256.New, g.signingKey)
	_, _ = mac.Write([]byte("pleazyng-gift-claim-v1:" + order.ID + ":" + order.Nonce))
	return order.ID + "." + hex.EncodeToString(mac.Sum(nil))
}

func (g *webGiftService) validateClaim(tx *bolt.Tx, token string) (webGiftOrder, error) {
	id, signature, ok := strings.Cut(token, ".")
	if !ok || !webGiftOrderID.MatchString(id) || !lgPaymentwallCredentialPattern.MatchString(signature) {
		return webGiftOrder{}, errWebGiftUnavailable
	}
	order, err := readWebGift(tx, id)
	if err != nil {
		return order, err
	}
	if !order.Paid || order.Revoked || order.Live != g.live || order.ClaimedID != "" || order.Nonce == "" ||
		!hmac.Equal([]byte(token), []byte(g.token(order))) {
		return webGiftOrder{}, errWebGiftUnavailable
	}
	return order, nil
}

func (g *webGiftService) claim(w http.ResponseWriter, token, handle, password string, create bool) error {
	var user lifetimeAccount
	err := g.accounts.db.View(func(tx *bolt.Tx) error {
		if _, err := g.validateClaim(tx, token); err != nil {
			return err
		}
		var err error
		user, err = lifetimeLoad(tx, handle)
		if errors.Is(err, errLifetimeUnauthorized) {
			return nil
		}
		return err
	})
	if err != nil {
		return err
	}
	salt := user.Salt
	if len(salt) == 0 {
		salt = make([]byte, 16)
		if create {
			rand.Read(salt)
		}
	}
	hash, ok := g.accounts.derive(w, password, salt)
	if !ok {
		return errWebGiftAlreadyReplied
	}
	if create {
		if user.ID != "" {
			return errLifetimeConflict
		}
		if !g.accounts.registerGlobal.allow("register", g.accounts.now()) {
			return errWebGiftBusy
		}
		user = lifetimeAccount{ID: lifetimeID(), Salt: salt, Password: hash, Sessions: map[string]time.Time{}, Claims: map[string]lifetimeProof{}}
	} else if user.ID == "" || subtle.ConstantTimeCompare(hash, user.Password) != 1 {
		return errLifetimeUnauthorized
	}
	return g.accounts.db.Update(func(tx *bolt.Tx) error {
		order, err := g.validateClaim(tx, token)
		if err != nil {
			return err
		}
		current, err := lifetimeLoad(tx, handle)
		if create {
			if err == nil {
				return errLifetimeConflict
			}
			if !errors.Is(err, errLifetimeUnauthorized) {
				return err
			}
			if err = tx.Bucket(lifetimeHandles).Put([]byte(user.ID), []byte(handle)); err != nil {
				return err
			}
			current = user
		} else if err != nil || current.ID != user.ID {
			return errLifetimeUnauthorized
		}
		if order.Live {
			current.WebGiftCount++
		}
		order.ClaimedHandle, order.ClaimedID = handle, current.ID
		order.Email, order.Nonce = "", ""
		if err = tx.Bucket(webGiftMail).Delete([]byte(order.ID)); err != nil {
			return err
		}
		if err = lifetimeSave(tx, handle, current); err != nil {
			return err
		}
		return saveWebGift(tx, order)
	})
}

func (g *webGiftService) deliver(ctx context.Context, id string) {
	var order webGiftOrder
	err := g.accounts.db.View(func(tx *bolt.Tx) error {
		var err error
		order, err = readWebGift(tx, id)
		return err
	})
	if err != nil || !order.Paid || order.Revoked || order.Live != g.live || order.ClaimedID != "" || order.Email == "" || order.NextMail.After(g.accounts.now()) {
		return
	}
	err = g.send(ctx, order.Email, giftOrigin+"/gift/claim#"+g.token(order), "pleazyng-gift/"+order.ID+"/"+order.Nonce)
	_ = g.accounts.db.Update(func(tx *bolt.Tx) error {
		current, loadErr := readWebGift(tx, id)
		if loadErr != nil || current.Nonce != order.Nonce || current.ClaimedID != "" || current.Revoked {
			return loadErr
		}
		if err == nil {
			return tx.Bucket(webGiftMail).Delete([]byte(id))
		}
		current.MailAttempts++
		delay := time.Minute * time.Duration(1<<min(current.MailAttempts, 9))
		current.NextMail = g.accounts.now().UTC().Add(delay)
		return saveWebGift(tx, current)
	})
}

func (g *webGiftService) run(ctx context.Context) {
	if g == nil {
		return
	}
	tick := time.NewTicker(5 * time.Second)
	defer tick.Stop()
	var mailCursor, pendingCursor string
	var nextVoidScan time.Time
	for {
		select {
		case <-ctx.Done():
			return
		case <-tick.C:
		}
		mailCursor = g.scan(webGiftMail, mailCursor, func(id string) { g.deliver(ctx, id) })
		if g.checkout != nil {
			pendingCursor = g.scan(webGiftPending, pendingCursor, func(id string) { g.reconcilePending(ctx, id) })
		}
		if len(g.native) != 0 {
			g.processNativeWork(ctx)
			if !g.accounts.now().Before(nextVoidScan) {
				nextVoidScan = g.accounts.now().Add(time.Minute)
				g.checkPlayGiftVoids(ctx)
			}
		}
	}
}

func (g *webGiftService) scan(bucket []byte, after string, visit func(string)) string {
	var ids []string
	var resume string
	_ = g.accounts.db.View(func(tx *bolt.Tx) error {
		c := tx.Bucket(bucket).Cursor()
		key, _ := c.Seek([]byte(after))
		if string(key) == after {
			key, _ = c.Next()
		}
		for key != nil && len(ids) < 12 {
			ids = append(ids, string(key))
			key, _ = c.Next()
		}
		if key != nil {
			resume = ids[len(ids)-1]
		}
		return nil
	})
	for _, id := range ids {
		visit(id)
	}
	return resume
}

// An order may have been paid while Stripe webhooks were unreachable. Retire
// only a checkout that was never delivered or is authoritatively expired.
func (g *webGiftService) reconcilePending(ctx context.Context, id string) {
	var order webGiftOrder
	err := g.accounts.db.View(func(tx *bolt.Tx) error {
		var err error
		order, err = readWebGift(tx, id)
		return err
	})
	if err != nil || order.Paid || order.Revoked || order.Live != g.live || g.accounts.now().Sub(order.Created) < 48*time.Hour {
		return
	}
	if order.Session != "" {
		session, err := g.checkout.session(ctx, order.Session)
		if err != nil || session.ID != order.Session || session.Reference != id ||
			session.Live != g.live || session.Metadata[stripeGiftOrderKey] != id {
			return
		}
		if session.Status == "complete" && session.PaymentState == "paid" {
			_ = g.acceptStripeSession(order.Session, id, session)
			return
		}
		if session.Status != "expired" || session.PaymentState != "unpaid" {
			return
		}
	}
	_ = g.accounts.db.Update(func(tx *bolt.Tx) error {
		current, err := readWebGift(tx, id)
		if err != nil || current.Paid || current.Revoked || current.Session != order.Session {
			return err
		}
		if err = tx.Bucket(webGiftOrders).Delete([]byte(id)); err != nil {
			return err
		}
		return tx.Bucket(webGiftPending).Delete([]byte(id))
	})
}
