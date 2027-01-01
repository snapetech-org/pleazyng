"""Build the Switch 2 edition on the reviewed, MIT-licensed KaiVideo source."""
from pathlib import Path
import re
import shutil
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "console/video"))
from extract import generate
from prepare_party import prepare
from prepare_panes import prepare_panes
from prepare_gl import prepare_gl
from prepare_hdr import prepare_hdr
from prepare_hevc import prepare_hevc
from prepare_sessions import prepare_sessions

tree = Path(sys.argv[1])
src = tree / "source"
generate(src / "portable_fel.h")
shutil.copy(ROOT / "console/video/fel.h", src)
shutil.copy(ROOT / "ps5/native/dv_base.h", src)


def edit(name, old, new):
    file = src / name
    text = file.read_text()
    if text.count(old) != 1:
        raise ValueError(f"Review integration point in {file.name} {old!r}")
    file.write_text(text.replace(old, new))


# The upstream installer must never overwrite this package or read another
# app's configuration. Keep spaces and format directives in translated keys.
for file in [*src.glob("*.[ch]"), *tree.glob("data/lang_*.txt")]:
    text = file.read_text()
    text = text.replace("KaiVideo", "Pleazyng").replace("kaivideo", "pleazyng")
    file.write_text(text.replace("mizuiroame/pleazyng", "snapetech-org/pleazyng"))
for file in ["updatefetch.c", "app_update.c"]:
    (src / file).unlink()
(src / "distribution.c").write_text(r'''
#include <stdio.h>
#include "app.h"
void appStartUpdates(App *app, const char *path) { (void)app; (void)path; }
void appStopUpdates(void) {}
void appUpdatesTick(App *app, uint64_t now) { (void)app; (void)now; }
void appUpdatesActivate(App *app, uint64_t now) {
    appShowMessage(app, "github.com/snapetech-org/pleazyng/releases", now);
}
void appUpdatesValue(const App *app, int row, char *out, size_t size) {
    (void)app; (void)row;
    snprintf(out, size, "GitHub Releases");
}
''')
edit("settings.c", "SETTING_CREDITS, SETTING_UPDATE_AUTO, SETTING_UPDATE_NOW", "SETTING_CREDITS, SETTING_UPDATE_NOW")
edit("settings.c", 'N_("Look for an update")', 'N_("Get Pleazyng updates")')
edit("ui_settings.c", "Open source (MIT)", "Pleazyng (GPLv3)")
edit("ui_settings.c", "Free and open source under the MIT license.",
     "Pleazyng (GPLv3) includes KaiVideo by Mizuiro (MIT).")
edit("ui_brand.c", 'T("Made by")' + ', COLOR_DIM', '"Based on", COLOR_DIM')
edit("ui_brand.c", 'T("Made by")', '"Based on"')
edit("main.c", 'appLog("%s: %s; %s", path,', 'appLog("%s; %s",')
edit("settings.h", "    SETTING_COUNT,", "    SETTING_FEL,\n    SETTING_COUNT,")
edit("settings.h", "bool hdr_to_sdr;", "bool fel_auto;\n    bool hdr_to_sdr;")
edit("settings.c", 'N_("HDR to SDR colors"), N_("Profile"),',
     'N_("HDR to SDR colors"), N_("Profile"), N_("Dolby Vision FEL"),')
edit("settings.c", "SETTING_HDR, SETTING_JF_QUALITY", "SETTING_HDR, SETTING_FEL, SETTING_JF_QUALITY")
edit("settings.c", "c->hdr_to_sdr = true;", "c->hdr_to_sdr = true;\n    c->fel_auto = true;")
edit("settings.c", 'else if (isKey(line, length, "hdr_to_sdr"))',
     'else if (isKey(line, length, "fel_auto"))\n        c->fel_auto = strcmp(value, "0") != 0;\n    else if (isKey(line, length, "hdr_to_sdr"))')
edit("settings.c", 'fprintf(f, "faster_4k=', 'fprintf(f, "fel_auto=%d\\n", c->fel_auto);\n    fprintf(f, "faster_4k=')
edit("settings.c", "row == SETTING_HDR;", "row == SETTING_HDR || row == SETTING_FEL;")
edit("settings.c", "case SETTING_HDR: c->", "case SETTING_FEL: c->fel_auto = !c->fel_auto; break;\n    case SETTING_HDR: c->")
edit("settings.c", "case SETTING_HDR: snprintf", 'case SETTING_FEL: snprintf(out, size, "%s", c->fel_auto ? "Auto" : T("Off")); break;\n    case SETTING_HDR: snprintf')
for name in ["main.c", "app_settings.c", "video.h", "video.c"]:
    file = src / name
    text = file.read_text()
    text = re.sub(r'videoSetPlayback\((app(?:->|\.)config)\.faster_4k, \1\.hdr_to_sdr\)',
                  r'videoSetPlayback(\1.faster_4k, \1.hdr_to_sdr, \1.fel_auto)', text)
    text = text.replace("videoSetPlayback(int faster_4k, bool hdr_to_sdr)",
                        "videoSetPlayback(int faster_4k, bool hdr_to_sdr, bool fel_auto)")
    file.write_text(text)
