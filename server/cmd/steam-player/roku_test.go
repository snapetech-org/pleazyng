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

	"github.com/gorilla/websocket"
)

func TestRokuGameRoundTrip(t *testing.T) {
	for _, source := range []string{"steam", "moonlight"} {
		t.Run(source, func(t *testing.T) { rokuGameRoundTrip(t, source) })
	}
}

func rokuGameRoundTrip(t *testing.T, source string) {
	ffmpeg, err := exec.LookPath("ffmpeg")
	if err != nil {
		t.Skip("FFmpeg is required for the Roku codec fixture")
	}
	p := testPlayer()
	pad := filepath.Join(t.TempDir(), "last-pad")
	worker := func(ctx context.Context) *exec.Cmd {
		worker := exec.CommandContext(ctx, os.Args[0], "-test.run=^TestSteamWorkerFixture$")
		worker.Env = append(os.Environ(), "PLEAZY_STEAM_TEST_WORKER=yes", "PLEAZY_STEAM_TEST_ROKU=yes",
			"PLEAZY_STEAM_TEST_PAD="+pad, "PLEAZY_STEAM_TEST_SOURCE="+source)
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
	options := "{}"
	if source == "moonlight" {
		p.roku.moonlightWorker = worker
		options = `{"mode":"moonlight","audio":true}`
		check(send("/roku/start", key, "", "{}"), http.StatusNotFound)
	} else {
		p.worker = worker
		check(send("/roku/start", key, "", `{"mode":"moonlight"}`), http.StatusNotFound)
	}
	check(send("/roku/start", key, p.origin, "{}"), http.StatusNotFound)
	check(send("/roku/start", strings.Repeat("0", 64), "", "{}"), http.StatusUnauthorized)
	started := send("/roku/start", key, "", options)
	check(started, http.StatusOK)
	var reply struct{ Session string }
	if json.Unmarshal(started.Body.Bytes(), &reply) != nil || len(reply.Session) != 64 || reply.Session == key {
		t.Fatal("missing a distinct session key")
	}
	defer send("/roku/end", reply.Session, "", "{}")
	check(send("/roku/start", key, "", options), http.StatusConflict)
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
	s.pictures[1].sequence = 1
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
		done <- s.readJPEG(reader, nil)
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

func TestRokuPCMFrameAndLease(t *testing.T) {
	const packetSize = 3840
	pcm := make([]byte, packetSize)
	binary.LittleEndian.PutUint16(pcm, 0x4010)
	if _, err := readEncoded(bytes.NewReader(packet('P', 0, pcm)), false); err == nil {
		t.Fatal("browser worker accepted raw PCM")
	}
	record, err := readEncoded(bytes.NewReader(packet('P', 0, pcm)), true)
	if err != nil || !bytes.Equal(record.sample.Data, pcm) {
		t.Fatal("Roku worker rejected valid PCM", err)
	}
	if _, err := readEncoded(bytes.NewReader(packet('P', 0, pcm[:packetSize-1])), true); err == nil {
		t.Fatal("Roku accepted a partial PCM packet")
	}

	p := testPlayer()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	s := &rokuSession{ctx: ctx, cancel: cancel, audio: &rokuAudio{wake: make(chan struct{})},
		wake: make(chan struct{}), controls: make(chan request, 2)}
	s.key[0] = 0xb9
	p.roku = &rokuPlayer{current: s}
	get := func(key []byte, after int) *httptest.ResponseRecorder {
		req := httptest.NewRequest(http.MethodPost, p.origin+"/roku/audio", strings.NewReader(`{"after":`+strconv.Itoa(after)+`}`))
		req.Header.Set("Authorization", "Bearer "+hex.EncodeToString(key))
		res := httptest.NewRecorder()
		p.ServeHTTP(res, req)
		return res
	}
	for i := 0; i < 5; i++ {
		s.appendPCM(record.sample)
	}
	if s.audio.sequence != 0 {
		t.Fatal("audio queued before a picture was presented")
	}
	s.seq, s.acked = 1, 1
	for i := 0; i < 5; i++ {
		s.appendPCM(record.sample)
	}
	if s.audio.last[1].mediaTime.IsZero() {
		t.Fatal("missing media clock")
	}
	// Pause picture presentation while the audio request is pending.
	// Only a matching frame acknowledgement may release the queued clip.
	if code := get(p.key[:], 0).Code; code != http.StatusGone {
		t.Fatalf("invitation key had access to session audio: HTTP %d", code)
	}
	pending := make(chan *httptest.ResponseRecorder, 1)
	go func() { pending <- get(s.key[:], 0) }()
	select {
	case early := <-pending:
		t.Fatalf("audio preceded the video acknowledgement: HTTP %d", early.Code)
	case <-time.After(15 * time.Millisecond):
	}
	s.mu.Lock()
	s.seq = 2
	s.pictures[2] = rokuPictureTime{sequence: 2, frame: 31, at: time.Now()}
	s.mu.Unlock()
	ack := httptest.NewRequest(http.MethodPost, p.origin+"/roku/frame", strings.NewReader(`{"after":2}`))
	ack.Header.Set("Authorization", "Bearer "+hex.EncodeToString(s.key[:]))
	go p.ServeHTTP(httptest.NewRecorder(), ack.WithContext(ctx))
	var res *httptest.ResponseRecorder
	select {
	case res = <-pending:
	case <-time.After(time.Second):
		t.Fatal("video acknowledgement did not release audio")
	}
	wav := res.Body.Bytes()
	if res.Code != http.StatusOK || res.Header().Get("Content-Type") != "audio/wav" ||
		res.Header().Get("X-Audio-Sequence") != "1" || len(wav) != 19244 ||
		string(wav[:4]) != "RIFF" || string(wav[8:16]) != "WAVEfmt " ||
		binary.LittleEndian.Uint16(wav[22:24]) != 2 || binary.LittleEndian.Uint32(wav[24:28]) != 48000 ||
		binary.LittleEndian.Uint16(wav[34:36]) != 16 || string(wav[36:40]) != "data" ||
		binary.LittleEndian.Uint32(wav[40:44]) != 19200 || !bytes.Equal(wav[44:44+packetSize], pcm) {
		t.Fatalf("invalid stereo WAV: HTTP %d, %d bytes", res.Code, len(wav))
	}
	if code := get(s.key[:], 2).Code; code != http.StatusBadRequest {
		t.Fatalf("accepted an unseen audio sequence: HTTP %d", code)
	}
	cancel()
	if code := get(s.key[:], 0).Code; code != http.StatusGone {
		t.Fatalf("retired session still served audio: HTTP %d", code)
	}
}

func TestRokuCompanionLease(t *testing.T) {
	p := testPlayer()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	s := &rokuSession{ctx: ctx, cancel: cancel, acked: 1, controls: make(chan request, 8)}
	s.key[0] = 42
	p.roku = &rokuPlayer{current: s}
	server := httptest.NewServer(p)
	defer server.Close()
	connect := func() (*websocket.Conn, string) {
		t.Helper()
		socket, _, err := websocket.DefaultDialer.Dial("ws"+strings.TrimPrefix(server.URL, "http")+"/play",
			http.Header{"Origin": {p.origin}, "Host": {p.host}})
		if err != nil {
			t.Fatal(err)
		}
		_ = socket.SetReadDeadline(time.Now().Add(2 * time.Second))
		if err := socket.WriteJSON(request{Type: "roku-controller", Key: hex.EncodeToString(p.key[:])}); err != nil {
			t.Fatal(err)
		}
		var reply request
		if err := socket.ReadJSON(&reply); err != nil {
			t.Fatal(err)
		}
		return socket, reply.Type
	}
	next := func() request {
		t.Helper()
		select {
		case input := <-s.controls:
			return input
		case <-time.After(time.Second):
			t.Fatal("no controller update")
		}
		return request{}
	}
	socket, kind := connect()
	defer socket.Close()
	if kind != "controller-ready" || next().Mask != 0 {
		t.Fatal("companion did not take a neutral seat")
	}
	other, kind := connect()
	defer other.Close()
	if kind != "error" {
		t.Fatal("two companions shared the seat")
	}
	if err := socket.WriteJSON(request{Type: "pad", Mask: 1, Axes: []int16{1200, -8000, 0, 0, 0, 32767}}); err != nil {
		t.Fatal(err)
	}
	if input := next(); input.Mask != 1 || input.Axes[1] != -8000 || input.Axes[5] != 32767 {
		t.Fatalf("lost analog controller update: %+v", input)
	}

	remote := httptest.NewRequest(http.MethodPost, p.origin+"/roku/input", strings.NewReader(`{"mask":2048}`))
	remote.Header.Set("Authorization", "Bearer "+hex.EncodeToString(s.key[:]))
	res := httptest.NewRecorder()
	p.ServeHTTP(res, remote)
	if res.Code != http.StatusNoContent || len(s.controls) != 0 {
		t.Fatal("Roku remote competed with the companion")
	}
	_ = socket.Close()
	if input := next(); input.Mask != 0 || len(input.Axes) != 6 {
		t.Fatalf("companion disconnect did not release input: %+v", input)
	}
	res = httptest.NewRecorder()
	remote = httptest.NewRequest(http.MethodPost, p.origin+"/roku/input", strings.NewReader(`{"mask":2048}`))
	remote.Header.Set("Authorization", "Bearer "+hex.EncodeToString(s.key[:]))
	p.ServeHTTP(res, remote)
	if res.Code != http.StatusNoContent || next().Mask != 2048 {
		t.Fatal("remote control did not resume")
	}
}
