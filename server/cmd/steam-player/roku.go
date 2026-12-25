package main

import (
	"bufio"
	"context"
	"crypto/rand"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"os/exec"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/gorilla/websocket"
	"github.com/pion/webrtc/v4/pkg/media"
)

const rokuJPEGMax = 512 << 10

type rokuPictureTime struct {
	sequence uint64
	frame    uint32
	at       time.Time
}

type rokuPlayer struct {
	ffmpeg          string
	pcmWorker       func(context.Context) *exec.Cmd
	moonlightWorker func(context.Context) *exec.Cmd
	mu              sync.Mutex
	current         *rokuSession
}

type rokuSession struct {
	companion bool
	key       [32]byte
	cancel    context.CancelFunc
	ctx       context.Context
	controls  chan request
	worker    func(context.Context) *exec.Cmd
	moonlight bool
	hd        bool
	avc       *consoleQueue
	mu        sync.Mutex
	last      time.Time
	seq       uint64
	acked     uint64
	ackedAt   time.Time
	pictures  [32]rokuPictureTime
	jpeg      []byte
	wake      chan struct{}
	audio     *rokuAudio
}

func rokuKey(r *http.Request) ([32]byte, bool) {
	var key [32]byte
	value := r.Header.Get("Authorization")
	if !strings.HasPrefix(value, "Bearer ") || len(value) != 71 {
		return key, false
	}
	n, err := hex.Decode(key[:], []byte(value[7:]))
	return key, err == nil && n == len(key)
}

