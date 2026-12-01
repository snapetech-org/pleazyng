package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"image/jpeg"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"
)

func TestRokuSteamRoundTrip(t *testing.T) {
	ffmpeg, err := exec.LookPath("ffmpeg")
	if err != nil {
		t.Skip("FFmpeg is required for the Roku codec fixture")
	}
	p := testPlayer()
	pad := filepath.Join(t.TempDir(), "last-pad")
	p.worker = func(ctx context.Context) *exec.Cmd {
		worker := exec.CommandContext(ctx, os.Args[0], "-test.run=^TestSteamWorkerFixture$")
		worker.Env = append(os.Environ(), "PLEAZY_STEAM_TEST_WORKER=yes", "PLEAZY_STEAM_TEST_ROKU=yes",
			"PLEAZY_STEAM_TEST_PAD="+pad)
		return worker
	}
	send := func(path, key, origin, json string) *httptest.ResponseRecorder {
		t.Helper()
		req := httptest.NewRequest(http.MethodPost, p.origin+path, strings.NewReader(json))
		req.Header.Set("Authorization", "Bearer "+key)
		req.Header.Set("Origin", origin)
		res := httptest.NewRecorder()
		p.ServeHTTP(res, req)
		return res
	}
	check := func(res *httptest.ResponseRecorder, code int) {
		t.Helper()
		if res.Code != code {
			t.Fatalf("HTTP %d, want %d (%q)", res.Code, code, res.Body.String())
		}
	}
	key := hex.EncodeToString(p.key[:])
	check(send("/roku/start", key, "", "{}"), http.StatusNotFound)
	p.roku = &rokuPlayer{ffmpeg: ffmpeg}
	check(send("/roku/start", key, p.origin, "{}"), http.StatusNotFound)
	check(send("/roku/start", strings.Repeat("0", 64), "", "{}"), http.StatusUnauthorized)
	started := send("/roku/start", key, "", "{}")
	check(started, http.StatusOK)
	var reply struct{ Session string }
	if json.Unmarshal(started.Body.Bytes(), &reply) != nil || len(reply.Session) != 64 || reply.Session == key {
		t.Fatal("missing a distinct session key")
	}
	defer send("/roku/end", reply.Session, "", "{}")
	check(send("/roku/start", key, "", "{}"), http.StatusConflict)
	check(send("/roku/frame", key, "", "{}"), http.StatusGone)
	check(send("/roku/frame", reply.Session, "", `{"after":30000000,"mask":0}`), http.StatusBadRequest)
	var frame *httptest.ResponseRecorder
	for attempt := 0; attempt < 8; attempt++ {
		frame = send("/roku/frame", reply.Session, "", `{"after":0,"mask":0}`)
		if frame.Code != http.StatusNoContent {
			break
		}
	}
	check(frame, http.StatusOK)
	picture, err := jpeg.Decode(bytes.NewReader(frame.Body.Bytes()))
	if err != nil || picture.Bounds().Dx() != 360 || picture.Bounds().Dy() != 360 {
		t.Fatalf("invalid FFmpeg JPEG: %v", err)
	}
	sequence, err := strconv.ParseUint(frame.Header().Get("X-Frame-Sequence"), 10, 64)
	if err != nil || sequence == 0 {
		t.Fatal("missing frame sequence")
	}
	response := send("/roku/frame", reply.Session, "", `{"after":`+strconv.FormatUint(sequence, 10)+`,"mask":1}`)
	if response.Code != http.StatusOK && response.Code != http.StatusNoContent {
		t.Fatalf("presentation/input rejected: HTTP %d", response.Code)
	}
	deadline := time.Now().Add(time.Second)
	for {
		raw, err := os.ReadFile(pad)
		if err == nil && len(raw) == 4 && binary.LittleEndian.Uint32(raw) == 1 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("displayed frame and controller input did not reach the Steam worker")
		}
		time.Sleep(10 * time.Millisecond)
	}
	check(send("/roku/end", reply.Session, "", "{}"), http.StatusNoContent)
	check(send("/roku/frame", reply.Session, "", "{}"), http.StatusGone)
}

func TestRokuInputWhileWaitingForVideo(t *testing.T) {
	p := testPlayer()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	s := &rokuSession{ctx: ctx, cancel: cancel, seq: 1, wake: make(chan struct{}), controls: make(chan request, 3)}
	s.key[0] = 0x83
	p.roku = &rokuPlayer{current: s}
	send := func(path, body string) int {
		req := httptest.NewRequest(http.MethodPost, p.origin+path, strings.NewReader(body))
		req.Header.Set("Authorization", "Bearer "+hex.EncodeToString(s.key[:]))
		res := httptest.NewRecorder()
		p.ServeHTTP(res, req)
		return res.Code
	}
	done := make(chan int, 1)
	go func() {
		done <- send("/roku/frame", `{"after":1}`)
	}()
	select {
	case ack := <-s.controls:
		if ack.Type != "presented" {
			t.Fatal("missing presentation acknowledgement")
		}
	case <-time.After(time.Second):
		t.Fatal("frame poll did not start")
	}
	start := time.Now()
	if code := send("/roku/input", `{"mask":2048}`); code != http.StatusNoContent {
		t.Fatalf("D-pad press rejected: %d", code)
	}
	if code := send("/roku/input", `{"mask":0}`); code != http.StatusNoContent {
		t.Fatalf("D-pad release rejected: %d", code)
	}
	select {
	case <-done:
		t.Fatal("input was held until the video poll completed")
	default:
	}
	t.Logf("two in-process input requests while video was stalled: %s", time.Since(start))
	for _, mask := range []uint32{2048, 0} {
		select {
		case input := <-s.controls:
			if input.Type != "pad" || input.Mask != mask {
				t.Fatalf("lost or reordered input: want %d, got %+v", mask, input)
			}
		default:
			t.Fatal("missing controller update")
		}
	}
	if code := send("/roku/input", `{}`); code != http.StatusBadRequest {
		t.Fatalf("missing controller mask accepted: %d", code)
	}
}

func TestRokuPublishesFrameBeforeNextBoundary(t *testing.T) {
	s := &rokuSession{wake: make(chan struct{})}
	wake := s.wake
	reader, writer := io.Pipe()
	defer reader.Close()
	defer writer.Close()
	done := make(chan error, 1)
	go func() {
		done <- s.readJPEG(reader)
	}()
	frame := []byte{0xff, 0xd8, 0x01, 0xff, 0xd9}
	body := append([]byte("--pleazyng\r\nContent-type: image/jpeg\r\nContent-length: 5\r\n\r\n"), frame...)
	if _, err := writer.Write(body); err != nil {
		t.Fatal(err)
	}
	select {
	case <-wake:
	case <-time.After(time.Second):
		t.Fatal("complete JPEG held behind the next frame boundary")
	}
	s.mu.Lock()
	published := bytes.Equal(s.jpeg, frame)
	s.mu.Unlock()
	if !published {
		t.Fatal("published JPEG differs")
	}
	writer.Close()
	<-done
}
