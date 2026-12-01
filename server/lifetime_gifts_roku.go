package main

import (
	"context"
	"crypto"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"io"
	"math/big"
	"net/http"
	"os"
	"regexp"
	"strings"
	"sync"
	"time"

	bolt "go.etcd.io/bbolt"
)

const rokuGiftAPI = "https://apipub.roku.com/listen/transaction-service.svc/"
const rokuGiftIssuer = "Roku, Inc. urn:roku:apps:partner-service.roku.com"

var (
	rokuGiftID      = regexp.MustCompile(`^[A-Za-z0-9_-]{1,128}$`)
	rokuGiftChannel = regexp.MustCompile(`^[1-9][0-9]{0,11}$`)
)

type rokuGiftProvider struct {
	client               *http.Client
	apiKey, channel, sku string
	mu                   sync.Mutex
	keys                 map[bool]rokuGiftKeys
}

type rokuGiftKeys struct {
	values map[string]*rsa.PublicKey
	next   time.Time
}

func rokuGiftFromEnv(client *http.Client) (*rokuGiftProvider, error) {
	key, err := billingSecret("LIFETIME_ROKU_PAY_KEY")
	if err != nil || key == "" {
		return nil, err
	}
	channel := strings.TrimSpace(os.Getenv("LIFETIME_ROKU_CHANNEL_ID"))
	sku := strings.TrimSpace(os.Getenv("LIFETIME_ROKU_GIFT_PRODUCT_ID"))
	if !rokuGiftID.MatchString(key) || !rokuGiftID.MatchString(sku) || !rokuGiftChannel.MatchString(channel) {
		return nil, errors.New("invalid Roku Pay credentials, channel ID or gift SKU")
	}
	return &rokuGiftProvider{client: client, apiKey: key, channel: channel, sku: sku, keys: make(map[bool]rokuGiftKeys)}, nil
}

type rokuGiftResult struct {
	Status    *int            `json:"status"`
	ID        string          `json:"transactionId"`
	Original  string          `json:"OriginalTransactionId"`
	Channel   json.RawMessage `json:"channelId"`
	SKU       string          `json:"productId"`
	Order     string          `json:"partnerReferenceId"`
	Currency  string          `json:"currency"`
	State     string          `json:"purchaseStatus"`
	Amount    json.Number     `json:"amount"`
	Quantity  int             `json:"quantity"`
	Cancelled *bool           `json:"cancelled"`
	Test      *bool           `json:"testTransaction"`
}

func (p *rokuGiftProvider) transaction(ctx context.Context, method, id string) (rokuGiftResult, error) {
	if !rokuGiftID.MatchString(id) {
		return rokuGiftResult{}, errLifetimeProof
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, rokuGiftAPI+method+"/"+p.apiKey+"/"+id, nil)
	if err != nil {
		return rokuGiftResult{}, errLifetimeProvider
	}
	req.Header.Set("Accept", "application/json")
	var result rokuGiftResult
	status, err := lifetimeRequest(p.client, req, &result)
	if status == http.StatusNotFound {
		return rokuGiftResult{}, errLifetimeProof
	}
	if err != nil || status != http.StatusOK || result.Status == nil || *result.Status != 0 {
		return rokuGiftResult{}, errLifetimeProvider
	}
	return result, nil
}

func (p *rokuGiftProvider) giftPayment(ctx context.Context, receipt string, live bool) (nativeGiftPayment, error) {
	return p.verifyPayment(ctx, receipt, live, false)
}