edit("app_settings.c", "row == SETTING_HDR)", "row == SETTING_HDR || row == SETTING_FEL)")
edit("video.c", "static bool g_hdr_convert = true;", "static bool g_fel_auto = true, g_hdr_convert = true;")
edit("video.c", "g_hdr_convert = hdr_to_sdr;", "g_hdr_convert = hdr_to_sdr;\n    g_fel_auto = fel_auto;")

# Store the RPU colour transform in the matching queue slot, never globally.
edit("gfx.h", "// A decoded video frame: NV12", """typedef struct {
    bool used, residual, wide;
    float input[9], linear[9], offset[3];
} PlzColor;
bool plzHdrShaderReady(void);
// A decoded video frame: NV12""")
edit("gfx.h", "float hdr_peak;", "PlzColor plz;\n    float hdr_peak;")
edit("video.c", '#include "video.h"', '#include "video.h"\n#include "native_hdr.h"\n#include "fel.h"\n#include "fel_policy.h"')
edit("video.c", "} Slot;", "    PlzColor plz;\n    bool tried_wide, wide_room;\n} Slot;")
edit("video.c", "char description[96];", """char description[96], enhanced[128], mapped[128];
    PlzLayers layers;
    PlzColor transform;
    int dv_profile;
    bool map_rpu, fel_available;
    PlzFelPacer fel_policy;""")
edit("video.c", "static void convertSoftwareFrame(", """static bool plzWideSlot(Slot *slot,int width,int height)
{
    // Capacity follows the buffers through display and preview swaps.
    if(!slot->tried_wide) {
        slot->tried_wide=true;
        size_t pixels=(size_t)width*height;
        uint8_t *y=realloc(slot->y,2*pixels);
        if(y) {
            slot->y=y;
            uint8_t *uv=realloc(slot->uv,pixels);
            if(uv) { slot->uv=uv;slot->wide_room=true; }
        }
    }
    return slot->wide_room;
}

static void convertSoftwareFrame(""")
edit("video.c", "    swframeToNv12(planes, lines, width, height, bits, s->y, s->uv, v->width);", """    s->plz = v->transform;
    s->plz.wide = bits == 10 && v->hdr != HDR_NONE &&
        f->width == v->width && f->height == v->height && s != &v->preview &&
        plzWideSlot(s,v->width,v->height) && plz_pack_main10(f,s->y,s->uv,v->width);
    if (!s->plz.wide)
        swframeToNv12(planes, lines, width, height, bits, s->y, s->uv, v->width);""")
edit("video.c", ".hdr = hdr, .hdr_peak = hdr_peak,", ".hdr = hdr, .hdr_peak = hdr_peak, .plz = v->shown.plz,")
edit("video.c", "return v->description;", "return v->shown.plz.used ? (v->shown.plz.residual ? v->enhanced : v->mapped) : v->description;")
edit("video.c", "    openHdr(v, par);", r"""
    const AVPacketSideData *dv = av_packet_side_data_get(par->coded_side_data, par->nb_coded_side_data, AV_PKT_DATA_DOVI_CONF);
    if (dv || plz_dolby_sample_entry(par->codec_tag)) {
        const AVDOVIDecoderConfigurationRecord *r = dv && dv->size >= sizeof(*r) ? (const void *)dv->data : NULL;
        const bool can_map = g_fel_auto && !max_threads && g_hdr_convert && plzHdrShaderReady() &&
                             par->codec_id == AV_CODEC_ID_HEVC;
        const bool profile5 = plz_profile5(r) && can_map;
        const enum AVColorTransferCharacteristic transfer = profile5 ? AVCOL_TRC_SMPTE2084 : plz_compatible_transfer(r);
        if (transfer == AVCOL_TRC_UNSPECIFIED ||
            (par->color_trc != AVCOL_TRC_UNSPECIFIED && par->color_trc != transfer)) {
            snprintf(error, error_size, "Dolby Vision needs a compatible server conversion for this file.");
            videoClose(v);
            return NULL;
        }
        par->color_trc = transfer;
        v->dv_profile = r->dv_profile;
        plz_layers_clear(&v->layers);
        v->map_rpu = can_map && transfer == AVCOL_TRC_SMPTE2084;
        v->fel_available = v->map_rpu;
        v->layers.threads = max_threads ? 2 : (cpuCores() >= 8 ? 4 : 2);
        plz_fel_pacer_reset(&v->fel_policy);
        v->layers.enabled = v->map_rpu && r->dv_profile == 7;
        if (par->extradata_size >= 23 && par->extradata[0] == 1)
            v->layers.lengths = 1 + (par->extradata[21] & 3);
    }
    openHdr(v, par);""")
