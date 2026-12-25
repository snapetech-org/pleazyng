package main

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"crypto/subtle"
	"embed"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/gorilla/websocket"
	"github.com/pion/transport/v5"
	"github.com/pion/transport/v5/stdnet"
	"github.com/pion/webrtc/v4"
	"github.com/pion/webrtc/v4/pkg/media"
)

//go:embed index.html player.js player.css
var assets embed.FS

const maxFrame = 8*1024*1024 + 14

const (
	handshakeProofLifetime = 2 * time.Minute
	handshakeFutureSkew    = 10 * time.Second
	handshakeNonceLimit    = 4096
)

type player struct {
	origin          string
	host            string
	key             [32]byte
	worker          func(context.Context) *exec.Cmd
	codecWorker     func(context.Context, string, int) *exec.Cmd
	moonlightWorker func(context.Context) *exec.Cmd
	ice             webrtc.SettingEngine
	active          chan struct{}
	pending         chan struct{}
	handshakeMu     sync.Mutex
	handshakeNonces map[string]time.Time
	nonceCleanupAt  time.Time
	api             *webrtc.API
	roku            *rokuPlayer
}

type request struct {
	Source     string `json:"source,omitempty"`
	frame      uint32
	Type       string  `json:"type"`
	SDP        string  `json:"sdp,omitempty"`
	HDR        bool    `json:"hdr,omitempty"`
	Compatible bool    `json:"compatible,omitempty"`
	Axes       []int16 `json:"axes,omitempty"`
	Mask       uint32  `json:"mask,omitempty"`
	Usage      uint32  `json:"usage,omitempty"`
	Down       bool    `json:"down,omitempty"`
}

func (p *player) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Security-Policy", "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self' wss://"+p.host+"; media-src 'self' blob:; frame-ancestors 'none'; base-uri 'none'")
	w.Header().Set("Permissions-Policy", "camera=(), microphone=(), geolocation=()")
	w.Header().Set("Referrer-Policy", "no-referrer")
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	if r.Host != p.host || r.URL.RawQuery != "" || r.URL.RawPath != "" {
		http.NotFound(w, r)
		return
	}
	if strings.HasPrefix(r.URL.Path, "/roku/") {
		p.serveRoku(w, r)
		return
	}
	if r.Method != http.MethodGet {
		w.WriteHeader(http.StatusMethodNotAllowed)
		return
	}
	switch r.URL.Path {
	case "/play":
		p.play(w, r)
	case "/", "/moonlight", "/player.js", "/player.css":
		if r.URL.Path == "/moonlight" && p.moonlightWorker == nil {
			http.NotFound(w, r)
			return
		}
		path, contentType := "index.html", "text/html; charset=utf-8"
		if r.URL.Path == "/player.js" {
			path, contentType = "player.js", "text/javascript; charset=utf-8"
		} else if r.URL.Path == "/player.css" {
			path, contentType = "player.css", "text/css; charset=utf-8"
		}
		body, err := assets.ReadFile(path)
		if err != nil {
			http.Error(w, "Player unavailable", http.StatusInternalServerError)
			return
		}
		w.Header().Set("Content-Type", contentType)
		_, _ = w.Write(body)
	default:
		http.NotFound(w, r)
	}
}

