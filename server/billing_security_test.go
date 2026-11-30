package main

import (
	"context"
	"errors"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"testing"
)

func TestBillingPublicHostPathAndProxyTrust(t *testing.T) {
	mux := newLGPaymentwallOnlyMux(nil)
	mux.HandleFunc(lifetimeAccountsPath+"gift", func(w http.ResponseWriter, r *http.Request) {
		t.Fatal("gift request reached public app")
	})
	mux.HandleFunc(lifetimeAccountsPath+"example", func(w http.ResponseWriter, r *http.Request) {
		ip, err := newClientIPResolver(nil).resolve(r)
		if err != nil || ip != "8.8.8.8" || r.Header.Get("X-Forwarded-For") != "" {
			t.Fatalf("unsafe resolved address: %q, %v", ip, err)
		}
		w.WriteHeader(http.StatusNoContent)
	})
	hosts, err := billingHosts("billing.timeways.net")
	if err != nil {
		t.Fatal(err)
	}
	public := billingUnixProxyHandler(billingPublicHandler(mux, hosts))
	for _, test := range []struct {
		host, path, ip string
		code           int
	}{
		{"billing.pleazyng.app", "/health", "8.8.8.8", 200},
		{"billing.pleazyng.app", "/health", "", 400},
		{"billing.pleazyng.app", "/health", "8.8.8.8, 1.1.1.1", 400},
		{"timeways.net", "/health", "8.8.8.8", 421},
		{"billing.timeways.net", "/account/v1/example", "8.8.8.8", 204},
		{"billing.pleazyng.app", "/account/v1/gift", "8.8.8.8", 404},
		{"billing.pleazyng.app", "/account/v1/%67ift", "8.8.8.8", 404},
		{"billing.pleazyng.app", "//relay", "8.8.8.8", 404},
		{"billing.pleazyng.app", "/logs", "8.8.8.8", 404},
	} {
		req := httptest.NewRequest("GET", "https://"+test.host+test.path, nil)
		if test.ip != "" {
			req.Header.Set("X-Pleazyng-Client-IP", test.ip)
		}
		req.Header.Set("X-Forwarded-For", "127.0.0.1")
		w := httptest.NewRecorder()
		public.ServeHTTP(w, req)
		if w.Code != test.code {
			t.Fatalf("%s %s returned %d, expected %d", test.host, test.path, w.Code, test.code)
		}
	}
}

func TestBillingProviderDialUsesOnlyVettedPublicAddresses(t *testing.T) {
	for _, address := range []string{"127.0.0.1", "10.1.1.1", "100.100.100.200", "169.254.169.254",
		"::ffff:127.0.0.1", "fe80::1", "fc00::1", "64:ff9b::a9fe:a9fe", "192.0.2.5", "2002:7f00:1::1"} {
		if billingIsPublic(netip.MustParseAddr(address)) {
			t.Fatalf("restricted IP accepted: %s", address)
		}
	}
	addresses := []netip.Addr{netip.MustParseAddr("8.8.8.8"), netip.MustParseAddr("169.254.169.254")}
	var dialed string
	dialer := billingDialer{
		lookup: func(context.Context, string, string) ([]netip.Addr, error) { return addresses, nil },
		dial: func(_ context.Context, _ string, address string) (net.Conn, error) {
			dialed = address
			a, b := net.Pipe()
			_ = b.Close()
			return a, nil
		},
	}
	if _, err := dialer.dialContext(t.Context(), "tcp", "example.org:443"); err == nil || dialed != "" {
		t.Fatalf("a mixed DNS answer reached the network")
	}
	addresses = addresses[:1]
	conn, err := dialer.dialContext(t.Context(), "tcp", "example.org:443")
	if err != nil || dialed != "8.8.8.8:443" {
		t.Fatalf("not pinned to approved IP: %s, %v", dialed, err)
	}
	_ = conn.Close()
}

func TestBillingRequiresSocketAndPrivateAdminDirectory(t *testing.T) {
	t.Setenv("LISTEN_FDS", "")
	t.Setenv("BILLING_REQUIRE_SOCKET_ACTIVATION", "true")
	if l, _, err := billingPublicListener(":0"); err == nil {
		_ = l.Close()
		t.Fatal("missing socket fell back to TCP")
	}
	dir, err := os.MkdirTemp("", "pl-billing-")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(dir) })
	if err := os.Chmod(dir, 0755); err != nil {
		t.Fatal(err)
	}
	sock := filepath.Join(dir, "admin.sock")
	if l, err := billingAdminListener(sock); err == nil {
		_ = l.Close()
		t.Fatal("admin accepted world-accessible parent directory")
	}
	if err := os.Chmod(dir, 0700); err != nil {
		t.Fatal(err)
	}
	l, err := billingAdminListener(sock)
	if errors.Is(err, syscall.EPERM) {
		t.Skip("execution environment does not allow AF_UNIX socket creation")
	}
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	stat, err := os.Stat(sock)
	if err != nil || stat.Mode().Perm() != 0600 {
		t.Fatalf("admin socket permissions are too wide")
	}
}

func TestBillingFileCredentialsRejectAmbiguity(t *testing.T) {
	const name = "TEST_BILLING_SECRET"
	file := filepath.Join(t.TempDir(), "secret")
	if err := os.WriteFile(file, []byte("from-file\n"), 0600); err != nil {
		t.Fatal(err)
	}
	t.Setenv(name+"_FILE", file)
	t.Setenv(name, "")
	if got, err := billingSecret(name); err != nil || got != "from-file" {
		t.Fatalf("credential read failed: %v", err)
	}
	t.Setenv(name, "from-env")
	if _, err := billingSecret(name); err == nil || strings.Contains(err.Error(), "from-env") {
		t.Fatalf("unsafe credential error: %v", err)
	}
}
