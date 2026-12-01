package main

import (
	"bytes"
	"context"
	"crypto"
	"crypto/ecdsa"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"io"
	"math/big"
	"net/http"
	"net/url"
	"os"
	"regexp"
	"strings"
	"sync"
	"time"
)

const lifetimeBundle = "org.snapetech.pleazyng"

var (
	appleTransactionID  = regexp.MustCompile(`^[0-9]{4,40}$`)
	lifetimeOpaqueProof = regexp.MustCompile(`^[A-Za-z0-9_+.=:/-]+$`)
	appleRootG3         = "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179"
	errLifetimeProvider = errors.New("store verification unavailable")
)

func validLifetimeOpaqueProof(value string) bool {
	return len(value) >= 12 && len(value) <= 4096 && lifetimeOpaqueProof.MatchString(value) &&
		value != "." && value != ".."
}

func lifetimeVerifiersFromEnv(lg *lgPaymentwallHandler, giftProviders map[string]nativeGiftProvider) (map[string]lifetimeVerifier, error) {
	client := newBillingProviderClient(5 * time.Second)
	roku, err := rokuGiftFromEnv(client)
	if err != nil {
		return nil, err
	}
	if roku != nil {
		giftProviders["roku"] = roku
	}
	result := map[string]lifetimeVerifier{}
	if lg != nil && lg.store != nil && lg.config.enabled && lg.statusAPI != nil {
		result["lg"] = lg.verifyLifetimeAccount
		if sku := strings.TrimSpace(os.Getenv("LIFETIME_LG_GIFT_PRODUCT_ID")); sku != "" {
			if !lgPaymentwallProjectKeyPattern.MatchString(sku) || sku == lgPaymentwallProductSKU {
				return nil, errors.New("configure a distinct Paymentwall gift product ID")
			}
			giftProviders["lg"] = &paymentwallGiftProvider{handler: lg, sku: sku}
		}
	}
	if file := os.Getenv("LIFETIME_APPLE_KEY_FILE"); file != "" {
		key, err := lifetimeReadKey(file)
		private, ok := key.(*ecdsa.PrivateKey)
		issuer, keyID := os.Getenv("LIFETIME_APPLE_ISSUER_ID"), os.Getenv("LIFETIME_APPLE_KEY_ID")
		if err != nil || !ok || private.Curve.Params().BitSize != 256 || issuer == "" || keyID == "" {
			return nil, errors.New("invalid App Store Server API credentials")
		}
		provider := &lifetimeApple{client: client, key: private, issuer: issuer, keyID: keyID}
		result["apple"] = provider.verify
		giftProviders["apple"] = provider
	}
	if file := os.Getenv("LIFETIME_PLAY_SERVICE_ACCOUNT_FILE"); file != "" {
		var service struct {
			Email string `json:"client_email"`
			Key   string `json:"private_key"`
		}
		data, err := os.ReadFile(file)
		if err != nil || json.Unmarshal(data, &service) != nil || service.Email == "" {
			return nil, errors.New("invalid Google Play service account")
		}
		key, err := lifetimeParseKey([]byte(service.Key))
		private, ok := key.(*rsa.PrivateKey)
		if err != nil || !ok || private.N.BitLen() < 2048 {
			return nil, errors.New("invalid Google Play service account key")
		}
		provider := &lifetimePlay{client: client, key: private, email: service.Email}
		result["play"] = provider.verify
		giftProviders["play"] = provider
	}
	secret, err := billingSecret("LIFETIME_AMAZON_RVS_SECRET")
	if err != nil {
		return nil, err
	}
	if secret != "" {
		if !validLifetimeOpaqueProof(secret) {
			return nil, errors.New("invalid Amazon RVS shared secret")
		}
		provider := &lifetimeAmazon{client: client, secret: secret}
		result["amazon"] = provider.verify
		giftProviders["amazon"] = provider
	}
	key, err := billingSecret("LIFETIME_SAMSUNG_SECURITY_KEY")
	if err != nil {
		return nil, err
	}
	if key != "" {
		appID, productID := os.Getenv("LIFETIME_SAMSUNG_APP_ID"), os.Getenv("LIFETIME_SAMSUNG_PRODUCT_ID")
		if appID == "" || productID == "" {
			return nil, errors.New("missing Samsung Checkout app or product ID")
		}
		provider := &lifetimeSamsung{client: client, appID: appID, securityKey: key, productID: productID}
		result["samsung"] = provider.verify
		if sku := strings.TrimSpace(os.Getenv("LIFETIME_SAMSUNG_GIFT_PRODUCT_ID")); sku != "" {
			if sku == productID || sku != nativeGiftSKU {
				return nil, errors.New("Samsung gift product ID must match the separate gift SKU")
			}
			giftProviders["samsung"] = &samsungGiftProvider{store: provider, sku: sku}
		}
	}
	return result, nil
}

