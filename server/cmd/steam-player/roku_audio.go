package main

import (
	"encoding/binary"
	"net/http"
	"strconv"
	"time"

	"github.com/pion/webrtc/v4/pkg/media"
)

const (
	rokuAudioRate     = 48000
	rokuAudioChannels = 2
	rokuPCMPacket     = rokuAudioRate * rokuAudioChannels * 2 / 50
	rokuAudioBytes    = rokuPCMPacket * 5
)

type rokuClip struct {
	wav       []byte
	sequence  uint64
	mediaTime time.Time
	at        time.Time
}

type rokuAudio struct {
	pcm      []byte
	last     [2]rokuClip
	sequence uint64
	start    time.Time
	wake     chan struct{}
}

// Call under the session lock when a clip arrives or presentation advances.
func (a *rokuAudio) notify() {
	close(a.wake)
	a.wake = make(chan struct{})
}

func (s *rokuSession) appendPCM(sample media.Sample) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.acked == 0 || len(sample.Data) != rokuPCMPacket {
		return
	}
	audio := s.audio
	at := sample.Timestamp
	if at.IsZero() {
		at = time.Now()
	}
	// Never assemble a clip across a disconnected audio interval.
	if len(audio.pcm) != 0 && at.Sub(audio.start) > time.Duration(len(audio.pcm)/rokuPCMPacket)*20*time.Millisecond+60*time.Millisecond {
		audio.pcm = audio.pcm[:0]
	}
	if len(audio.pcm) == 0 {
		audio.start = at
	}
	audio.pcm = append(audio.pcm, sample.Data...)
	if len(audio.pcm) < rokuAudioBytes {
		return
	}
	wav := make([]byte, 44+rokuAudioBytes)
	copy(wav, "RIFF")
	binary.LittleEndian.PutUint32(wav[4:], uint32(len(wav)-8))
	copy(wav[8:], "WAVEfmt ")
	binary.LittleEndian.PutUint32(wav[16:], 16)
	binary.LittleEndian.PutUint16(wav[20:], 1)
	binary.LittleEndian.PutUint16(wav[22:], rokuAudioChannels)
	binary.LittleEndian.PutUint32(wav[24:], rokuAudioRate)
	binary.LittleEndian.PutUint32(wav[28:], rokuAudioRate*rokuAudioChannels*2)
	binary.LittleEndian.PutUint16(wav[32:], rokuAudioChannels*2)
	binary.LittleEndian.PutUint16(wav[34:], 16)
	copy(wav[36:], "data")
	binary.LittleEndian.PutUint32(wav[40:], rokuAudioBytes)
	copy(wav[44:], audio.pcm)
	audio.pcm = audio.pcm[:0]
	audio.sequence++
	audio.last[0] = audio.last[1]
	audio.last[1] = rokuClip{wav: wav, sequence: audio.sequence, mediaTime: audio.start, at: time.Now()}
	audio.notify()
}

func (s *rokuSession) audioFrame(w http.ResponseWriter, r *http.Request) {
	if s.audio == nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	var body struct {
		After uint64 `json:"after"`
	}
	if !decodeRokuBody(w, r, &body) {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	timer := time.NewTimer(200 * time.Millisecond)
	defer timer.Stop()
	for {
		s.mu.Lock()
		var clip rokuClip
		sequence, wake := s.audio.sequence, s.audio.wake
		for _, candidate := range s.audio.last {
			if candidate.sequence <= body.After || candidate.mediaTime.After(s.ackedAt) || time.Since(candidate.at) > 200*time.Millisecond {
				continue
			}
			clip = candidate
			if body.After > 0 && candidate.sequence == body.After+1 && time.Since(candidate.at) <= 150*time.Millisecond {
				break
			}
		}
		s.mu.Unlock()
		if body.After > sequence {
			w.WriteHeader(http.StatusBadRequest)
			return
		}
		if clip.sequence > body.After {
			w.Header().Set("Content-Type", "audio/wav")
			w.Header().Set("Content-Length", strconv.Itoa(len(clip.wav)))
			w.Header().Set("X-Audio-Sequence", strconv.FormatUint(clip.sequence, 10))
			_, _ = w.Write(clip.wav)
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
