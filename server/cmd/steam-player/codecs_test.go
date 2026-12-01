package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"fmt"
	"net/netip"
	"os"
	"os/exec"
	"testing"
	"time"

	"github.com/pion/webrtc/v4"
)

func TestSelectAdvancedMedia(t *testing.T) {
	const video = "v=0\r\no=- 1 1 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n" +
		"m=video 9 UDP/TLS/RTP/SAVPF 96 97 98 99\r\n" +
		"a=rtpmap:96 H264/90000\r\na=fmtp:96 packetization-mode=1\r\n" +
		"a=rtpmap:97 H265/90000\r\na=fmtp:97 profile-id=1\r\n" +
		"a=rtpmap:98 H265/90000\r\na=fmtp:98 profile-id=2;tier-flag=0\r\n" +
		"a=rtpmap:99 AV1/90000\r\na=fmtp:99 profile=0\r\n"
	const audio = "m=audio 9 UDP/TLS/RTP/SAVPF 111 112\r\na=rtpmap:111 opus/48000/2\r\n" +
		"a=rtpmap:112 multiopus/48000/6\r\na=fmtp:112 channel_mapping=0,4,1,2,3,5;num_streams=4;coupled_streams=2\r\n"
	for _, test := range []struct {
		hdr  bool
		mode string
	}{
		{false, "av1"}, {true, "hevc-hdr10"},
	} {
		profile, err := selectMediaProfile(request{SDP: video + audio, HDR: test.hdr})
		if err != nil || profile.mode != test.mode || profile.channels != 6 {
			t.Fatalf("profile = %+v, %v", profile, err)
		}
		if _, err := profile.api(webrtc.SettingEngine{}); err != nil {
			t.Fatal(err)
		}
	}
}

func TestHEVCGatewayRTP(t *testing.T) {
	profile := mediaProfile{
		mode: "hevc", channels: 2,
		video: webrtc.RTPCodecParameters{PayloadType: 110, RTPCodecCapability: webrtc.RTPCodecCapability{
			MimeType: webrtc.MimeTypeH265, ClockRate: 90000, SDPFmtpLine: "profile-id=1"}},
		audio: webrtc.RTPCodecParameters{PayloadType: 111, RTPCodecCapability: webrtc.RTPCodecCapability{
			MimeType: webrtc.MimeTypeOpus, ClockRate: 48000, Channels: 2}},
	}
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	p := testPlayer()
	engine := webrtc.SettingEngine{}
	engine.SetNetworkTypes([]webrtc.NetworkType{webrtc.NetworkTypeUDP4})
	bindICE(&engine, netip.MustParseAddr("127.0.0.1"))
	p.ice = engine
	api, err := profile.api(engine)
	if err != nil {
		t.Fatal(err)
	}
	client, err := api.NewPeerConnection(webrtc.Configuration{})
	if err != nil {
		t.Fatal(err)
	}
	defer client.Close()
	for _, kind := range []webrtc.RTPCodecType{webrtc.RTPCodecTypeVideo, webrtc.RTPCodecTypeAudio} {
		if _, err := client.AddTransceiverFromKind(kind, webrtc.RTPTransceiverInit{Direction: webrtc.RTPTransceiverDirectionRecvonly}); err != nil {
			t.Fatal(err)
		}
	}
	got := make(chan error, 1)
	client.OnTrack(func(track *webrtc.TrackRemote, _ *webrtc.RTPReceiver) {
		if track.Kind() != webrtc.RTPCodecTypeVideo {
			return
		}
		packet, _, err := track.ReadRTP()
		if err != nil || track.Codec().MimeType != webrtc.MimeTypeH265 || len(packet.Payload) == 0 {
			got <- fmt.Errorf("invalid HEVC RTP packet: %v, %s", err, track.Codec().MimeType)
			return
		}
		got <- nil
	})
	offer, err := client.CreateOffer(nil)
	if err != nil {
		t.Fatal(err)
	}
	gathered := webrtc.GatheringCompletePromise(client)
	if err := client.SetLocalDescription(offer); err != nil {
		t.Fatal(err)
	}
	select {
	case <-gathered:
	case <-ctx.Done():
		t.Fatal(ctx.Err())
	}
	p.codecWorker = func(ctx context.Context, codec string, channels int) *exec.Cmd {
		cmd := exec.CommandContext(ctx, os.Args[0], "-test.run=^TestSteamWorkerFixture$")
		cmd.Env = append(os.Environ(), "PLEAZY_STEAM_TEST_WORKER=yes", "PLEAZY_STEAM_TEST_HEVC="+codec)
		return cmd
	}
	done := make(chan error, 1)
	go func() {
		advanced, err := p.receive(ctx, request{SDP: client.LocalDescription().SDP}, nil, func(reply any) error {
			return client.SetRemoteDescription(webrtc.SessionDescription{Type: webrtc.SDPTypeAnswer, SDP: reply.(request).SDP})
		}, make(chan request))
		if !advanced {
			err = fmt.Errorf("expected advanced negotiation: %v", err)
		}
		done <- err
	}()
	select {
	case err := <-got:
		if err != nil {
			t.Fatal(err)
		}
	case err := <-done:
		t.Fatalf("gateway stopped early: %v", err)
	case <-ctx.Done():
		t.Fatal("no HEVC RTP received")
	}
	cancel()
	<-done
}

func TestRokuWorkerClockRecords(t *testing.T) {
	for _, kind := range []byte{'v', 'p'} {
		payload := []byte{kind}
		if kind == 'v' {
			payload = binary.LittleEndian.AppendUint32(payload, 11)
			payload = append(payload, 1)
		}
		payload = binary.LittleEndian.AppendUint64(payload, 7654321)
		data := []byte{0x65}
		if kind == 'p' {
			data = make([]byte, rokuPCMPacket)
		}
		wire := binary.LittleEndian.AppendUint32(nil, uint32(len(payload)+len(data)))
		wire = append(append(wire, payload...), data...)
		record, err := readEncoded(bytes.NewReader(wire), true)
		if err != nil || record.sample.Timestamp.UnixMicro() != 7654321 || !bytes.Equal(record.sample.Data, data) {
			t.Fatalf("timed record %c: %v", kind, err)
		}
		if record.video != (kind == 'v') || (kind == 'v' && record.id != 11) {
			t.Fatalf("incorrect video framing for %c", kind)
		}
		if _, err := readEncoded(bytes.NewReader(wire), false); err == nil {
			t.Fatal("accepted timed Roku wire format on the browser")
		}
	}
}
