package main

import (
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"errors"
	"net/http"
	"strings"
	"time"

	bolt "go.etcd.io/bbolt"
)

var errLifetimePassword = errors.New("incorrect current passphrase")

func lifetimeRecoveryCode() string {
	code := make([]byte, 32)
	rand.Read(code)
	return "plr1-" + hex.EncodeToString(code)
}

func lifetimeRecoveryDigest(accountID, code string) []byte {
	code = strings.ToLower(strings.TrimSpace(code))
	value, ok := strings.CutPrefix(code, "plr1-")
	if !ok || !lgPaymentwallCredentialPattern.MatchString(value) {
		return nil
	}
	digest := sha256.Sum256([]byte("pleazyng-account-recovery-v1\x00" + accountID + "\x00" + code))
	return digest[:]
}

func validLifetimePassword(password string) bool {
	return len(password) >= 14 && len(password) <= 256
}

func (a *lifetimeAccounts) allowCredentialAttempt(w http.ResponseWriter, r *http.Request, key string) bool {
	ip, _ := a.clientIPs.resolve(r)
	if !a.authRate.allow(ip, a.now()) || !a.userRate.allow(key, a.now()) {
		markRateLimit(w, "Too many account security attempts", time.Minute)
		return false
	}
	return true
}

// Confirm the passphrase as well as the bearer token before allowing a session
// to replace recovery credentials or sign other devices out.
func (a *lifetimeAccounts) confirmPassword(w http.ResponseWriter, r *http.Request, password string) (string, lifetimeAccount, bool) {
	digest, account, err := a.session(r)
	if err != nil {
		lifetimeStatus(w, err)
		return "", account, false
	}
	if !a.allowCredentialAttempt(w, r, "security:"+account.ID) {
		return "", account, false
	}
	if !validLifetimePassword(password) {
		lifetimeStatus(w, errLifetimePassword)
		return "", account, false
	}
	derived, ok := a.derive(w, password, account.Salt)
	if !ok {
		return "", account, false
	}
	if subtle.ConstantTimeCompare(derived, account.Password) != 1 {
		lifetimeStatus(w, errLifetimePassword)
		return "", account, false
	}
	return digest, account, true
}

// PBKDF2 runs outside the write transaction. Recheck the exact credential
// generation inside it so an in-flight old-password request cannot undo a
// password change or a session revocation.
func sameLifetimeCredentials(left, right lifetimeAccount) bool {
	return left.ID == right.ID && left.AuthVersion == right.AuthVersion &&
		subtle.ConstantTimeCompare(left.Password, right.Password) == 1 &&
		subtle.ConstantTimeCompare(left.Salt, right.Salt) == 1
}

func (a *lifetimeAccounts) confirmedSession(tx *bolt.Tx, digest string, expected lifetimeAccount) (string, lifetimeAccount, error) {
	handle, current, err := a.authenticated(tx, digest)
	if err == nil && !sameLifetimeCredentials(current, expected) {
		err = errLifetimeUnauthorized
	}
	return handle, current, err
}

func (a *lifetimeAccounts) rotateRecoveryCode(w http.ResponseWriter, r *http.Request) {
	var input struct{ Password string }
	if !requireJSON(w, r) || !decodeLGPaymentwallJSON(w, r, &input) {
		return
	}
	digest, account, ok := a.confirmPassword(w, r, input.Password)
	if !ok {
		return
	}
	code := lifetimeRecoveryCode()
	err := a.db.Update(func(tx *bolt.Tx) error {
		handle, current, err := a.confirmedSession(tx, digest, account)
		if err != nil {
			return err
		}
		current.RecoveryDigest = lifetimeRecoveryDigest(current.ID, code)
		return lifetimeSave(tx, handle, current)
	})
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	lifetimeReply(w, map[string]string{"recoveryCode": code})
}

func revokeLifetimeSessions(tx *bolt.Tx, account *lifetimeAccount, keep string) error {
	for digest := range account.Sessions {
		if digest == keep {
			continue
		}
		if err := tx.Bucket(lifetimeSessions).Delete([]byte(digest)); err != nil {
			return err
		}
		delete(account.Sessions, digest)
	}
	return nil
}