// A production-signed Roku push establishes mode if this API version omits
// a test flag. Direct live proofs require an explicit production marker.
func (p *rokuGiftProvider) verifyPayment(ctx context.Context, receipt string, live, signed bool) (nativeGiftPayment, error) {
	result, err := p.transaction(ctx, "validate-transaction", receipt)
	if err != nil {
		return nativeGiftPayment{}, err
	}
	if result.ID != receipt || strings.Trim(string(result.Channel), `"`) != p.channel ||
		result.SKU != p.sku || !webGiftOrderID.MatchString(result.Order) ||
		result.Quantity != 1 || !strings.EqualFold(result.Currency, "USD") || result.Cancelled == nil ||
		(result.Test != nil && *result.Test == live) || (result.Test == nil && live && !signed) {
		return nativeGiftPayment{}, errLifetimeProof
	}
	amount := strings.TrimRight(result.Amount.String(), "0")
	if amount != "2.99" {
		return nativeGiftPayment{}, errLifetimeProof
	}
	revoked := *result.Cancelled || strings.EqualFold(result.State, "Refunded")
	if !revoked && !strings.EqualFold(result.State, "Active") {
		return nativeGiftPayment{}, errNativeGiftPending
	}
	// Roku's TVOD validation documents isEntitled=false for paid purchases.
	return nativeGiftPayment{order: result.Order, receipt: receipt, consumed: true, revoked: revoked}, nil
}

func (p *rokuGiftProvider) completeGift(context.Context, string) error { return nil }

func rokuGiftJWKS(live bool) string {
	if live {
		return "https://assets.cs.roku.com/keys/partner-jwks.json"
	}
	return "https://assets.cs.roku.com/keys/partner-jwks-test.json"
}

func (p *rokuGiftProvider) signingKey(ctx context.Context, live bool, kid string, now time.Time) (*rsa.PublicKey, error) {
	p.mu.Lock()
	defer p.mu.Unlock()
	cache := p.keys[live]
	if now.Before(cache.next) {
		if key := cache.values[kid]; key != nil {
			return key, nil
		}
		return nil, errLifetimeProof
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, rokuGiftJWKS(live), nil)
	if err != nil {
		return nil, errLifetimeProvider
	}
	var response struct {
		Keys []struct {
			Kind      string `json:"kty"`
			Algorithm string `json:"alg"`
			ID        string `json:"kid"`
			Modulus   string `json:"n"`
			Exponent  string `json:"e"`
		}
	}
	if status, err := lifetimeRequest(p.client, req, &response); err != nil || status != http.StatusOK || len(response.Keys) > 32 {
		return nil, errLifetimeProvider
	}
	cache = rokuGiftKeys{values: make(map[string]*rsa.PublicKey), next: now.Add(15 * time.Minute)}
	for _, entry := range response.Keys {
		n, ne := base64.RawURLEncoding.DecodeString(entry.Modulus)
		e, ee := base64.RawURLEncoding.DecodeString(entry.Exponent)
		if ne != nil || ee != nil || entry.Kind != "RSA" || entry.Algorithm != "RS256" || len(e) == 0 || len(e) > 4 {
			continue
		}
		modulus := new(big.Int).SetBytes(n)
		exponent := new(big.Int).SetBytes(e).Int64()
		if modulus.BitLen() < 2048 || modulus.BitLen() > 4096 || exponent < 3 || exponent > 1<<30 || exponent%2 == 0 {
			continue
		}
		cache.values[entry.ID] = &rsa.PublicKey{N: modulus, E: int(exponent)}
	}
	p.keys[live] = cache
	if key := cache.values[kid]; key != nil {
		return key, nil
	}
	return nil, errLifetimeProof
}

type rokuGiftPush struct {
	Kind     string `json:"transactionType"`
	ID       string `json:"transactionId"`
	Original string `json:"originalTransactionId"`
	Channel  string `json:"channelId"`
	Product  string `json:"productCode"`
}

