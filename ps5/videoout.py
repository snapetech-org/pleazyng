# SPDX-License-Identifier: GPL-3.0-or-later
"""Bind the embedded renderer to VideoOut completion, including late flips."""


def wire_videoout(app, replace):
    runtime = app / "media/src/evo_agc_runtime.c"
    loop = app / "core/src/Application.cpp"
    # Preserve fixed RGB8 timing for the external transmitter only while
    # explicitly armed. Do not change any persisted HDR preferences.
    replace(loop, "const int want = (isPlayer && setting_on && (trc == 16 || trc == 18))",
            "const int want = (isPlayer && setting_on && !pleazyng_dv_bridge_active() && (trc == 16 || trc == 18))")
    replace(loop, "const bool rrMatch = rrMode !=", "const bool rrMatch = !pleazyng_dv_bridge_active() && rrMode !=")
    replace(loop, "const bool rrPlayback = !rrMatch &&", "const bool rrPlayback = !pleazyng_dv_bridge_active() && !rrMatch &&")
    replace(loop,"        int uiActive = (frame < 10)", """        // Keep the diagnostic clock running when the normal menu would
        // sleep. Repaint both UI buffers after cancellation or expiry.
        static unsigned barRepaint=0;
        if(pleazyng_dv_bars_active())barRepaint=3;
        const bool barDraw=barRepaint!=0;
        if(barRepaint)--barRepaint;
        int uiActive = barDraw || (frame < 10)""")
    loop.write_text('#include "pleazyng/dv_output.h"\n'+loop.read_text())
    replace(loop, "        if (swap && uiActive) {", """        if(barDraw && !isPlayer){
            evo_agc_runtime_note_draw();
            swap=true;
        }
        if (swap && uiActive) {""")
    # The player retains the whole metadata object with the source frame.
    # Its GPU uniform block ends before the CPU-only correlation token.
    replace(app / "media/include/evo_dovi.h", "} evo_dovi_params;",
            "    uint64_t plz_probe_token; /* CPU only */\n"
            "    int plz_reconstructed; /* source picture used a FEL residual */\n"
            "    int plz_fel_profile7; /* source picture belongs to Profile 7 */\n"
            "    int plz_base_trc; /* nonzero only for a compatible, unmodified base */\n"
            "    uint64_t plz_fel_session; /* CPU-only foreground playback generation */\n"
            "    uint64_t plz_fel_picture; /* CPU-only decoded picture identity */\n} evo_dovi_params;")
    # Publish and read the timing and CPU-only ticket under the same lock.
    # Otherwise a second frame can replace display_pts_us after the snapshot.
    header = app / "pp/include/pp_playback.h"
    playback = app / "pp/src/pp_playback.c"
    replace(header, '#include "pp_frame.h"', '#include "pp_frame.h"\n#include "../../media/include/evo_dovi.h"')
    replace(header, "    uint32_t gl_dovi_size;", """    uint32_t gl_dovi_size;
    evo_dovi_params plz_published;""")
    replace(header, "} pp_video_frame;", """    int64_t plz_pts_us;
    evo_dovi_params plz_metadata;
} pp_video_frame;""")
    replace(playback, """    pb->gl_dovi = src->dovi;
    pb->gl_dovi_size = src->dovi ? src->dovi_size : 0;""", """    pb->gl_dovi = NULL;
    pb->gl_dovi_size = 0;
    if(src->dovi && src->dovi_size==sizeof(pb->plz_published)){
        memcpy(&pb->plz_published,src->dovi,sizeof(pb->plz_published));
        pb->gl_dovi=&pb->plz_published;
        pb->gl_dovi_size=sizeof(pb->plz_published);
    }""")
    replace(playback, """    if (pb->lock)
        pthread_mutex_unlock(mtx(pb));
    return got;""", """    if(got){
        f->plz_pts_us=pb->display_pts_us;
        if(f->dovi){
            memcpy(&f->plz_metadata,f->dovi,sizeof(f->plz_metadata));
            f->dovi=&f->plz_metadata;
        }
    }
    if (pb->lock)
        pthread_mutex_unlock(mtx(pb));
    return got;""")
    replace(loop, "            pp_video_frame f;", """            // Run on the render thread even while waiting for the first
            // decoded frame. No HDMI signalling occurs until selection.
            if(pleazyng_dv_bridge_active())pleazyng_dv_prepare_surfaces();
            pp_video_frame f;""")
    replace(loop, "int64_t current_pts = g_pp_pb.display_pts_us;",
            "int64_t current_pts = have ? f.plz_pts_us : INT64_MIN;")
    text = runtime.read_text()
    if text.count("sizeof(evo_dovi_params)") != 3:
        raise ValueError("Check VideoOut Dolby uniform uploads")
    runtime.write_text(text.replace("sizeof(evo_dovi_params)", "offsetof(evo_dovi_params,plz_probe_token)"))
    replace(runtime, "static evo_agc_device_t g_agc_dev = {0};", """static evo_agc_device_t g_agc_dev = {0};
#include "pleazyng/videoout.h"
#include "pleazyng/videoout_link.h"
#include <pthread.h>
static plz_videoout plz_vo;
static uint64_t plz_frame_probe;
static unsigned plz_frame_fel;
static uint64_t plz_frame_fel_session;
static uint64_t plz_frame_fel_picture;
static pthread_mutex_t plz_fel_mutex=PTHREAD_MUTEX_INITIALIZER;
static int plz_bar_pending,plz_bridge_pending;
static void plz_surface_retired(void);
// Select the transfer before deriving HDR state or applying a static peak.
// The reshaped result is PQ, but a compatible P8 base can also be SDR or HLG.
static int plz_dv_base_fallback(int trc,int ten,const void **raw){
    const evo_dovi_params *p=*raw;
    if(!p || !p->plz_base_trc || p->lohi[2][3]!=EVO_DOVI_KIND_RESHAPE)return trc;
    int hdr=g_agc_dev.is_hdr && !g_agc_dev.current_layer_target;
    if(ten && g_agc_dev.pipelines[EVO_AGC_PIPE_VIDEO_DOVI].valid &&
       (!hdr || g_agc_dev.pipelines[EVO_AGC_PIPE_VIDEO_DOVI_PQ].valid))return trc;
    *raw=NULL;
    return p->plz_base_trc;
}
plz_flip_stats pleazyng_flip_stats(void){
    // Export one coherent counter snapshot while the presenter is active.
    pthread_mutex_lock(&plz_fel_mutex);
    plz_flip_stats stats={plz_vo.submitted,plz_vo.retired,plz_vo.rejected,
        plz_vo.timeouts,plz_vo.late,plz_vo.fenceTimeouts};
    pthread_mutex_unlock(&plz_fel_mutex);
    return stats;
}
uint64_t pleazyng_fel_session_begin(void){
    pthread_mutex_lock(&plz_fel_mutex);
    uint64_t session=plz_fel_session_begin(&plz_vo);
    pthread_mutex_unlock(&plz_fel_mutex);
    return session;
}
unsigned pleazyng_fel_count(int reconstructed){
    pthread_mutex_lock(&plz_fel_mutex);
    unsigned count=reconstructed?plz_vo.felReconstructed:plz_vo.felBase;
    pthread_mutex_unlock(&plz_fel_mutex);
    return count;
}""")
    replace(runtime, "    g_agc_dev.flip_arg = 1;", """    g_agc_dev.flip_arg = 1;
    pthread_mutex_lock(&plz_fel_mutex);
    uint64_t felSession=plz_vo.session,lastFelPicture=plz_vo.lastFelPicture;
    unsigned felReconstructed=plz_vo.felReconstructed,felBase=plz_vo.felBase,lastFelClass=plz_vo.lastFelClass;
    plz_vo=(plz_videoout){0};
    plz_vo.session=felSession;plz_vo.lastFelPicture=lastFelPicture;
    plz_vo.felReconstructed=felReconstructed;plz_vo.felBase=felBase;plz_vo.lastFelClass=lastFelClass;
    pthread_mutex_unlock(&plz_fel_mutex);
    plz_link=(plz_link_report){0};
    pleazyng_dv_set_tilemap(PS5_tilemap);
    plz_frame_probe=0;plz_frame_fel=PLZ_FEL_FRAME_NONE;
    plz_frame_fel_session=plz_frame_fel_picture=0;
    plz_bar_pending=plz_bridge_pending=0;""")
    replace(runtime, "static void agc_wait_gpu_idle(unsigned timeout_ms)", """// Query only the port owned by this player. A timeout cannot authorize
// reusing the buffer still on the panel, including during a mode change.
static int plz_poll_flip(void){
    if(!plz_vo.marker)return 1;
    uint64_t status[16]={0};
    int rc=sceVideoOutGetFlipStatus(g_agc_dev.video_handle,status);
    uint64_t token=plz_vo.probe;
    pthread_mutex_lock(&plz_fel_mutex);
    int retired=plz_flip_retire(&plz_vo,rc,status[3]);
    pthread_mutex_unlock(&plz_fel_mutex);
    if(!retired)return 0;
    plz_surface_retired();
    if(plz_bar_pending){
        plz_output_sample after=plz_begin_link_read();
        pleazyng_dv_bars_retire(status[3],&after,plz_read_matched_edid);
        plz_bar_pending=0;
    }
    if(plz_bridge_pending){
        plz_output_sample after=plz_begin_link_read();
        pleazyng_dv_bridge_retire(status[3],&after,plz_read_matched_edid);
        plz_bridge_pending=0;
        token=0;
    }
    plz_output_retired(token,status[3],plz_vo.pts);
    agc_mode_switch_presented();
    return 1;
}
static void plz_write_analyzer_frame(const uint32_t *tiled,size_t bytes){
    int index=g_agc_dev.active_backbuffer;
    stream_copy_rows(g_agc_dev.scanout_buffers[index],bytes,(const uint8_t*)tiled,bytes,bytes,1);
    // A paused frame or a failed submission must never reuse the diagnostic
    // contents as a cached movie frame. Force a redraw on reuse of this slot.
    g_agc_dev.video_pts[index]=INT64_MIN;
    g_agc_dev.ui_dirty[index]=1;
}
#include "pleazyng/dv_surfaces.h"
static void plz_prime_video(uint32_t *dst,const uint32_t *src,size_t bytes){
    stream_copy_rows((uint8_t*)dst,bytes,(const uint8_t*)src,bytes,bytes,1);
}
void pleazyng_dv_prepare_surfaces(void){
    if(plz_vo.marker || plz_surface.pending || pleazyng_dv_direct_requested()!=PLZ_DV_DIRECT_NEW)return;
    plz_update_surfaces();
    if(plz_surface.registered)pleazyng_dv_prime_surface(plz_prime_video);
}
static int plz_submit_video_flip(void){
    if(plz_vo.marker || !g_agc_dev.flip_arg)return -1;
    plz_refresh_owner();
    plz_update_surfaces();
    int index=g_agc_dev.active_backbuffer;
    const int64_t pts=g_agc_dev.video_pts[index];
    // The GPU fence has completed. The menu's timed bench test and
    // the analyzer's decoded samples are mutually exclusive.
    if(pleazyng_dv_bars_active()){
        plz_output_sample mode=plz_begin_link_read();
        int available=!plz_frame_probe && !g_agc_dev.is_player_mode && g_agc_dev.initialized &&
            !g_agc_dev.is_hdr && g_agc_dev.scanout_buffers[index];
        plz_bar_pending=pleazyng_dv_bars_copy(g_agc_dev.flip_arg,&mode,g_agc_dev.width,g_agc_dev.height,
            scanout_tiled_bytes(),plz_read_matched_edid,available?plz_write_analyzer_frame:NULL);
    }
    const int bridgeActive=pleazyng_dv_bridge_active();
    if(plz_frame_probe || bridgeActive)plz_before=plz_begin_link_read();
    if(bridgeActive){
        int available=g_agc_dev.initialized && !g_agc_dev.is_hdr && g_agc_dev.scanout_buffers[index];
        plz_bridge_pending=pleazyng_dv_bridge_copy(g_agc_dev.flip_arg,plz_frame_probe,pts,&plz_before,
            g_agc_dev.is_player_mode,g_agc_dev.width,g_agc_dev.height,scanout_tiled_bytes(),
            plz_read_matched_edid,available?plz_select_surface:NULL);
    }else if(plz_frame_probe){
        int available=g_agc_dev.initialized && !g_agc_dev.is_hdr && g_agc_dev.scanout_buffers[index];
        pleazyng_dv_wire_copy(plz_frame_probe,pts,&plz_before,g_agc_dev.width,g_agc_dev.height,
            scanout_tiled_bytes(),plz_read_matched_edid,available?plz_write_analyzer_frame:NULL);
    }
    if(plz_surface.candidate)index=plz_surface.candidate;
    int rc=sceVideoOutSubmitFlip(g_agc_dev.video_handle,index,1,(int64_t)g_agc_dev.flip_arg);
    if(rc && plz_surface.candidate)pleazyng_dv_direct_flip(0);
    if(!rc){
        plz_surface.pending=plz_surface.candidate;
        pthread_mutex_lock(&plz_fel_mutex);
        plz_flip_sent(&plz_vo,(uint64_t)g_agc_dev.flip_arg,plz_frame_probe,pts,
                      plz_frame_fel,plz_frame_fel_session,plz_frame_fel_picture);
        pthread_mutex_unlock(&plz_fel_mutex);
        plz_frame_probe=0;
        plz_frame_fel=PLZ_FEL_FRAME_NONE;
        plz_frame_fel_session=plz_frame_fel_picture=0;
    }
    return rc;
}
static void plz_drop_frame(void){
    if(plz_bridge_pending){
        pleazyng_dv_bridge_retire(0,NULL,NULL);
        plz_bridge_pending=0;
    }
    if(plz_bar_pending || pleazyng_dv_bars_active()){
        pleazyng_dv_bars_retire(0,NULL,NULL);
        plz_bar_pending=0;
    }
    if(plz_frame_probe)pleazyng_dv_revoke(plz_frame_probe);
    plz_frame_probe=0;
    plz_frame_fel=PLZ_FEL_FRAME_NONE;
    plz_frame_fel_session=plz_frame_fel_picture=0;
    g_agc_dev.frame_active=0;
    g_agc_dev.ui_dirty[g_agc_dev.active_backbuffer]=1;
    g_agc_dev.video_pts[g_agc_dev.active_backbuffer]=INT64_MIN;
}
static void agc_wait_gpu_idle(unsigned timeout_ms)""")
    replace(runtime, 'waited >= timeout_ms ? "STILL BUSY - releasing anyway"', 'waited >= timeout_ms ? "STILL BUSY"')
    replace(runtime, """        g_agc_dev.fence_expect[slot] = 0;
    }
    if (!waited_any)""", """        if(waited<timeout_ms)g_agc_dev.fence_expect[slot]=0;
    }
    if (!waited_any)""")
    replace(runtime, "    /* Diagnostic trace for the first dozen frames only", """    if(!plz_poll_flip())return;
    plz_frame_probe=0;
    plz_frame_fel=PLZ_FEL_FRAME_NONE;
    plz_frame_fel_session=plz_frame_fel_picture=0;
    /* Diagnostic trace for the first dozen frames only""")
    replace(runtime, "        } else if (tracing) {\n            evo_boot_log(\"agc frame_begin", """            return;
        } else if (tracing) {
            evo_boot_log("agc frame_begin""")
    replace(runtime, "    /* Initialize DCB writer for this slot */", """    if(ring_rc!=EVO_AGC_TRANSIENT_OK)return;
    /* Initialize DCB writer for this slot */""")
    replace(runtime, '        printf(EVO_AGC_LOG_PREFIX "sceAgcDriverSubmitDcb failed: %d\\n", submit_rc);',
            '''        printf(EVO_AGC_LOG_PREFIX "sceAgcDriverSubmitDcb failed: %d\\n", submit_rc);
        // A declined command buffer cannot write its fence.
        g_agc_dev.fence_expect[slot]=0;
        ++plz_vo.rejected;
        plz_drop_frame();
        return;''')
    text = runtime.read_text()
    a = text.index("            int32_t fliprc = sceVideoOutSubmitFlip")
    b = text.index("            g_agc_dev.fence_expect[slot] = 0;", a)
    replace(runtime, text[a:b], """            if(waits>=500000u/step_us){
                // Keep both slot and fence until frame_begin observes completion.
                ++plz_vo.fenceTimeouts;
                plz_drop_frame();
                return;
            }
            int32_t fliprc = plz_submit_video_flip();
""")
    text = runtime.read_text()
    a = text.index("             * Bounded so a stalled display")
    b = text.index("            /* Frame 40:", a)
    replace(runtime, text[a:b], """             * A late flip remains pending. Poll it on the next frame_begin.
             */
            if(fliprc!=0){
                ++plz_vo.rejected;
                plz_drop_frame();
                return;
            }
            unsigned fwaits=0;
            while(!plz_poll_flip() && fwaits<120u){
                sceVideoOutWaitVblank(g_agc_dev.video_handle);
                ++fwaits;
            }
            g_agc_dev.flip_waits+=fwaits;
            if(plz_vo.marker){
                pthread_mutex_lock(&plz_fel_mutex);
                plz_flip_timeout(&plz_vo);
                pthread_mutex_unlock(&plz_fel_mutex);
                if(plz_bridge_pending){
                    pleazyng_dv_bridge_retire(0,NULL,NULL);
                    plz_bridge_pending=0;
                }
                if(plz_bar_pending){
                    pleazyng_dv_bars_retire(0,NULL,NULL);
                    plz_bar_pending=0;
                }
                ++g_agc_dev.flip_timeouts;
            }

""")
    replace(runtime, "        sceVideoOutClose(g_agc_dev.video_handle);",
            "        pleazyng_dv_close_videoout();\n        sceVideoOutClose(g_agc_dev.video_handle);\n        plz_surface_closed();")
    front = "const uint32_t *src = (const uint32_t *)g_agc_dev.scanout_buffers[front];"
    if runtime.read_text().count(front) != 2:
        raise ValueError("Check VideoOut readback paths")
    runtime.write_text(runtime.read_text().replace(front, "const uint32_t *src = plz_displayed_surface(front);"))
    # On playback entry the front buffer may still be scanned out. Clear
    # each buffer only on its own next frame_begin, as for HDR changes.
    text = runtime.read_text()
    a = text.index("        /* Clear both scanout buffers once upon entering player mode")
    b = text.index("        memset(g_agc_dev.stage_cache", a)
    replace(runtime, text[a:b], """        g_agc_dev.ui_dirty[0]=g_agc_dev.ui_dirty[1]=1;
        g_agc_dev.video_pts[0]=g_agc_dev.video_pts[1]=INT64_MIN;
""")
    text = runtime.read_text()
    if text.count("    agc_wait_gpu_idle(200);") != 2:
        raise ValueError("Check HDR and refresh-rate drains")
    runtime.write_text(text.replace("    agc_wait_gpu_idle(200);", """    if(g_agc_dev.frame_active || !plz_poll_flip() || !pleazyng_dv_allow_modeset())return -1;
    agc_wait_gpu_idle(200);
    for(int i=0;i<EVO_AGC_FRAME_SLOTS;i++)if(g_agc_dev.fence_expect[i])return -1;"""))
    replace(runtime, "    evo_agc_runtime_frame_begin();\n\n    const uint32_t slot", """    evo_agc_runtime_frame_begin();
    if(!g_agc_dev.frame_active)return -1;
    const uint64_t probe=dovi?((const evo_dovi_params*)dovi)->plz_probe_token:0;
    const evo_dovi_params *metadata=(const evo_dovi_params*)dovi;
    const unsigned fel=metadata && metadata->plz_fel_profile7?
        (metadata->plz_reconstructed?PLZ_FEL_FRAME_RECONSTRUCTED:PLZ_FEL_FRAME_BASE):PLZ_FEL_FRAME_NONE;
    const uint64_t fel_session=fel!=PLZ_FEL_FRAME_NONE?metadata->plz_fel_session:0;
    const uint64_t fel_picture=fel!=PLZ_FEL_FRAME_NONE?metadata->plz_fel_picture:0;
    color_trc=plz_dv_base_fallback(color_trc,ten_bit,&dovi);

    const uint32_t slot""")
    replace(runtime, "const int interp_active = agc_motion_smoothing_plan(",
            "const int interp_active = !pleazyng_dv_bridge_active() && agc_motion_smoothing_plan(")
    replace(runtime, "    evo_agc_runtime_note_video_pts(pts_us);\n    return 0;", """    evo_agc_runtime_note_video_pts(pts_us);
    plz_frame_probe=probe;
    plz_frame_fel=fel;
    plz_frame_fel_session=fel_session;
    plz_frame_fel_picture=fel_picture;
    return 0;""")

    # Keep the requested mode for the existing retry policy. Read the
    # physical refresh back from the port after presentation.
    replace(runtime, "    if (rc == 0) {\n        agc_mode_switch_note(k_vo_rates[rate].name, switch_t0);",
            """    static const unsigned refresh[EVO_VO_RATE_COUNT]={
        [EVO_VO_RATE_23_976]=1,[EVO_VO_RATE_24]=4,[EVO_VO_RATE_50]=2,[EVO_VO_RATE_119_88]=13};
    plz_configured(rc,refresh[rate]);
    if (rc == 0) {
        agc_mode_switch_note(k_vo_rates[rate].name, switch_t0);""")
    replace(runtime, "        g_agc_dev.is_120hz = (rate == EVO_VO_RATE_119_88) ? 1 : 0;",
            "        if(!vrc && vres.refresh_rate)g_agc_dev.is_120hz=vres.refresh_rate==13;")
    # The display can hold the old buffer set across a timing change.
    # Mutating GPU targets while unregister was refused breaks scanout.
    replace(runtime, "    if (new_w > 0 && new_h > 0 && (new_w != g_agc_dev.width || new_h != g_agc_dev.height)) {",
            "    if (!rc && new_w > 0 && new_h > 0 && (new_w != g_agc_dev.width || new_h != g_agc_dev.height)) {")
    replace(runtime, """            sceVideoOutUnregisterBuffers(g_agc_dev.video_handle, 0);
            (void)evo_agc_apply_render_size(g_agc_dev.agc_defaults, new_w, new_h);""",
            """            int unreg=sceVideoOutUnregisterBuffers(g_agc_dev.video_handle,0);
            if(unreg){
                evo_boot_log("agc: keeping registered scanout after unregister rc=%d",unreg);
                evo_boot_log_flush();
                return rc;
            }
            (void)evo_agc_apply_render_size(g_agc_dev.agc_defaults, new_w, new_h);""")
