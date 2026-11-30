package main

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"net/http"
	"net/url"
	"os"
	"regexp"
	"slices"
	"strings"
	"sync"
	"time"

	bolt "go.etcd.io/bbolt"
)

const (
	microsoftStoreResource       = "https://onestore.microsoft.com"
	microsoftCollectionsResource = microsoftStoreResource + "/b2b/keys/create/collections"
	microsoftCollectionsEndpoint = "https://collections.mp.microsoft.com/v6.0"
	microsoftCollectionsUser     = "http://schemas.microsoft.com/marketplace/2015/08/claims/key/userId"
)

var (
	microsoftUUID    = regexp.MustCompile(`^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$`)
	microsoftProduct = regexp.MustCompile(`^[A-Z0-9]{12}$`)
	microsoftSKU     = regexp.MustCompile(`^[A-Z0-9]{4}$`)
)

type lifetimeMicrosoft struct {
	client                            *http.Client
	tenant, app, secret, product, sku string
	mu                                sync.Mutex
	tokens                            map[string]microsoftAccessToken
	now                               func() time.Time
}

type microsoftAccessToken struct {
	value  string
	expiry time.Time
}

func lifetimeMicrosoftFromEnv() (*lifetimeMicrosoft, error) {
	secret, err := billingSecret("LIFETIME_MICROSOFT_CLIENT_SECRET")
	if err != nil {
		return nil, err
	}
	if secret == "" {
		return nil, nil
	}
	tenant := strings.TrimSpace(os.Getenv("LIFETIME_MICROSOFT_TENANT_ID"))
	app := strings.TrimSpace(os.Getenv("LIFETIME_MICROSOFT_CLIENT_ID"))
	product := strings.TrimSpace(os.Getenv("LIFETIME_MICROSOFT_PRODUCT_ID"))
	sku := strings.TrimSpace(os.Getenv("LIFETIME_MICROSOFT_SKU_ID"))
	if !microsoftUUID.MatchString(tenant) || !microsoftUUID.MatchString(app) ||
		!microsoftProduct.MatchString(product) || !microsoftSKU.MatchString(sku) {
		return nil, errors.New("invalid Microsoft billing identifiers")
	}
	return &lifetimeMicrosoft{
		client: newBillingProviderClient(5 * time.Second),
		tenant: tenant, app: app, secret: secret, product: product, sku: sku,
		tokens: map[string]microsoftAccessToken{}, now: time.Now,
	}, nil
}

func (m *lifetimeMicrosoft) token(ctx context.Context, resource string) (string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	now := m.now()
	if cached := m.tokens[resource]; cached.expiry.After(now.Add(time.Minute)) {
		return cached.value, nil
	}
	form := url.Values{"grant_type": {"client_credentials"}, "client_id": {m.app}, "client_secret": {m.secret}, "resource": {resource}}
	endpoint := "https://login.microsoftonline.com/" + m.tenant + "/oauth2/token"
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, strings.NewReader(form.Encode()))
	if err != nil {
		return "", errLifetimeProvider
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	var result struct {
		Token   string      `json:"access_token"`
		Expires json.Number `json:"expires_in"`
	}
	status, err := lifetimeRequest(m.client, req, &result)
	expires, expErr := result.Expires.Int64()
	if err != nil || status != http.StatusOK || result.Token == "" || expErr != nil || expires < 60 || expires > 7200 {
		return "", errLifetimeProvider
	}
	m.tokens[resource] = microsoftAccessToken{result.Token, now.Add(time.Duration(expires) * time.Second)}
	return result.Token, nil
}

func (m *lifetimeMicrosoft) post(ctx context.Context, endpoint, bearer string, body any, output any) (int, error) {
	raw, err := json.Marshal(body)
	if err != nil {
		return 0, errLifetimeProvider
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, microsoftCollectionsEndpoint+endpoint, bytes.NewReader(raw))
	if err != nil {
		return 0, errLifetimeProvider
	}
	req.Header.Set("Content-Type", "application/json")
	if bearer != "" {
		req.Header.Set("Authorization", "Bearer "+bearer)
	}
	return lifetimeRequest(m.client, req, output)
}

// This is an untrusted parse for size, account binding and renewal scheduling.
// Only the authenticated Collections response can grant ownership.
func microsoftKeyExpiry(key, accountID string) (time.Time, bool) {
	parts := strings.Split(key, ".")
	if len(parts) != 3 || len(key) > 12<<10 || parts[0] == "" || parts[2] == "" {
		return time.Time{}, false
	}
	raw, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return time.Time{}, false
	}
	var fields struct {
		Expiry  int64  `json:"exp"`
		Account string `json:"http://schemas.microsoft.com/marketplace/2015/08/claims/key/userId"`
	}
	if json.Unmarshal(raw, &fields) != nil || fields.Account != accountID || fields.Expiry <= 0 {
		return time.Time{}, false
	}
	return time.Unix(fields.Expiry, 0), true
}

type microsoftCollectionItem struct {
	Product     string    `json:"productId"`
	SKU         string    `json:"skuId"`
	Type        string    `json:"productType"`
	Status      string    `json:"status"`
	Ownership   string    `json:"ownershipType"`
	Reference   string    `json:"localTicketReference"`
	Transaction string    `json:"transactionId"`
	From        time.Time `json:"startDate"`
	To          time.Time `json:"endDate"`
}