edit("video.c", "    if (v->software && !max_threads)", r"""
    if (v->dv_profile) {
        snprintf(v->enhanced, sizeof(v->enhanced), "%s / P7 FEL + RPU", v->description);
        snprintf(v->mapped, sizeof(v->mapped), "%s / P%d RPU", v->description, v->dv_profile);
        size_t len = strlen(v->description);
        snprintf(v->description + len, sizeof(v->description) - len, " / P%d base", v->dv_profile);
    }
    if (v->software && !max_threads)""")
edit("video.c", "    if (last)\n        avcodec_send_packet(v->software, NULL);", """    if (sent == 0 && v->fel_available && plz_fel_resume(&v->fel_policy, p->flags & AV_PKT_FLAG_KEY)) {
        v->map_rpu = true;
        v->layers.enabled = v->dv_profile == 7;
    }
    if (sent == 0) plz_layers_send(&v->layers, p, v->time_base);
    if (last) plz_layers_send(&v->layers, NULL, v->time_base);
    if (last)
        avcodec_send_packet(v->software, NULL);""")
edit("video.c", "avcodec_flush_buffers(v->software);", """plz_layers_clear(&v->layers);
        if (v->fel_available) {
            v->map_rpu = true;
            v->layers.enabled = v->dv_profile == 7;
        }
        plz_fel_pacer_reset(&v->fel_policy);
        avcodec_flush_buffers(v->software);""")
edit("video.c", "avcodec_free_context(&v->software);", "plz_layers_clear(&v->layers);\n    avcodec_free_context(&v->software);")
edit("video.c", "static bool takeSoftwareFrames(Video *v)", r"""
static bool plzColor(PlzColor *out, const AVFrame *f) {
    const AVDOVIMetadata *metadata = plz_metadata(f);
    if (!metadata) return false;
    const AVDOVIColorMetadata *m = av_dovi_get_color(metadata);
    // BT.2020 inverse HPE transform, without crosstalk (libplacebo colorspace.c).
    const float rgb[9] = {3.064397f,-2.165961f,.101557f,-.656131f,1.785569f,-.129440f,.017361f,-.047245f,1.029889f};
    for (int i = 0; i < 3; i++) {
        float off = av_q2d(m->ycc_to_rgb_offset[i]);
        if (!isfinite(off) || fabsf(off) > 1) return false;
        out->offset[i] = off;
        for (int j = 0; j < 3; j++) {
            float a = av_q2d(m->ycc_to_rgb_matrix[3*i+j]), b = 0;
            for (int k = 0; k < 3; k++) b += rgb[3*i+k] * av_q2d(m->rgb_to_lms_matrix[3*k+j]);
            if (!isfinite(a) || !isfinite(b) || fabsf(a) > 16 || fabsf(b) > 16) return false;
            out->input[3*j+i] = a;
            out->linear[3*j+i] = b;
        }
    }
    return true;
}

static bool takeSoftwareFrames(Video *v)""")
edit("video.c", "        bool ok = handleSoftwareFrame(v, f, pts_ns);", """        v->transform.used = false;
        if (v->fel_policy.suspended && pts_ns >= v->skip_until_ns) {
            pthread_mutex_lock(&v->lock);
            plz_fel_observe_base(&v->fel_policy, v->clock_ns, pts_ns, SWFRAME_NO_CLOCK);
            pthread_mutex_unlock(&v->lock);
        }
        if (v->map_rpu && (v->dv_profile==5 || pts_ns >= v->skip_until_ns)) {
            pthread_mutex_lock(&v->lock);
            int64_t clock = v->clock_ns;
            pthread_mutex_unlock(&v->lock);
            int decision = plz_fel_decide(&v->fel_policy, v->dv_profile, clock, pts_ns,
                                          v->frame_ns, SWFRAME_NO_CLOCK);
            if (decision == PLZ_FEL_SKIP) {
                // Keep the enhancement timestamp pairing intact while the
                // compatible base picture takes this late frame.
                plz_layers_skip(&v->layers, f);
            } else if (decision == PLZ_FEL_SUSPEND) {
                plz_layers_suspend(&v->layers);
                v->map_rpu = false;
            } else {
                int mode=0;
                if(plzColor(&v->transform,f)) {
                    if(pts_ns>=v->skip_until_ns && f->width==v->width && f->height==v->height) {
                        Slot *slot=waitForSlot(v);
                        if(!slot){av_frame_unref(f);return false;}
                        u64 began=armGetSystemTick();
                        plzWideSlot(slot,v->width,v->height);
                        mode=plz_process_packed(&v->layers,f,v->dv_profile,slot->y,slot->uv,v->width,slot->wide_room);
                        if(mode) {
                            v->preview_wanted=false;
                            slot->plz=v->transform;slot->plz.used=true;slot->plz.residual=mode==1;
                            slot->plz.wide=slot->wide_room;
                            slot->pts_ns=pts_ns;
                            av_frame_unref(f);
                            if(!commitSlot(v,armTicksToNs(armGetSystemTick()-began)/1e6))return false;
                            continue;
                        }
                    } else mode=plz_process_picture(&v->layers,f,v->dv_profile);
                }
                v->transform.used = mode!=0;
                v->transform.residual = mode==1;
                if (!mode && v->dv_profile==5) {
                    av_frame_unref(f);
                    fail(v,"Profile 5 color metadata missing. Select server conversion.");
                    return false;
                }
            }
        }
        bool ok = handleSoftwareFrame(v, f, pts_ns);""")
