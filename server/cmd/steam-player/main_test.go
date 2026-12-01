package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/hex"
	"io"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"os"
	"os/exec"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"
	"github.com/pion/webrtc/v4"
)

func loopbackAPI() *webrtc.API {
	engine := webrtc.SettingEngine{}
	engine.SetNetworkTypes([]webrtc.NetworkType{webrtc.NetworkTypeUDP4})
	bindICE(&engine, netip.MustParseAddr("127.0.0.1"))
	return webrtc.NewAPI(webrtc.WithSettingEngine(engine))
}

func testPlayer() *player {
	p := &player{origin: "https://steam.example", host: "steam.example",
		active: make(chan struct{}, 1), pending: make(chan struct{}, 8), api: loopbackAPI()}
	p.key[0] = 0x15
	return p
}

func TestAccessBoundaries(t *testing.T) {
	p := testPlayer()
	for _, test := range []struct {
		path   string
		origin string
		want   int
	}{
		{"https://steam.example/", "", 200},
		{"https://steam.example/player.js", "", 200},
		{"https://steam.example/player.css", "", 200},
		{"https://bad.example/player.js", "", 404},
		{"https://steam.example/play?key=private", p.origin, 404},
		{"https://steam.example/play", "https://bad.example", 403},
		{"https://steam.example/credentials", p.origin, 404},
	} {
		request := httptest.NewRequest(http.MethodGet, test.path, nil)
		request.Header.Set("Origin", test.origin)
		response := httptest.NewRecorder()
		p.ServeHTTP(response, request)
		if response.Code != test.want {
			t.Errorf("%s: expected %d, got %d", test.path, test.want, response.Code)
		}
		if !strings.Contains(response.Header().Get("Content-Security-Policy"), "frame-ancestors 'none'") {
			t.Fatal("response must deny embedding from another origin")
		}
	}
}

func packet(kind byte, id uint32, data []byte) []byte {
	payload := []byte{kind}
	if kind == 'V' {
		payload = binary.LittleEndian.AppendUint32(payload, id)
		payload = append(payload, 1)
	}
	payload = append(payload, data...)
	return append(binary.LittleEndian.AppendUint32(nil, uint32(len(payload))), payload...)
}

func TestWorkerPacketBoundaries(t *testing.T) {
	sample := []byte{0, 0, 0, 1, 0x65, 0xaa}
	msg := packet('V', 17, sample)
	frame, err := readEncoded(bytes.NewReader(msg), false)
	if err != nil || frame.id != 17 || !frame.key || !frame.video || !bytes.Equal(frame.sample.Data, sample) {
		t.Fatal("video frame did not survive pipe framing", frame, err)
	}
	bad := [][]byte{msg[:len(msg)-1], packet('V', 0, sample), packet('B', 0, sample),
		binary.LittleEndian.AppendUint32(nil, maxFrame+1), []byte{1, 0, 0, 0, 0}}
	for _, raw := range bad {
		if _, err := readEncoded(bytes.NewReader(raw), false); err == nil {
			t.Errorf("accepted malformed worker packet %x", raw)
		}
	}
}

// TestSteamWorkerFixture runs in a child process for the receiver round trips.
func TestSteamWorkerFixture(t *testing.T) {
	if os.Getenv("PLEAZY_STEAM_TEST_WORKER") != "yes" {
		return
	}
	// Same 64x64 red H.264 access unit as the native decoder fixture.
	video, _ := hex.DecodeString("0000000109f0000000016742d00b8c8d4212403c2211a80000000168ce3c800000000165b80004000009fffff8228a000201be38000815c700010be93159393ac56baebaebaeba92baebc0")
	if os.Getenv("PLEAZY_STEAM_TEST_HEVC") == "hevc" {
		video = []byte{0, 0, 0, 1, 0x26, 1, 0x55, 0x80}
	}
	frames := uint32(3)
	if os.Getenv("PLEAZY_STEAM_TEST_ROKU") == "yes" {
		frames = 15
	}
	for id := uint32(1); id <= frames; id++ {
		if _, err := os.Stdout.Write(packet('V', id, video)); err != nil {
			os.Exit(1)
		}
		audio := packet('A', 0, []byte{0xf8, 0xff, 0xfe})
		if os.Getenv("PLEAZY_STEAM_TEST_SOURCE") == "moonlight" {
			audio = packet('P', 0, make([]byte, rokuPCMPacket))
		}
		if _, err := os.Stdout.Write(audio); err != nil {
			os.Exit(1)
		}
		time.Sleep(25 * time.Millisecond)
	}
	var control [17]byte
	for {
		if _, err := io.ReadFull(os.Stdin, control[:]); err != nil {
			os.Exit(0)
		}
		if control[0] == 'P' && frames == 15 {
			_ = os.WriteFile(os.Getenv("PLEAZY_STEAM_TEST_PAD"), control[1:5], 0600)
		}
	}
}

