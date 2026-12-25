package main

/*
#include <stdlib.h>
*/
import "C"
import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/subtle"
	"encoding/base64"
	"encoding/json"
	"errors"
	"image"
	_ "image/jpeg"
	_ "image/png"
	"io"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"
	"unsafe"

	"github.com/makiuchi-d/gozxing"
	"github.com/makiuchi-d/gozxing/qrcode"
	"tailscale.com/tsnet"
	"tailscale.com/types/logger"
)

type session struct {
	host, addr, token string
	scheme            string
	listener          net.Listener
	proxyListener     net.Listener
	proxyServer       *http.Server
	shareListener     net.Listener
	shareServer       *http.Server
	shareToken        string
	sharePath         string
	shareCertificate  string
	shareMu           sync.RWMutex
	dial              func(context.Context, string, string) (net.Conn, error)
	stop              func()
	store             vaultStore
	ts                *tsnet.Server
	ctx               context.Context
	cancel            context.CancelFunc
}

var sessions sync.Map

type request struct {
	Op, Host, Port, Config, Token, State, Image, Dir, Address, Name, Control, Provider, Scheme, GatewayHost string
	GatewayURL, GatewayToken, GatewayCA, Server                                                             string
	RouteToken                                                                                              string
	Width, Height                                                                                           int
	Proxy, Gateway                                                                                          bool
}
type result map[string]any

func (s *session) close() {
	if s.cancel != nil {
		s.cancel()
	}
	if s.listener != nil {
		s.listener.Close()
	}
	if s.proxyServer != nil {
		s.proxyServer.Close()
	}
	if s.proxyListener != nil {
		s.proxyListener.Close()
	}
	s.shareMu.Lock()
	if s.shareServer != nil {
		s.shareServer.Close()
	}
	if s.shareListener != nil {
		s.shareListener.Close()
	}
	s.shareServer, s.shareListener = nil, nil
	s.shareToken, s.sharePath, s.shareCertificate = "", "", ""
	s.shareMu.Unlock()
	if s.stop != nil {
		s.stop()
	}
}
func (s *session) serve() {
	for {
		c, e := s.listener.Accept()
		if e != nil {
			return
		}
		go s.forward(c)
	}
}

