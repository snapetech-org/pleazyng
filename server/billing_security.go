package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"net/netip"
	"os"
	"os/signal"
	"path"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"syscall"
	"time"
)

var billingHostPattern = regexp.MustCompile(`^[a-z0-9](?:[a-z0-9.-]{0,251}[a-z0-9])?$`)

var billingNonPublic = []netip.Prefix{
	netip.MustParsePrefix("0.0.0.0/8"), netip.MustParsePrefix("100.64.0.0/10"),
	netip.MustParsePrefix("192.0.0.0/24"), netip.MustParsePrefix("192.0.2.0/24"),
	netip.MustParsePrefix("198.18.0.0/15"), netip.MustParsePrefix("198.51.100.0/24"),
	netip.MustParsePrefix("203.0.113.0/24"), netip.MustParsePrefix("240.0.0.0/4"),
	netip.MustParsePrefix("::/96"), netip.MustParsePrefix("64:ff9b::/96"),
	netip.MustParsePrefix("64:ff9b:1::/48"), netip.MustParsePrefix("100::/64"),
	netip.MustParsePrefix("2001::/23"), netip.MustParsePrefix("2001:db8::/32"),
	netip.MustParsePrefix("2002::/16"), netip.MustParsePrefix("3fff::/20"),
}

func billingIsPublic(addr netip.Addr) bool {
	addr = addr.Unmap()
	if !addr.IsGlobalUnicast() || addr.IsPrivate() || addr.Zone() != "" {
		return false
	}
	for _, blocked := range billingNonPublic {
		if blocked.Contains(addr) {
			return false
		}
	}
	return true
}

// Resolve once and connect to the vetted IP. TLS still authenticates the
// vendor hostname associated with the fixed HTTPS endpoint.
type billingDialer struct {
	lookup func(context.Context, string, string) ([]netip.Addr, error)
	dial   func(context.Context, string, string) (net.Conn, error)
}

func (d billingDialer) dialContext(ctx context.Context, network, destination string) (net.Conn, error) {
	host, port, err := net.SplitHostPort(destination)
	if err != nil || port != "443" || (network != "tcp" && network != "tcp4" && network != "tcp6") {
		return nil, errors.New("invalid billing provider destination")
	}
	var result []netip.Addr
	if ip, err := netip.ParseAddr(host); err == nil {
		result = append(result, ip)
	} else {
		result, err = d.lookup(ctx, "ip", host)
		if err != nil {
			return nil, errors.New("billing provider DNS unavailable")
		}
	}
	for _, addr := range result {
		if !billingIsPublic(addr) {
			return nil, errors.New("billing provider resolved to a restricted network")
		}
	}
	for _, addr := range result {
		conn, err := d.dial(ctx, network, net.JoinHostPort(addr.Unmap().String(), port))
		if err == nil {
			return conn, nil
		}
		if ctx.Err() != nil {
			break
		}
	}
	return nil, errors.New("billing provider connection unavailable")
}

func newBillingProviderClient(timeout time.Duration) *http.Client {
	d := billingDialer{
		lookup: net.DefaultResolver.LookupNetIP,
		dial:   (&net.Dialer{Timeout: 2 * time.Second, KeepAlive: 30 * time.Second}).DialContext,
	}
	return &http.Client{
		Timeout: timeout,
		Transport: &http.Transport{
			// Service traffic uses public HTTPS directly. Environment proxies
			// would replace the vetted destination with the proxy's own route.
			DialContext: d.dialContext, ForceAttemptHTTP2: true,
			MaxIdleConns: 16, MaxIdleConnsPerHost: 4, MaxConnsPerHost: 12,
			IdleConnTimeout: time.Minute, TLSHandshakeTimeout: 3 * time.Second,
			ResponseHeaderTimeout: timeout, MaxResponseHeaderBytes: 32 << 10,
		},
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}
}

