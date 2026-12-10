package main

import (
	"context"
	"crypto/ed25519"
	"crypto/pbkdf2"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"net/http"
	"os"
	"regexp"
	"slices"
	"strings"
	"time"

	bolt "go.etcd.io/bbolt"
)

const lifetimeAccountsPath = "/account/v1/"

var (
	lifetimeUsers           = []byte("users")
	lifetimeHandles         = []byte("handles")
	lifetimeSessions        = []byte("sessions")
	lifetimeClaims          = []byte("claims")
	lifetimeGifts           = []byte("gifts")
	lifetimeHandlePattern   = regexp.MustCompile(`^[a-z0-9][a-z0-9._-]{3,39}$`)
	lifetimeOrderPattern    = regexp.MustCompile(`^[A-Za-z0-9_.:-]{8,120}$`)
	errLifetimeProof        = errors.New("invalid store proof")
	errLifetimeConflict     = errors.New("already claimed")
	errLifetimeUnauthorized = errors.New("session ended")
)

type lifetimeAccount struct {
	ID           string
	Salt         []byte
	Password     []byte
	Sessions     map[string]time.Time
	Claims       map[string]lifetimeProof
	GiftCount    int
	WebGiftCount int
	// Optional fields keep existing accounts readable without a migration.
	// Only the digest of a high-entropy recovery code is retained.
	RecoveryDigest []byte
	AuthVersion    uint64
}

type lifetimeProof struct {
	Store   string `json:"store"`
	Receipt string `json:"receipt"`
	Aux     string `json:"aux,omitempty"`
}

type lifetimeVerified struct {
	id    string
	owned bool
	// Persist only the minimum fields needed to recheck ownership.
	proof lifetimeProof
}

type lifetimeVerifier func(context.Context, lifetimeProof, string, bool) (lifetimeVerified, error)

type lifetimeAccounts struct {
	db                              *bolt.DB
	clientIPs                       clientIPResolver
	verify                          map[string]lifetimeVerifier
	destinations                    []string
	giftSecret                      string
	now                             func() time.Time
	authRate, userRate, requestRate *lgPaymentwallRateGate
	verifySlots                     chan struct{}
	microsoft                       *lifetimeMicrosoft
	webGifts                        *webGiftService
	rateGlobal, registerGlobal      *lgPaymentwallRateGate
	passwordSlots                   chan struct{}
	offlineKey                      ed25519.PrivateKey
}

func openLifetimeAccounts(path string, ips clientIPResolver, verify map[string]lifetimeVerifier, destinations []string, giftSecret string) (*lifetimeAccounts, error) {
	db, err := bolt.Open(path, 0600, &bolt.Options{Timeout: time.Second})
	if err != nil {
		return nil, err
	}
	var offlineKey ed25519.PrivateKey
	if err = db.Update(func(tx *bolt.Tx) error {
		for _, bucket := range [][]byte{lifetimeUsers, lifetimeHandles, lifetimeSessions, lifetimeClaims, lifetimeGifts, webGiftOrders, webGiftMail, webGiftPending, nativeGiftWork, nativeGiftReceipts, nativeGiftPending, nativeGiftLatest} {
			if _, err := tx.CreateBucketIfNotExists(bucket); err != nil {
				return err
			}
		}
		var err error
		offlineKey, err = lifetimeOfflineSigningKey(tx)
		return err
	}); err != nil {
		_ = db.Close()
		return nil, err
	}
	return &lifetimeAccounts{
		db: db, clientIPs: ips, verify: verify, destinations: destinations, giftSecret: giftSecret, now: time.Now,
		authRate:       newLGPaymentwallRateGate(12, time.Minute, 4000),
		userRate:       newLGPaymentwallRateGate(10, time.Minute, 4000),
		requestRate:    newLGPaymentwallRateGate(60, time.Minute, 4000),
		passwordSlots:  make(chan struct{}, 4),
		verifySlots:    make(chan struct{}, 8),
		rateGlobal:     newLGPaymentwallRateGate(1200, time.Minute, 1),
		registerGlobal: newLGPaymentwallRateGate(120, time.Minute, 1),
		offlineKey:     offlineKey,
	}, nil
}

