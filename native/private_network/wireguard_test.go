package main

import (
	"crypto/ecdh"
	"crypto/rand"
	"encoding/base64"
	"fmt"
	"golang.zx2c4.com/wireguard/conn"
	"golang.zx2c4.com/wireguard/device"
	"golang.zx2c4.com/wireguard/tun/netstack"
	"io"
	"net"
	"net/http"
	"net/netip"
	"os"
	"os/exec"
	"strings"
	"testing"
	"time"
)

func testPeer(t *testing.T) (net.Listener, string) {
	t.Helper()
	a, _ := ecdh.X25519().GenerateKey(rand.Reader)
	b, _ := ecdh.X25519().GenerateKey(rand.Reader)
	addr := netip.MustParseAddr("10.44.0.1")
	tun, stack, e := netstack.CreateNetTUN([]netip.Addr{addr}, nil, 1420)
	if e != nil {
		t.Fatal(e)
	}
	peer := device.NewDevice(tun, conn.NewDefaultBind(), device.NewLogger(device.LogLevelSilent, ""))
	t.Cleanup(peer.Close)
	if e = peer.IpcSet(fmt.Sprintf("private_key=%x\npublic_key=%x\nallowed_ip=10.44.0.2/32\n", b.Bytes(), a.PublicKey().Bytes())); e != nil {
		t.Fatal(e)
	}
	if e = peer.Up(); e != nil {
		t.Fatal(e)
	}
	info, _ := peer.IpcGet()
	port := strings.Split(strings.Split(info, "listen_port=")[1], "\n")[0]
	ln, e := stack.ListenTCPAddrPort(netip.AddrPortFrom(addr, 8096))
	if e != nil {
		t.Fatal(e)
	}
	t.Cleanup(func() { ln.Close() })
	conf := fmt.Sprintf("[Interface]\nPrivateKey = %s\nAddress=10.44.0.2/32\n[Peer]\nPublicKey=%s\nEndpoint=127.0.0.1:%s\nAllowedIPs=10.44.0.1/32\n", base64.StdEncoding.EncodeToString(a.Bytes()), base64.StdEncoding.EncodeToString(b.PublicKey().Bytes()), port)
	return ln, conf
}
func TestTunnel(t *testing.T) {
	ln, conf := testPeer(t)
	addr := netip.MustParseAddr("10.44.0.1")
	var e error
	go func() {
		c, e := ln.Accept()
		if e == nil {
			defer c.Close()
			io.Copy(c, c)
		}
	}()
	for _, extra := range []string{"PostUp=anything", "DNS=1.2.3.4", "PersistentKeepalive=99999", "AllowedIPs=bad"} {
		if _, e := parse(conf + extra); e == nil {
			t.Fatal("accepted", extra)
		}
	}
	if _, e = run(request{Op: "start", Host: "10.44.0.3", Port: "8096", Config: conf}); e == nil {
		t.Fatal("accepted unreachable address")
	}
	r, e := run(request{Op: "start", Host: addr.String(), Port: "8096", Config: conf})
	if e != nil {
		t.Fatal(e)
	}
	token := r["token"].(string)
	defer run(request{Op: "stop", Token: token})
	for _, valid := range []bool{false, true} {
		c, e := net.Dial("tcp", fmt.Sprintf("127.0.0.1:%v", r["port"]))
		if e != nil {
			t.Fatal(e)
		}
		defer c.Close()
		c.SetDeadline(time.Now().Add(6 * time.Second))
		key := token
		if !valid {
			key = strings.Repeat("-", len(token))
		}
		io.WriteString(c, key+"media")
		b := make([]byte, 5)
		_, e = io.ReadFull(c, b)
		if valid && (e != nil || string(b) != "media") {
			t.Fatalf("echo failed: %v", e)
		}
		if !valid && e == nil {
			t.Fatal("accepted unauthenticated request")
		}
	}
}

// Run the real Flutter transport and playlist gateway against a server that
// exists only inside this process's WireGuard userspace network.
func TestFlutterPrivatePlayback(t *testing.T) {
	if os.Getenv("PLEAZYNG_TEST_PRIVATE_PLAYBACK") != "1" {
		t.Skip("explicit Flutter integration test")
	}
	ln, conf := testPeer(t)
	server := &http.Server{Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/":
			io.WriteString(w, "OK")
		case "/System/Info/Public":
			w.Header().Set("Content-Type", "application/json")
			io.WriteString(w, `{"ServerName":"Fixture"}`)
		case "/stream.m3u8":
			w.Header().Set("Content-Type", "application/vnd.apple.mpegurl")
			io.WriteString(w, "#EXTM3U\n#EXTINF:2,\nsegment.ts\n#EXT-X-ENDLIST\n")
		case "/segment.ts":
			if r.Header.Get("X-Test") != "fixture" {
				http.Error(w, "missing header", 401)
				return
			}
			http.ServeContent(w, r, "segment.ts", time.Time{}, strings.NewReader("video-sample"))
		default:
			http.NotFound(w, r)
		}
	})}
	defer server.Close()
	go server.Serve(ln)
	cmd := exec.Command("flutter", "test", "--no-pub", "-r", "expanded", "--plain-name", "private server discovery", "test/private_network_test.dart")
	cmd.Dir = "../.."
	cmd.Env = append(os.Environ(), "PLEAZYNG_TEST_PEER="+base64.StdEncoding.EncodeToString([]byte(conf)))
	if output, e := cmd.CombinedOutput(); e != nil {
		t.Fatalf("Flutter integration failed: %s", output)
	}
}
