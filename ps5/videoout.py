# SPDX-License-Identifier: GPL-3.0-or-later
"""Bind the embedded renderer to VideoOut completion, including late flips."""


def wire_videoout(app, replace):
    runtime = app / "media/src/evo_agc_runtime.c"
    # The player retains the whole metadata object with the source frame.
    # Its GPU uniform block ends before the CPU-only correlation token.
    replace(app / "media/include/evo_dovi.h", "} evo_dovi_params;",
            "    uint64_t plz_probe_token; /* CPU only */\n} evo_dovi_params;")
    text = runtime.read_text()
    if text.count("sizeof(evo_dovi_params)") != 3:
        raise ValueError("Check VideoOut Dolby uniform uploads")
    runtime.write_text(text.replace("sizeof(evo_dovi_params)", "offsetof(evo_dovi_params,plz_probe_token)"))
    replace(runtime, "static evo_agc_device_t g_agc_dev = {0};", """static evo_agc_device_t g_agc_dev = {0};
#include "pleazyng/videoout.h"
static plz_videoout plz_vo;
static uint64_t plz_frame_probe;
plz_flip_stats pleazyng_flip_stats(void){
    return (plz_flip_stats){plz_vo.submitted,plz_vo.retired,plz_vo.rejected,
        plz_vo.timeouts,plz_vo.late,plz_vo.fenceTimeouts};
}""")
    replace(runtime, "    g_agc_dev.flip_arg = 1;", """    g_agc_dev.flip_arg = 1;
    plz_vo=(plz_videoout){0};
    pleazyng_dv_set_tilemap(PS5_tilemap);
    plz_frame_probe=0;""")
    replace(runtime, "static void agc_wait_gpu_idle(unsigned timeout_ms)", """// Query only the port owned by this player. A timeout cannot authorize
// reusing the buffer still on the panel, including during a mode change.
static int plz_poll_flip(void){
    if(!plz_vo.marker)return 1;
    uint64_t status[16]={0};
    int rc=sceVideoOutGetFlipStatus(g_agc_dev.video_handle,status);
    if(!plz_flip_retire(&plz_vo,rc,status[3]))return 0;
    agc_mode_switch_presented();
    return 1;
}
static void plz_drop_frame(void){
    if(plz_frame_probe)pleazyng_dv_revoke(plz_frame_probe);
    plz_frame_probe=0;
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
    replace(runtime, "            int32_t fliprc = sceVideoOutSubmitFlip", """            if(waits>=500000u/step_us){
                // Keep both slot and fence until frame_begin observes completion.
                ++plz_vo.fenceTimeouts;
                plz_drop_frame();
                return;
            }
            int32_t fliprc = sceVideoOutSubmitFlip""")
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
            plz_flip_sent(&plz_vo,(uint64_t)g_agc_dev.flip_arg,plz_frame_probe,
                          g_agc_dev.video_pts[g_agc_dev.active_backbuffer]);
            plz_frame_probe=0;
            unsigned fwaits=0;
            while(!plz_poll_flip() && fwaits<120u){
                sceVideoOutWaitVblank(g_agc_dev.video_handle);
                ++fwaits;
            }
            g_agc_dev.flip_waits+=fwaits;
            if(plz_vo.marker){
                plz_flip_timeout(&plz_vo);
                ++g_agc_dev.flip_timeouts;
            }

""")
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
    runtime.write_text(text.replace("    agc_wait_gpu_idle(200);", """    if(g_agc_dev.frame_active || !plz_poll_flip())return -1;
    agc_wait_gpu_idle(200);
    for(int i=0;i<EVO_AGC_FRAME_SLOTS;i++)if(g_agc_dev.fence_expect[i])return -1;"""))
    replace(runtime, "    evo_agc_runtime_frame_begin();\n\n    const uint32_t slot", """    evo_agc_runtime_frame_begin();
    if(!g_agc_dev.frame_active)return -1;
    const uint64_t probe=dovi?((const evo_dovi_params*)dovi)->plz_probe_token:0;

    const uint32_t slot""")
    replace(runtime, "    evo_agc_runtime_note_video_pts(pts_us);\n    return 0;", """    evo_agc_runtime_note_video_pts(pts_us);
    plz_frame_probe=probe;
    return 0;""")