edit("gfx_gl.c", "static VideoProgram g_video_sdr, g_video_hdr;", """static VideoProgram g_video_sdr, g_video_hdr;
bool plzHdrShaderReady(void) { return g_video_hdr.program != 0; }""")
edit("gfx_gl.c", '    "uniform int hlg;', r'''    "uniform int enhanced, wide;\n"
    "uniform mat3 opponent, linearRGB;\n"
    "uniform int hlg;''')
# Sample the two bytes independently. Linear filtering commutes with
# reconstructing hi + lo/256, including at a carry between adjacent pixels.
edit("gfx_gl.c", r"""    "precision highp float;\n"
    "uniform sampler2D plane_y;""", r"""    "precision highp float;\n"
    "precision highp sampler2D;\n"
    "uniform sampler2D plane_y;""")
edit("gfx_gl.c", r"""    "    vec3 yuv = (vec3(texture(plane_y, uv).r, texture(plane_uv, uv).rg) - offset) * scale;\n"
    "    vec3 rgb = clamp(YUV_2020""", r"""    "    vec2 y = texture(plane_y, uv).rg;\n"
    "    vec4 c = texture(plane_uv, uv);\n"
    "    const vec2 unpack10 = vec2(1.0/256.0, 1.0);\n"
    "    vec3 codes = wide == 1 ? vec3(dot(y,unpack10),dot(c.rg,unpack10),dot(c.ba,unpack10)) : vec3(y.r,c.rg);\n"
    "    vec3 yuv = (codes - offset) * scale;\n"
    "    vec3 rgb = clamp(YUV_2020""")
edit("gfx_gl.c", "    bool resize = f->width != g_video_w || f->height != g_video_h;", """
    static bool previous_wide;
    bool wide = f->plz.wide;
    bool resize = f->width != g_video_w || f->height != g_video_h || previous_wide != wide;
    previous_wide = wide;""")
for plane, internal, external, wide_internal, wide_external in (
        ("y", "GL_R8", "GL_RED", "GL_RG8", "GL_RG"),
        ("uv", "GL_RG8", "GL_RG", "GL_RGBA8", "GL_RGBA")):
    edit("gfx_gl.c", f"0, {internal}, f->width", f"0, wide ? {wide_internal} : {internal}, f->width")
    for height in ("f->height", "f->height, 0") if plane == "y" else ("f->height / 2", "f->height / 2, 0"):
        tail = f"{external}, GL_UNSIGNED_BYTE, f->{plane});"
        edit("gfx_gl.c", f"{height}, {tail}", f"{height}, wide ? {wide_external} : {tail}")
edit("gfx_gl.c", "clamp(YUV_2020 * yuv", "clamp(enhanced == 1 ? opponent * yuv : YUV_2020 * yuv")
edit("gfx_gl.c", "max(TO_709 * nits", "max(TO_709 * (enhanced == 1 ? linearRGB * nits : nits)")
edit("gfx_gl.c", "        HdrParams p = hdrParams(", """        glUniform1i(glGetUniformLocation(vp->program, "enhanced"), frame->plz.used);
        glUniform1i(glGetUniformLocation(vp->program, "wide"), frame->plz.wide);
        if (frame->plz.used) {
            glUniformMatrix3fv(glGetUniformLocation(vp->program, "opponent"), 1, GL_FALSE, frame->plz.input);
            glUniformMatrix3fv(glGetUniformLocation(vp->program, "linearRGB"), 1, GL_FALSE, frame->plz.linear);
        }
        HdrParams p = hdrParams(""")
