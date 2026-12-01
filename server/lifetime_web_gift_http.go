package main

import (
	"encoding/json"
	"errors"
	"html/template"
	"io"
	"mime"
	"net/http"
	"strings"
	"time"

	bolt "go.etcd.io/bbolt"
)

var (
	errWebGiftAlreadyReplied = errors.New("gift response sent")
	errWebGiftBusy           = errors.New("gift service busy")
	webGiftHTML              = template.Must(template.New("gift").Parse(`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{{.Title}} · Pleazyng</title>
<style>
:root{color-scheme:dark light;font:16px/1.5 system-ui,sans-serif;background:Canvas;color:CanvasText}
body{max-width:31rem;margin:clamp(2rem,10vh,7rem) auto;padding:0 1.25rem}
p{max-width:44ch}h1{font-size:clamp(1.9rem,6vw,2.7rem);line-height:1.12;letter-spacing:-.045em}
label,input,select,button{display:block}label{margin:1rem 0 .25rem}input,select,button{font:inherit;border-radius:.5rem}
input,select{width:100%;box-sizing:border-box;padding:.65rem;background:Canvas;color:CanvasText;border:1px solid GrayText}
button{padding:.65rem 1.1rem;margin-top:1.25rem;background:#5847c2;color:white;border:1px solid transparent;font-weight:650}
button:focus-visible,input:focus-visible,select:focus-visible{outline:3px solid Highlight;outline-offset:2px}
.message{padding:.7rem .85rem;border-left:3px solid #806bee;background:Canvas}
</style></head><body><header><strong>Pleazyng</strong></header><main>
<h1>{{.Title}}</h1>
{{if .Message}}<p class="message" role="status">{{.Message}}</p>{{end}}
{{if eq .Page "buy"}}
<p>Send lifetime access to someone else for $2.99 USD, plus applicable tax. They can claim it after they install Pleazyng or create an account now.</p>
<form method="post" action="/gift/checkout">
<label for="email">Recipient’s email</label><input id="email" name="email" type="email" required maxlength="254" autocomplete="off">
<label for="confirm">Confirm their email</label><input id="confirm" name="confirm" type="email" required maxlength="254" autocomplete="off">
<button type="submit">Continue to checkout</button></form>
<p>Available in these Pleazyng builds: {{.Platforms}}.</p>
<p>We use the recipient’s address to deliver the gift. Check your payment receipt for billing and refund details.</p>
{{else if eq .Page "claim"}}
<p>Use your Pleazyng account to add lifetime access. You can create an account here if this is your first time.</p>
<form method="post" action="/gift/claim">
<label for="gift-code">Claim code</label><input id="gift-code" name="gift" value="{{.Token}}" autocomplete="off" maxlength="101" required>
<label for="handle">Pleazyng account name</label><input id="handle" name="handle" autocomplete="username" required minlength="4" maxlength="40" autocapitalize="none">
<label for="password">Passphrase</label><input id="password" name="password" type="password" autocomplete="off" required minlength="14" maxlength="256">
<label for="account">Account</label><select id="account" name="account"><option value="existing">Use my account</option><option value="new">Create an account</option></select>
<button type="submit">Claim gift</button></form>
<script nonce="{{.ScriptNonce}}">if(location.hash.length===102){document.getElementById('gift-code').value=location.hash.slice(1);history.replaceState(null,'',location.pathname);}</script>
{{end}}</main></body></html>`))
)

type webGiftPage struct {
	Title, Page, Message, Token, ScriptNonce, Platforms string
}

func writeWebGiftPage(w http.ResponseWriter, status int, data webGiftPage) {
	data.ScriptNonce = lifetimeID()
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	formTargets := " 'self'"
	if data.Page == "buy" {
		formTargets += " https://checkout.stripe.com"
	}
	w.Header().Set("Content-Security-Policy", "default-src 'none'; script-src 'nonce-"+data.ScriptNonce+"'; style-src 'unsafe-inline'; form-action"+formTargets+"; frame-ancestors 'none'; base-uri 'none'")
	w.Header().Set("Referrer-Policy", "same-origin")
	w.Header().Set("X-Robots-Tag", "noindex, nofollow")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	_ = webGiftHTML.Execute(w, data)
}