func (p *player) play(w http.ResponseWriter, r *http.Request) {
	if r.Header.Get("Origin") != p.origin {
		http.Error(w, "Origin rejected", http.StatusForbidden)
		return
	}
	if !p.acceptHandshakeProof(r, time.Now()) {
		http.Error(w, "Player authentication required", http.StatusForbidden)
		return
	}
	select {
	case p.pending <- struct{}{}:
		defer func() { <-p.pending }()
	default:
		http.Error(w, "Player busy", http.StatusServiceUnavailable)
		return
	}
	upgrader := websocket.Upgrader{CheckOrigin: func(request *http.Request) bool {
		return request.Header.Get("Origin") == p.origin
	}}
	socket, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		return
	}
	defer socket.Close()
	send := func(value any) error {
		_ = socket.SetWriteDeadline(time.Now().Add(3 * time.Second))
		return socket.WriteJSON(value)
	}
	socket.SetReadLimit(64 * 1024)
	_ = socket.SetReadDeadline(time.Now().Add(10 * time.Second))
	var offer request
	if socket.ReadJSON(&offer) != nil || (offer.Type != "offer" && offer.Type != "roku-controller") || len(offer.SDP) > 48*1024 {
		return
	}
	if offer.Type == "roku-controller" {
		p.controlRoku(socket, send)
		return
	}
	worker := p.worker
	switch offer.Source {
	case "", "steam":
	case "moonlight":
		worker = p.moonlightWorker
	default:
		return
	}
	if worker == nil {
		_ = send(map[string]string{"type": "error", "message": "This game source is unavailable on this gateway."})
		return
	}
	select {
	case p.active <- struct{}{}:

	default:
		_ = send(map[string]string{"type": "error", "message": "The gaming computer is already streaming"})
		return
	}
	session, cancel := context.WithCancel(r.Context())
	defer cancel()
	socket.SetReadLimit(2048)
	_ = socket.SetReadDeadline(time.Time{})
	controls := make(chan request, 32)
	go receiveControls(session, socket, controls, cancel)
	advanced, err := func() (bool, error) {
		defer func() { <-p.active }()
		return p.receive(session, offer, worker, send, controls)
	}()
	if err != nil && session.Err() == nil {
		kind := "error"
		if advanced {
			kind = "compatibility"
		}
		_ = send(map[string]string{"type": kind, "message": "Could not start a compatible game stream"})
	}
}

func (p *player) acceptHandshakeProof(r *http.Request, now time.Time) bool {
	values := r.Header.Values("Sec-WebSocket-Protocol")
	if len(values) != 1 || strings.Contains(values[0], ",") {
		return false
	}
	parts := strings.Split(values[0], ".")
	if len(parts) != 5 || parts[0] != "pleazyng" || parts[1] != "v1" {
		return false
	}
	issued, err := strconv.ParseInt(parts[2], 10, 64)
	if err != nil || strconv.FormatInt(issued, 10) != parts[2] {
		return false
	}
	issuedAt := time.Unix(issued, 0)
	if issuedAt.After(now.Add(handshakeFutureSkew)) || now.Sub(issuedAt) > handshakeProofLifetime {
		return false
	}
	nonce, err := hex.DecodeString(parts[3])
	if err != nil || len(nonce) != 16 || hex.EncodeToString(nonce) != parts[3] {
		return false
	}
	signature, err := hex.DecodeString(parts[4])
	if err != nil || len(signature) != sha256.Size || hex.EncodeToString(signature) != parts[4] {
		return false
	}
	message := "pleazyng-player-v1\n" + parts[2] + "\n" + parts[3]
	mac := hmac.New(sha256.New, p.key[:])
	_, _ = mac.Write([]byte(message))
	if subtle.ConstantTimeCompare(signature, mac.Sum(nil)) != 1 {
		return false
	}

	p.handshakeMu.Lock()
	defer p.handshakeMu.Unlock()
	if p.handshakeNonces == nil {
		p.handshakeNonces = make(map[string]time.Time)
	}
	if !now.Before(p.nonceCleanupAt) || len(p.handshakeNonces) >= handshakeNonceLimit {
		for seen, expires := range p.handshakeNonces {
			if !now.Before(expires) {
				delete(p.handshakeNonces, seen)
			}
		}
		p.nonceCleanupAt = now.Add(15 * time.Second)
	}
	if _, replay := p.handshakeNonces[parts[3]]; replay || len(p.handshakeNonces) >= handshakeNonceLimit {
		return false
	}
	p.handshakeNonces[parts[3]] = issuedAt.Add(handshakeProofLifetime)
	return true
}

func receiveControls(ctx context.Context, socket *websocket.Conn, controls chan<- request, cancel context.CancelFunc) {
	defer cancel()
	for {
		_ = socket.SetReadDeadline(time.Now().Add(20 * time.Second))
		var control request
		if socket.ReadJSON(&control) != nil {
			return
		}
		switch control.Type {
		case "end":
			return
		case "ping":
			continue
		case "presented":
		case "pad":
			if len(control.Axes) != 6 || control.Mask > 0x7fff {
				return
			}
		case "key":
			if control.Usage < 4 || control.Usage > 231 {
				return
			}
		default:
			return
		}
		select {
		case controls <- control:
		case <-ctx.Done():
			return
		default:
			// A flooded control queue must release input and close the seat.
			return
		}
	}
}

