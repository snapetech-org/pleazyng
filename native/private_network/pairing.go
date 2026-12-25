package main

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/base64"
	"encoding/json"
	"errors"
	"image"
	"image/color"
	"image/png"
	"io"
	"net"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/makiuchi-d/gozxing"
	"github.com/makiuchi-d/gozxing/qrcode"
	"github.com/tailscale/tailcat"
	"tailscale.com/types/logger"
)

// The display receives one pending setup. No general TCP forwarding, account
// credentials or access to the display's saved keys is offered to the sender.
const pairPrefix = "pleazyng-pair-v1:"
const pairPort = 3760

var pairs sync.Map
var pairError = errors.New("Could not pair. Check the new code and try again.")

func pairingQR(code string) (string, error) {
	if len(code) > 4096 {
		return "", pairError
	}
	matrix, err := qrcode.NewQRCodeWriter().Encode(code, gozxing.BarcodeFormat_QR_CODE, 400, 400, nil)
	if err != nil {
		return "", pairError
	}
	img := image.NewGray(image.Rect(0, 0, matrix.GetWidth(), matrix.GetHeight()))
	for y := 0; y < matrix.GetHeight(); y++ {
		for x := 0; x < matrix.GetWidth(); x++ {
			if matrix.Get(x, y) {
				img.SetGray(x, y, color.Gray{Y: 0})
			} else {
				img.SetGray(x, y, color.Gray{Y: 255})
			}
		}
	}
	var output bytes.Buffer
	if png.Encode(&output, img) != nil || output.Len() > 256*1024 {
		return "", pairError
	}
	return base64.StdEncoding.EncodeToString(output.Bytes()), nil
}

type pairing struct {
	server  tailcat.Server
	pending chan result
	once    sync.Once
}
type transfer struct{ Address, Config, Name string }

func (p *pairing) receive(c net.Conn) {
	defer c.Close()
	c.SetDeadline(time.Now().Add(12 * time.Second))
	var t transfer
	if json.NewDecoder(io.LimitReader(c, 100000)).Decode(&t) != nil || len(t.Name) > 80 || len(t.Address) > 2048 {
		return
	}
	if _, e := parse(t.Config); e != nil {
		return
	}
	p.once.Do(func() {
		if _, e := io.WriteString(c, "OK"); e == nil {
			p.pending <- result{"address": t.Address, "config": t.Config, "name": t.Name}
		}
	})
}
func endPair(id string) {
	if v, ok := pairs.LoadAndDelete(id); ok {
		v.(*pairing).server.Close()
	}
}
func pair(r request) (result, error) {
	switch r.Op {
	case "receive":
		p := &pairing{pending: make(chan result, 1)}
		p.server.Logf = logger.Discard
		p.server.OnTCP = func(port uint16) func(net.Conn) {
			if port == pairPort {
				return p.receive
			}
			return nil
		}
		ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
		defer cancel()
		if p.server.StartContext(ctx) != nil {
			p.server.Close()
			return nil, pairError
		}
		id := rand.Text()
		pairs.Store(id, p)
		time.AfterFunc(3*time.Minute, func() { endPair(id) })
		code := pairPrefix + string(p.server.TailcatAddr())
		qr, e := pairingQR(code)
		if e != nil {
			endPair(id)
			return nil, e
		}
		return result{"id": id, "code": code, "image": qr}, nil
	case "cancel":
		endPair(r.Token)
		return result{}, nil
	case "poll":
		if v, ok := pairs.Load(r.Token); ok {
			select {
			case data := <-v.(*pairing).pending:
				endPair(r.Token)
				return data, nil
			default:
				return result{}, nil
			}
		}
	case "send":
		if _, e := parse(r.Config); e != nil {
			return nil, e
		}
		code, ok := strings.CutPrefix(r.Token, pairPrefix)
		if !ok {
			return nil, pairError
		}
		addr := tailcat.Addr(code)
		info, e := tailcat.ParseAddr(addr)
		if e != nil || info.PresharedKey.IsZero() {
			return nil, pairError
		}
		c := tailcat.NewClient(addr)
		c.Logf = logger.Discard
		defer c.Close()
		ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
		defer cancel()
		conn, e := c.DialTCPPort(ctx, pairPort)
		if e != nil {
			return nil, pairError
		}
		defer conn.Close()
		conn.SetDeadline(time.Now().Add(12 * time.Second))
		if json.NewEncoder(conn).Encode(transfer{r.Address, r.Config, r.Name}) != nil {
			return nil, pairError
		}
		b := make([]byte, 2)
		if _, e := io.ReadFull(conn, b); e == nil && string(b) == "OK" {
			return result{}, nil
		}
	}
	return nil, pairError
}

func (s *session) cat(r request) error {
	addr := tailcat.Addr(r.Config)
	info, e := tailcat.ParseAddr(addr)
	if e != nil || info.PresharedKey.IsZero() {
		return errors.New("Use a Tailcat address with a pre-shared key.")
	}
	port, e := strconv.ParseUint(r.Port, 10, 16)
	if e != nil {
		return pairError
	}
	c := tailcat.NewClient(addr)
	c.Logf = logger.Discard
	s.stop = func() { c.Close() }
	s.dial = func(ctx context.Context, network, addr string) (net.Conn, error) {
		return c.DialTCPPort(ctx, uint16(port))
	}
	return nil
}