// Replace credentials, consume the previous recovery code, revoke all old
// sessions and issue the replacement session in one durable transaction.
func (a *lifetimeAccounts) replaceCredentials(w http.ResponseWriter, handle, digest string, account lifetimeAccount, password string, recovering bool) {
	salt := make([]byte, 16)
	rand.Read(salt)
	hash, ok := a.derive(w, password, salt)
	if !ok {
		return
	}
	token := make([]byte, 32)
	rand.Read(token)
	tokenText := hex.EncodeToString(token)
	tokenDigest := lifetimeDigest(tokenText)
	code := lifetimeRecoveryCode()
	err := a.db.Update(func(tx *bolt.Tx) error {
		var current lifetimeAccount
		var err error
		if recovering {
			current, err = lifetimeLoad(tx, handle)
			if err == nil && (!sameLifetimeCredentials(current, account) ||
				subtle.ConstantTimeCompare(current.RecoveryDigest, account.RecoveryDigest) != 1) {
				err = errLifetimeUnauthorized
			}
		} else {
			handle, current, err = a.confirmedSession(tx, digest, account)
		}
		if err != nil {
			return err
		}
		if err := revokeLifetimeSessions(tx, &current, ""); err != nil {
			return err
		}
		current.Salt, current.Password = salt, hash
		current.AuthVersion++
		current.RecoveryDigest = lifetimeRecoveryDigest(current.ID, code)
		if current.Sessions == nil {
			current.Sessions = make(map[string]time.Time)
		}
		current.Sessions[tokenDigest] = a.now().Add(365 * 24 * time.Hour)
		if err := tx.Bucket(lifetimeSessions).Put([]byte(tokenDigest), []byte(handle)); err != nil {
			return err
		}
		return lifetimeSave(tx, handle, current)
	})
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	lifetimeReply(w, map[string]string{"token": tokenText, "accountId": account.ID, "handle": handle, "recoveryCode": code})
}

func (a *lifetimeAccounts) recoverAccount(w http.ResponseWriter, r *http.Request) {
	var input struct{ Handle, RecoveryCode, Password string }
	if !requireJSON(w, r) || !decodeLGPaymentwallJSON(w, r, &input) {
		return
	}
	input.Handle = strings.ToLower(strings.TrimSpace(input.Handle))
	if !lifetimeHandlePattern.MatchString(input.Handle) || !validLifetimePassword(input.Password) {
		http.Error(w, "Invalid account name or passphrase", http.StatusBadRequest)
		return
	}
	if !a.allowCredentialAttempt(w, r, input.Handle) {
		return
	}
	var account lifetimeAccount
	err := a.db.View(func(tx *bolt.Tx) error {
		var err error
		account, err = lifetimeLoad(tx, input.Handle)
		return err
	})
	digest := lifetimeRecoveryDigest(account.ID, input.RecoveryCode)
	if err != nil || len(digest) != sha256.Size || len(account.RecoveryDigest) != sha256.Size ||
		subtle.ConstantTimeCompare(digest, account.RecoveryDigest) != 1 {
		http.Error(w, "Invalid account name or recovery code", http.StatusUnauthorized)
		return
	}
	a.replaceCredentials(w, input.Handle, "", account, input.Password, true)
}

func (a *lifetimeAccounts) changePassword(w http.ResponseWriter, r *http.Request) {
	var input struct{ CurrentPassword, Password string }
	if !requireJSON(w, r) || !decodeLGPaymentwallJSON(w, r, &input) {
		return
	}
	if !validLifetimePassword(input.Password) {
		http.Error(w, "Invalid new passphrase", http.StatusBadRequest)
		return
	}
	digest, account, ok := a.confirmPassword(w, r, input.CurrentPassword)
	if !ok {
		return
	}
	a.replaceCredentials(w, "", digest, account, input.Password, false)
}

func (a *lifetimeAccounts) revokeSessions(w http.ResponseWriter, r *http.Request) {
	var input struct {
		Password string
		All      bool
	}
	if !requireJSON(w, r) || !decodeLGPaymentwallJSON(w, r, &input) {
		return
	}
	digest, account, ok := a.confirmPassword(w, r, input.Password)
	if !ok {
		return
	}
	err := a.db.Update(func(tx *bolt.Tx) error {
		handle, current, err := a.confirmedSession(tx, digest, account)
		if err != nil {
			return err
		}
		keep := digest
		if input.All {
			keep = ""
		}
		if err := revokeLifetimeSessions(tx, &current, keep); err != nil {
			return err
		}
		current.AuthVersion++
		return lifetimeSave(tx, handle, current)
	})
	if err != nil {
		lifetimeStatus(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