func lifetimeAccountFromEnv(ips clientIPResolver, lg *lgPaymentwallHandler) (*lifetimeAccounts, error) {
	if !envEnabled("LIFETIME_ACCOUNTS_ENABLED") {
		return nil, nil
	}
	path := os.Getenv("LIFETIME_ACCOUNTS_STATE_FILE")
	if path == "" {
		path = "/data/lifetime-accounts.db"
	}
	destinations := strings.Fields(os.Getenv("LIFETIME_ACCOUNTS_STORES"))
	if len(destinations) == 0 {
		return nil, errors.New("configure LIFETIME_ACCOUNTS_STORES")
	}
	for _, store := range destinations {
		if !slices.Contains([]string{"apple", "play", "amazon", "lg", "samsung", "microsoft", "roku"}, store) {
			return nil, errors.New("unrecognized lifetime accounts storefront")
		}
	}
	secret, err := billingSecret("LIFETIME_ACCOUNTS_GIFT_SECRET")
	if err != nil {
		return nil, err
	}
	if secret != "" && !lgPaymentwallCredentialPattern.MatchString(secret) {
		return nil, errors.New("gift secret must be 32 random bytes encoded as lowercase hex")
	}
	giftProviders := make(map[string]nativeGiftProvider)
	verify, err := lifetimeVerifiersFromEnv(lg, giftProviders)
	if err != nil {
		return nil, err
	}
	microsoft, err := lifetimeMicrosoftFromEnv()
	if err != nil {
		return nil, err
	}
	if microsoft != nil {
		verify["microsoft"] = microsoft.verify
	}
	if len(verify) == 0 && secret == "" && !envEnabled("LIFETIME_WEB_GIFTS_ENABLED") {
		return nil, errors.New("no lifetime store verifiers or gifting configured")
	}
	accounts, err := openLifetimeAccounts(path, ips, verify, destinations, secret)
	if err != nil {
		return nil, err
	}
	accounts.microsoft = microsoft
	accounts.webGifts, err = webGiftsFromEnv(accounts, giftProviders)
	if err == nil && accounts.webGifts != nil {
		lgGift, _ := accounts.webGifts.native["lg"].(*paymentwallGiftProvider)
		if lgGift != nil {
			lgGift.handler.gifts = accounts.webGifts
		}
	}
	if err != nil {
		_ = accounts.db.Close()
		return nil, err
	}
	return accounts, nil
}

func (a *lifetimeAccounts) register(mux *http.ServeMux) {
	if a == nil {
		return
	}
	for path, handler := range map[string]http.HandlerFunc{
		"capabilities":    a.capabilities,
		"register":        a.registerAccount,
		"login":           a.login,
		"logout":          a.logout,
		"delete":          a.deleteAccount,
		"state":           a.state,
		"claim":           a.claim,
		"recovery-code":   a.rotateRecoveryCode,
		"recover":         a.recoverAccount,
		"password":        a.changePassword,
		"revoke-sessions": a.revokeSessions,
	} {
		mux.HandleFunc(lifetimeAccountsPath+path, a.prepare(handler))
	}
	if a.webGifts != nil && (len(a.webGifts.native) != 0 || a.webGifts.windowsGiftCheckout) {
		mux.HandleFunc(lifetimeAccountsPath+"gift-order", a.prepare(a.webGifts.nativeOrder))
		mux.HandleFunc(lifetimeAccountsPath+"gift-purchase", a.prepare(a.webGifts.nativePurchase))
		mux.HandleFunc(lifetimeAccountsPath+"gift-status", a.prepare(a.webGifts.nativeStatus))
		if a.webGifts.native["amazon"] != nil {
			mux.HandleFunc(lifetimeAccountsPath+"gift-cancel", a.prepare(a.webGifts.cancelAmazonGift))
		}
	}
	if a.microsoft != nil {
		mux.HandleFunc(lifetimeAccountsPath+"microsoft-ticket", a.prepare(a.microsoftTicket))
	}
}