func (p *player) serveRoku(w http.ResponseWriter, r *http.Request) {
	if p.roku == nil || r.Header.Get("Origin") != "" {
		http.NotFound(w, r)
		return
	}
	if r.Method != http.MethodPost {
		w.WriteHeader(http.StatusMethodNotAllowed)
		return
	}
	key, ok := rokuKey(r)
	if !ok {
		w.WriteHeader(http.StatusUnauthorized)
		return
	}
	switch r.URL.Path {
	case "/roku/start":
		if subtle.ConstantTimeCompare(key[:], p.key[:]) != 1 {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		var body struct {
			Audio bool   `json:"audio"`
			Mode  string `json:"mode"`
		}
		if !decodeRokuBody(w, r, &body) {
			w.WriteHeader(http.StatusBadRequest)
			return
		}
		worker := p.worker
		pcm := p.roku.pcmWorker
		switch body.Mode {
		case "", "steam":
		case "moonlight":
			worker, pcm = p.roku.moonlightWorker, p.roku.moonlightWorker
		default:
			w.WriteHeader(http.StatusBadRequest)
			return
		}
		if worker == nil {
			w.WriteHeader(http.StatusNotFound)
			return
		}
		audio := body.Audio && pcm != nil
		if audio {
			worker = pcm
		}
		p.startRoku(w, worker, audio, body.Mode == "moonlight", r.Header.Get("X-Pleazyng-Video") == "720p", r.Header.Get("X-Pleazyng-Codec") == "h264")
	case "/roku/frame", "/roku/input", "/roku/audio", "/roku/end":
		p.roku.mu.Lock()
		s := p.roku.current
		p.roku.mu.Unlock()
		if s == nil || subtle.ConstantTimeCompare(key[:], s.key[:]) != 1 || s.ctx.Err() != nil {
			w.WriteHeader(http.StatusGone)
			return
		}
		switch r.URL.Path {
		case "/roku/end":
			s.cancel()
			w.WriteHeader(http.StatusNoContent)
		case "/roku/input":
			s.input(w, r)
		case "/roku/audio":
			s.audioFrame(w, r)
		default:
			s.frame(w, r)
		}
	default:
		http.NotFound(w, r)
	}
}

func (p *player) startRoku(w http.ResponseWriter, worker func(context.Context) *exec.Cmd, audio, moonlight, hd, avc bool) {
	select {
	case p.active <- struct{}{}:
	default:
		http.Error(w, "The host is already streaming", http.StatusConflict)
		return
	}
	ctx, cancel := context.WithCancel(context.Background())
	s := &rokuSession{ctx: ctx, cancel: cancel, controls: make(chan request, 24),
		last: time.Now(), wake: make(chan struct{}), worker: worker, moonlight: moonlight, hd: hd}
	if avc {
		s.avc = &consoleQueue{}
	}
	if audio {
		s.audio = &rokuAudio{wake: make(chan struct{})}
	}
	if _, err := rand.Read(s.key[:]); err != nil {
		cancel()
		<-p.active
		w.WriteHeader(http.StatusServiceUnavailable)
		return
	}
	p.roku.mu.Lock()
	p.roku.current = s
	p.roku.mu.Unlock()
	go func() {
		defer func() {
			cancel()
			p.roku.mu.Lock()
			p.roku.current = nil
			p.roku.mu.Unlock()
			<-p.active
		}()
		_ = p.runRoku(s)
	}()
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(struct {
		Session string `json:"session"`
		Audio   bool   `json:"audio"`
		Gamepad bool   `json:"gamepad"`
		AVC     bool   `json:"h264,omitempty"`
	}{hex.EncodeToString(s.key[:]), audio, true, avc})
}

func decodeRokuBody(w http.ResponseWriter, r *http.Request, value any) bool {
	d := json.NewDecoder(http.MaxBytesReader(w, r.Body, 256))
	d.DisallowUnknownFields()
	return d.Decode(value) == nil && d.Decode(new(any)) == io.EOF
}

func (s *rokuSession) enqueue(w http.ResponseWriter, row request) bool {
	if s.ctx.Err() != nil {
		w.WriteHeader(http.StatusGone)
		return false
	}
	select {
	case s.controls <- row:
		return true
	default:
		s.cancel()
		w.WriteHeader(http.StatusTooManyRequests)
		return false
	}
}

// A companion holding the gateway invitation controls the existing Roku
// seat for its lifetime. The Roku remote can still end the whole session.
func (p *player) controlRoku(socket *websocket.Conn, send func(any) error) {
	var s *rokuSession
	if p.roku != nil {
		p.roku.mu.Lock()
		s = p.roku.current
		p.roku.mu.Unlock()
	}
	if s == nil || !s.acquireCompanion() {
		_ = send(map[string]string{"type": "error", "message": "Start a Roku game with this gateway first. One companion can connect."})
		return
	}
	defer s.releaseCompanion()
	if send(request{Type: "controller-ready"}) != nil {
		return
	}
	closed := make(chan struct{})
	defer close(closed)
	go func() {
		select {
		case <-s.ctx.Done():
			_ = socket.Close()
		case <-closed:
		}
	}()
	socket.SetReadLimit(2048)
	for {
		_ = socket.SetReadDeadline(time.Now().Add(15 * time.Second))
		var input request
		if socket.ReadJSON(&input) != nil {
			return
		}
		switch input.Type {
		case "ping":
		case "end":
			return
		case "pad":
			if len(input.Axes) != 6 || input.Mask > 0x7fff || !s.queuePad(input) {
				return
			}
		default:
			return
		}
	}
}

func (s *rokuSession) queuePad(input request) bool {
	select {
	case <-s.ctx.Done():
		return false
	case s.controls <- input:
		return true
	default:
		return false
	}
}

func (s *rokuSession) acquireCompanion() bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.companion || s.acked == 0 || !s.queuePad(request{Type: "pad", Axes: make([]int16, 6)}) {
		return false
	}
	s.companion = true
	return true
}

func (s *rokuSession) releaseCompanion() {
	s.mu.Lock()
	defer s.mu.Unlock()
	if !s.queuePad(request{Type: "pad", Axes: make([]int16, 6)}) {
		s.cancel()
	}
	s.companion = false
}