func (p *player) receive(ctx context.Context, offer request, worker func(context.Context) *exec.Cmd, send func(any) error, controls <-chan request) (bool, error) {
	api := p.api
	videoCodec := webrtc.RTPCodecCapability{MimeType: webrtc.MimeTypeH264, ClockRate: 90000}
	audioCodec := webrtc.RTPCodecCapability{MimeType: webrtc.MimeTypeOpus, ClockRate: 48000, Channels: 2}
	advanced := false
	if p.codecWorker != nil && offer.Source != "moonlight" && !offer.Compatible {
		profile, err := selectMediaProfile(offer)
		if err != nil {
			return false, err
		}
		advanced = profile.mode != "h264" || profile.channels != 2
		if advanced {
			api, err = profile.api(p.ice)
			if err != nil {
				return true, err
			}
			worker = func(ctx context.Context) *exec.Cmd { return p.codecWorker(ctx, profile.mode, profile.channels) }
			videoCodec, audioCodec = profile.video.RTPCodecCapability, profile.audio.RTPCodecCapability
		}
	}
	peer, err := api.NewPeerConnection(webrtc.Configuration{})
	if err != nil {
		return advanced, err
	}
	defer peer.Close()
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	ready := make(chan struct{}, 1)
	peer.OnConnectionStateChange(func(state webrtc.PeerConnectionState) {
		switch state {
		case webrtc.PeerConnectionStateConnected:
			select {
			case ready <- struct{}{}:
			default:
			}
		case webrtc.PeerConnectionStateFailed, webrtc.PeerConnectionStateClosed:
			cancel()
		}
	})
	video, err := webrtc.NewTrackLocalStaticSample(
		videoCodec, "video", "steam")
	if err != nil {
		return advanced, err
	}
	audio, err := webrtc.NewTrackLocalStaticSample(
		audioCodec, "audio", "steam", webrtc.WithPayloader(opusPayloader))
	if err != nil {
		return advanced, err
	}
	for _, track := range []*webrtc.TrackLocalStaticSample{video, audio} {
		sender, err := peer.AddTrack(track)
		if err != nil {
			return advanced, err
		}
		go func() {
			packet := make([]byte, 1500)
			for {
				if _, _, err := sender.Read(packet); err != nil {
					return
				}
			}
		}()
	}
	if err := peer.SetRemoteDescription(webrtc.SessionDescription{Type: webrtc.SDPTypeOffer, SDP: offer.SDP}); err != nil {
		return advanced, err
	}
	if len(peer.GetTransceivers()) != 2 {
		return advanced, errors.New("expected exactly two media transceivers")
	}
	answer, err := peer.CreateAnswer(nil)
	if err != nil {
		return advanced, err
	}
	gathered := webrtc.GatheringCompletePromise(peer)
	if err := peer.SetLocalDescription(answer); err != nil {
		return advanced, err
	}
	startup, endStartup := context.WithTimeout(ctx, 12*time.Second)
	defer endStartup()
	select {
	case <-gathered:
		if err := send(request{Type: "answer", SDP: peer.LocalDescription().SDP}); err != nil {
			return advanced, err
		}
	case <-startup.Done():
		return advanced, startup.Err()
	}
	select {
	case <-ready:
	case <-startup.Done():
		return advanced, startup.Err()
	}
	return advanced, stream(ctx, worker, controls, func(frame encoded) error { return video.WriteSample(frame.sample) }, audio.WriteSample, false)
}

type encoded struct {
	id     uint32
	video  bool
	key    bool
	sample media.Sample
}