func (a *lifetimeAccounts) prepare(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		// Account tools are native clients, using bearer authentication.
		if len(r.Header.Values("Origin")) > 0 {
			http.Error(w, "Forbidden", http.StatusForbidden)
			return
		}
		ip, err := a.clientIPs.resolve(r)
		if err != nil || !a.requestRate.allow(ip, a.now()) || !a.rateGlobal.allow("public", a.now()) {
			markRateLimit(w, "Too many account requests", time.Second)
			return
		}
		method := http.MethodPost
		if r.URL.Path == lifetimeAccountsPath+"state" || r.URL.Path == lifetimeAccountsPath+"capabilities" {
			method = http.MethodGet
		}
		if r.Method != method {
			w.Header().Set("Allow", method)
			http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
			return
		}
		next(w, r)
	}
}

func lifetimeReply(w http.ResponseWriter, value any) {
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(value)
}

func (a *lifetimeAccounts) capabilities(w http.ResponseWriter, r *http.Request) {
	store := r.URL.Query().Get("store")
	available := slices.Contains(a.destinations, store)
	response := map[string]bool{
		"available": available, "import": available && a.verify[store] != nil,
		"accountSecurity": available, "durableOffline": available,
	}
	if available && a.webGifts != nil && a.webGifts.processesNativeGifts(store) {
		response["nativeGift"] = a.webGifts.nativeSales[store]
		response["recoverNativeGift"] = true
	}
	lifetimeReply(w, response)
}

func lifetimeDigest(value string) string {
	hash := sha256.Sum256([]byte(value))
	return hex.EncodeToString(hash[:])
}

func lifetimeID() string {
	id := make([]byte, 16)
	rand.Read(id)
	id[6] = id[6]&0x0f | 0x40
	id[8] = id[8]&0x3f | 0x80
	return fmt.Sprintf("%08x-%04x-%04x-%04x-%012x", id[:4], id[4:6], id[6:8], id[8:10], id[10:])
}

func lifetimePassword(password string, salt []byte) []byte {
	key, _ := pbkdf2.Key(sha256.New, password, salt, 600_000, 32)
	return key
}

func lifetimeLoad(tx *bolt.Tx, handle string) (lifetimeAccount, error) {
	var account lifetimeAccount
	data := tx.Bucket(lifetimeUsers).Get([]byte(handle))
	if data == nil {
		return account, errLifetimeUnauthorized
	}
	return account, json.Unmarshal(data, &account)
}

func lifetimeSave(tx *bolt.Tx, handle string, account lifetimeAccount) error {
	data, err := json.Marshal(account)
	if err != nil {
		return err
	}
	return tx.Bucket(lifetimeUsers).Put([]byte(handle), data)
}

type lifetimeCredentials struct{ Handle, Password string }

func (a *lifetimeAccounts) credentials(w http.ResponseWriter, r *http.Request) (lifetimeCredentials, bool) {
	var input lifetimeCredentials
	if !requireJSON(w, r) || !decodeLGPaymentwallJSON(w, r, &input) {
		return input, false
	}
	input.Handle = strings.ToLower(strings.TrimSpace(input.Handle))
	if !lifetimeHandlePattern.MatchString(input.Handle) || !validLifetimePassword(input.Password) {
		http.Error(w, "Invalid account name or passphrase", http.StatusBadRequest)
		return input, false
	}
	ip, _ := a.clientIPs.resolve(r)
	now := a.now()
	if !a.authRate.allow(ip, now) || !a.userRate.allow(input.Handle, now) {
		markRateLimit(w, "Too many sign-in attempts", time.Minute)
		return input, false
	}
	return input, true
}

func (a *lifetimeAccounts) derive(w http.ResponseWriter, password string, salt []byte) ([]byte, bool) {
	select {
	case a.passwordSlots <- struct{}{}:
		defer func() { <-a.passwordSlots }()
		return lifetimePassword(password, salt), true
	default:
		markRateLimit(w, "Too many sign-in attempts", time.Second)
		return nil, false
	}
}

func (a *lifetimeAccounts) registerAccount(w http.ResponseWriter, r *http.Request) {
	input, ok := a.credentials(w, r)
	if !ok {
		return
	}
	if !a.registerGlobal.allow("register", a.now()) {
		markRateLimit(w, "Too many account signups", time.Minute)
		return
	}
	salt := make([]byte, 16)
	rand.Read(salt)
	password, ok := a.derive(w, input.Password, salt)
	if !ok {
		return
	}
	account := lifetimeAccount{
		ID: lifetimeID(), Salt: salt, Password: password,
		Sessions: map[string]time.Time{}, Claims: map[string]lifetimeProof{},
	}
	code := lifetimeRecoveryCode()
	account.RecoveryDigest = lifetimeRecoveryDigest(account.ID, code)
	a.issueSession(w, input.Handle, account, true, code)
}