func (s *rokuSession) remotePad(w http.ResponseWriter, mask uint32, axes []int16) bool {
	if axes == nil {
		axes = make([]int16, 6)
	} else if len(axes) != 6 || axes[4] < 0 || axes[5] < 0 {
		w.WriteHeader(http.StatusBadRequest)
		return false
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.companion || s.enqueue(w, request{Type: "pad", Mask: mask, Axes: axes})
}

func (s *rokuSession) input(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Mask *uint32 `json:"mask"`
		Axes []int16 `json:"axes,omitempty"`
	}
	if !decodeRokuBody(w, r, &body) || body.Mask == nil || *body.Mask > 0x7fff {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	if s.remotePad(w, *body.Mask, body.Axes) {
		w.WriteHeader(http.StatusNoContent)
	}
}

func (s *rokuSession) frame(w http.ResponseWriter, r *http.Request) {
	var body struct {
		After uint64  `json:"after"`
		Mask  *uint32 `json:"mask"` // The first Roku development build sent input with frame polls.
	}
	if !decodeRokuBody(w, r, &body) || (body.Mask != nil && *body.Mask > 0x7fff) {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	s.mu.Lock()
	picture := s.pictures[body.After%uint64(len(s.pictures))]
	valid := body.After <= s.acked || (body.After <= s.seq && picture.sequence == body.After)
	if s.avc != nil {
		valid = valid && s.ackAVC(body.After)
	}
	first := valid && body.After > s.acked
	if valid {
		s.last = time.Now()
	}
	if first {
		s.acked = body.After
		s.ackedAt = picture.at
		if s.audio != nil {
			s.audio.notify()
		}
	}
	s.mu.Unlock()
	if !valid {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	if first && !s.enqueue(w, request{Type: "presented", frame: picture.frame}) {
		return
	}
	if body.Mask != nil && !s.remotePad(w, *body.Mask, nil) {
		return
	}
	if s.avc != nil {
		s.consoleFrame(w, r, body.After)
		return
	}
	timer := time.NewTimer(500 * time.Millisecond)
	defer timer.Stop()
	for {
		s.mu.Lock()
		seq, jpeg, wake := s.seq, s.jpeg, s.wake
		s.mu.Unlock()
		if seq > body.After {
			w.Header().Set("Content-Type", "image/jpeg")
			w.Header().Set("X-Frame-Sequence", strconv.FormatUint(seq, 10))
			w.Header().Set("Content-Length", strconv.Itoa(len(jpeg)))
			_, _ = w.Write(jpeg)
			return
		}
		select {
		case <-wake:
		case <-r.Context().Done():
			return
		case <-s.ctx.Done():
			w.WriteHeader(http.StatusGone)
			return
		case <-timer.C:
			w.WriteHeader(http.StatusNoContent)
			return
		}
	}
}

func (p *player) runRoku(s *rokuSession) error {
	go func() {
		ticker := time.NewTicker(time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-s.ctx.Done():
				return
			case <-ticker.C:
				s.mu.Lock()
				idle := time.Since(s.last) > 12*time.Second
				s.mu.Unlock()
				if idle {
					s.cancel()
					return
				}
			}
		}
	}()
	if s.avc != nil {
		return s.runAVC()
	}
	// Only clients that explicitly advertise HD can opt into larger frames.
	// Keep Roku deployments and older gateways on the existing 360p stream.
	scale := "scale=640:360:force_original_aspect_ratio=decrease"
	if s.hd {
		scale = "scale=1280:720:force_original_aspect_ratio=decrease"
	}
	command := exec.CommandContext(s.ctx, p.roku.ffmpeg, "-nostdin", "-loglevel", "error", "-xerror",
		"-threads", "1", "-f", "h264", "-probesize", "32", "-analyzeduration", "0",
		"-err_detect", "explode", "-flags", "low_delay",
		"-i", "pipe:0", "-vf", scale, "-fps_mode", "passthrough", "-an",
		"-c:v", "mjpeg", "-threads", "1", "-q:v", "6", "-flush_packets", "1",
		"-f", "mpjpeg", "-boundary_tag", "pleazyng", "pipe:1")
	command.Env = []string{}
	stdin, err := command.StdinPipe()
	if err != nil {
		return err
	}
	defer stdin.Close()
	stdout, err := command.StdoutPipe()
	if err != nil {
		return err
	}
	defer stdout.Close()
	if err := command.Start(); err != nil {
		return err
	}
	defer func() { s.cancel(); _ = command.Wait() }()
	timeline := make(chan rokuPictureTime, 24)
	go func() {
		defer s.cancel()
		if err := s.readJPEG(stdout, timeline); err != nil {
			return
		}
	}()
	frames := make(chan encoded, 4)
	go func() {
		for {
			select {
			case <-s.ctx.Done():
				return
			case frame := <-frames:
				at := frame.sample.Timestamp
				if at.IsZero() {
					at = time.Now()
				}
				select {
				case timeline <- rokuPictureTime{frame: frame.id, at: at}:
				default:
					s.cancel()
					return
				}
				if _, err := stdin.Write(frame.sample.Data); err != nil {
					s.cancel()
					return
				}
			}
		}
	}()
	return stream(s.ctx, s.worker, s.controls, func(frame encoded) error {
		// A blocked FFmpeg pipe must never hold the host's input loop. Abort a
		// broken decoder rather than dropping H.264 delta frames out of order.
		select {
		case frames <- frame:
			return nil
		default:
			return errors.New("Roku video decoder fell behind")
		}
	}, func(sample media.Sample) error {
		if s.audio != nil {
			s.appendPCM(sample)
		}
		return nil
	}, s.audio != nil || s.moonlight)
}

func (s *rokuSession) readJPEG(stdout io.Reader, timeline <-chan rokuPictureTime) error {
	var last time.Time
	reader := bufio.NewReaderSize(stdout, 4096)
	for {
		line, err := reader.ReadSlice('\n')
		if err != nil {
			return err
		}
		if string(line) != "--pleazyng\r\n" {
			return errors.New("invalid Roku frame boundary")
		}
		length, jpeg := 0, false
		for header := 0; ; header++ {
			raw, err := reader.ReadSlice('\n')
			if err != nil || header > 8 {
				return errors.New("invalid Roku frame header")
			}
			line := strings.TrimSpace(string(raw))
			if line == "" {
				break
			}
			key, value, ok := strings.Cut(line, ":")
			if !ok {
				return errors.New("invalid Roku frame header")
			}
			switch strings.ToLower(key) {
			case "content-type":
				jpeg = strings.TrimSpace(value) == "image/jpeg"
			case "content-length":
				length, err = strconv.Atoi(strings.TrimSpace(value))
				if err != nil {
					return errors.New("invalid Roku frame length")
				}
			}
		}
		if !jpeg || length < 4 || length > rokuJPEGMax {
			return errors.New("invalid Roku frame")
		}
		image := make([]byte, length)
		if _, err := io.ReadFull(reader, image); err != nil || image[0] != 0xff || image[1] != 0xd8 ||
			image[length-2] != 0xff || image[length-1] != 0xd9 {
			return errors.New("truncated Roku frame")
		}
		var picture rokuPictureTime
		if timeline != nil {
			// The low-delay decoder emits each access unit once. FFmpeg runs
			// with frame duplication disabled and aborts on a decoder error.
			select {
			case picture = <-timeline:
			default:
				return errors.New("Roku decoder emitted an untracked picture")
			}
		}
		// Rate-limit only after decode so the surviving JPEG retains its clock
		// and ticket, without discarding any compressed reference frames.
		now := time.Now()
		if now.Sub(last) >= 49*time.Millisecond {
			last = now
			s.mu.Lock()
			s.seq++
			picture.sequence = s.seq
			s.pictures[s.seq%uint64(len(s.pictures))] = picture
			s.jpeg = image
			close(s.wake)
			s.wake = make(chan struct{})
			s.mu.Unlock()
		}
		var end [2]byte
		if _, err := io.ReadFull(reader, end[:]); err != nil || end != [2]byte{'\r', '\n'} {
			return errors.New("invalid Roku frame ending")
		}
	}
}