// A listener can reach one fixed server only. Authenticate before dialing.
func (s *session) forward(c net.Conn) {
	defer c.Close()
	done := context.AfterFunc(s.ctx, func() { c.Close() })
	defer done()
	c.SetReadDeadline(time.Now().Add(5 * time.Second))
	b := make([]byte, len(s.token))
	if _, e := io.ReadFull(c, b); e != nil || subtle.ConstantTimeCompare(b, []byte(s.token)) != 1 {
		return
	}
	c.SetReadDeadline(time.Time{})
	ctx, cancel := context.WithTimeout(s.ctx, 15*time.Second)
	defer cancel()
	remote, e := s.dial(ctx, "tcp", s.addr)
	if e != nil {
		return
	}
	defer remote.Close()
	go func() { io.Copy(remote, c); remote.Close() }()
	io.Copy(c, remote)
}
func (s *session) tail(r request) error {
	// Restrict tsnet to tailnet IPs and known peer names, never public fallback.
	dir, e := os.MkdirTemp(r.Dir, "pleazyng-tail-")
	if e != nil {
		return errors.New("Private storage unavailable.")
	}
	s.ts = &tsnet.Server{ControlURL: r.Control, Dir: dir, Store: &s.store, Hostname: "pleazyng", Logf: logger.Discard, UserLogf: logger.Discard}
	s.stop = func() { s.ts.Close(); os.RemoveAll(dir) }
	if r.State != "" && s.store.LoadFromJSON([]byte(r.State)) != nil {
		return errors.New("Sign in to Tailscale again.")
	}
	if s.ts.Start() != nil {
		return errors.New("Could not start Tailscale.")
	}
	s.dial = func(ctx context.Context, network, addr string) (net.Conn, error) {
		lc, err := s.ts.LocalClient()
		if err != nil {
			return nil, err
		}
		st, err := lc.Status(ctx)
		if err != nil {
			return nil, err
		}
		for _, p := range st.Peer {
			for _, ip := range p.TailscaleIPs {
				if s.host == ip.String() || strings.EqualFold(s.host, strings.TrimSuffix(p.DNSName, ".")) {
					return s.ts.Dial(ctx, network, net.JoinHostPort(ip.String(), r.Port))
				}
			}
		}
		return nil, errors.New("Server not found in this tailnet.")
	}
	return nil
}
func decode(data string, width, height int) (result, error) {
	bad := errors.New("Choose a clear PNG or JPEG of your WireGuard QR code.")
	if len(data) > 16000000 {
		return nil, bad
	}
	b, e := base64.StdEncoding.DecodeString(data)
	if e != nil {
		return nil, bad
	}
	if width != 0 || height != 0 {
		if width < 1 || height < 1 || width > 4096 || height > 4096 || len(b) != width*height {
			return nil, bad
		}
		return decodeImage(&image.Gray{Pix: b, Stride: width, Rect: image.Rect(0, 0, width, height)})
	}
	cfg, _, e := image.DecodeConfig(bytes.NewReader(b))
	if e != nil || cfg.Width > 8192 || cfg.Height > 8192 || cfg.Width*cfg.Height > 16000000 {
		return nil, bad
	}
	img, _, e := image.Decode(bytes.NewReader(b))
	if e != nil {
		return nil, bad
	}
	return decodeImage(img)
}
func decodeImage(img image.Image) (result, error) {
	bad := errors.New("Could not read a QR code. Try a clearer image.")
	bm, e := gozxing.NewBinaryBitmapFromImage(img)
	if e != nil {
		return nil, bad
	}
	qr, e := qrcode.NewQRCodeReader().Decode(bm, nil)
	if e != nil {
		return nil, bad
	}
	if strings.HasPrefix(qr.GetText(), pairPrefix) {
		return result{"code": qr.GetText()}, nil
	}
	if strings.HasPrefix(qr.GetText(), clientPairPrefix) {
		code, err := parseClientPairCode(qr.GetText())
		if err != nil {
			return nil, err
		}
		return result{"gatewayPair": qr.GetText(), "gatewayID": code.ID}, nil
	}
	if _, e = parse(qr.GetText()); e != nil {
		return nil, e
	}
	return result{"config": qr.GetText()}, nil
}
func run(r request) (result, error) {
	switch r.Op {
	case "receive", "send", "poll", "cancel":
		return pair(r)
	case "gateway-pair":
		if v, ok := sessions.Load(r.RouteToken); ok {
			return pairGateway(r, v.(*session))
		}
		return nil, errors.New("Private connection is no longer active.")
	case "gateway-preview":
		code, err := parseClientPairCode(r.Token)
		if err != nil {
			return nil, err
		}
		return result{"id": code.ID}, nil
	case "qr":
		return decode(r.Image, r.Width, r.Height)
	case "start":
		if _, e := netip.ParseAddrPort(net.JoinHostPort("127.0.0.1", r.Port)); e != nil || r.Host == "" {
			return nil, errors.New("Check the server address.")
		}
		scheme := r.Scheme
		if scheme == "" {
			scheme = "https"
		}
		if scheme != "http" && scheme != "https" {
			return nil, errors.New("Check the server address.")
		}
		s := &session{host: r.Host, addr: net.JoinHostPort(r.Host, r.Port), token: rand.Text(), scheme: scheme}
		s.ctx, s.cancel = context.WithCancel(context.Background())
		var e error
		if r.Provider == "Tailcat" {
			e = s.cat(r)
		} else if r.Config == "" {
			e = s.tail(r)
		} else {
			e = s.wire(r.Config)
		}
		if e != nil {
			s.close()
			return nil, e
		}
		s.listener, e = net.Listen("tcp4", "127.0.0.1:0")
		if e != nil {
			s.close()
			return nil, errors.New("Local connection unavailable.")
		}
		sessions.Store(s.token, s)
		go s.serve()
		out := result{"token": s.token, "port": s.listener.Addr().(*net.TCPAddr).Port}
		if s.ts != nil {
			ctx, cancel := context.WithTimeout(s.ctx, 3*time.Second)
			if client, err := s.ts.LocalClient(); err == nil {
				if status, err := client.Status(ctx); err == nil {
					out["authUrl"] = status.AuthURL
					out["ready"] = status.BackendState == "Running"
				}
			}
			cancel()
		}
		if r.Proxy {
			proxyPort, err := s.startProxy()
			if err != nil {
				sessions.Delete(s.token)
				s.close()
				return nil, errors.New("Local media route unavailable.")
			}
			proxyURL := url.URL{
				Scheme: "http",
				User:   url.User(s.token),
				Host:   net.JoinHostPort("127.0.0.1", strconv.Itoa(proxyPort)),
				Path:   "/" + s.token + "/",
			}
			out["proxy"] = proxyURL.String()
		}
		if r.Gateway {
			shared, err := s.startGateway(r.GatewayHost)
			if err != nil {
				sessions.Delete(s.token)
				s.close()
				return nil, err
			}
			for key, value := range shared {
				out[key] = value
			}
		}
		return out, nil
	case "stop":
		if v, ok := sessions.LoadAndDelete(r.Token); ok {
			v.(*session).close()
		}
		return result{}, nil
	case "share":
		if v, ok := sessions.Load(r.Token); ok {
			return v.(*session).startGateway(r.GatewayHost)
		}
		return nil, errors.New("Private connection is no longer active.")
	case "unshare":
		if v, ok := sessions.Load(r.Token); ok {
			s := v.(*session)
			s.shareMu.Lock()
			if s.shareServer != nil {
				_ = s.shareServer.Close()
			}
			if s.shareListener != nil {
				_ = s.shareListener.Close()
			}
			s.shareServer, s.shareListener = nil, nil
			s.shareToken, s.sharePath, s.shareCertificate = "", "", ""
			s.shareMu.Unlock()
		}
		return result{}, nil
	case "status":
		if v, ok := sessions.Load(r.Token); ok {
			s := v.(*session)
			if s.ts != nil {
				ctx, cancel := context.WithTimeout(s.ctx, 3*time.Second)
				defer cancel()
				if lc, e := s.ts.LocalClient(); e == nil {
					if st, e := lc.Status(ctx); e == nil {
						snap := s.store.snapshot()
						snap["url"] = st.AuthURL
						snap["ready"] = st.BackendState == "Running"
						return snap, nil
					}
				}
			}
		}
	}
	return nil, errors.New("Connection unavailable.")
}

//export PleazyngNetwork
func PleazyngNetwork(in *C.char) (out *C.char) {
	defer func() {
		if recover() != nil {
			out = C.CString(`{"error":"Private connection failed."}`)
		}
	}()
	var r request
	json.Unmarshal([]byte(C.GoString(in)), &r)
	res, e := run(r)
	if e != nil {
		res = result{"error": e.Error()}
	}
	b, _ := json.Marshal(res)
	return C.CString(string(b))
}

//export PleazyngFree
func PleazyngFree(p *C.char) { C.free(unsafe.Pointer(p)) }
func main()                  {}