func (a *lifetimeAccounts) login(w http.ResponseWriter, r *http.Request) {
	input, ok := a.credentials(w, r)
	if !ok {
		return
	}
	var account lifetimeAccount
	err := a.db.View(func(tx *bolt.Tx) error {
		var err error
		account, err = lifetimeLoad(tx, input.Handle)
		return err
	})
	salt := account.Salt
	if len(salt) == 0 {
		salt = make([]byte, 16)
	}
	password, ok := a.derive(w, input.Password, salt)
	if !ok {
		return
	}
	if err != nil || subtle.ConstantTimeCompare(password, account.Password) != 1 {
		http.Error(w, "Invalid account name or passphrase", http.StatusUnauthorized)
		return
	}
	a.issueSession(w, input.Handle, account, false, "")
}

func (a *lifetimeAccounts) issueSession(w http.ResponseWriter, handle string, account lifetimeAccount, create bool, recoveryCode string) {
	token := make([]byte, 32)
	rand.Read(token)
	tokenText := hex.EncodeToString(token)
	digest := lifetimeDigest(tokenText)
	now := a.now()
	err := a.db.Update(func(tx *bolt.Tx) error {
		current, err := lifetimeLoad(tx, handle)
		if create {
			if err == nil {
				return errLifetimeConflict
			}
			if !errors.Is(err, errLifetimeUnauthorized) {
				return err
			}
			if err := tx.Bucket(lifetimeHandles).Put([]byte(account.ID), []byte(handle)); err != nil {
				return err
			}
			current = account
		} else if err != nil || !sameLifetimeCredentials(current, account) {
			return errLifetimeUnauthorized
		}
		sessions := tx.Bucket(lifetimeSessions)
		var earliest string
		for key, expires := range current.Sessions {
			if !expires.After(now) {
				if err := sessions.Delete([]byte(key)); err != nil {
					return err
				}
				delete(current.Sessions, key)
			} else if earliest == "" || expires.Before(current.Sessions[earliest]) {
				earliest = key
			}
		}
		if len(current.Sessions) >= 32 {
			if err := sessions.Delete([]byte(earliest)); err != nil {
				return err
			}
			delete(current.Sessions, earliest)
		}
		current.Sessions[digest] = now.Add(365 * 24 * time.Hour)
		if err := sessions.Put([]byte(digest), []byte(handle)); err != nil {
			return err
		}
		return lifetimeSave(tx, handle, current)
	})
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	response := map[string]string{"token": tokenText, "accountId": account.ID, "handle": handle}
	if recoveryCode != "" {
		response["recoveryCode"] = recoveryCode
	}
	lifetimeReply(w, response)
}

func lifetimeBearer(r *http.Request) string {
	if len(r.Header.Values("Authorization")) != 1 {
		return ""
	}
	token, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	if !ok || !lgPaymentwallCredentialPattern.MatchString(token) {
		return ""
	}
	return token
}

func (a *lifetimeAccounts) authenticated(tx *bolt.Tx, digest string) (string, lifetimeAccount, error) {
	handle := string(tx.Bucket(lifetimeSessions).Get([]byte(digest)))
	account, err := lifetimeLoad(tx, handle)
	if err == nil && !account.Sessions[digest].After(a.now()) {
		err = errLifetimeUnauthorized
	}
	return handle, account, err
}

func (a *lifetimeAccounts) session(r *http.Request) (string, lifetimeAccount, error) {
	token := lifetimeBearer(r)
	if token == "" {
		return "", lifetimeAccount{}, errLifetimeUnauthorized
	}
	digest := lifetimeDigest(token)
	var account lifetimeAccount
	err := a.db.View(func(tx *bolt.Tx) error {
		var err error
		_, account, err = a.authenticated(tx, digest)
		return err
	})
	return digest, account, err
}