func lifetimeReadKey(path string) (any, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return lifetimeParseKey(data)
}

func lifetimeParseKey(data []byte) (any, error) {
	block, rest := pem.Decode(data)
	if block == nil || len(bytes.TrimSpace(rest)) != 0 {
		return nil, errLifetimeProvider
	}
	return x509.ParsePKCS8PrivateKey(block.Bytes)
}

func lifetimeJWT(header, claims any, signer func([]byte) ([]byte, error)) (string, error) {
	a, err := json.Marshal(header)
	if err != nil {
		return "", err
	}
	b, err := json.Marshal(claims)
	if err != nil {
		return "", err
	}
	unsigned := base64.RawURLEncoding.EncodeToString(a) + "." + base64.RawURLEncoding.EncodeToString(b)
	digest := sha256.Sum256([]byte(unsigned))
	sig, err := signer(digest[:])
	if err != nil {
		return "", err
	}
	return unsigned + "." + base64.RawURLEncoding.EncodeToString(sig), nil
}

func lifetimeRequest(client *http.Client, request *http.Request, output any) (int, error) {
	response, err := client.Do(request)
	// Provider request URLs can contain store secrets or proof tokens.
	if err != nil {
		return 0, errLifetimeProvider
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK || output == nil {
		return response.StatusCode, nil
	}
	data, err := io.ReadAll(io.LimitReader(response.Body, 131073))
	if err != nil || len(data) > 131072 || json.Unmarshal(data, output) != nil {
		return 0, errLifetimeProvider
	}
	return response.StatusCode, nil
}

type lifetimeApple struct {
	client        *http.Client
	key           *ecdsa.PrivateKey
	issuer, keyID string
}

type lifetimeAppleTransaction struct {
	BundleID       string `json:"bundleId"`
	ProductID      string `json:"productId"`
	TransactionID  string `json:"transactionId"`
	OriginalID     string `json:"originalTransactionId"`
	Environment    string `json:"environment"`
	Type           string `json:"type"`
	Owner          string `json:"inAppOwnershipType"`
	RevocationDate int64  `json:"revocationDate"`
	SignedDate     int64  `json:"signedDate"`
	AccountToken   string `json:"appAccountToken"`
	Quantity       int    `json:"quantity"`
}

func lifetimeAppleJWS(jws string) (lifetimeAppleTransaction, error) {
	var tx lifetimeAppleTransaction
	err := lifetimeAppleSigned(jws, &tx)
	return tx, err
}

func lifetimeAppleSigned(jws string, output any) error {
	parts := strings.Split(jws, ".")
	if len(parts) != 3 || len(jws) > 48*1024 {
		return errLifetimeProof
	}
	rawHeader, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return errLifetimeProof
	}
	var header struct {
		Algorithm    string   `json:"alg"`
		Certificates []string `json:"x5c"`
	}
	if json.Unmarshal(rawHeader, &header) != nil || header.Algorithm != "ES256" || len(header.Certificates) != 3 {
		return errLifetimeProof
	}
	certs := make([]*x509.Certificate, len(header.Certificates))
	for i, s := range header.Certificates {
		der, err := base64.StdEncoding.DecodeString(s)
		if err != nil {
			return errLifetimeProof
		}
		certs[i], err = x509.ParseCertificate(der)
		if err != nil {
			return errLifetimeProof
		}
	}
	if lifetimeDigest(string(certs[2].Raw)) != appleRootG3 ||
		!lifetimeHasOID(certs[0], "1.2.840.113635.100.6.11.1") ||
		!lifetimeHasOID(certs[1], "1.2.840.113635.100.6.2.1") {
		return errLifetimeProof
	}
	payload, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil || json.Unmarshal(payload, output) != nil {
		return errLifetimeProof
	}
	key, ok := certs[0].PublicKey.(*ecdsa.PublicKey)
	sig, err := base64.RawURLEncoding.DecodeString(parts[2])
	if !ok || err != nil || len(sig) != 64 || key.Curve.Params().BitSize != 256 {
		return errLifetimeProof
	}
	roots, intermediates := x509.NewCertPool(), x509.NewCertPool()
	roots.AddCert(certs[2])
	intermediates.AddCert(certs[1])
	var timestamp struct {
		SignedDate int64 `json:"signedDate"`
	}
	if json.Unmarshal(payload, &timestamp) != nil || timestamp.SignedDate <= 0 {
		return errLifetimeProof
	}
	now := time.Now()
	signedAt := time.UnixMilli(timestamp.SignedDate)
	if signedAt.After(now.Add(5 * time.Minute)) {
		return errLifetimeProof
	}
	if _, err := certs[0].Verify(x509.VerifyOptions{
		Roots: roots, Intermediates: intermediates, CurrentTime: signedAt,
		KeyUsages: []x509.ExtKeyUsage{x509.ExtKeyUsageAny},
	}); err != nil {
		return errLifetimeProof
	}
	digest := sha256.Sum256([]byte(parts[0] + "." + parts[1]))
	if !lifetimeVerifyECDSA(key, digest[:], sig) {
		return errLifetimeProof
	}
	return nil
}