func readEncoded(reader io.Reader, pcmAudio bool) (encoded, error) {
	var header [4]byte
	if _, err := io.ReadFull(reader, header[:]); err != nil {
		return encoded{}, err
	}
	size := binary.LittleEndian.Uint32(header[:])
	if size < 2 || size > maxFrame {
		return encoded{}, errors.New("invalid worker packet size")
	}
	packet := make([]byte, size)
	if _, err := io.ReadFull(reader, packet); err != nil {
		return encoded{}, err
	}
	if (!pcmAudio && packet[0] == 'A' && size <= 2049) || (pcmAudio && packet[0] == 'P' && size == rokuPCMPacket+1) {
		return encoded{sample: media.Sample{Data: packet[1:], Duration: 20 * time.Millisecond}}, nil
	}
	if pcmAudio && packet[0] == 'p' && size == rokuPCMPacket+9 {
		if timestamp := binary.LittleEndian.Uint64(packet[1:9]); timestamp > 0 && timestamp <= uint64((24*time.Hour)/time.Microsecond) {
			return encoded{sample: media.Sample{Data: packet[9:], Duration: 20 * time.Millisecond,
				Timestamp: time.UnixMicro(int64(timestamp))}}, nil
		}
	}
	if (packet[0] == 'V' || (pcmAudio && packet[0] == 'v')) && size > 6 && packet[5] <= 1 {
		id := binary.LittleEndian.Uint32(packet[1:5])
		offset := 6
		var timestamp time.Time
		if packet[0] == 'v' && size > 14 {
			stamp := binary.LittleEndian.Uint64(packet[6:14])
			if stamp == 0 || stamp > uint64((24*time.Hour)/time.Microsecond) {
				return encoded{}, errors.New("invalid video timestamp")
			}
			timestamp, offset = time.UnixMicro(int64(stamp)), 14
		}
		if id != 0 && len(packet)-offset <= 8*1024*1024 && (packet[0] == 'V' || offset == 14) {
			return encoded{id: id, video: true, key: packet[5] == 1,
				sample: media.Sample{Data: packet[offset:], Duration: time.Second / 30, Timestamp: timestamp}}, nil
		}
	}
	return encoded{}, errors.New("invalid worker packet")
}

func stream(ctx context.Context, worker func(context.Context) *exec.Cmd, controls <-chan request,
	video func(encoded) error, audio func(media.Sample) error, pcmAudio bool) error {
	ctx, cancel := context.WithCancel(ctx)
	command := worker(ctx)
	input, err := command.StdinPipe()
	if err != nil {
		cancel()
		return err
	}
	output, err := command.StdoutPipe()
	if err != nil {
		cancel()
		_ = input.Close()
		return err
	}
	if err := command.Start(); err != nil {
		cancel()
		_ = input.Close()
		_ = output.Close()
		return err
	}
	defer func() {
		cancel()
		_ = input.Close()
		_ = command.Wait()
	}()
	samples := make(chan encoded, 2)
	go func() {
		defer close(samples)
		for {
			frame, err := readEncoded(output, pcmAudio)
			if err != nil {
				return
			}
			select {
			case samples <- frame:
			case <-ctx.Done():
				return
			}
		}
	}()
	var awaiting []uint32
	first, needsKey := false, true
	progress := time.NewTimer(65 * time.Second)
	defer progress.Stop()
	write := func(kind byte, value uint32, data bool, axes []int16) error {
		var record [17]byte
		record[0] = kind
		binary.LittleEndian.PutUint32(record[1:], value)
		if data {
			record[5] = 1
		}
		for i, axis := range axes {
			binary.LittleEndian.PutUint16(record[5+i*2:], uint16(axis))
		}
		_, err := input.Write(record[:])
		return err
	}
	for {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-progress.C:
			return errors.New("no receiver frame")
		case in := <-controls:
			switch in.Type {
			case "presented":
				through := len(awaiting)
				if in.frame != 0 {
					through = 0
					for index, id := range awaiting {
						if id == in.frame {
							through = index + 1
							break
						}
					}
				}
				for _, id := range awaiting[:through] {
					if err := write('V', id, in.frame == 0 || id == in.frame, nil); err != nil {
						return err
					}
				}
				if through != 0 {
					awaiting = awaiting[through:]
					first = true
					progress.Reset(8 * time.Second)
				}
			case "pad":
				if first {
					if err := write('P', in.Mask, false, in.Axes); err != nil {
						return err
					}
				}
			case "key":
				if first {
					if err := write('K', in.Usage, in.Down, nil); err != nil {
						return err
					}
				}
			}
		case frame, available := <-samples:
			if !available {
				return errors.New("steam receiver stopped")
			}
			if frame.video {
				if needsKey && !frame.key {
					if err := write('V', frame.id, false, nil); err != nil {
						return err
					}
					continue
				}
				needsKey = false
				if len(awaiting) == 24 {
					if err := write('V', awaiting[0], false, nil); err != nil {
						return err
					}
					awaiting = awaiting[1:]
				}
				if err := video(frame); err != nil {
					return err
				}
				awaiting = append(awaiting, frame.id)
			} else if err := audio(frame.sample); err != nil {
				return err
			}
		}
	}
}

type fixedNetwork struct {
	*stdnet.Net
	interfaces []*transport.Interface
}

func (n fixedNetwork) Interfaces() ([]*transport.Interface, error) { return n.interfaces, nil }