func lifetimeStatus(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, errLifetimeUnauthorized):
		http.Error(w, "Sign in required", http.StatusUnauthorized)
	case errors.Is(err, errLifetimeConflict):
		http.Error(w, "Already in use", http.StatusConflict)
	case errors.Is(err, errLifetimeProof):
		http.Error(w, "No eligible purchase", http.StatusUnprocessableEntity)
	case errors.Is(err, errLifetimePassword):
		http.Error(w, "Incorrect current passphrase", http.StatusBadRequest)
	default:
		http.Error(w, "Account service unavailable", http.StatusServiceUnavailable)
	}
}

func (a *lifetimeAccounts) logout(w http.ResponseWriter, r *http.Request) {
	digest, _, err := a.session(r)
	if err == nil {
		err = a.db.Update(func(tx *bolt.Tx) error {
			handle, account, err := a.authenticated(tx, digest)
			if err != nil {
				return err
			}
			delete(account.Sessions, digest)
			if err := tx.Bucket(lifetimeSessions).Delete([]byte(digest)); err != nil {
				return err
			}
			return lifetimeSave(tx, handle, account)
		})
	}
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *lifetimeAccounts) deleteAccount(w http.ResponseWriter, r *http.Request) {
	digest, _, err := a.session(r)
	if err == nil {
		err = a.db.Update(func(tx *bolt.Tx) error {
			handle, account, err := a.authenticated(tx, digest)
			if err != nil {
				return err
			}
			for key := range account.Sessions {
				if err := tx.Bucket(lifetimeSessions).Delete([]byte(key)); err != nil {
					return err
				}
			}
			for key := range account.Claims {
				if err := tx.Bucket(lifetimeClaims).Delete([]byte(key)); err != nil {
					return err
				}
			}
			if err := tx.Bucket(lifetimeHandles).Delete([]byte(account.ID)); err != nil {
				return err
			}
			return tx.Bucket(lifetimeUsers).Delete([]byte(handle))
		})
	}
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *lifetimeAccounts) takeVerifier() bool {
	select {
	case a.verifySlots <- struct{}{}:
		return true
	default:
		return false
	}
}

func (a *lifetimeAccounts) releaseVerifier() {
	<-a.verifySlots
}

func (a *lifetimeAccounts) state(w http.ResponseWriter, r *http.Request) {
	if !slices.Contains(a.destinations, r.URL.Query().Get("store")) {
		http.NotFound(w, r)
		return
	}
	if r.URL.Query().Get("offline") == "1" && !lgPaymentwallCredentialPattern.MatchString(r.URL.Query().Get("device")) {
		http.Error(w, "Invalid installation identity", http.StatusBadRequest)
		return
	}
	digest, account, err := a.session(r)
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	if len(account.Claims) > 0 {
		if !a.userRate.allow("state:"+account.ID, a.now()) || !a.takeVerifier() {
			markRateLimit(w, "Too many billing requests", time.Second)
			return
		}
		defer a.releaseVerifier()
	}
	ctx, cancel := context.WithTimeout(r.Context(), 8*time.Second)
	defer cancel()
	var purchased, unavailable bool
	for _, proof := range account.Claims {
		verifier := a.verify[proof.Store]
		if verifier == nil {
			unavailable = true
			continue
		}
		result, err := verifier(ctx, proof, account.ID, false)
		if err != nil {
			unavailable = unavailable || !errors.Is(err, errLifetimeProof)
			continue
		}
		if purchased = result.owned; purchased {
			break
		}
	}
	// Read the current gifting decision and session after all provider calls.
	err = a.db.View(func(tx *bolt.Tx) error {
		_, current, err := a.authenticated(tx, digest)
		if err == nil {
			if !maps.Equal(account.Claims, current.Claims) {
				// A purchase linked during verification must be checked before
				// reporting a negative ownership decision for this account.
				return errLifetimeProvider
			}
			account.GiftCount = current.GiftCount
			account.WebGiftCount = current.WebGiftCount
		}
		return err
	})
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	gift := account.GiftCount > 0 || a.webGifts.allowGrant(r, account.WebGiftCount)
	if !purchased && !gift && unavailable {
		lifetimeStatus(w, errors.New("store unreachable"))
		return
	}
	a.replyState(w, r, account.ID, purchased || gift)
}

