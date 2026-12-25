package main

import (
	"encoding/binary"
	"errors"
	"net/http"
	"strconv"
	"time"

	"github.com/pion/webrtc/v4/pkg/media"
)

// Preserve the host's prediction chain. A slow poll can return several access
// units. The receiver decodes them in order and presents the newest picture.
// Never keep an unbounded backlog or quietly drop a reference frame.
const (
	consoleBatchMax = (8 << 20) + 4
	consoleFrames   = 24
	consoleBytes    = 16 << 20
)

type consoleQueue struct {
	units [consoleFrames][]byte
	bytes int
	sent  uint64
}

func (s *rokuSession) queueAVC(frame encoded) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	q := s.avc
	data := frame.sample.Data
	if len(data) < 4 || len(data)+4 > consoleBatchMax || s.seq-s.acked >= consoleFrames || q.bytes+len(data) > consoleBytes {
		return errors.New("console H.264 stream exceeded the presentation window")
	}
	at := frame.sample.Timestamp
	if at.IsZero() {
		at = time.Now()
	}
	s.seq++
	q.units[s.seq%consoleFrames] = data
	q.bytes += len(data)
	s.pictures[s.seq%uint64(len(s.pictures))] = rokuPictureTime{sequence: s.seq, frame: frame.id, at: at}
	close(s.wake)
	s.wake = make(chan struct{})
	return nil
}

// The session mutex protects both the clock and the compressed packet window.
func (s *rokuSession) ackAVC(after uint64) bool {
	q := s.avc
	if after < s.acked || after > q.sent {
		return false
	}
	for seq := s.acked + 1; seq <= after; seq++ {
		index := seq % consoleFrames
		q.bytes -= len(q.units[index])
		q.units[index] = nil
	}
	return true
}

func (s *rokuSession) consoleFrame(w http.ResponseWriter, r *http.Request, after uint64) {
	timer := time.NewTimer(500 * time.Millisecond)
	defer timer.Stop()
	for {
		s.mu.Lock()
		if after != s.acked {
			s.mu.Unlock()
			w.WriteHeader(http.StatusConflict)
			return
		}
		q := s.avc
		last, length := after, 0
		for last < s.seq && last-after < 6 {
			n := 4 + len(q.units[(last+1)%consoleFrames])
			if length+n > consoleBatchMax {
				break
			}
			length += n
			last++
		}
		if length != 0 {
			// Copy only slice headers under the lock. Published samples are immutable.
			var units [6][]byte
			for i := after + 1; i <= last; i++ {
				units[i-after-1] = q.units[i%consoleFrames]
			}
			q.sent = last
			s.mu.Unlock()
			w.Header().Set("Content-Type", "application/octet-stream")
			w.Header().Set("X-Frame-Sequence", strconv.FormatUint(last, 10))
			w.Header().Set("Content-Length", strconv.Itoa(length))
			var prefix [4]byte
			for _, unit := range units[:last-after] {
				binary.LittleEndian.PutUint32(prefix[:], uint32(len(unit)))
				if _, err := w.Write(prefix[:]); err != nil {
					return
				}
				if _, err := w.Write(unit); err != nil {
					return
				}
			}
			return
		}
		wake := s.wake
		s.mu.Unlock()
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

func (s *rokuSession) runAVC() error {
	return stream(s.ctx, s.worker, s.controls, s.queueAVC, func(sample media.Sample) error {
		if s.audio != nil {
			s.appendPCM(sample)
		}
		return nil
	}, s.audio != nil || s.moonlight)
}