edit("gfx_gl.c", "    if (frame->full_range) {", """    if (hdr && frame->plz.used) {
        glUniform3f(vp->offset, frame->plz.offset[0]*256/255, frame->plz.offset[1]*256/255, frame->plz.offset[2]*256/255);
        glUniform3f(vp->scale, 255.f/256, 255.f/256, 255.f/256);
    } else if (frame->full_range) {""")

caps = (ROOT / 'console/common/console_caps.hpp').read_text()
pixel_rate = int(re.search(r'kPixelRate\s*=\s*(\d+)ULL', caps).group(1))
# viddec's service-wide pixel limit is separate from the per-decoder fps cap.
# Reject impossible configurations before requesting the 4K work allocation.
edit("video.c", "    Result rc = videoDecoderCreate(", """    if (fps > VIDEO_DECODER_MAX_FRAME_RATE ||
        (fps > 0 && (double)config.width * config.height * fps > PIXEL_RATE.0)) {
        snprintf(error, error_size, "Video exceeds the Switch 2 hardware limit. Select server conversion.");
        return false;
    }
    Result rc = videoDecoderCreate(""".replace("PIXEL_RATE", str(pixel_rate)))
edit("video.c", "    v->width = par->width & ~1;", """    if (par->width < 2 || par->height < 2 || par->width > 4096 || par->height > 2304 ||
        (int64_t)par->width * par->height > 4096LL * 2160) {
        snprintf(error, error_size, "Unsupported frame size. Select server conversion.");
        videoClose(v);
        return NULL;
    }
    v->width = par->width & ~1;""")

prepare(src, Path(sys.argv[2]))
# Keep the default menu pad on player one. Read players 2-4 independently during direct play.
edit("main.c","padConfigureInput(1, HidNpadStyleSet_NpadStandard);","padConfigureInput(4, HidNpadStyleSet_NpadStandard);")
# Ship the same book, controller and motion code used by the Xbox client.
for name in ("novel.h", "midpoint.h", "motion_pool.h", "motion_pacing.h", "soak.h", "picture_timing.h", "game_shelf.h", "game_wire.h", "game_avc.h", "record_ts.h", "record_hls.h", "record_window.h"):
    shutil.copy(ROOT / "console/common" / name, src)
shutil.copy(ROOT / "console/switch2/fel_policy.h", src)
for name in ("extras.h", "extras.c", "game.c", "direct_game.h", "game_library.h", "podcast.c", "podcast.h", "motion_pool.cpp", "record.c", "watch.c"):
    shutil.copy(ROOT / "console/switch2" / name, src)
shutil.copy(ROOT / "ps5/native/motion_weights.hpp", src)
edit("net.h", "    const char *authorization;", "    bool gateway, hls_segment;\n    bool (*interrupted)(void);\n    uint64_t *game_sequence;\n    const char *authorization;")
# Keep the upstream cancel flag for existing requests. The recorder also
# needs to read an atomic stop flag and its deadline while the socket is idle.
edit("net.c", "    const volatile bool *cancel = user;", """    const NetRequest *request = user;
    if (request->interrupted && request->interrupted()) return 1;
    const volatile bool *cancel = request->cancel;""")
edit("net.c", "CURLOPT_XFERINFODATA, (void *)r->cancel", "CURLOPT_XFERINFODATA, (void *)r")
edit("net.c", "    if (r->post_json)\n        headers", """    if (r->gateway)
        { headers = curl_slist_append(headers, "X-Pleazyng-Video: 720p"); headers = curl_slist_append(headers, "X-Pleazyng-Codec: h264"); }
    if (r->post_json)
        headers""")
edit("net.c", "if (unchecked &&", "if (!r->gateway && !r->hls_segment && unchecked &&")
edit("net.c", "CURLOPT_FOLLOWLOCATION, r->post_json ?", "CURLOPT_FOLLOWLOCATION, (r->post_json || r->hls_segment) ?")
edit("net.c", "static void setOptions(", """#include "game_wire.h"
static size_t gameHeader(char *data, size_t one, size_t count, void *user) {
    size_t n = one * count;
    if (n > 17 && (!strncasecmp(data,"X-Frame-Sequence:",17) ||
                   !strncasecmp(data,"X-Audio-Sequence:",17)))
        *(uint64_t*)user = plz_sequence(data+17,n-17);
    return n;
}
static void setOptions(""")
edit("net.c", "    if (r->total_size) {", """    if (r->game_sequence) {
        curl_easy_setopt(curl, CURLOPT_HEADERFUNCTION, gameHeader);
        curl_easy_setopt(curl, CURLOPT_HEADERDATA, r->game_sequence);
    } else if (r->total_size) {""")
for name in ("main.c","app_settings.c"):
    edit(name, '#include "app.h"', '#include "app.h"\n#include "extras.h"')
