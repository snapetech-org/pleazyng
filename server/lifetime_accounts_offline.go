package main

import (
	"crypto/ed25519"
	"crypto/rand"
	"encoding/base64"
	"encoding/json"
	"errors"
	"net/http"

	bolt "go.etcd.io/bbolt"
)

var lifetimeMetadata = []byte("accountMetadata")
var lifetimeOfflineSeed = []byte("offlineSigningSeedV1")

type lifetimeOfflineGrant struct {
	Algorithm string `json:"algorithm"`
	Payload   string `json:"payload"`
	Signature string `json:"signature"`
	PublicKey string `json:"publicKey"`
}

type lifetimeOfflinePayload struct {
	Version   int    `json:"version"`
	Audience  string `json:"audience"`
	AccountID string `json:"accountId"`
	Store     string `json:"store"`
	Device    string `json:"device"`
	IssuedAt  int64  `json:"issuedAt"`
	Owned     bool   `json:"owned"`
}

// The signing seed is part of the same protected, backed-up database as the
// accounts. Never regenerate an existing malformed key: that would conceal
// damaged state and silently replace the offline trust anchor.
func lifetimeOfflineSigningKey(tx *bolt.Tx) (ed25519.PrivateKey, error) {
	bucket, err := tx.CreateBucketIfNotExists(lifetimeMetadata)
	if err != nil {
		return nil, err
	}
	seed := bucket.Get(lifetimeOfflineSeed)
	if seed == nil {
		seed = make([]byte, ed25519.SeedSize)
		rand.Read(seed)
		if err := bucket.Put(lifetimeOfflineSeed, seed); err != nil {
			return nil, err
		}
	}
	if len(seed) != ed25519.SeedSize {
		return nil, errors.New("invalid lifetime offline signing seed")
	}
	return ed25519.NewKeyFromSeed(seed), nil
}

// Older clients receive their original boolean response. New clients request
// an installation-bound signed grant only after authenticating over the fixed
// HTTPS account endpoint. The grant has no time-based expiry: a store outage
// is not evidence of a refund. A subsequent confirmed negative state or an
// invalidated account session still removes the local grant.
func (a *lifetimeAccounts) replyState(w http.ResponseWriter, r *http.Request, accountID string, owned bool) {
	if r.URL.Query().Get("offline") != "1" {
		lifetimeReply(w, map[string]bool{"owned": owned})
		return
	}
	payload, err := json.Marshal(lifetimeOfflinePayload{
		Version: 1, Audience: "pleazyng.account.v1", AccountID: accountID,
		Store: r.URL.Query().Get("store"), Device: r.URL.Query().Get("device"),
		IssuedAt: a.now().Unix(), Owned: owned,
	})
	if err != nil || len(a.offlineKey) != ed25519.PrivateKeySize {
		lifetimeStatus(w, errors.New("offline account signing unavailable"))
		return
	}
	grant := lifetimeOfflineGrant{
		Algorithm: "Ed25519",
		Payload:   base64.RawURLEncoding.EncodeToString(payload),
		Signature: base64.RawURLEncoding.EncodeToString(ed25519.Sign(a.offlineKey, payload)),
		PublicKey: base64.RawURLEncoding.EncodeToString(a.offlineKey.Public().(ed25519.PublicKey)),
	}
	lifetimeReply(w, struct {
		Owned bool                 `json:"owned"`
		Grant lifetimeOfflineGrant `json:"grant"`
	}{owned, grant})
}