func (p *rokuGiftProvider) verifyPush(ctx context.Context, body string, live bool, now time.Time) (rokuGiftPush, error) {
	var push rokuGiftPush
	parts := strings.Split(body, ".")
	if len(parts) != 3 {
		return push, errLifetimeProof
	}
	header, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return push, errLifetimeProof
	}
	var jose struct{ Alg, Kid, Jku string }
	if json.Unmarshal(header, &jose) != nil || jose.Alg != "RS256" || !rokuGiftID.MatchString(jose.Kid) ||
		(jose.Jku != "" && jose.Jku != rokuGiftJWKS(live)) {
		return push, errLifetimeProof
	}
	signature, err := base64.RawURLEncoding.DecodeString(parts[2])
	if err != nil || len(signature) < 256 || len(signature) > 512 {
		return push, errLifetimeProof
	}
	key, err := p.signingKey(ctx, live, jose.Kid, now)
	if err != nil {
		return push, err
	}
	digest := sha256.Sum256([]byte(parts[0] + "." + parts[1]))
	if rsa.VerifyPKCS1v15(key, crypto.SHA256, digest[:], signature) != nil {
		return push, errLifetimeProof
	}
	payload, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return push, errLifetimeProof
	}
	var claims struct {
		Iss      string
		Exp      int64
		Nbf      int64
		Message  string `json:"x-Roku-message"`
		Encoding string `json:"x-Roku-message-encoding"`
		Type     string `json:"x-Roku-message-type"`
	}
	if json.Unmarshal(payload, &claims) != nil || claims.Iss != rokuGiftIssuer ||
		claims.Nbf <= 0 || claims.Nbf > now.Unix() || claims.Exp <= now.Unix() || claims.Exp-claims.Nbf > 26*3600 ||
		claims.Type != "roku.rpay.push" || claims.Encoding != "base64-utf8" {
		return push, errLifetimeProof
	}
	message, err := base64.RawURLEncoding.DecodeString(claims.Message)
	if err != nil || json.Unmarshal(message, &push) != nil {
		return push, errLifetimeProof
	}
	return push, nil
}

func (g *webGiftService) rokuGiftNotification(w http.ResponseWriter, r *http.Request, p *rokuGiftProvider) {
	w.Header().Set("Cache-Control", "no-store")
	now := g.accounts.now()
	ip, err := g.accounts.clientIPs.resolve(r)
	if err != nil || !g.accounts.requestRate.allow("roku-gift:"+ip, now) || !g.webhookGlobal.allow("roku", now) || !g.accounts.takeVerifier() {
		markRateLimit(w, "Too many gift notifications", time.Second)
		return
	}
	defer g.accounts.releaseVerifier()
	body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, 24<<10))
	if err != nil {
		http.Error(w, "Invalid notification", http.StatusBadRequest)
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 8*time.Second)
	defer cancel()
	push, err := p.verifyPush(ctx, strings.TrimSpace(string(body)), g.live, now)
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	if push.Channel != p.channel || push.Product != p.sku || !rokuGiftID.MatchString(push.ID) {
		w.WriteHeader(200)
		return
	}
	switch push.Kind {
	case "Sale":
		var payment nativeGiftPayment
		payment, err = p.verifyPayment(ctx, push.ID, g.live, true)
		if err == nil {
			err = g.acceptNativePayment(ctx, "roku", "", payment)
		}
	case "Refund":
		err = g.revokeRokuGift(ctx, p, push)
	}
	if err != nil && !errors.Is(err, errLifetimeProof) && !errors.Is(err, errNativeGiftRevoked) {
		lifetimeStatus(w, err)
		return
	}
	w.WriteHeader(http.StatusOK)
}

func (g *webGiftService) revokeRokuGift(ctx context.Context, p *rokuGiftProvider, push rokuGiftPush) error {
	if !rokuGiftID.MatchString(push.Original) {
		return errLifetimeProof
	}
	refund, err := p.transaction(ctx, "validate-refund", push.ID)
	if err != nil {
		return err
	}
	if refund.ID != push.ID || refund.Original != push.Original || refund.SKU != p.sku ||
		(refund.Test != nil && *refund.Test == g.live) || !strings.HasPrefix(refund.Amount.String(), "-") {
		return errLifetimeProof
	}
	// A refund may arrive before the sale notification. Resolve the original
	// signed order through Roku so the later sale cannot revive the gift.
	payment, err := p.verifyPayment(ctx, push.Original, g.live, true)
	if err == nil {
		payment.revoked = true
		return g.acceptNativePayment(ctx, "roku", "", payment)
	}
	var id string
	_ = g.accounts.db.View(func(tx *bolt.Tx) error {
		id = string(tx.Bucket(nativeGiftReceipts).Get([]byte("roku:" + lifetimeDigest(push.Original))))
		return nil
	})
	if id != "" {
		return g.revoke(id, push.Original)
	}
	return err
}