// File-based credentials let systemd keep secrets out of the environment.
// Preserve existing environment deployments while rejecting ambiguous inputs.
func billingSecret(name string) (string, error) {
	value, file := strings.TrimSpace(os.Getenv(name)), strings.TrimSpace(os.Getenv(name+"_FILE"))
	if file == "" {
		return value, nil
	}
	if value != "" || !filepath.IsAbs(file) {
		return "", fmt.Errorf("invalid credential configuration for %s", name)
	}
	input, err := os.Open(file)
	if err != nil {
		return "", fmt.Errorf("cannot read credential %s", name)
	}
	defer input.Close()
	data, err := io.ReadAll(io.LimitReader(input, 8193))
	if err != nil || len(data) > 8192 || len(strings.TrimSpace(string(data))) == 0 {
		return "", fmt.Errorf("invalid credential file for %s", name)
	}
	return strings.TrimSpace(string(data)), nil
}

func billingHosts(raw string) (map[string]bool, error) {
	hosts := map[string]bool{"billing.pleazyng.app": true}
	for _, host := range strings.Fields(raw) {
		if !billingHostPattern.MatchString(host) || !strings.Contains(host, ".") || strings.Contains(host, "..") {
			return nil, errors.New("invalid billing hostname")
		}
		hosts[host] = true
	}
	return hosts, nil
}

func billingPublicHandler(next http.Handler, hosts map[string]bool) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Cache-Control", "no-store")
		host := strings.ToLower(r.Host)
		if r.URL.Path == "/health" && (host == "127.0.0.1:8080" || host == "[::1]:8080") {
			if peer, _, err := net.SplitHostPort(r.RemoteAddr); err == nil {
				if ip, err := netip.ParseAddr(peer); err == nil && ip.IsLoopback() {
					next.ServeHTTP(w, r)
					return
				}
			}
		}
		if !hosts[host] {
			http.Error(w, "Unrecognized billing host", http.StatusMisdirectedRequest)
			return
		}
		if r.URL.RawPath != "" || r.URL.Path != path.Clean(r.URL.Path) ||
			(r.URL.Path == lifetimeAccountsPath+"gift" || r.URL.Path == lifetimeAccountsPath+"gift-reissue") {
			http.NotFound(w, r)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func newBillingHTTPServer(handler http.Handler) *http.Server {
	return &http.Server{
		Handler: handler, ReadHeaderTimeout: 4 * time.Second, ReadTimeout: 10 * time.Second,
		WriteTimeout: 18 * time.Second, IdleTimeout: 30 * time.Second, MaxHeaderBytes: 16 << 10,
	}
}

func billingAdminListener(socket string) (net.Listener, error) {
	if !filepath.IsAbs(socket) || filepath.Clean(socket) != socket {
		return nil, errors.New("billing admin socket must be an absolute, clean path")
	}
	dir, err := os.Lstat(filepath.Dir(socket))
	if err != nil || !dir.IsDir() || dir.Mode().Perm()&0077 != 0 {
		return nil, errors.New("billing admin directory must be a private directory")
	}
	listener, err := net.Listen("unix", socket)
	if err != nil {
		return nil, fmt.Errorf("cannot listen on the billing admin socket: %w", err)
	}
	if err := os.Chmod(socket, 0600); err != nil {
		_ = listener.Close()
		return nil, errors.New("cannot restrict billing admin socket permissions")
	}
	return listener, nil
}

// The Unix socket is created by the service manager. Only its configured
// proxy group can set the client address, and the proxy replaces it.
func billingUnixProxyHandler(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		values := r.Header.Values("X-Pleazyng-Client-IP")
		if len(values) != 1 {
			http.Error(w, "Billing proxy address required", http.StatusBadRequest)
			return
		}
		ip, err := netip.ParseAddr(values[0])
		if err != nil || ip.Zone() != "" || ip.IsUnspecified() || ip.IsMulticast() {
			http.Error(w, "Invalid billing proxy address", http.StatusBadRequest)
			return
		}
		r.RemoteAddr = net.JoinHostPort(ip.Unmap().String(), "0")
		for _, name := range []string{"X-Pleazyng-Client-IP", "X-Forwarded-For", "X-Real-IP", "Forwarded"} {
			r.Header.Del(name)
		}
		next.ServeHTTP(w, r)
	})
}