func TestSteamPlayerWebRTC(t *testing.T) {
	p := testPlayer()
	starts := make(chan struct{}, 1)
	p.worker = func(ctx context.Context) *exec.Cmd {
		starts <- struct{}{}
		command := exec.CommandContext(ctx, os.Args[0], "-test.run=^TestSteamWorkerFixture$")
		command.Env = append(os.Environ(), "PLEAZY_STEAM_TEST_WORKER=yes")
		return command
	}
	server := httptest.NewServer(p)
	defer server.Close()
	target := "ws" + strings.TrimPrefix(server.URL, "http") + "/play"
	headers := http.Header{"Origin": {p.origin}, "Host": {p.host}}
	bad, _, err := websocket.DefaultDialer.Dial(target, headers)
	if err != nil {
		t.Fatal(err)
	}
	if err := bad.WriteJSON(request{Type: "offer", Key: strings.Repeat("0", 64), SDP: "not SDP"}); err != nil {
		t.Fatal(err)
	}
	var invalid request
	if err := bad.ReadJSON(&invalid); err != nil || invalid.Type != "error" {
		t.Fatal("the wrong key did not produce an admission error", err)
	}
	_ = bad.Close()
	if len(starts) != 0 {
		t.Fatal("unauthorized launch")
	}

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	peer, err := loopbackAPI().NewPeerConnection(webrtc.Configuration{})
	if err != nil {
		t.Fatal(err)
	}
	defer peer.Close()
	var audio, video = make(chan struct{}, 1), make(chan struct{}, 1)
	peer.OnTrack(func(track *webrtc.TrackRemote, _ *webrtc.RTPReceiver) {
		if _, _, err := track.ReadRTP(); err == nil {
			if track.Kind() == webrtc.RTPCodecTypeVideo {
				video <- struct{}{}
			} else {
				audio <- struct{}{}
			}
		}
	})
	for _, kind := range []webrtc.RTPCodecType{webrtc.RTPCodecTypeVideo, webrtc.RTPCodecTypeAudio} {
		if _, err := peer.AddTransceiverFromKind(kind, webrtc.RTPTransceiverInit{Direction: webrtc.RTPTransceiverDirectionRecvonly}); err != nil {
			t.Fatal(err)
		}
	}
	sdp, err := peer.CreateOffer(nil)
	if err != nil {
		t.Fatal(err)
	}
	gather := webrtc.GatheringCompletePromise(peer)
	if err := peer.SetLocalDescription(sdp); err != nil {
		t.Fatal(err)
	}
	select {
	case <-gather:
	case <-ctx.Done():
		t.Fatal("fixture did not gather ICE candidates")
	}
	socket, _, err := websocket.DefaultDialer.Dial(target, headers)
	if err != nil {
		t.Fatal(err)
	}
	defer socket.Close()
	_ = socket.SetReadDeadline(time.Now().Add(8 * time.Second))
	if err := socket.WriteJSON(request{Type: "offer", Key: hex.EncodeToString(p.key[:]), SDP: peer.LocalDescription().SDP}); err != nil {
		t.Fatal(err)
	}
	var answer request
	if err := socket.ReadJSON(&answer); err != nil || answer.Type != "answer" {
		t.Fatal("invalid response to WebRTC offer", answer.Type, err)
	}
	if err := peer.SetRemoteDescription(webrtc.SessionDescription{Type: webrtc.SDPTypeAnswer, SDP: answer.SDP}); err != nil {
		t.Fatal(err)
	}
	for _, ready := range []<-chan struct{}{video, audio} {
		select {
		case <-ready:
		case <-ctx.Done():
			t.Fatal("media did not reach the real WebRTC receiver")
		}
	}
	if err := socket.WriteJSON(request{Type: "end"}); err != nil {
		t.Fatal(err)
	}
	if _, _, err := socket.ReadMessage(); err == nil {
		t.Fatal("disconnect did not retire the seat")
	}
}