func lifetimeSignECDSA(key *ecdsa.PrivateKey, hash []byte) ([]byte, error) {
	r, s, err := ecdsa.Sign(rand.Reader, key, hash)
	if err != nil {
		return nil, err
	}
	sig := make([]byte, 64)
	r.FillBytes(sig[:32])
	s.FillBytes(sig[32:])
	return sig, nil
}

func lifetimeVerifyECDSA(key *ecdsa.PublicKey, digest, sig []byte) bool {
	return ecdsa.Verify(key, digest, new(big.Int).SetBytes(sig[:32]), new(big.Int).SetBytes(sig[32:]))
}

func lifetimeHasOID(cert *x509.Certificate, oid string) bool {
	for _, ext := range cert.Extensions {
		if ext.Id.String() == oid {
			return true
		}
	}
	return false
}

func (tx lifetimeAppleTransaction) matches() bool {
	return tx.BundleID == lifetimeBundle && tx.ProductID == lgPaymentwallProductSKU &&
		tx.Environment == "Production" && tx.Type == "Non-Consumable" &&
		tx.Owner == "PURCHASED" && appleTransactionID.MatchString(tx.TransactionID) &&
		appleTransactionID.MatchString(tx.OriginalID)
}

func (a *lifetimeApple) verify(ctx context.Context, proof lifetimeProof, _ string, claim bool) (lifetimeVerified, error) {
	transaction := proof.Receipt
	if claim {
		tx, err := lifetimeAppleJWS(proof.Receipt)
		if err != nil || !tx.matches() || tx.RevocationDate != 0 {
			return lifetimeVerified{}, errLifetimeProof
		}
		transaction = tx.OriginalID
	}
	if !appleTransactionID.MatchString(transaction) {
		return lifetimeVerified{}, errLifetimeProof
	}
	tx, err := a.transaction(ctx, "https://api.storekit.apple.com", transaction)
	if err != nil || !tx.matches() || tx.OriginalID != transaction {
		return lifetimeVerified{}, errLifetimeProvider
	}
	return lifetimeVerified{transaction, tx.RevocationDate == 0, lifetimeProof{Store: "apple", Receipt: transaction}}, nil
}