edit("settings.h","    SETTING_FEL,", "    SETTING_FEL, SETTING_NEURAL, SETTING_BOOKS, SETTING_GAMES, SETTING_RECORDER, SETTING_PANES, SETTING_PODCASTS,")
edit("settings.h","bool fel_auto;","bool fel_auto, neural;")
edit("settings.c",'N_("Dolby Vision FEL"),','N_("Dolby Vision FEL"), N_("Motion smoothing"), N_("Reading room"), N_("Game streaming"), N_("Record live TV"), N_("Multiview and Watch Together"), N_("Audio and podcasts"),')
edit("settings.c","SETTING_THUMBNAILS, SETTING_COUNT","SETTING_THUMBNAILS, SETTING_PODCASTS, SETTING_COUNT")
# Audio-only files need input demuxers as well as the decoders used by video.
edit("mediafile.h",'"mov,matroska,mpegts"','"mov,matroska,mpegts,mp3,ogg,flac,aac,wav"')
edit("audio.c",'"aac,mp3float,mp3,','"aac,mp3float,mp3,pcm_s16le,pcm_s24le,')
edit("../ffmpeg/Dockerfile","--enable-demuxer=mov,matroska,hls,mpegts,webvtt,aac ",
     "--enable-demuxer=mov,matroska,hls,mpegts,webvtt,aac,mp3,ogg,flac,wav ")
edit("../ffmpeg/Dockerfile","--enable-decoder=hevc,h264,vp9,", "--enable-decoder=hevc,h264,vp9,pcm_s16le,pcm_s24le,")
edit("settings.c","SETTING_FEL, SETTING_JF_QUALITY, SETTING_COUNT","SETTING_FEL, SETTING_NEURAL, SETTING_JF_QUALITY, SETTING_BOOKS, SETTING_GAMES, SETTING_RECORDER, SETTING_PANES")
edit("settings.c","c->fel_auto = true;","c->fel_auto = true;\n    c->neural = false;")
edit("settings.c",'else if (isKey(line, length, "fel_auto"))','else if (isKey(line, length, "neural"))\n        c->neural = !strcmp(value, "1");\n    else if (isKey(line, length, "fel_auto"))')
edit("settings.c",'fprintf(f, "fel_auto=', 'fprintf(f, "neural=%d\\n", c->neural);\n    fprintf(f, "fel_auto=')
edit("settings.c","row == SETTING_FEL;", "row == SETTING_FEL || row == SETTING_NEURAL;")
edit("settings.c","case SETTING_FEL: c->","case SETTING_NEURAL: c->neural = !c->neural; break;\n    case SETTING_FEL: c->")
edit("settings.c","case SETTING_FEL: snprintf",'case SETTING_NEURAL: snprintf(out, size, "%s", c->neural ? "Neural (CPU)" : T("Off")); break;\n    case SETTING_FEL: snprintf')
edit("app_settings.c","    case SETTING_LIBRARY:",'''    case SETTING_PODCASTS: plzPodcasts(); break;
    case SETTING_BOOKS: plzShelf(); break;
    case SETTING_GAMES: plzGames(); break;
    case SETTING_RECORDER: plzRecord(); break;
    case SETTING_PANES: appShowMessage(app,"In playback: ZL + ZR adds a pane. ZL + A changes sound. ZL + Y opens Watch Together.",now); break;
    case SETTING_LIBRARY:''')
edit("app_settings.c","        settingStep(&app->config, row, delta);","        settingStep(&app->config, row, delta);\n        plzSetMotion(app->config.neural);")
edit("main.c","    loadSettings(&app, folder, sizeof(folder));","    loadSettings(&app, folder, sizeof(folder));\n    plzSetMotion(app.config.neural);")
edit("main.c","        appUpdatesTick(&app, now);","""        if (!app.player && !app.opening && plzOverlay(pressed,padGetButtons(&pad),&pad)) {
            gfxEnd();continue;
        }
        appUpdatesTick(&app, now);""")
edit("main.c","            bool keep = playerInput(",'''            bool modal=plzWatchInput(app.player,!appPlayingLive(&app) && !app.menu.open && app.app_menu==APP_MENU_NONE,
                                     padGetButtonsDown(&pad),padGetButtons(&pad),now);
            if(modal)plzResetChord();
            else pressed=plzPaneButtons(app.player,pressed,padGetButtonsDown(&pad),padGetButtons(&pad),now);
            bool keep = modal || playerInput(''')
edit("main.c","    if (frame)\n        gfxDrawVideo(frame,",'''    plzMeasure(app->player,now,app->seeks,app->playing_converted,app->config.neural);
    if (plzGrid(app->player,frame,now)) return;
    if (frame)
        gfxDrawVideo(frame,''')