func billingPublicListener(addr string) (net.Listener, bool, error) {
	fds := os.Getenv("LISTEN_FDS")
	if fds == "" {
		if envEnabled("BILLING_REQUIRE_SOCKET_ACTIVATION") {
			return nil, false, errors.New("billing requires a systemd Unix socket")
		}
		listener, err := net.Listen("tcp", addr)
		return listener, false, err
	}
	if fds != "1" || os.Getenv("LISTEN_PID") != strconv.Itoa(os.Getpid()) {
		return nil, false, errors.New("billing requires one inherited Unix listener")
	}
	file := os.NewFile(3, "pleazyng-billing-http")
	if file == nil {
		return nil, false, errors.New("billing socket descriptor is missing")
	}
	defer file.Close()
	listener, err := net.FileListener(file)
	if err != nil {
		return nil, false, errors.New("billing socket descriptor is unavailable")
	}
	if _, ok := listener.(*net.UnixListener); !ok {
		_ = listener.Close()
		return nil, false, errors.New("billing accepts only an inherited Unix socket")
	}
	return listener, true, nil
}

func runBillingOnly(addr string, lg *lgPaymentwallHandler, accounts *lifetimeAccounts) error {
	hosts, err := billingHosts(os.Getenv("BILLING_ALLOWED_HOSTS"))
	if err != nil {
		return err
	}
	if envEnabled("BILLING_REQUIRE_LOOPBACK") {
		host, _, err := net.SplitHostPort(addr)
		ip, parseErr := netip.ParseAddr(host)
		if err != nil || parseErr != nil || !ip.IsLoopback() {
			return errors.New("billing backend must listen on a numeric loopback address")
		}
	}
	public := newLGPaymentwallOnlyMux(lg)
	accounts.register(public)
	if accounts != nil {
		accounts.webGifts.routes(public)
	}
	listener, isUnix, err := billingPublicListener(addr)
	if err != nil {
		return err
	}
	defer listener.Close()
	handler := billingPublicHandler(public, hosts)
	if isUnix {
		handler = billingUnixProxyHandler(handler)
	}
	httpSrv := newBillingHTTPServer(handler)

	var adminSrv *http.Server
	var admin net.Listener
	socket := strings.TrimSpace(os.Getenv("BILLING_ADMIN_SOCKET"))
	if accounts != nil && accounts.giftSecret != "" {
		if socket == "" {
			return errors.New("BILLING_ADMIN_SOCKET is required when gifting is enabled")
		}
		admin, err = billingAdminListener(socket)
		if err != nil {
			return err
		}
		defer admin.Close()
		mux := http.NewServeMux()
		mux.HandleFunc("POST "+lifetimeAccountsPath+"gift", accounts.gift)
		if accounts.webGifts != nil {
			mux.HandleFunc("POST "+lifetimeAccountsPath+"gift-reissue", accounts.webGifts.reissue)
		}
		adminSrv = newBillingHTTPServer(mux)
	}

	serveErr := make(chan error, 2)
	serve := func(srv *http.Server, listener net.Listener) {
		if err := srv.Serve(listener); err != nil && !errors.Is(err, http.ErrServerClosed) {
			serveErr <- err
		}
	}
	go serve(httpSrv, listener)
	if adminSrv != nil {
		go serve(adminSrv, admin)
	}
	log.Printf("Starting isolated billing service on %s", listener.Addr())

	ctx, cancel := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer cancel()
	renewDone := make(chan struct{})
	giftDone := make(chan struct{})
	go func() {
		defer close(giftDone)
		if accounts != nil {
			accounts.webGifts.run(ctx)
		}
	}()
	go func() {
		defer close(renewDone)
		accounts.renewMicrosoftClaims(ctx)
	}()
	select {
	case err = <-serveErr:
	case <-ctx.Done():
	}
	cancel()
	<-renewDone
	<-giftDone
	shutdown, stop := context.WithTimeout(context.Background(), 10*time.Second)
	defer stop()
	if adminSrv != nil {
		err = errors.Join(err, adminSrv.Shutdown(shutdown))
	}
	return errors.Join(err, httpSrv.Shutdown(shutdown))
}