func (a *lifetimeApple) transaction(ctx context.Context, host, transaction string) (lifetimeAppleTransaction, error) {
	now := time.Now()
	bearer, err := lifetimeJWT(
		map[string]string{"alg": "ES256", "kid": a.keyID, "typ": "JWT"},
		map[string]any{"iss": a.issuer, "iat": now.Unix(), "exp": now.Add(5 * time.Minute).Unix(), "aud": "appstoreconnect-v1", "bid": lifetimeBundle},
		func(digest []byte) ([]byte, error) { return lifetimeSignECDSA(a.key, digest) },
	)
	if err != nil {
		return lifetimeAppleTransaction{}, errLifetimeProvider
	}
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, host+"/inApps/v1/transactions/"+transaction, nil)
	if err != nil {
		return lifetimeAppleTransaction{}, errLifetimeProvider
	}
	request.Header.Set("Authorization", "Bearer "+bearer)
	var response struct {
		Signed string `json:"signedTransactionInfo"`
	}
	status, err := lifetimeRequest(a.client, request, &response)
	if err != nil || status != http.StatusOK {
		return lifetimeAppleTransaction{}, errLifetimeProvider
	}
	tx, err := lifetimeAppleJWS(response.Signed)
	return tx, err
}

type lifetimePlay struct {
	client  *http.Client
	key     *rsa.PrivateKey
	email   string
	mu      sync.Mutex
	token   string
	expires time.Time
}

func (p *lifetimePlay) accessToken(ctx context.Context) (string, error) {
	p.mu.Lock()
	defer p.mu.Unlock()
	now := time.Now()
	if p.token != "" && p.expires.After(now.Add(time.Minute)) {
		return p.token, nil
	}
	const endpoint = "https://oauth2.googleapis.com/token"
	jwt, err := lifetimeJWT(
		map[string]string{"alg": "RS256", "typ": "JWT"},
		map[string]any{"iss": p.email, "aud": endpoint, "scope": "https://www.googleapis.com/auth/androidpublisher", "iat": now.Unix(), "exp": now.Add(time.Hour).Unix()},
		func(digest []byte) ([]byte, error) {
			return rsa.SignPKCS1v15(rand.Reader, p.key, crypto.SHA256, digest)
		},
	)
	if err != nil {
		return "", errLifetimeProvider
	}
	values := url.Values{"grant_type": {"urn:ietf:params:oauth:grant-type:jwt-bearer"}, "assertion": {jwt}}
	request, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, strings.NewReader(values.Encode()))
	if err != nil {
		return "", errLifetimeProvider
	}
	request.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	var result struct {
		Token   string `json:"access_token"`
		Expires int    `json:"expires_in"`
	}
	status, err := lifetimeRequest(p.client, request, &result)
	if err != nil || status != http.StatusOK || result.Token == "" || result.Expires < 60 || result.Expires > 7200 {
		return "", errLifetimeProvider
	}
	p.token, p.expires = result.Token, now.Add(time.Duration(result.Expires)*time.Second)
	return p.token, nil
}

func (p *lifetimePlay) verify(ctx context.Context, proof lifetimeProof, _ string, _ bool) (lifetimeVerified, error) {
	if !validLifetimeOpaqueProof(proof.Receipt) {
		return lifetimeVerified{}, errLifetimeProof
	}
	token, err := p.accessToken(ctx)
	if err != nil {
		return lifetimeVerified{}, err
	}
	endpoint := "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/" + lifetimeBundle + "/purchases/productsv2/tokens/" + url.PathEscape(proof.Receipt)
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return lifetimeVerified{}, errLifetimeProvider
	}
	request.Header.Set("Authorization", "Bearer "+token)
	var result struct {
		State struct {
			Value string `json:"purchaseState"`
		} `json:"purchaseStateContext"`
		Items []struct {
			Product string `json:"productId"`
			Offer   struct {
				State string `json:"consumptionState"`
			} `json:"productOfferDetails"`
		} `json:"productLineItem"`
		Test *json.RawMessage `json:"testPurchaseContext"`
	}
	status, err := lifetimeRequest(p.client, request, &result)
	if status == http.StatusNotFound || status == http.StatusGone {
		return lifetimeVerified{}, errLifetimeProof
	}
	if err != nil || status != http.StatusOK {
		return lifetimeVerified{}, errLifetimeProvider
	}
	if result.Test != nil || len(result.Items) != 1 || result.Items[0].Product != lgPaymentwallProductSKU {
		return lifetimeVerified{}, errLifetimeProof
	}
	return lifetimeVerified{proof.Receipt, result.State.Value == "PURCHASED" &&
		result.Items[0].Offer.State == "CONSUMPTION_STATE_YET_TO_BE_CONSUMED", lifetimeProof{Store: "play", Receipt: proof.Receipt}}, nil
}

