package main

import (
	"context"
	"crypto/rand"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"mime/multipart"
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
	ffmpeg  string
	mu      sync.Mutex
	current *rokuSession
}

type rokuSession struct {
	key      [32]byte
	cancel   context.CancelFunc
	ctx      context.Context
	controls chan request
	mu       sync.Mutex
	last     time.Time
	seq      uint64
	jpeg     []byte
	wake     chan struct{}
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
		p.startRoku(w)
	case "/roku/frame", "/roku/end":
		p.roku.mu.Lock()
		s := p.roku.current
		p.roku.mu.Unlock()
		if s == nil || subtle.ConstantTimeCompare(key[:], s.key[:]) != 1 || s.ctx.Err() != nil {
			w.WriteHeader(http.StatusGone)
			return
		}
		if r.URL.Path == "/roku/end" {
			s.cancel()
			w.WriteHeader(http.StatusNoContent)
			return
		}
		s.frame(w, r)
	default:
		http.NotFound(w, r)
	}
}

func (p *player) startRoku(w http.ResponseWriter) {
	select {
	case p.active <- struct{}{}:
	default:
		http.Error(w, "The host is already streaming", http.StatusConflict)
		return
	}
	ctx, cancel := context.WithCancel(context.Background())
	s := &rokuSession{ctx: ctx, cancel: cancel, controls: make(chan request, 8),
		last: time.Now(), wake: make(chan struct{})}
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
	}{hex.EncodeToString(s.key[:])})
}

func (s *rokuSession) frame(w http.ResponseWriter, r *http.Request) {
	var body struct {
		After uint64 `json:"after"`
		Mask  uint32 `json:"mask"`
	}
	d := json.NewDecoder(http.MaxBytesReader(w, r.Body, 256))
	d.DisallowUnknownFields()
	if d.Decode(&body) != nil || d.Decode(new(any)) != io.EOF || body.Mask > 0x7fff {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	s.mu.Lock()
	valid := body.After <= s.seq
	if valid {
		s.last = time.Now()
	}
	s.mu.Unlock()
	if !valid {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	enqueue := func(row request) bool {
		select {
		case s.controls <- row:
			return true
		case <-s.ctx.Done():
			return false
		default:
			return false
		}
	}
	if body.After > 0 && !enqueue(request{Type: "presented"}) {
		s.cancel()
		w.WriteHeader(http.StatusTooManyRequests)
		return
	}
	if !enqueue(request{Type: "pad", Mask: body.Mask, Axes: make([]int16, 6)}) {
		s.cancel()
		w.WriteHeader(http.StatusTooManyRequests)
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
		"-c:v", "mjpeg", "-threads", "1", "-q:v", "6", "-f", "mpjpeg", "-boundary_tag", "pleazyng", "pipe:1")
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
	return stream(s.ctx, p.worker, s.controls, func(sample media.Sample) error {
		_, err := stdin.Write(sample.Data)
		return err
	}, func(media.Sample) error { return nil })
}

func (s *rokuSession) readJPEG(stdout io.Reader) error {
	parts := multipart.NewReader(stdout, "pleazyng")
	for {
		part, err := parts.NextPart()
		if err != nil {
			return err
		}
		declared, err := strconv.Atoi(part.Header.Get("Content-Length"))
		if err != nil || declared < 4 || declared > rokuJPEGMax || part.Header.Get("Content-Type") != "image/jpeg" {
			return errors.New("invalid Roku frame")
		}
		data, err := io.ReadAll(io.LimitReader(part, int64(declared)+1))
		if err != nil || len(data) != declared || data[0] != 0xff || data[1] != 0xd8 ||
			data[len(data)-2] != 0xff || data[len(data)-1] != 0xd9 {
			return errors.New("truncated Roku frame")
		}
		s.mu.Lock()
		s.seq++
		s.jpeg = data
		close(s.wake)
		s.wake = make(chan struct{})
		s.mu.Unlock()
	}
}