func (g *webGiftService) buyPage(message string) webGiftPage {
	if !g.live && message == "" {
		message = "Test checkout. Production lifetime access is unavailable in this environment."
	}
	names := map[string]string{
		"apple": "Apple App Store", "play": "Google Play", "amazon": "Amazon Fire OS", "lg": "LG webOS",
		"samsung": "Samsung Tizen", "microsoft": "Microsoft Store", "roku": "Roku",
	}
	platforms := make([]string, 0, len(g.stores))
	for _, store := range g.stores {
		platforms = append(platforms, names[store])
	}
	return webGiftPage{Title: "Give Pleazyng", Page: "buy", Message: message, Platforms: strings.Join(platforms, ", ")}
}

func (g *webGiftService) routes(mux *http.ServeMux) {
	if g == nil {
		return
	}
	mux.HandleFunc("GET /gift", func(w http.ResponseWriter, r *http.Request) {
		if !g.sells {
			http.NotFound(w, r)
			return
		}
		writeWebGiftPage(w, 200, g.buyPage(""))
	})
	mux.HandleFunc("POST /gift/checkout", g.startCheckout)
	mux.HandleFunc("GET /gift/thanks", func(w http.ResponseWriter, r *http.Request) {
		writeWebGiftPage(w, 200, webGiftPage{Title: "Thanks for gifting Pleazyng", Message: "Once payment is confirmed, we’ll email the recipient a claim link."})
	})
	mux.HandleFunc("GET /gift/claim", func(w http.ResponseWriter, r *http.Request) {
		writeWebGiftPage(w, 200, webGiftPage{Title: "Claim your Pleazyng gift", Page: "claim"})
	})
	mux.HandleFunc("POST /gift/claim", g.redeem)
	if g.checkout != nil {
		mux.HandleFunc("POST /gift/webhook/stripe", g.webhook)
	}
	if provider, ok := g.native["lg"].(*paymentwallGiftProvider); ok {
		mux.HandleFunc("GET /gift/lg/{order}", provider.serveCheckout)
	}
	if provider, ok := g.native["roku"].(*rokuGiftProvider); ok {
		mux.HandleFunc("POST /gift/webhook/roku", func(w http.ResponseWriter, r *http.Request) {
			g.rokuGiftNotification(w, r, provider)
		})
	}
	if g.native["apple"] != nil {
		mux.HandleFunc("POST /gift/webhook/apple", g.appleGiftNotification)
	}
}

func readGiftForm(w http.ResponseWriter, r *http.Request) bool {
	if len(r.Header.Values("Origin")) != 1 || r.Header.Get("Origin") != giftOrigin {
		http.Error(w, "Invalid gift request origin", http.StatusForbidden)
		return false
	}
	kind, _, err := mime.ParseMediaType(r.Header.Get("Content-Type"))
	if err != nil || kind != "application/x-www-form-urlencoded" {
		http.Error(w, "Expected gift form", http.StatusUnsupportedMediaType)
		return false
	}
	r.Body = http.MaxBytesReader(w, r.Body, 4096)
	if r.URL.RawQuery != "" || r.ParseForm() != nil {
		http.Error(w, "Invalid gift form", http.StatusBadRequest)
		return false
	}
	for _, values := range r.PostForm {
		if len(values) != 1 {
			http.Error(w, "Invalid gift form", http.StatusBadRequest)
			return false
		}
	}
	return true
}

func (g *webGiftService) startCheckout(w http.ResponseWriter, r *http.Request) {
	if !g.sells {
		http.NotFound(w, r)
		return
	}
	if !readGiftForm(w, r) {
		return
	}
	ip, err := g.accounts.clientIPs.resolve(r)
	now := g.accounts.now()
	if err != nil || !g.checkoutIP.allow(ip, now) || !g.checkoutGlobal.allow("checkout", now) {
		markRateLimit(w, "Too many gift requests", time.Minute)
		return
	}
	email := strings.TrimSpace(r.PostForm.Get("email"))
	if !webGiftEmailValid(email) || email != strings.TrimSpace(r.PostForm.Get("confirm")) {
		writeWebGiftPage(w, 400, g.buyPage("Enter the same valid recipient email address twice."))
		return
	}
	location, err := g.makeOrder(r.Context(), email)
	if err != nil {
		writeWebGiftPage(w, 503, g.buyPage("Checkout is temporarily unavailable. Try again shortly."))
		return
	}
	http.Redirect(w, r, location, http.StatusSeeOther)
}

