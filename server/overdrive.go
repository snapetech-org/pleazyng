package main

// OverDrive's supported hosted sign-in flow requires a confidential client.
// Only an explicitly configured relay holds those per-library credentials.
// See https://developer.overdrive.com/api-docs/authentication/qr-code-authentication.

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/url"
	"os"
	"regexp"
	"slices"
	"strings"
	"sync"
	"time"
)

const overdrivePath = "/auth/overdrive/"
const overdriveTokenOrigin = "https://oauth-patron.overdrive.com"
const overdriveSessionTTL = 10 * time.Minute

var overdriveLibraryID = regexp.MustCompile(`^[a-z0-9][a-z0-9_-]{0,63}$`)
var overdriveWebsiteID = regexp.MustCompile(`^[0-9]{1,12}$`)

type overdriveLibrary struct {
	ID          string `json:"id"`
	Name        string `json:"name"`
	WebsiteID   string `json:"websiteId"`
	ClientID    string `json:"clientId"`
	Secret      string `json:"clientSecret"`
	Integration bool   `json:"integration"`
	Brand       string `json:"brand"`
}

type overdrivePublicLibrary struct {
	ID          string `json:"id"`
	Name        string `json:"name"`
	Integration bool   `json:"integration"`
	Brand       string `json:"brand"`
}

func (l overdriveLibrary) public() overdrivePublicLibrary {
	return overdrivePublicLibrary{l.ID, l.Name, l.Integration, l.Brand}
}

type overdriveTokens struct {
	AccessToken  string `json:"accessToken"`
	RefreshToken string `json:"refreshToken"`
	ExpiresIn    int    `json:"expiresIn"`
}

type overdriveAuthSession struct {
	library  string
	browser  string
	poll     [sha256.Size]byte
	expires  time.Time
	done     chan struct{}
	claimed  bool
	finished bool
	tokens   overdriveTokens
	error    string
}

type overdriveRelay struct {
	base      string
	libraries map[string]overdriveLibrary
	client    *http.Client
	ips       clientIPResolver
	now       func() time.Time
	startRate *lgPaymentwallRateGate
	apiRate   *lgPaymentwallRateGate
	slots     chan struct{}
	mu        sync.Mutex
	browsers  map[string]*overdriveAuthSession
	polls     map[[sha256.Size]byte]*overdriveAuthSession
}

func newOverdriveRelay(base string, libraries []overdriveLibrary, ips clientIPResolver) (*overdriveRelay, error) {
	origin, err := url.Parse(base)
	if err != nil || origin.Scheme != "https" || origin.Host == "" || origin.User != nil || origin.RawQuery != "" || origin.Fragment != "" {
		return nil, errors.New("OverDrive requires an HTTPS relay base URL")
	}
	if len(libraries) == 0 || len(libraries) > 100 {
		return nil, errors.New("OverDrive requires between 1 and 100 configured libraries")
	}
	configured := make(map[string]overdriveLibrary)
	for _, library := range libraries {
		if !overdriveLibraryID.MatchString(library.ID) || strings.TrimSpace(library.Name) == "" || len(library.Name) > 200 ||
			!overdriveWebsiteID.MatchString(library.WebsiteID) || !validOverdriveToken(library.ClientID) ||
			!validOverdriveToken(library.Secret) || strings.Contains(library.ClientID, ":") ||
			(library.Brand != "libby" && library.Brand != "sora") {
			return nil, errors.New("invalid OverDrive library configuration")
		}
		if _, exists := configured[library.ID]; exists {
			return nil, errors.New("duplicate OverDrive library ID")
		}
		configured[library.ID] = library
	}
	return &overdriveRelay{
		base: strings.TrimRight(base, "/"), libraries: configured, ips: ips, now: time.Now,
		client:    &http.Client{Timeout: 25 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }},
		startRate: newLGPaymentwallRateGate(8, time.Minute, 4000),
		apiRate:   newLGPaymentwallRateGate(90, time.Minute, 4000), slots: make(chan struct{}, 8),
		browsers: make(map[string]*overdriveAuthSession), polls: make(map[[sha256.Size]byte]*overdriveAuthSession),
	}, nil
}

