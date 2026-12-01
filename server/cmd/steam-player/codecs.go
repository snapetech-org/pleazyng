package main

import (
	"errors"
	"strconv"
	"strings"

	"github.com/pion/rtp"
	"github.com/pion/rtp/codecs"
	"github.com/pion/sdp/v3"
	"github.com/pion/webrtc/v4"
)

type mediaProfile struct {
	mode     string
	channels int
	video    webrtc.RTPCodecParameters
	audio    webrtc.RTPCodecParameters
}

func codecParams(codec sdp.Codec, channels uint16) webrtc.RTPCodecParameters {
	kind := "video/"
	if channels > 0 {
		kind = "audio/"
	}
	return webrtc.RTPCodecParameters{
		RTPCodecCapability: webrtc.RTPCodecCapability{
			MimeType: kind + codec.Name, ClockRate: codec.ClockRate, Channels: channels, SDPFmtpLine: codec.Fmtp,
		},
		PayloadType: webrtc.PayloadType(codec.PayloadType),
	}
}

func fmtpValue(fmtp, name string) string {
	for param := range strings.SplitSeq(fmtp, ";") {
		key, value, ok := strings.Cut(strings.TrimSpace(param), "=")
		if ok && key == name {
			return value
		}
	}
	return ""
}

func zeroOrAbsent(fmtp, name string) bool {
	value := fmtpValue(fmtp, name)
	return value == "" || value == "0"
}

func selectMediaProfile(offer request) (mediaProfile, error) {
	var description sdp.SessionDescription
	if err := description.UnmarshalString(offer.SDP); err != nil {
		return mediaProfile{}, err
	}
	if len(description.MediaDescriptions) != 2 {
		return mediaProfile{}, errors.New("expected one video and one audio offer")
	}
	profile := mediaProfile{channels: 2}
	var best int
	mediaKinds := make(map[string]bool)
	offered := description.GetCodecMap()
	for _, media := range description.MediaDescriptions {
		kind := media.MediaName.Media
		if mediaKinds[kind] || (kind != "video" && kind != "audio") {
			return mediaProfile{}, errors.New("expected one video and one audio offer")
		}
		mediaKinds[kind] = true
		for _, format := range media.MediaName.Formats {
			payload, err := strconv.ParseUint(format, 10, 7)
			if err != nil {
				continue
			}
			codec := offered[uint8(payload)]
			name := strings.ToLower(codec.Name)
			if kind == "audio" && codec.ClockRate == 48000 {
				switch {
				case name == "multiopus" && codec.EncodingParameters == "6" &&
					fmtpValue(codec.Fmtp, "num_streams") == "4" &&
					fmtpValue(codec.Fmtp, "coupled_streams") == "2" &&
					fmtpValue(codec.Fmtp, "channel_mapping") == "0,4,1,2,3,5":
					profile.audio, profile.channels = codecParams(codec, 6), 6
				case name == "opus" && codec.EncodingParameters == "2" && profile.channels == 2:
					profile.audio = codecParams(codec, 2)
				}
			}
			if kind != "video" || codec.ClockRate != 90000 {
				continue
			}
			mode, priority := "", 0
			switch {
			case name == "h265" && zeroOrAbsent(codec.Fmtp, "sprop-max-don-diff") &&
				zeroOrAbsent(codec.Fmtp, "tier-flag"):
				switch fmtpValue(codec.Fmtp, "profile-id") {
				case "2":
					if offer.HDR {
						mode, priority = "hevc-hdr10", 4
					}
				case "", "1":
					mode, priority = "hevc", 2
				}
			case name == "av1" && zeroOrAbsent(codec.Fmtp, "profile") && zeroOrAbsent(codec.Fmtp, "tier"):
				mode, priority = "av1", 3
			case name == "h264" && fmtpValue(codec.Fmtp, "packetization-mode") == "1":
				mode, priority = "h264", 1
			}
			if priority > best {
				profile.video, profile.mode, best = codecParams(codec, 0), mode, priority
			}
		}
	}
	if best == 0 || profile.audio.MimeType == "" {
		return mediaProfile{}, errors.New("no compatible WebRTC media codecs")
	}
	return profile, nil
}

func (profile mediaProfile) api(engine webrtc.SettingEngine) (*webrtc.API, error) {
	media := &webrtc.MediaEngine{}
	if err := media.RegisterCodec(profile.video, webrtc.RTPCodecTypeVideo); err != nil {
		return nil, err
	}
	if err := media.RegisterCodec(profile.audio, webrtc.RTPCodecTypeAudio); err != nil {
		return nil, err
	}
	return webrtc.NewAPI(webrtc.WithMediaEngine(media), webrtc.WithSettingEngine(engine)), nil
}

// The RTP payload is one complete Opus multistream packet, without fragmentation.
func opusPayloader(webrtc.RTPCodecCapability) (rtp.Payloader, error) {
	return &codecs.OpusPayloader{}, nil
}
