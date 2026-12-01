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

	"github.com/pion/webrtc/v4/pkg/media"
)

const rokuJPEGMax = 512 << 10

type rokuPlayer struct {
	ffmpeg    string
	pcmWorker func(context.Context) *exec.Cmd
	mu        sync.Mutex
	current   *rokuSession
}

type rokuSession struct {
	key      [32]byte
	cancel   context.CancelFunc
	ctx      context.Context
	controls chan request
	mu       sync.Mutex
	last     time.Time
	seq      uint64
	acked    uint64
	jpeg     []byte
	wake     chan struct{}
	audio    *rokuAudio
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
			Audio bool `json:"audio"`
		}
		if !decodeRokuBody(w, r, &body) {
			w.WriteHeader(http.StatusBadRequest)
			return
		}
		p.startRoku(w, body.Audio && p.roku.pcmWorker != nil)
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

func (p *player) startRoku(w http.ResponseWriter, audio bool) {
	select {
	case p.active <- struct{}{}:
	default:
		http.Error(w, "The host is already streaming", http.StatusConflict)
		return
	}
	ctx, cancel := context.WithCancel(context.Background())
	s := &rokuSession{ctx: ctx, cancel: cancel, controls: make(chan request, 24),
		last: time.Now(), wake: make(chan struct{})}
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
	}{hex.EncodeToString(s.key[:]), audio})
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

func (s *rokuSession) input(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Mask *uint32 `json:"mask"`
	}
	if !decodeRokuBody(w, r, &body) || body.Mask == nil || *body.Mask > 0x7fff {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	if s.enqueue(w, request{Type: "pad", Mask: *body.Mask, Axes: make([]int16, 6)}) {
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
	valid := body.After <= s.seq
	first := valid && body.After > s.acked
	if valid {
		s.last = time.Now()
	}
	if first {
		s.acked = body.After
		if s.audio != nil {
			s.audio.notify()
		}
	}
	s.mu.Unlock()
	if !valid {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	if first && !s.enqueue(w, request{Type: "presented"}) {
		return
	}
	if body.Mask != nil && !s.enqueue(w, request{Type: "pad", Mask: *body.Mask, Axes: make([]int16, 6)}) {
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
	command := exec.CommandContext(s.ctx, p.roku.ffmpeg, "-nostdin", "-loglevel", "error",
		"-threads", "1", "-f", "h264", "-probesize", "32", "-analyzeduration", "0", "-flags", "low_delay",
		"-i", "pipe:0", "-vf", "scale=640:360:force_original_aspect_ratio=decrease", "-r", "20", "-an",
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
	go func() {
		defer s.cancel()
		if err := s.readJPEG(stdout); err != nil {
			return
		}
	}()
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
	frames := make(chan []byte, 4)
	go func() {
		for {
			select {
			case <-s.ctx.Done():
				return
			case frame := <-frames:
				if _, err := stdin.Write(frame); err != nil {
					s.cancel()
					return
				}
			}
		}
	}()
	worker := p.worker
	if s.audio != nil {
		worker = p.roku.pcmWorker
	}
	return stream(s.ctx, worker, s.controls, func(sample media.Sample) error {
		// A blocked FFmpeg pipe must never hold the host's input loop. Abort a
		// broken decoder rather than dropping H.264 delta frames out of order.
		select {
		case frames <- sample.Data:
			return nil
		default:
			return errors.New("Roku video decoder fell behind")
		}
	}, func(sample media.Sample) error {
		if s.audio != nil {
			s.appendPCM(sample.Data)
		}
		return nil
	}, s.audio != nil)
}

func (s *rokuSession) readJPEG(stdout io.Reader) error {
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
		// The body length is enough to publish this complete JPEG. Do not wait
		// for FFmpeg to flush the next multipart boundary.
		s.mu.Lock()
		s.seq++
		s.jpeg = image
		close(s.wake)
		s.wake = make(chan struct{})
		s.mu.Unlock()
		var end [2]byte
		if _, err := io.ReadFull(reader, end[:]); err != nil || end != [2]byte{'\r', '\n'} {
			return errors.New("invalid Roku frame ending")
		}
	}
}