func overdriveFromEnv(base string, ips clientIPResolver) (*overdriveRelay, error) {
	path := os.Getenv("OVERDRIVE_LIBRARIES_FILE")
	if path == "" {
		return nil, nil
	}
	file, err := os.Open(path)
	if err != nil {
		return nil, errors.New("cannot read OverDrive library credentials")
	}
	defer file.Close()
	stat, err := file.Stat()
	if err != nil || !stat.Mode().IsRegular() || stat.Mode().Perm()&0077 != 0 || stat.Size() > 256<<10 {
		return nil, errors.New("OverDrive credential file must be private and at most 256 KiB")
	}
	var libraries []overdriveLibrary
	decoder := json.NewDecoder(io.LimitReader(file, 256<<10))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(&libraries); err != nil {
		return nil, errors.New("invalid OverDrive credential file")
	}
	var trailing any
	if decoder.Decode(&trailing) != io.EOF {
		return nil, errors.New("invalid OverDrive credential file")
	}
	return newOverdriveRelay(base, libraries, ips)
}

func validOverdriveToken(token string) bool {
	if len(token) == 0 || len(token) > 16384 {
		return false
	}
	for _, c := range token {
		if c <= 32 || c >= 127 {
			return false
		}
	}
	return true
}

func overdriveSecret() string {
	value := make([]byte, 32)
	rand.Read(value)
	return hex.EncodeToString(value)
}

func (o *overdriveRelay) register(mux *http.ServeMux) {
	if o == nil {
		return
	}
	mux.HandleFunc(overdrivePath+"libraries", o.api(http.MethodGet, o.listLibraries))
	mux.HandleFunc(overdrivePath+"start", o.api(http.MethodPost, o.start))
	mux.HandleFunc(overdrivePath+"result", o.api(http.MethodGet, o.result))
	mux.HandleFunc(overdrivePath+"refresh", o.api(http.MethodPost, o.refresh))
	mux.HandleFunc(overdrivePath+"cancel", o.api(http.MethodPost, o.cancel))
	mux.HandleFunc(overdrivePath+"callback", o.callback)
}

func (o *overdriveRelay) api(method string, handler http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		overdriveHeaders(w)
		if r.Method != method {
			w.Header().Set("Allow", method)
			http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
			return
		}
		if len(r.Header.Values("Origin")) > 0 || r.URL.RawQuery != "" {
			http.Error(w, "Forbidden", http.StatusForbidden)
			return
		}
		ip, err := o.ips.resolve(r)
		if err != nil || !o.apiRate.allow(ip, o.now()) {
			markRateLimit(w, "Too many library requests", time.Minute)
			return
		}
		handler(w, r)
	}
}