edit("main.c","    app->seeks = 0;", "    app->seeks = 0; plzHdrStartSession(); memset(&plzSoak,0,sizeof(plzSoak)); plzSoak.session=(int64_t)(nowNs()/1000)+1;")
edit("main.c","    // Remember where it was left", "    plzLeaveWatch(); plzReportPanes(app->player); plzClosePanes();\n    // Remember where it was left")
edit("main.c","    uint64_t step_at = nowNs();","    plzExit();\n    uint64_t step_at = nowNs();")
# Per-player frame IDs start at one. Cache identity must include the plane.
edit("gfx_gl.c","static unsigned g_video_id;", "static unsigned g_video_id;\nstatic const uint8_t *g_last_plane;")
edit("gfx_gl.c","g_video_id = f->id;","g_video_id = f->id; g_last_plane = f->y;")
edit("gfx_gl.c","frame->id != g_video_id","frame->y != g_last_plane || frame->id != g_video_id")
edit("video.c",'#include "fel.h"', '''#include "fel.h"
#include "motion_pool.h"
#include "motion_pacing.h"
#include <libavutil/time.h>
static int motionEnabled;
void plzSetMotion(bool enabled) { __atomic_store_n(&motionEnabled,enabled,__ATOMIC_RELAXED); }''')
edit("video.c","    unsigned frame_id;","""    unsigned frame_id;
    uint8_t *motion;
    PlzMotionPool *motion_workers;
    PlzMotionPacer motion_pacer;
    bool tried, between, fresh;
    GfxVideoFrame mid;""")
edit("video.c","    free(v);","    plzMotionFree(v->motion_workers); free(v->motion);\n    free(v);")
edit("video.c","    v->seek_requested = true;", "    v->fresh = v->between = false;\n    plz_motion_reset(&v->motion_pacer);\n    v->seek_requested = true;")
edit("video.c","    int hdr = v->hdr_convert ?",'''    if(taken||previewed) {
        v->fresh=taken;v->between=v->tried=false;
        plz_motion_frame(&v->motion_pacer);
    }
    bool between=v->between;
    int64_t gap=0,start=0; size_t pixels=(size_t)v->width*v->height;
    if (!taken && !previewed && v->fresh && !v->tried && !v->max_threads &&
        !v->motion_pacer.backoff && v->count && !v->hdr && !v->dv_profile && v->width<=3840 &&
        v->height<=2160 && __atomic_load_n(&motionEnabled,__ATOMIC_RELAXED)) {
        Slot *next=&v->slots[v->head];
        gap=plz_motion_window(v->shown.pts_ns,next->pts_ns,media_ns);
        if(gap) {
            v->tried=true;
            start=av_gettime_relative();
            if(!v->motion) {
                v->motion=malloc(pixels*3);
                if(v->motion && pixels>=1920u*1080u)
                    v->motion_workers=plzMotionCreateWith(v->pane?1:3);
            }
            if(v->motion) {
                // The presenter owns shown until its next call. Only snapshot
                // the queue slot that can be recycled on a concurrent seek.
                uint8_t *b=v->motion;
                memcpy(b,next->y,pixels);memcpy(b+pixels,next->uv,pixels/2);
            } else gap=0;
        }
    }
    int hdr = v->hdr_convert ?''')
edit("video.c","    return v->frame_id ? &v->frame : NULL;",'''    if(gap) {
        uint8_t *out=v->motion+pixels*3/2;
        bool ready=plzMotionFrame(v->motion_workers,v->shown.y,v->shown.uv,v->motion,v->motion+pixels,out,v->width,v->height);
        int64_t elapsed=(av_gettime_relative()-start)*1000;
        // A seek can invalidate both pictures while the workers are outside
        // the queue lock. Never publish that pair or penalize the new segment.
        pthread_mutex_lock(&v->lock);
        if(v->fresh && __atomic_load_n(&motionEnabled,__ATOMIC_RELAXED)) {
            if(!plz_motion_complete(&v->motion_pacer,gap,elapsed)) ++v->stats.budget_misses;
            else if(ready) {
                v->mid=v->frame;v->mid.y=out;v->mid.uv=out+pixels;
                v->mid.id=++v->frame_id;v->between=true;
            }
        }
        between=v->between;
        pthread_mutex_unlock(&v->lock);
    }
    if(between)return &v->mid;
    return v->frame_id ? &v->frame : NULL;''')

edit("main.c","                followLoop(&app, now);",'                plzWatchTick(app.player,now,pressed!=0);\n                followLoop(&app, now);')
edit("main.c","        uiDrawNotices(app.notice_views,", "        if(app.player)plzWatchDraw(now);\n        uiDrawNotices(app.notice_views,")

