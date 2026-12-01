package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"image/jpeg"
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