func (a *lifetimeAccounts) claim(w http.ResponseWriter, r *http.Request) {
	digest, account, err := a.session(r)
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	var proof lifetimeProof
	if !requireJSON(w, r) || !decodeLGPaymentwallJSON(w, r, &proof) {
		return
	}
	verify := a.verify[proof.Store]
	if verify == nil || !slices.Contains(a.destinations, proof.Store) {
		http.NotFound(w, r)
		return
	}
	if !a.userRate.allow("claim:"+account.ID, a.now()) {
		markRateLimit(w, "Too many restore requests", time.Minute)
		return
	}
	if !a.takeVerifier() {
		markRateLimit(w, "Too many billing requests", time.Second)
		return
	}
	defer a.releaseVerifier()
	ctx, cancel := context.WithTimeout(r.Context(), 8*time.Second)
	defer cancel()
	result, err := verify(ctx, proof, account.ID, true)
	if err == nil && (!result.owned || result.id == "" || result.proof.Store != proof.Store) {
		err = errLifetimeProof
	}
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	key := proof.Store + ":" + lifetimeDigest(result.id)
	err = a.db.Update(func(tx *bolt.Tx) error {
		handle, current, err := a.authenticated(tx, digest)
		if err != nil {
			return err
		}
		index := tx.Bucket(lifetimeClaims)
		if owner := index.Get([]byte(key)); owner != nil {
			if string(owner) != current.ID {
				return errLifetimeConflict
			}
			if proof.Store != "microsoft" || current.Claims[key] == result.proof {
				return nil
			}
			// A fresh Store ID key can resume an existing Windows claim.
			previous, _ := microsoftKeyExpiry(current.Claims[key].Receipt, current.ID)
			fresh, ok := microsoftKeyExpiry(result.proof.Receipt, current.ID)
			if !ok || !fresh.After(previous) {
				return nil
			}
			current.Claims[key] = result.proof
			return lifetimeSave(tx, handle, current)
		}
		if len(current.Claims) >= 12 {
			return errLifetimeConflict
		}
		current.Claims[key] = result.proof
		if err := index.Put([]byte(key), []byte(current.ID)); err != nil {
			return err
		}
		return lifetimeSave(tx, handle, current)
	})
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

type lifetimeGift struct {
	AccountID string `json:"accountId"`
	Revoked   bool   `json:"revoked"`
}

// An operator assigns a complimentary or already-settled seat. The external
// order reference is single-use and accepts an idempotent refund.
func (a *lifetimeAccounts) gift(w http.ResponseWriter, r *http.Request) {
	if a.giftSecret == "" {
		http.NotFound(w, r)
		return
	}
	if subtle.ConstantTimeCompare([]byte(a.giftSecret), []byte(lifetimeBearer(r))) != 1 {
		lifetimeStatus(w, errLifetimeUnauthorized)
		return
	}
	var input struct {
		AccountID, Order string
		Revoke           bool
	}
	if !requireJSON(w, r) || !decodeLGPaymentwallJSON(w, r, &input) {
		return
	}
	if len(input.AccountID) != 36 || !lifetimeOrderPattern.MatchString(input.Order) {
		lifetimeStatus(w, errLifetimeProof)
		return
	}
	err := a.db.Update(func(tx *bolt.Tx) error {
		gifts := tx.Bucket(lifetimeGifts)
		key := []byte(lifetimeDigest(input.Order))
		var gift lifetimeGift
		if data := gifts.Get(key); data != nil {
			if err := json.Unmarshal(data, &gift); err != nil {
				return err
			}
			if gift.AccountID != input.AccountID {
				return errLifetimeConflict
			}
			if gift.Revoked || !input.Revoke {
				return nil
			}
		} else {
			if input.Revoke {
				return errLifetimeProof
			}
			gift.AccountID = input.AccountID
		}
		handle := tx.Bucket(lifetimeHandles).Get([]byte(input.AccountID))
		if handle != nil {
			account, err := lifetimeLoad(tx, string(handle))
			if err != nil {
				return err
			}
			if input.Revoke {
				account.GiftCount--
			} else {
				account.GiftCount++
			}
			if err := lifetimeSave(tx, string(handle), account); err != nil {
				return err
			}
		} else if !input.Revoke {
			return errLifetimeProof
		}
		gift.Revoked = input.Revoke
		data, err := json.Marshal(gift)
		if err != nil {
			return err
		}
		return gifts.Put(key, data)
	})
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