# Count what reached the presenter, excluding previews, stale queue entries
# and skipped midpoints. The standalone JSON never includes source paths.
edit("video.h", "#pragma once", '#pragma once\n#include "picture_timing.h"')
edit("video.h", "    unsigned shown;", """    PlzPictureTiming timing;
    unsigned fel, rpu, ten_bit, base_ten_bit, unmapped_ten_bit, hevc_hw, hevc_sw, tone_mapped, native_hdr, hdr_fallbacks, midpoints, budget_misses;
    unsigned shown;""")
edit("video.c","        v->stats.shown++;","""        v->stats.shown++;
        plz_picture_at(&v->stats.timing, armTicksToNs(armGetSystemTick()) / 1000);
        if (v->fmt->streams[v->stream]->codecpar->codec_id == AV_CODEC_ID_HEVC) {
            if (v->decoder_open) ++v->stats.hevc_hw;
            else ++v->stats.hevc_sw;
        }
        if (v->hdr != HDR_NONE && plzHdrActive()) ++v->stats.native_hdr;
        else {
            if (v->stats.native_hdr) ++v->stats.hdr_fallbacks;
            if (v->hdr_convert && v->hdr != HDR_NONE && plzHdrShaderReady()) ++v->stats.tone_mapped;
        }
        if (v->shown.plz.used) {
            if (v->shown.plz.wide) ++v->stats.ten_bit;
            if (v->shown.plz.residual) ++v->stats.fel;
            else ++v->stats.rpu;
        } else if (v->shown.plz.wide) {
            ++v->stats.base_ten_bit;
            if (!plzHdrActive() && !(v->hdr_convert && plzHdrShaderReady())) ++v->stats.unmapped_ten_bit;
        }""")

edit("video.c","v->mid.id=++v->frame_id;","v->mid.id=++v->frame_id;++v->stats.midpoints;")
edit("video.c","    VideoStats s = v->stats;", """    pthread_mutex_t *lock = (pthread_mutex_t *)&v->lock;
    pthread_mutex_lock(lock);
    VideoStats s = v->stats;""")
edit("video.c","v->copy_total_ms / s.decoded : 0.0;",
     "v->copy_total_ms / s.decoded : 0.0;\n    pthread_mutex_unlock(lock);")
edit("main.c","    VideoStats s = playerStats(app->player);",r'''    VideoStats s = playerStats(app->player);
    char summary[1024];
    if(plz_soak_json(&plzSoak,summary,sizeof(summary),0,error && error[0])) {
        appConfigPath(path, sizeof(path), "last-soak.json");
        FILE *timing=fopen(path,"w");
        if(timing){fputs(summary,timing);fclose(timing);}
    }
    appConfigPath(path, sizeof(path), "last-playback.json");
    FILE *stats_file=fopen(path,"w");
    if(stats_file) {
        // Borrow the active window's display. A format mask describes
        // capabilities only. Never infer an active HDMI transfer from it.
        Vi2Display *display=NULL;
        Vi2DisplayModeCapability modes={0};
        NWindow *window=nwindowGetDefault();
        int queried=window && R_SUCCEEDED(nwindowGetVi2Display(window,&display)) && display &&
            R_SUCCEEDED(vi2QueryDisplayModeCapability(display,&modes));
        fprintf(stats_file,
            "{\"schema\":1,\"platform\":\"switch2\",\"session\":%lld,\"decoded\":%u,\"shown\":%u,"
            "\"dropped\":%u,\"fel\":%u,\"rpuOnly\":%u,\"tenBit\":%u,\"baseTenBit\":%u,\"midpoints\":%u,"
            "\"hevcHardware\":%u,\"hevcSoftware\":%u,\"toneMapped\":%u,"
            "\"unmappedTenBit\":%u,\"nativeHdr\":%u,\"hdrFallbacks\":%u,\"hdrSwaps\":%u,\"hdrSwapFailures\":%u,\"displayQueried\":%d,\"hdrFormats\":%u,"
            "\"midpointMisses\":%u,\"seeks\":%u,\"rebuffers\":%u,\"serverConverted\":%d,"
            "\"elapsedMs\":%llu,\"error\":%d}\n",
            (long long)plzSoak.session,s.decoded,s.shown,s.dropped,s.fel,s.rpu,s.ten_bit,s.base_ten_bit,s.midpoints,
            s.hevc_hw,s.hevc_sw,s.tone_mapped,s.unmapped_ten_bit,s.native_hdr,s.hdr_fallbacks,
            plzHdrSwaps(),plzHdrSwapFailures(),queried,queried?(unsigned)(modes.hdr_output_formats&3):0,s.budget_misses,
            app->seeks,playerRebuffers(app->player),!!app->playing_converted,
            (unsigned long long)((nowNs()-app->started)/1000000),!!(error && error[0]));
        fclose(stats_file);
    }''')

prepare_sessions(src, edit)
prepare_panes(src, edit)
prepare_gl(src, edit)
prepare_hdr(src, edit, tree)
prepare_hevc(src, edit)
