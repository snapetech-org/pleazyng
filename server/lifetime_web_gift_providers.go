package main

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"
)

const stripeGiftOrderKey = "pleazyng_gift_order"

var (
	stripeGiftSessionID = regexp.MustCompile(`^cs_(live|test)_[A-Za-z0-9]{8,220}$`)
	stripeGiftChargeID  = regexp.MustCompile(`^ch_[A-Za-z0-9]{8,120}$`)
	stripeGiftPaymentID = regexp.MustCompile(`^pi_[A-Za-z0-9]{8,120}$`)
)

type stripeGiftClient struct {
	client *http.Client
	key    string
	tax    bool
}

type stripeGiftSession struct {
	ID           string            `json:"id"`
	URL          string            `json:"url"`
	Reference    string            `json:"client_reference_id"`
	Mode         string            `json:"mode"`
	Status       string            `json:"status"`
	PaymentState string            `json:"payment_status"`
	Currency     string            `json:"currency"`
	Subtotal     int               `json:"amount_subtotal"`
	Total        int               `json:"amount_total"`
	Live         bool              `json:"livemode"`
	Metadata     map[string]string `json:"metadata"`
	Intent       *stripeGiftIntent `json:"payment_intent"`
	Payment      string            `json:"-"`
}

type stripeGiftIntent struct {
	ID, Status, Currency string
	AmountReceived       int               `json:"amount_received"`
	Charge               *stripeGiftCharge `json:"latest_charge"`
	Metadata             map[string]string
	Live                 bool `json:"livemode"`
}

type stripeGiftCharge struct {
	ID, Status, Currency               string
	Payment                            string `json:"payment_intent"`
	RefundedAmount                     int    `json:"amount_refunded"`
	Captured, Paid, Refunded, Disputed bool
	Amount                             int
	Live                               bool `json:"livemode"`
	Metadata                           map[string]string
}

func stripeGiftURL(input string) bool {
	u, err := url.Parse(input)
	return err == nil && u.Scheme == "https" && u.Host == "checkout.stripe.com" &&
		u.User == nil && strings.HasPrefix(u.Path, "/c/pay/") && len(input) < 4096
}

func (s *stripeGiftClient) request(ctx context.Context, method, path string, values url.Values, idem string, out any) error {
	req, err := http.NewRequestWithContext(ctx, method, "https://api.stripe.com/v1"+path, strings.NewReader(values.Encode()))
	if err != nil {
		return errLifetimeProvider
	}
	req.Header.Set("Authorization", "Bearer "+s.key)
	if method == http.MethodPost {
		req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	}
	if idem != "" {
		req.Header.Set("Idempotency-Key", idem)
	}
	status, err := lifetimeRequest(s.client, req, out)
	if err != nil || status != http.StatusOK {
		return errLifetimeProvider
	}
	return nil
}

func (s *stripeGiftClient) create(ctx context.Context, id string) (result stripeGiftSession, err error) {
	data := url.Values{
		"mode":                                 {"payment"},
		"client_reference_id":                  {id},
		"metadata[" + stripeGiftOrderKey + "]": {id},
		"payment_intent_data[metadata][" + stripeGiftOrderKey + "]": {id},
		"success_url":                                   {giftOrigin + "/gift/thanks"},
		"cancel_url":                                    {giftOrigin + "/gift"},
		"payment_method_types[]":                        {"card"},
		"adaptive_pricing[enabled]":                     {"false"},
		"line_items[0][quantity]":                       {"1"},
		"line_items[0][price_data][currency]":           {"usd"},
		"line_items[0][price_data][unit_amount]":        {strconv.Itoa(giftAmount)},
		"line_items[0][price_data][product_data][name]": {"Pleazyng lifetime gift"},
		"line_items[0][price_data][tax_behavior]":       {"exclusive"},
	}
	if s.tax {
		data.Set("automatic_tax[enabled]", "true")
	}
	// Session creation can return an unset or unexpanded PaymentIntent.
	var init struct {
		ID, URL string
		Live    bool `json:"livemode"`
	}
	err = s.request(ctx, http.MethodPost, "/checkout/sessions", data, "pleazyng-gift-"+id, &init)
	return stripeGiftSession{ID: init.ID, URL: init.URL, Live: init.Live}, err
}

func (s *stripeGiftClient) session(ctx context.Context, id string) (result stripeGiftSession, err error) {
	if !stripeGiftSessionID.MatchString(id) {
		return result, errLifetimeProof
	}
	err = s.request(ctx, http.MethodGet, "/checkout/sessions/"+id+"?expand%5B%5D=payment_intent.latest_charge", nil, "", &result)
	return
}

func (s *stripeGiftClient) charge(ctx context.Context, id string) (result stripeGiftCharge, err error) {
	if !stripeGiftChargeID.MatchString(id) {
		return result, errLifetimeProof
	}
	err = s.request(ctx, http.MethodGet, "/charges/"+id, nil, "", &result)
	return
}

func (s *stripeGiftClient) paymentIntent(ctx context.Context, id string) (result stripeGiftIntent, err error) {
	if !stripeGiftPaymentID.MatchString(id) {
		return result, errLifetimeProof
	}
	err = s.request(ctx, http.MethodGet, "/payment_intents/"+id+"?expand%5B%5D=latest_charge", nil, "", &result)
	return
}