func bindICE(engine *webrtc.SettingEngine, ip netip.Addr) {
	address := transport.NewInterface(net.Interface{Index: 1, Name: "steam-player", Flags: net.FlagUp})
	address.AddAddress(&net.IPNet{IP: net.IP(ip.AsSlice()), Mask: net.CIDRMask(32, 32)})
	engine.SetNet(fixedNetwork{Net: &stdnet.Net{}, interfaces: []*transport.Interface{address}})
	engine.SetIncludeLoopbackCandidate(ip.IsLoopback())
}

func config() (*player, string, error) {
	public, err := url.Parse(os.Getenv("STEAM_PLAYER_PUBLIC_ORIGIN"))
	if err != nil || public.Scheme != "https" || public.Hostname() == "" || public.User != nil ||
		public.Path != "" || public.RawQuery != "" || public.ForceQuery || public.Fragment != "" {
		return nil, "", errors.New("STEAM_PLAYER_PUBLIC_ORIGIN must be a dedicated HTTPS origin")
	}
	key, err := hex.DecodeString(os.Getenv("STEAM_PLAYER_KEY"))
	if err != nil || len(key) != 32 {
		return nil, "", errors.New("STEAM_PLAYER_KEY must contain 32 random bytes in hex")
	}
	worker := os.Getenv("STEAM_PLAYER_WORKER")
	if !filepath.IsAbs(worker) {
		return nil, "", errors.New("configure an absolute gateway worker executable path")
	}
	trust, steamHost := os.Getenv("STEAM_PLAYER_TRUST"), os.Getenv("STEAM_PLAYER_HOST")
	moonlightHost := os.Getenv("MOONLIGHT_PLAYER_HOST")
	var steamArgs []string
	if steamHost != "" || moonlightHost == "" {
		if !filepath.IsAbs(trust) {
			return nil, "", errors.New("configure an absolute Steam trust file path")
		}
		ip, port, err := privateEndpoint(steamHost, os.Getenv("STEAM_PLAYER_HOST_PORT"), "27036")
		if err != nil {
			return nil, "", fmt.Errorf("invalid Steam host: %w", err)
		}
		hostID, err := strconv.ParseUint(os.Getenv("STEAM_PLAYER_HOST_ID"), 10, 64)
		if err != nil || hostID == 0 {
			return nil, "", errors.New("configure the Steam computer's numeric host ID")
		}
		app := os.Getenv("STEAM_PLAYER_APP_ID")
		if app == "" {
			app = "0"
		}
		if _, err := strconv.ParseUint(app, 10, 64); err != nil {
			return nil, "", errors.New("invalid Steam app ID")
		}
		steamArgs = []string{ip, port, strconv.FormatUint(hostID, 10), trust, app}
	}
	listen := os.Getenv("STEAM_PLAYER_LISTEN")
	if listen == "" {
		listen = "127.0.0.1:8099"
	}
	bind, _, err := net.SplitHostPort(listen)
	if err != nil || !net.ParseIP(bind).IsLoopback() {
		return nil, "", errors.New("the HTTPS reverse proxy listener must be loopback")
	}
	engine := webrtc.SettingEngine{}
	engine.SetNetworkTypes([]webrtc.NetworkType{webrtc.NetworkTypeUDP4})
	if value := os.Getenv("STEAM_PLAYER_ICE_IPV4"); value != "" {
		address, err := netip.ParseAddr(value)
		if err != nil || !address.Is4() || !(address.IsPrivate() || address.IsLoopback()) {
			return nil, "", errors.New("STEAM_PLAYER_ICE_IPV4 must be a local private IPv4 address")
		}
		bindICE(&engine, address)
	}
	if startText := os.Getenv("STEAM_PLAYER_UDP_FIRST"); startText != "" {
		start, err := strconv.ParseUint(startText, 10, 16)
		if err != nil || start < 1024 || start > 65520 {
			return nil, "", errors.New("invalid first WebRTC UDP port")
		}
		if err := engine.SetEphemeralUDPPortRange(uint16(start), uint16(start+15)); err != nil {
			return nil, "", err
		}
	}
	makeWorker := func(mode string, args ...string) func(context.Context) *exec.Cmd {
		return func(ctx context.Context) *exec.Cmd {
			cmd := exec.CommandContext(ctx, worker, append([]string{mode}, args...)...)
			cmd.Env = []string{}
			return cmd
		}
	}
	p := &player{origin: public.String(), host: public.Host, key: [32]byte(key),
		active: make(chan struct{}, 1), pending: make(chan struct{}, 8),
		api: webrtc.NewAPI(webrtc.WithSettingEngine(engine)), ice: engine}
	if steamArgs != nil {
		p.worker = makeWorker("stream", steamArgs...)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	probe := exec.CommandContext(ctx, worker, "capabilities")
	probe.Env = []string{}
	report, err := probe.Output()
	cancel()
	var supportsPCM, supportsClock, supportsMoonlightPCM, supportsMoonlightStream bool
	if err == nil {
		for _, capability := range strings.Fields(string(report)) {
			switch capability {
			case "stream-pcm":
				supportsPCM = true
			case "stream-pcm-clock":
				supportsClock = true
			case "moonlight-pcm-v1":
				supportsMoonlightPCM = true
			case "moonlight-stream-v1":
				supportsMoonlightStream = true
			case "stream-codecs-v1":
				p.codecWorker = func(ctx context.Context, codec string, channels int) *exec.Cmd {
					args := append(append([]string(nil), steamArgs...), codec, strconv.Itoa(channels))
					return makeWorker("stream-codec", args...)(ctx)
				}
			}
		}
	}
	if decoder := os.Getenv("STEAM_PLAYER_ROKU_FFMPEG"); decoder != "" {
		if !filepath.IsAbs(decoder) {
			return nil, "", errors.New("STEAM_PLAYER_ROKU_FFMPEG must be an absolute executable path")
		}
		p.roku = &rokuPlayer{ffmpeg: decoder}
		if supportsPCM && steamArgs != nil {
			mode := "stream-pcm"
			if supportsClock {
				mode = "stream-pcm-clock"
			}
			p.roku.pcmWorker = makeWorker(mode, steamArgs...)
		}
	}
	if moonlightHost != "" {
		rokuMoonlight := p.roku != nil && supportsMoonlightPCM
		if !supportsMoonlightStream && !rokuMoonlight {
			return nil, "", errors.New("configure a Moonlight-capable gateway worker")
		}
		ip, port, err := privateEndpoint(moonlightHost, os.Getenv("MOONLIGHT_PLAYER_HOST_PORT"), "47989")
		if err != nil {
			return nil, "", fmt.Errorf("invalid Moonlight host: %w", err)
		}
		dir, hostID, app := os.Getenv("MOONLIGHT_PLAYER_TRUST_DIRECTORY"),
			strings.ToLower(os.Getenv("MOONLIGHT_PLAYER_HOST_ID")), os.Getenv("MOONLIGHT_PLAYER_APP_ID")
		if !filepath.IsAbs(dir) || len(hostID) < 16 || len(hostID) > 64 ||
			strings.Trim(hostID, "abcdef0123456789-") != "" {
			return nil, "", errors.New("configure the Moonlight trust directory and paired host ID")
		}
		appID, err := strconv.ParseUint(app, 10, 31)
		if err != nil || appID == 0 {
			return nil, "", errors.New("invalid Moonlight app ID")
		}
		args := []string{ip, port, dir, hostID, strconv.FormatUint(appID, 10)}
		if supportsMoonlightStream {
			p.moonlightWorker = makeWorker("moonlight-stream", args...)
		}
		if rokuMoonlight {
			p.roku.moonlightWorker = makeWorker("moonlight-pcm", args...)
		}
	}
	return p, listen, nil
}

func privateEndpoint(address, port, defaultPort string) (string, string, error) {
	ip, err := netip.ParseAddr(address)
	if err != nil || !ip.Is4() || !(ip.IsPrivate() || ip.IsLoopback()) {
		return "", "", errors.New("configure a private IPv4 address")
	}
	if port == "" {
		port = defaultPort
	}
	value, err := strconv.ParseUint(port, 10, 16)
	if err != nil || value == 0 {
		return "", "", errors.New("invalid port")
	}
	return ip.String(), strconv.FormatUint(value, 10), nil
}

func main() {
	p, listen, err := config()
	if err != nil {
		log.Fatal(err)
	}
	server := http.Server{Addr: listen, Handler: p, ReadHeaderTimeout: 5 * time.Second,
		IdleTimeout: 30 * time.Second, MaxHeaderBytes: 8 * 1024}
	log.Fatal(fmt.Errorf("Steam player: %w", server.ListenAndServe()))
}