func overdriveHeaders(w http.ResponseWriter) {
	w.Header().Set("Cache-Control", "no-store, private")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.Header().Set("Referrer-Policy", "no-referrer")
	w.Header().Set("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
}

func (o *overdriveRelay) listLibraries(w http.ResponseWriter, _ *http.Request) {
	libraries := make([]overdrivePublicLibrary, 0, len(o.libraries))
	for _, library := range o.libraries {
		libraries = append(libraries, library.public())
	}
	slices.SortFunc(libraries, func(a, b overdrivePublicLibrary) int { return strings.Compare(a.Name, b.Name) })
	writeJSON(w, 200, map[string]any{"libraries": libraries})
}

func overdriveInput(w http.ResponseWriter, r *http.Request, output any) bool {
	if !requireJSON(w, r) {
		return false
	}
	decoder := json.NewDecoder(http.MaxBytesReader(w, r.Body, 32<<10))
	decoder.DisallowUnknownFields()
	if decoder.Decode(output) != nil {
		http.Error(w, "Invalid library request", http.StatusBadRequest)
		return false
	}
	var trailing any
	if decoder.Decode(&trailing) != io.EOF {
		http.Error(w, "Invalid library request", http.StatusBadRequest)
		return false
	}
	return true
}

func (o *overdriveRelay) pruneLocked() {
	for _, session := range o.browsers {
		if !session.expires.After(o.now()) {
			o.removeLocked(session)
		}
	}
}

func (o *overdriveRelay) removeLocked(session *overdriveAuthSession) {
	delete(o.browsers, session.browser)
	delete(o.polls, session.poll)
	if !session.finished {
		session.finished = true
		close(session.done)
	}
	session.tokens = overdriveTokens{}
}

func (o *overdriveRelay) start(w http.ResponseWriter, r *http.Request) {
	var input struct {
		Library string `json:"library"`
	}
	if !overdriveInput(w, r, &input) {
		return
	}
	library, ok := o.libraries[input.Library]
	if !ok {
		http.NotFound(w, r)
		return
	}
	ip, _ := o.ips.resolve(r)
	if !o.startRate.allow(ip, o.now()) {
		markRateLimit(w, "Too many library sign-ins", time.Minute)
		return
	}
	poll := overdriveSecret()
	session := &overdriveAuthSession{
		library: input.Library, browser: overdriveSecret(), poll: sha256.Sum256([]byte(poll)),
		expires: o.now().Add(overdriveSessionTTL), done: make(chan struct{}),
	}
	o.mu.Lock()
	o.pruneLocked()
	if len(o.browsers) >= 500 {
		o.mu.Unlock()
		http.Error(w, "Library sign-in temporarily busy", http.StatusServiceUnavailable)
		return
	}
	o.browsers[session.browser], o.polls[session.poll] = session, session
	o.mu.Unlock()
	callback := o.base + overdrivePath + "callback?state=" + session.browser
	parameters := url.Values{
		"client_id": {library.ClientID}, "website_id": {library.WebsiteID}, "redirect_url": {callback},
		"abandon_url": {callback + "&error=access_denied"}, "error_url": {callback + "&error=authorization_failed"},
	}
	writeJSON(w, 200, map[string]any{
		"session": poll, "url": overdriveTokenOrigin + "/device/initiate?" + parameters.Encode(),
		"expiresIn": int(overdriveSessionTTL.Seconds()), "library": library.public(),
	})
}

func (o *overdriveRelay) pollSession(r *http.Request) *overdriveAuthSession {
	token := lifetimeBearer(r)
	if token == "" {
		return nil
	}
	o.mu.Lock()
	defer o.mu.Unlock()
	o.pruneLocked()
	return o.polls[sha256.Sum256([]byte(token))]
}

func (o *overdriveRelay) result(w http.ResponseWriter, r *http.Request) {
	session := o.pollSession(r)
	if session == nil {
		http.Error(w, "Sign-in session ended", http.StatusGone)
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 25*time.Second)
	defer cancel()
	select {
	case <-session.done:
	case <-ctx.Done():
		w.WriteHeader(http.StatusNoContent)
		return
	}
	o.mu.Lock()
	if o.polls[session.poll] != session || !session.expires.After(o.now()) {
		o.mu.Unlock()
		http.Error(w, "Sign-in session ended", http.StatusGone)
		return
	}
	tokens, failure, library := session.tokens, session.error, o.libraries[session.library].public()
	o.removeLocked(session)
	o.mu.Unlock()
	if failure != "" {
		writeJSON(w, 200, map[string]string{"error": failure})
	} else {
		writeJSON(w, 200, struct {
			overdriveTokens
			Library overdrivePublicLibrary `json:"library"`
		}{tokens, library})
	}
}

func (o *overdriveRelay) cancel(w http.ResponseWriter, r *http.Request) {
	session := o.pollSession(r)
	if session != nil {
		o.mu.Lock()
		o.removeLocked(session)
		o.mu.Unlock()
	}
	w.WriteHeader(http.StatusNoContent)
}

func (o *overdriveRelay) callback(w http.ResponseWriter, r *http.Request) {
	overdriveHeaders(w)
	if r.Method != http.MethodGet {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}
	query := r.URL.Query()
	if len(query["state"]) != 1 || len(query["code"]) > 1 || len(query["error"]) > 1 ||
		(query.Get("code") == "") == (query.Get("error") == "") {
		renderErrorPage(w, 400, "Incomplete library sign-in. Start again from Pleazyng.")
		return
	}
	o.mu.Lock()
	o.pruneLocked()
	session := o.browsers[query.Get("state")]
	if session == nil || session.claimed {
		o.mu.Unlock()
		renderErrorPage(w, 410, "This library sign-in has ended. Start again from Pleazyng.")
		return
	}
	session.claimed = true
	o.mu.Unlock()
	var tokens overdriveTokens
	var publicError string
	if query.Get("error") != "" {
		publicError = "authorization_failed"
	} else if code := query.Get("code"); len(code) != 64 || !validOverdriveToken(code) {
		publicError = "authorization_failed"
	} else {
		var err error
		tokens, err = o.exchange(r.Context(), o.libraries[session.library], "code", url.Values{"grant_type": {"authorization_code"}, "code": {code}})
		if err != nil {
			publicError = "authorization_failed"
		}
	}
	o.mu.Lock()
	if o.browsers[session.browser] != session || session.finished || !session.expires.After(o.now()) {
		o.mu.Unlock()
		renderErrorPage(w, 410, "This library sign-in has ended. Start again from Pleazyng.")
		return
	}
	session.tokens, session.error, session.finished = tokens, publicError, true
	close(session.done)
	o.mu.Unlock()
	if publicError != "" {
		renderErrorPage(w, 200, "Library sign-in could not be completed. Return to Pleazyng to try again.")
		return
	}
	renderSuccessPage(w)
}

var errOverdriveAuthorization = errors.New("library authorization expired")

func (o *overdriveRelay) exchange(ctx context.Context, library overdriveLibrary, operation string, form url.Values) (overdriveTokens, error) {
	select {
	case o.slots <- struct{}{}:
		defer func() { <-o.slots }()
	default:
		return overdriveTokens{}, errors.New("library authorization busy")
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, overdriveTokenOrigin+"/patrontoken/"+operation, strings.NewReader(form.Encode()))
	if err != nil {
		return overdriveTokens{}, errors.New("invalid library authorization request")
	}
	req.SetBasicAuth(library.ClientID, library.Secret)
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded;charset=UTF-8")
	req.Header.Set("Accept", "application/json")
	response, err := o.client.Do(req)
	if err != nil {
		return overdriveTokens{}, errors.New("library authorization unavailable")
	}
	defer response.Body.Close()
	raw, err := io.ReadAll(io.LimitReader(response.Body, (64<<10)+1))
	if err != nil || len(raw) > 64<<10 {
		return overdriveTokens{}, errors.New("invalid library authorization response")
	}
	if response.StatusCode != 200 {
		var failure struct {
			Error string `json:"error"`
		}
		_ = json.Unmarshal(raw, &failure)
		// An operator's expired client secret or a provider outage must not be
		// mistaken for revocation of the patron's refresh credential.
		if (response.StatusCode == 400 || response.StatusCode == 401) && failure.Error == "invalid_grant" {
			return overdriveTokens{}, errOverdriveAuthorization
		}
		return overdriveTokens{}, errors.New("library authorization unavailable")
	}
	var token struct {
		AccessToken  string `json:"access_token"`
		RefreshToken string `json:"refresh_token"`
		TokenType    string `json:"token_type"`
		Scope        string `json:"scope"`
		ExpiresIn    int    `json:"expires_in"`
	}
	if json.Unmarshal(raw, &token) != nil || !strings.EqualFold(token.TokenType, "bearer") ||
		!validOverdriveToken(token.AccessToken) || !validOverdriveToken(token.RefreshToken) || token.ExpiresIn < 1 || token.ExpiresIn > 86400 {
		return overdriveTokens{}, errors.New("invalid library authorization response")
	}
	scopes := strings.Fields(token.Scope)
	if !slices.Contains(scopes, "website:"+library.WebsiteID) && !slices.Contains(scopes, "websiteid:"+library.WebsiteID) {
		return overdriveTokens{}, errors.New("library authorization scope mismatch")
	}
	return overdriveTokens{token.AccessToken, token.RefreshToken, token.ExpiresIn}, nil
}

func (o *overdriveRelay) refresh(w http.ResponseWriter, r *http.Request) {
	var input struct {
		Library      string `json:"library"`
		RefreshToken string `json:"refreshToken"`
	}
	if !overdriveInput(w, r, &input) {
		return
	}
	library, ok := o.libraries[input.Library]
	if !ok || !validOverdriveToken(input.RefreshToken) {
		http.Error(w, "Invalid library session", http.StatusBadRequest)
		return
	}
	tokens, err := o.exchange(r.Context(), library, "refresh", url.Values{"grant_type": {"refresh_token"}, "refresh_token": {input.RefreshToken}})
	if err != nil {
		status := http.StatusServiceUnavailable
		if errors.Is(err, errOverdriveAuthorization) {
			status = http.StatusUnauthorized
		}
		http.Error(w, "Library authorization unavailable", status)
		return
	}
	writeJSON(w, 200, struct {
		overdriveTokens
		Library overdrivePublicLibrary `json:"library"`
	}{tokens, library.public()})
}