func (g *webGiftService) redeem(w http.ResponseWriter, r *http.Request) {
	if !readGiftForm(w, r) {
		return
	}
	token := strings.TrimSpace(r.PostForm.Get("gift"))
	handle := strings.ToLower(strings.TrimSpace(r.PostForm.Get("handle")))
	password, mode := r.PostForm.Get("password"), r.PostForm.Get("account")
	if len(token) != 101 || !lifetimeHandlePattern.MatchString(handle) || len(password) < 14 ||
		len(password) > 256 || (mode != "new" && mode != "existing") {
		writeWebGiftPage(w, 400, webGiftPage{Title: "Claim your Pleazyng gift", Page: "claim", Token: token, Message: "Check your claim code, account name and passphrase."})
		return
	}
	ip, err := g.accounts.clientIPs.resolve(r)
	now := g.accounts.now()
	if err != nil || !g.accounts.authRate.allow(ip, now) || !g.accounts.userRate.allow(handle, now) {
		markRateLimit(w, "Too many gift claim attempts", time.Minute)
		return
	}
	err = g.claim(w, token, handle, password, mode == "new")
	switch {
	case err == nil:
		message := "Lifetime access is ready. Open Pleazyng, go to Lifetime access, and sign into the account you used here."
		if !g.live {
			message = "Test claim completed. This order did not add production lifetime access."
		}
		writeWebGiftPage(w, 200, webGiftPage{Title: "Gift claimed", Message: message})
	case errors.Is(err, errWebGiftUnavailable):
		writeWebGiftPage(w, 409, webGiftPage{Title: "Gift unavailable", Message: "This link is invalid, has been replaced or has already been used. If you already claimed the gift, sign into that Pleazyng account."})
	case errors.Is(err, errLifetimeUnauthorized) || errors.Is(err, errLifetimeConflict):
		writeWebGiftPage(w, 400, webGiftPage{Title: "Claim your Pleazyng gift", Page: "claim", Token: token, Message: "Check your account name and passphrase, or choose a new account name."})
	case errors.Is(err, errWebGiftAlreadyReplied):
		return
	case errors.Is(err, errWebGiftBusy):
		markRateLimit(w, "Too many gift claim attempts", time.Minute)
	default:
		writeWebGiftPage(w, 503, webGiftPage{Title: "Claim your Pleazyng gift", Page: "claim", Token: token, Message: "Gift claiming is temporarily unavailable. Try again shortly."})
	}
}

func (g *webGiftService) webhook(w http.ResponseWriter, r *http.Request) {
	if len(r.Header.Values("Stripe-Signature")) != 1 {
		http.Error(w, "Invalid payment notification", 400)
		return
	}
	if !requireJSON(w, r) {
		return
	}
	raw, err := io.ReadAll(http.MaxBytesReader(w, r.Body, 64<<10))
	if err != nil || !verifyGiftStripeSignature(raw, r.Header.Get("Stripe-Signature"), g.webhookKey, g.accounts.now()) {
		http.Error(w, "Invalid payment notification", http.StatusBadRequest)
		return
	}
	if !g.webhookGlobal.allow("stripe", g.accounts.now()) {
		markRateLimit(w, "Too many payment notifications", time.Minute)
		return
	}
	var event giftStripeEvent
	if json.Unmarshal(raw, &event) != nil || event.Live != g.live || event.Account != "" {
		http.Error(w, "Invalid payment notification", http.StatusBadRequest)
		return
	}
	if err = g.processStripeEvent(r.Context(), event); err != nil {
		http.Error(w, "Payment verification unavailable", http.StatusServiceUnavailable)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (g *webGiftService) reissue(w http.ResponseWriter, r *http.Request) {
	if !constantGiftOperator(r, g.accounts.giftSecret) {
		lifetimeStatus(w, errLifetimeUnauthorized)
		return
	}
	var input struct{ Order, Email string }
	if !requireJSON(w, r) || !decodeLGPaymentwallJSON(w, r, &input) {
		return
	}
	if !webGiftOrderID.MatchString(input.Order) || !webGiftEmailValid(input.Email) {
		lifetimeStatus(w, errLifetimeProof)
		return
	}
	err := g.accounts.db.Update(func(tx *bolt.Tx) error {
		order, err := readWebGift(tx, input.Order)
		if err != nil || !order.Paid || order.Revoked || order.ClaimedID != "" || order.Live != g.live {
			return errLifetimeProof
		}
		order.Email, order.Nonce = input.Email, lifetimeID()
		order.NextMail, order.MailAttempts = g.accounts.now().UTC(), 0
		if err = tx.Bucket(webGiftMail).Put([]byte(order.ID), nil); err != nil {
			return err
		}
		return saveWebGift(tx, order)
	})
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