func verifyGiftStripeSignature(data []byte, header, key string, now time.Time) bool {
	var ts string
	var sigs []string
	for _, part := range strings.Split(header, ",") {
		k, v, ok := strings.Cut(strings.TrimSpace(part), "=")
		if !ok {
			continue
		}
		switch k {
		case "t":
			if ts != "" {
				return false
			}
			ts = v
		case "v1":
			sigs = append(sigs, v)
		}
	}
	unix, err := strconv.ParseInt(ts, 10, 64)
	if err != nil || unix < now.Unix()-300 || unix > now.Unix()+300 {
		return false
	}
	mac := hmac.New(sha256.New, []byte(key))
	_, _ = mac.Write([]byte(ts + "."))
	_, _ = mac.Write(data)
	digest := mac.Sum(nil)
	for _, sig := range sigs {
		b, err := hex.DecodeString(sig)
		if err == nil && hmac.Equal(b, digest) {
			return true
		}
	}
	return false
}

type giftStripeEvent struct {
	Type    string
	Live    bool `json:"livemode"`
	Account string
	Data    struct {
		Object struct {
			ID, Charge string
			Metadata   map[string]string
		}
	}
}

func (g *webGiftService) processStripeEvent(ctx context.Context, event giftStripeEvent) error {
	switch event.Type {
	case "checkout.session.completed", "checkout.session.async_payment_succeeded":
		id := event.Data.Object.ID
		if !stripeGiftSessionID.MatchString(id) ||
			!webGiftOrderID.MatchString(event.Data.Object.Metadata[stripeGiftOrderKey]) {
			return nil
		}
		session, err := g.checkout.session(ctx, id)
		if err != nil {
			return err
		}
		return g.acceptStripeSession(id, event.Data.Object.Metadata[stripeGiftOrderKey], session)
	case "charge.refunded", "charge.dispute.created":
		id := event.Data.Object.ID
		if event.Type == "charge.dispute.created" {
			id = event.Data.Object.Charge
		}
		if !stripeGiftChargeID.MatchString(id) {
			return nil
		}
		charge, err := g.checkout.charge(ctx, id)
		if err != nil {
			return err
		}
		if charge.ID != id || charge.Live != g.live || !stripeGiftPaymentID.MatchString(charge.Payment) {
			return errLifetimeProof
		}
		intent, err := g.checkout.paymentIntent(ctx, charge.Payment)
		if err != nil {
			return err
		}
		orderID := intent.Metadata[stripeGiftOrderKey]
		if !webGiftOrderID.MatchString(orderID) {
			return nil
		}
		if intent.ID != charge.Payment || intent.Live != g.live || intent.Status != "succeeded" ||
			intent.Charge == nil || intent.Charge.ID != charge.ID || intent.Charge.Payment != intent.ID ||
			intent.Charge.Live != g.live {
			return errLifetimeProof
		}
		if event.Type == "charge.refunded" && !charge.Refunded && charge.RefundedAmount == 0 {
			return errLifetimeProvider
		}
		return g.revoke(orderID, charge.Payment)
	default:
		return nil
	}
}

func (g *webGiftService) acceptStripeSession(id, orderID string, session stripeGiftSession) error {
	if session.ID != id || session.Live != g.live || session.Mode != "payment" ||
		!webGiftOrderID.MatchString(session.Reference) || session.Metadata[stripeGiftOrderKey] != session.Reference ||
		orderID != session.Reference {
		return errLifetimeProof
	}
	if session.Status != "complete" || session.PaymentState != "paid" {
		return nil
	}
	intent := session.Intent
	if intent == nil || !stripeGiftPaymentID.MatchString(intent.ID) || intent.Live != g.live || intent.Status != "succeeded" ||
		intent.Currency != "usd" || session.Currency != "usd" || session.Subtotal != giftAmount ||
		session.Total < giftAmount || intent.AmountReceived != session.Total ||
		intent.Metadata[stripeGiftOrderKey] != session.Reference {
		return errLifetimeProof
	}
	charge := intent.Charge
	if charge == nil || !stripeGiftChargeID.MatchString(charge.ID) || !charge.Paid ||
		!charge.Captured || charge.Status != "succeeded" || charge.Live != g.live ||
		charge.Currency != "usd" || charge.Amount != session.Total || charge.Payment != intent.ID {
		return errLifetimeProof
	}
	if charge.Refunded || charge.RefundedAmount > 0 || charge.Disputed {
		return g.revoke(session.Reference, intent.ID)
	}
	session.Payment = intent.ID
	return g.markPaid(session)
}

func giftResend(client *http.Client, key, from string) func(context.Context, string, string, string) error {
	return func(ctx context.Context, to, link, idem string) error {
		message := map[string]any{"from": from, "to": []string{to}, "subject": "A Pleazyng lifetime gift for you",
			"text": "Someone bought you lifetime access to Pleazyng. Open the link to claim it once using your own Pleazyng account.\n\n" + link +
				"\n\nIf you weren’t expecting this gift, you can ignore this message. Keep the claim link private.\n"}
		data, err := json.Marshal(message)
		if err != nil {
			return err
		}
		req, err := http.NewRequestWithContext(ctx, http.MethodPost, "https://api.resend.com/emails", bytes.NewReader(data))
		if err != nil {
			return errLifetimeProvider
		}
		req.Header.Set("Authorization", "Bearer "+key)
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("Idempotency-Key", idem)
		var output struct{ ID string }
		status, err := lifetimeRequest(client, req, &output)
		if err != nil || status != http.StatusOK || output.ID == "" {
			return errors.New("gift email delivery unavailable")
		}
		return nil
	}
}