type lifetimeAmazon struct {
	client *http.Client
	secret string
}

type lifetimeAmazonReceipt struct {
	SKU       string `json:"productId"`
	Type      string `json:"productType"`
	Receipt   string `json:"receiptId"`
	Cancelled *int64 `json:"cancelDate"`
	Purchased int64  `json:"purchaseDate"`
	Quantity  *int   `json:"quantity"`
	Test      bool   `json:"testTransaction"`
}

func (a *lifetimeAmazon) lookup(ctx context.Context, proof lifetimeProof) (lifetimeAmazonReceipt, int, error) {
	if !validLifetimeOpaqueProof(proof.Receipt) || !validLifetimeOpaqueProof(proof.Aux) {
		return lifetimeAmazonReceipt{}, 0, errLifetimeProof
	}
	endpoint := "https://appstore-sdk.amazon.com/version/1.0/verifyReceiptId/developer/" +
		url.PathEscape(a.secret) + "/user/" + url.PathEscape(proof.Aux) + "/receiptId/" + url.PathEscape(proof.Receipt)
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return lifetimeAmazonReceipt{}, 0, errLifetimeProvider
	}
	var result lifetimeAmazonReceipt
	status, err := lifetimeRequest(a.client, request, &result)
	return result, status, err
}

func (a *lifetimeAmazon) verify(ctx context.Context, proof lifetimeProof, _ string, _ bool) (lifetimeVerified, error) {
	result, status, err := a.lookup(ctx, proof)
	if errors.Is(err, errLifetimeProof) || status == http.StatusGone || status == http.StatusBadRequest {
		return lifetimeVerified{}, errLifetimeProof
	}
	if err != nil || status != http.StatusOK {
		return lifetimeVerified{}, errLifetimeProvider
	}
	if result.SKU != lgPaymentwallProductSKU || result.Receipt != proof.Receipt || result.Type != "ENTITLED" || result.Test {
		return lifetimeVerified{}, errLifetimeProof
	}
	return lifetimeVerified{proof.Receipt, result.Cancelled == nil, proof}, nil
}

func (h *lgPaymentwallHandler) verifyLifetimeAccount(ctx context.Context, proof lifetimeProof, _ string, claim bool) (lifetimeVerified, error) {
	uid := proof.Receipt
	if !lgPaymentwallUIDPattern.MatchString(uid) {
		return lifetimeVerified{}, errLifetimeProof
	}
	if claim && (!lgPaymentwallCredentialPattern.MatchString(proof.Aux) || !h.store.authorized(uid, proof.Aux)) {
		return lifetimeVerified{}, errLifetimeProof
	}
	fence, err := h.store.captureMutationFence(uid)
	if err != nil {
		return lifetimeVerified{}, errLifetimeProvider
	}
	started := h.now()
	payments, err := h.statusAPI.queryByUID(ctx, uid)
	if err != nil {
		return lifetimeVerified{}, errLifetimeProvider
	}
	snapshot, err := h.store.reconcileWithFence(uid, payments, fence, started, h.now())
	if err != nil {
		return lifetimeVerified{}, errLifetimeProvider
	}
	return lifetimeVerified{uid, snapshot.Owned, lifetimeProof{Store: "lg", Receipt: uid}}, nil
}