func (m *lifetimeMicrosoft) verify(ctx context.Context, proof lifetimeProof, accountID string, claim bool) (lifetimeVerified, error) {
	expires, ok := microsoftKeyExpiry(proof.Receipt, accountID)
	now := m.now()
	if !ok || !expires.After(now) || expires.After(now.Add(32*24*time.Hour)) {
		if claim {
			return lifetimeVerified{}, errLifetimeProof
		}
		return lifetimeVerified{}, errLifetimeProvider
	}
	token, err := m.token(ctx, microsoftStoreResource)
	if err != nil {
		return lifetimeVerified{}, err
	}
	body := map[string]any{
		"beneficiaries": []map[string]string{{"identityType": "b2b", "identityValue": proof.Receipt, "localTicketReference": accountID}},
		"productSkuIds": []map[string]string{{"productId": m.product, "skuId": m.sku}},
		"productTypes":  []string{"Durable"},
		"validityType":  "Valid",
		"maxPageSize":   25,
	}
	for range 4 {
		var response struct {
			Items        []microsoftCollectionItem `json:"items"`
			Continuation string                    `json:"continuationToken"`
		}
		status, err := m.post(ctx, "/collections/query", token, body, &response)
		if err != nil || status != http.StatusOK || response.Items == nil {
			return lifetimeVerified{}, errLifetimeProvider
		}
		for _, item := range response.Items {
			if item.Product != m.product || item.SKU != m.sku || item.Type != "Durable" ||
				item.Ownership != "OwnedByBeneficiary" || item.Reference != accountID ||
				!strings.EqualFold(item.Status, "Active") || !microsoftUUID.MatchString(item.Transaction) ||
				item.From.IsZero() || item.From.After(now) || !item.To.After(now) {
				continue
			}
			transaction := strings.ToLower(item.Transaction)
			if !claim && transaction != proof.Aux {
				continue
			}
			return lifetimeVerified{transaction, true, lifetimeProof{Store: "microsoft", Receipt: proof.Receipt, Aux: transaction}}, nil
		}
		if response.Continuation == "" {
			return lifetimeVerified{}, errLifetimeProof
		}
		body["continuationToken"] = response.Continuation
	}
	return lifetimeVerified{}, errLifetimeProvider
}

func (m *lifetimeMicrosoft) renew(ctx context.Context, proof lifetimeProof, accountID string) (lifetimeProof, error) {
	token, err := m.token(ctx, microsoftStoreResource)
	if err != nil {
		return lifetimeProof{}, err
	}
	var response struct {
		Key string `json:"key"`
	}
	status, err := m.post(ctx, "/b2b/keys/renew", "", map[string]string{
		"serviceTicket": token, "key": proof.Receipt,
	}, &response)
	before, _ := microsoftKeyExpiry(proof.Receipt, accountID)
	after, ok := microsoftKeyExpiry(response.Key, accountID)
	if err != nil || status != http.StatusOK || !ok || !after.After(before) || after.After(m.now().Add(32*24*time.Hour)) {
		return lifetimeProof{}, errLifetimeProvider
	}
	proof.Receipt = response.Key
	return proof, nil
}

func (a *lifetimeAccounts) microsoftTicket(w http.ResponseWriter, r *http.Request) {
	_, account, err := a.session(r)
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	if a.microsoft == nil || !slices.Contains(a.destinations, "microsoft") {
		http.NotFound(w, r)
		return
	}
	if !a.userRate.allow("microsoft-ticket:"+account.ID, a.now()) {
		markRateLimit(w, "Too many billing requests", time.Minute)
		return
	}
	token, err := a.microsoft.token(r.Context(), microsoftCollectionsResource)
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	lifetimeReply(w, map[string]string{"ticket": token, "publisherUserId": account.ID})
}

// Renew live keys before Microsoft expires them, even when no Windows client
// is open. Short transactions and a bounded cursor protect the live ledger.
func (a *lifetimeAccounts) renewMicrosoftClaims(ctx context.Context) {
	if a == nil || a.microsoft == nil {
		return
	}
	ticker := time.NewTicker(30 * time.Second)
	defer ticker.Stop()
	var cursor string
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			cursor = a.renewMicrosoftPage(ctx, cursor)
		}
	}
}

func (a *lifetimeAccounts) renewMicrosoftPage(ctx context.Context, after string) string {
	type candidate struct {
		handle, accountID, key string
		proof                  lifetimeProof
	}
	var due []candidate
	var last string
	now := a.now()
	err := a.db.View(func(tx *bolt.Tx) error {
		users := tx.Bucket(lifetimeUsers).Cursor()
		handle, data := users.Seek([]byte(after))
		if after != "" && string(handle) == after {
			handle, data = users.Next()
		}
		for count := 0; handle != nil && count < 40; count++ {
			var account lifetimeAccount
			if err := json.Unmarshal(data, &account); err != nil {
				return err
			}
			for key, proof := range account.Claims {
				if proof.Store != "microsoft" {
					continue
				}
				expiry, ok := microsoftKeyExpiry(proof.Receipt, account.ID)
				if ok && expiry.After(now) && expiry.Before(now.Add(10*24*time.Hour)) {
					due = append(due, candidate{string(handle), account.ID, key, proof})
				}
			}
			last = string(handle)
			handle, data = users.Next()
		}
		if handle == nil {
			last = ""
		}
		return nil
	})
	if err != nil {
		return after
	}
	for _, item := range due {
		if ctx.Err() != nil {
			break
		}
		if !a.takeVerifier() {
			return after
		}
		renewCtx, cancel := context.WithTimeout(ctx, 6*time.Second)
		fresh, err := a.microsoft.renew(renewCtx, item.proof, item.accountID)
		cancel()
		a.releaseVerifier()
		if err != nil {
			continue
		}
		_ = a.db.Update(func(tx *bolt.Tx) error {
			account, err := lifetimeLoad(tx, item.handle)
			if err != nil || account.ID != item.accountID || account.Claims[item.key] != item.proof {
				return nil
			}
			account.Claims[item.key] = fresh
			return lifetimeSave(tx, item.handle, account)
		})
	}
	return last
}
