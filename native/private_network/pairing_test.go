package main

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"image"
	"image/png"
	"io"
	"net"
	"strings"
	"testing"
	"time"

	"github.com/makiuchi-d/gozxing"
	"github.com/makiuchi-d/gozxing/qrcode"
)

func TestPairImageAndCamera(t *testing.T) {
	text := pairPrefix + "one-time-fixture"
	matrix, err := qrcode.NewQRCodeWriter().EncodeWithoutHint(text, gozxing.BarcodeFormat_QR_CODE, 320, 320)
	if err != nil {
		t.Fatal(err)
	}
	img := image.NewGray(image.Rect(0, 0, 320, 320))
	for y := 0; y < 320; y++ {
		for x := 0; x < 320; x++ {
			if !matrix.Get(x, y) {
				img.Pix[320*y+x] = 255
			}
		}
	}
	var buf bytes.Buffer
	if err = png.Encode(&buf, img); err != nil {
		t.Fatal(err)
	}
	for _, r := range []request{{Op: "qr", Image: base64.StdEncoding.EncodeToString(buf.Bytes())}, {Op: "qr", Width: 320, Height: 320, Image: base64.StdEncoding.EncodeToString(img.Pix)}} {
		data, e := run(r)
		if e != nil || data["code"] != text {
			t.Fatalf("decode: %v", e)
		}
	}
}

func TestPairingQRRoundTrips(t *testing.T) {
	code := pairPrefix + "one-use-qr-fixture"
	imageData, err := pairingQR(code)
	if err != nil {
		t.Fatal(err)
	}
	result, err := decode(imageData, 0, 0)
	if err != nil || result["code"] != code {
		t.Fatalf("pair QR did not round trip: result=%v err=%v", result, err)
	}
}

func TestOneUseSetup(t *testing.T) {
	p := pairing{pending: make(chan result, 1)}
	secret := base64.StdEncoding.EncodeToString(bytes.Repeat([]byte{42}, 32))
	raw := "[Interface]\nAddress=10.1.0.2\nPrivateKey=" + secret + "\n[Peer]\nPublicKey=" + secret + "\nAllowedIPs=10.1.0.1/32\nEndpoint=127.0.0.1:51820"
	for i, config := range []string{"invalid", raw, raw} {
		a, b := net.Pipe()
		go p.receive(a)
		b.SetDeadline(time.Now().Add(time.Second))
		if err := json.NewEncoder(b).Encode(transfer{Config: config, Name: "My TV"}); err != nil {
			t.Fatal(err)
		}
		reply, _ := io.ReadAll(b)
		b.Close()
		if (string(reply) == "OK") != (i == 1) {
			t.Fatal("unexpected transfer acknowledgement")
		}
	}
	if len(p.pending) != 1 || (<-p.pending)["name"] != "My TV" {
		t.Fatal("expected a single pending review")
	}
	if _, err := pair(request{Op: "send", Config: raw, Token: pairPrefix + strings.Repeat("!", 20)}); err == nil {
		t.Fatal("accepted invalid receiver")
	}
}
