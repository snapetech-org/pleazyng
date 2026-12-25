package main

import (
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestTailnetEnrollmentStartsWithVault(t *testing.T) {
	control := httptest.NewServer(http.NotFoundHandler())
	defer control.Close()
	r, e := run(request{Op: "start", Provider: "Tailscale", Control: control.URL, Dir: t.TempDir(), Host: "100.64.0.1", Port: "8096"})
	if e != nil {
		t.Fatal(e)
	}
	defer run(request{Op: "stop", Token: r["token"].(string)})
	data, e := run(request{Op: "status", Token: r["token"].(string)})
	if e != nil || data["ready"] != false {
		t.Fatalf("unexpected initial status: %v", e)
	}
}
func TestStateRoundTrip(t *testing.T) {
	var source, dest vaultStore
	source.WriteState("device", []byte("fixture"))
	if e := dest.LoadFromJSON([]byte(source.snapshot()["state"].(string))); e != nil {
		t.Fatal(e)
	}
	b, e := dest.ReadState("device")
	if e != nil || string(b) != "fixture" {
		t.Fatal("state not restored")
	}
}
