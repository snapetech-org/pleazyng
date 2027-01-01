"""Install the Pleazyng controller and library into the pinned player."""
from pathlib import Path
import os
import shutil
import re
import sys

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent))


OPENAGC_APP_SOURCE_NAMES = (
    "runtime.c", "capabilities.c", "memory.c", "cb.c", "cb_builders.c",
    "context_state.c", "register_defaults.c", "register_defaults_v0.c",
    "register_defaults_v4.c", "register_defaults_v5.c", "register_defaults_v7.c",
    "register_defaults_v8.c", "register_defaults_v9.c", "register_defaults_v10.c",
    "register_defaults_v11.c", "register_defaults_versions.c", "acb.c", "dcb.c",
    "texture.c", "shader.c", "graphics.c", "game_compat.c", "driver_ops.c",
    "driver_registry.c", "agc_workload_packet.c", "agc_workload_state.c",
    "videoout_generic.c", "driver_prospero.c", "pleazyng_vm_operation_lock.c",
)


def openagc_makefile_fragment():
    sources = " \\\n    ".join(OPENAGC_APP_SOURCE_NAMES)
    return f"""OPENAGC_ROOT := ../../third_party/openagc
OPENAGC_SOURCE_NAMES := {sources}
ifneq ($(wildcard $(OPENAGC_ROOT)/src/runtime.c),)
    OPENAGC_SRCS := $(addprefix $(OPENAGC_ROOT)/src/,$(OPENAGC_SOURCE_NAMES))
    CFLAGS += -DOPENAGC_PROSPERO -DOPENAGC_REQUIRE_ABI -DOPENAGC_PROSPERO_APP -I$(OPENAGC_ROOT)/include
    CXXFLAGS += -DOPENAGC_PROSPERO -DOPENAGC_REQUIRE_ABI -DOPENAGC_PROSPERO_APP -I$(OPENAGC_ROOT)/include
else
    OPENAGC_SRCS :=
endif
C_SRCS := $(PP_SRCS) $(UI_SRCS) $(MEDIA_SRCS) $(ADDON_SRCS) $(OPENAGC_SRCS)"""


def replace(path, needle, replacement):
    data = path.read_text()
    if data.count(needle) != 1:
        raise ValueError(f"Unsupported {path.name} at {needle}")
    path.write_text(data.replace(needle, replacement))


def install_subtitle_editor(app):
    source = app / "media/src/evo_subtitle.c"
    # Keep the stock player's audio and automatic subtitle defaults unless a
    # profile explicitly supplies an ordered set of subtitle languages.
    prefs=app / "media/src/evo_langpref.c"
    replace(prefs, '#include "evo_langpref.h"',
            '#include "evo_langpref.h"\n#define PLZ_SUB_ORDER_IMPLEMENTATION\n#include "pleazyng/subtitle_order.h"')
    replace(prefs, '{ return g_subtitle; }', '{ return plz_first_subtitle(g_subtitle); }')
    replace(prefs, '    if (pref[0]) {', """    if (kind == 's') {
        int rank=plz_rank_language(c);
        if (rank>=0) return rank;
    }
    if (pref[0]) {""")
    replace(source, '    if (rank == 2)\n        score += 100;',
            '    if (rank >= 2)\n        score += 100 + (rank-2)*50;')
    replace(source,'prospero_subtitle_audio_in(want) && rank == 2',
            'prospero_subtitle_audio_in(want) && rank >= 2 && evo_lang_is(language ? language->value : NULL, want)')
    replace(source,'prospero_subtitle_stream_rank(format->streams[best_pgs]) == 2 &&',
            'prospero_subtitle_stream_rank(format->streams[best_pgs]) >= 2 &&')
    replace(source,'prospero_subtitle_stream_rank(format->streams[best_stream]) < 2',
            'prospero_subtitle_stream_rank(format->streams[best_stream]) < prospero_subtitle_stream_rank(format->streams[best_pgs])')
    replace(source,'if (have_pref && evo_lang_is(tag, pref3))',
            "if (have_pref && evo_langpref_rank(tag,'s')>=2)")
    replace(source,'_r = 20;',"_r = 20 + evo_langpref_rank(tag,'s');")
    # A lower-priority embedded language can be replaced by an explicitly
    # preferred online one. Respect manual tracks, forced tracks and sidecars.
    controller=app / "core/src/services/PlaybackController.cpp"
    replace(controller,'    if (embRank >= 2)',"""    if (embRank >= 2 && embRank >= evo_langpref_rank(evo_langpref_subtitle(), 's'))""")
    replace(source, "#define PROSPERO_SUBTITLE_MAX_CUES 2048",
            "#define PROSPERO_SUBTITLE_MAX_CUES 8192\nstatic unsigned plz_subtitle_track;")
    replace(source, "    evo_subsync_cancel();\n    prospero_subtitle_count = 0;",
            "    evo_subsync_cancel();\n    ++plz_subtitle_track;\n    prospero_subtitle_count = 0;")
    replace(source, "    fclose(file);\n\nhave_raw:", """    if (fgetc(file) != EOF || ferror(file)) {
        free(raw);
        raw = NULL;
    }
    fclose(file);

have_raw:""")
    # Parse in a staging buffer. An empty or oversized sidecar must not
    # replace the user's edited track with an incomplete set of lines.
    replace(source, """    prospero_subtitle_count = 0;

    char line[1024];

    while (
        prospero_subtitle_count <
            PROSPERO_SUBTITLE_MAX_CUES &&
        subtitle_text_gets(line, sizeof(line), &src)
    ) {""", """    int count = 0;
    ProsperoSubtitleCue *draft = calloc(PROSPERO_SUBTITLE_MAX_CUES, sizeof(*draft));
    if (!draft) {
        subtitle_text_close(&src);
        return 0;
    }
    char line[1024];
    while (subtitle_text_gets(line, sizeof(line), &src)) {""")
    replace(source, """        ProsperoSubtitleCue *cue =
            &prospero_subtitle_cues[
                prospero_subtitle_count
            ];""", """        if (count >= PROSPERO_SUBTITLE_MAX_CUES) {
            subtitle_text_close(&src);
            free(draft);
            return 0;
        }
        ProsperoSubtitleCue *cue = &draft[count];""")
    replace(source, """            prospero_subtitle_count++;
        }
    }

    subtitle_text_close(&src);

    if (prospero_subtitle_count <= 0) {
        return 0;
    }""", """            ++count;
        }
    }
    subtitle_text_close(&src);
    if (!count) {
        free(draft);
        return 0;
    }
    evo_subsync_cancel();
    memcpy(prospero_subtitle_cues, draft, count * sizeof(*draft));
    free(draft);
    ++plz_subtitle_track;
    prospero_subtitle_count = count;""")
    marker = "int prospero_subtitle_get_cue_count(int is_secondary) {"
    replace(source, marker, """unsigned pleazyng_subtitle_track(void){return plz_subtitle_track;}
int pleazyng_edit_cue(int i,const ProsperoSubtitleCue *cue){
    if(!cue || !pleazyng_external_cue(i))return 0;
    evo_subsync_cancel();
    prospero_subtitle_cues[i]=*cue;
    return 1;
}
int pleazyng_restore_cues(const ProsperoSubtitleCue *cues,int n){
    if(!cues || n<1 || n>PROSPERO_SUBTITLE_MAX_CUES)return 0;
    prospero_subtitle_clear();
    memcpy(prospero_subtitle_cues,cues,n*sizeof(*cues));
    prospero_subtitle_count=n;
    snprintf(prospero_subtitle_external_label,sizeof(prospero_subtitle_external_label),"Saved version");
    prospero_subtitle_requested_stream=-1;
    return prospero_subtitle_select_primary(-1);
}

"""+marker)


def install_pause_audio(app):
    # Use the same output format as the existing soft-underrun branch.
    # Do not consume a grain, change the media clock, or bypass scrub/seek.
    output = app / "media/src/evo_audio_out.c"
    running = "        if (screen == 2 && !player_paused && audio_handle >= 1) {"
    replace(output, running, """        if (screen == 2 && player_paused && audio_handle >= 1) {
            static uint8_t paused_carrier[16384];
            video_rel_at_wait = -1.0;
            video_stuck_iters = 0;
            const int pt = evo_pt_is_active();
            if ((pt && (size_t)evo_pt_grain_bytes() > sizeof(paused_carrier)) ||
                sceAudioOutOutput(audio_handle, pt ? (void *)paused_carrier : (void *)silence) < 0)
                usleep(2000);
            continue;
        }
""" + running)



def install_frame_step(app):
    movie = app / "media/src/evo_playback.c"
    demux = app / "media/src/evo_demux.c"
    controller = app / "core/src/services/PlaybackController.cpp"
    playback = app / "pp/src/pp_playback.c"
    # Keep the frozen frame alive across both seeks. The original decoder
    # pool slot can already be reused during the reverse scan.
    replace(playback, "\n    pb->hold_valid = hold_snapshot(pb);\n    if (pb->lock)",
            "\n    if (!pb->hold_valid) pb->hold_valid = hold_snapshot(pb);\n    if (pb->lock)")
    replace(movie, 'static int present_pp_frame(const pp_frame *pf);',
            '#define PLZ_FRAME_IMPLEMENTATION\n#include "pleazyng/frame_step.h"\nstatic int present_pp_frame(const pp_frame *pf);')
    replace(movie, '    (void)pp_playback_push_frame(&g_pp_pb, (pp_frame *)pf);',
            '    if (step_decode()) step_present(pf);\n    else (void)pp_playback_push_frame(&g_pp_pb, (pp_frame *)pf);')
    replace(movie, '            return 0;\n        }\n\n        int64_t send_pts_us',
            '            if(step_decode()) step_eof();\n            return 0;\n        }\n\n        int64_t send_pts_us')
    replace(movie, 'if (!video_decode_ready || player_paused) return 0;',
            'if (!video_decode_ready || (player_paused && !step_decode())) return 0;')
    replace(movie, 'if (player_paused || video_decode_hold)',
            'if ((player_paused && !step_decode()) || video_decode_hold)')
    replace(movie, '            player_paused ||\n            video_decode_hold ||',
            '            (player_paused && !step_decode()) ||\n            video_decode_hold ||')
    replace(demux, '#include "evo_demux.h"', '#include "evo_demux.h"\n#include "pleazyng/frame_step.h"')
    replace(demux, '    pp_playback_notify_seek_end(\n        &g_pp_pb,',
            '    if (result < 0 && restore_paused >= 2) {\n'
            '        // Keep the paused snapshot instead of exposing flushed decoder planes.\n'
            '        g_pp_pb.stats.seek_failures++;\n        g_pp_pb.seek_discarding = 0;\n'
            '    } else pp_playback_notify_seek_end(\n        &g_pp_pb,')
    replace(demux, '    if (media_duration_sec > 1.0) {',
            '    if (restore_paused < 2 && media_duration_sec > 1.0) {')
    replace(demux, '    if (!restore_paused)\n        pp_playback_resume(&g_pp_pb);',
            '    if (restore_paused >= 2 && !plz_frame_ready(restore_paused,result >= 0))\n'
            '        restore_paused = player_paused;\n'
            '    if (!restore_paused)\n        pp_playback_resume(&g_pp_pb);')
    replace(controller, '#include "evo/services/PlaybackController.hpp"',
            '#include "evo/services/PlaybackController.hpp"\n#include "pleazyng/frame_step.h"')
    for signature in ('void PlaybackController::stopPlayback() {',
                      'void PlaybackController::seekTo(double targetSeconds) {'):
        replace(controller, signature, signature+'\n    plz_frame_cancel();')
    replace(controller, '                player_paused = 0;\n                pp_playback_resume(&g_pp_pb);',
            '                plz_frame_cancel();\n                player_paused = 0;\n                pp_playback_resume(&g_pp_pb);')


def install_tempo(app):
    output = app / "media/src/evo_audio_out.c"
    replace(output, "static void audio_queue_push(int16_t *buf) {",
            '#include "pleazyng/tempo_output.h"\nstatic void audio_queue_push(int16_t *buf) {')
    replace(output, "    memcpy(audio_queue[audio_queue_write], buf,", """    pthread_mutex_lock(&plz_pcm_lock);
    memcpy(audio_queue[audio_queue_write], buf,""")
    replace(output, "    audio_queue_count++;", """    __atomic_fetch_add(&audio_queue_count,1,__ATOMIC_RELEASE);
    pthread_mutex_unlock(&plz_pcm_lock);""")
    replace(output, "                int16_t *cur_buf = audio_queue[audio_queue_read];", """                unsigned epoch;
                int used=plz_audio_pull(&epoch);
                if(!used){sceAudioOutOutput(audio_handle,silence);continue;}
                int16_t *cur_buf=plz_pcm.output;""")
    replace(output, """                audio_samples_played += AUDIO_BLOCK_SAMPLES;
                audio_clock_seconds = (double)audio_samples_played / 48000.0;
                audio_queue_read = (audio_queue_read + 1) % AUDIO_QUEUE_BLOCKS;
                audio_queue_count--;""", "                plz_audio_complete(epoch,used);")
    controller = app / "core/src/services/PlaybackController.cpp"
    demux = app / "media/src/evo_demux.c"
    for source in (demux,controller):
        replace(source, '#include "evo_audio_out.h"', '#include "evo_audio_out.h"\n#include "pleazyng/tempo.h"')
        replace(source, """    audio_queue_count = 0;
    audio_queue_read = 0;
    audio_queue_write = 0;""", "    pleazyng_audio_reset();")
    replace(controller, """                    audio_queue_read = 0;
                    audio_queue_write = 0;
                    audio_queue_count = 0;""", """                    pleazyng_set_speed(100);
                    pleazyng_audio_reset();""")


def tabs(target):
    root=Path(__file__).resolve().parents[1]
    file=root / "lib/navigation/navigation_tabs.dart"
    block=file.read_text().split("const allNavigationTabs = [",1)[1].split("];",1)[0]
    ids=re.findall(r"id:\s*NavigationTabId\.(\w+)",block)
    rail=(root / "lib/ng/tv/shell/ng_rail_entries.dart").read_text()
    entries=rail.split("final entries = <NgRailEntry>[",1)[1].split("return qualifyDuplicateRailLabels(",1)[0]
    # The native drawer has one row per route, matching moreLabel == null.
    # Read local entry IDs at their insertion sites, not at declaration or
    # again in the alternative secondary list used by the More expander.
    prefix,definitions=entries.split("final savedPicks =",1)
    declarations,tail=definitions.split("  entries.addAll([",1)
    declarations="final savedPicks ="+declarations
    for variable in ("savedPicks","connectors"):
        definition=declarations.split(f"final {variable} =",1)[1].split(";",1)[0]
        route=re.search(r"id:\s*'([a-z-]+)'",definition)
        if not route or tail.count("?"+variable)!=1:
            raise ValueError(f"Check TV rail entry {variable}")
        tail=tail.replace("?"+variable,route.group(0))
    entries=prefix+tail
    order=[]
    for tab,action in re.findall(r"tab\(NavigationTabId\.(\w+)|id:\s*'([a-z-]+)'",entries):
        if action in ("now-playing","hidden-libraries","reconnect","more"):continue
        name=tab or action
        if name=="settings":order.append("multiview")
        order.append(name)
    source=(root / "ps5/native/hub.hpp").read_text()
    supported=re.findall(r'if\(id=="([a-zA-Z-]+)"\)\s*(?:add|\{)',source.split("for(string id:pleazyng_tv_tabs){",1)[1])
    if not ids or len(set(ids))!=len(ids) or not set(ids)<=set(order) or sorted(order)!=sorted(supported) or len(order)>16:
        raise ValueError(f"Check TV rail routes: {order}, {supported}, {ids}")
    target.write_text("// Generated from allNavigationTabs and buildNgRailEntries\n#pragma once\n"
                      "inline constexpr const char *pleazyng_tv_tabs[]={"+
                      ",".join('"'+name+'"' for name in order)+"};\n")


def plex_home(app):
    """Query Plex home hubs with the existing per-server auth and XML parser."""
    source=app / "addons/src/provider_plex.c"
    replace(source,"static void plex_sign_out(void) { token[0] = 0;",
            "static void plz_clear_servers(void);\nstatic void plex_sign_out(void) { plz_clear_servers(); token[0] = 0;")
    data=source.read_text()
    if data.count('!strcmp(type, "artist") ? "Music" :')!=2:
        raise ValueError("Check Plex photo library mapping")
    source.write_text(data.replace('!strcmp(type, "artist") ? "Music" :',
        '!strcmp(type, "photo") ? "Photos" : !strcmp(type, "artist") ? "Music" :'))
    replace(source,"    int uri_count;", "    int allow_download;\n    int uri_count;")
    replace(source,"        server->uri_count = ncand;", """        server->allow_download =
            cJSON_IsTrue(cJSON_GetObjectItemCaseSensitive(resource,"owned")) ||
            cJSON_IsTrue(cJSON_GetObjectItemCaseSensitive(resource,"allowSync"));
        server->uri_count = ncand;""")
    replace(source,"static int plex_server_count;","static int plex_server_count;\n#include \"pleazyng/plex_identity.h\"")
    replace(source,"    long index = strtol(p, &end, 10);", """    long index;
    if (*p=='@') {
        end=strchr(p+1,':');
        if(!end)return 0;
        index=plz_server_for_id(p+1,(size_t)(end-p-1));
    } else index=strtol(p,&end,10); /* existing numeric recents */""")
    for fmt,params,values in (
        ("lib:%d:%s","server_index, key",'"lib",server_index,key'),
        ("lib:%d:%s","ctx->server_index, key",'"lib",ctx->server_index,key'),
        ("%s:%d:%s","prefix, server_index, key","prefix,server_index,key"),
        ("video:%d:%s","server_index, key",'"video",server_index,key'),
    ):
        indent=" "* (17 if params.startswith("ctx->") else 21)
        old='snprintf(it->id, sizeof it->id,\n'+indent+'"'+fmt+'", '+params+');'
        fail="continue;" if params.startswith("ctx->") else "{p=tag_end+1;continue;}"
        replace(source,old,"if(!plz_media_id(it->id,sizeof it->id,"+values+"))"+fail)
    # Tracks carry their own provider IDs. Album and artist directories
    # still use the ordinary Plex metadata children endpoint.
    replace(source,'                   !memcmp(tag, "<Video", 6)) {',
            '                   (!memcmp(tag, "<Video", 6) || !memcmp(tag, "<Track", 6))) {')
    replace(source,'if(!plz_media_id(it->id,sizeof it->id,"video",server_index,key))',
            'if(!plz_media_id(it->id,sizeof it->id,tag[1]==\'T\'?"track":"video",server_index,key))')
    replace(source,'            it->kind = EVO_MEDIA_VIDEO;\n            it->is_folder = 0;', """            it->kind = tag[1]=='T'?EVO_MEDIA_AUDIO:EVO_MEDIA_VIDEO;
            if(it->kind==EVO_MEDIA_AUDIO){
                char artist[128]={0},album[128]={0};
                plex_xml_attribute(tag+prefix_len,tag_end,"grandparentTitle",artist,sizeof artist);
                plex_xml_attribute(tag+prefix_len,tag_end,"parentTitle",album,sizeof album);
                if(!*artist)plex_xml_attribute(tag+prefix_len,tag_end,"originalTitle",artist,sizeof artist);
                snprintf(it->subtitle,sizeof it->subtitle,"%s%s%s",artist,*artist && *album?" · ":"",album);
            }
            it->is_folder = 0;""")
    data=source.read_text()
    needle='plex_parse_media_id(item_id, "video:",'
    if data.count(needle)!=2:raise ValueError("Review Plex playback and timeline")
    source.write_text(data.replace(needle,'plz_plex_playable(item_id,'))
    replace(source,'if (plex_parse_media_id(id, "video:", server_index, key, cap))',
            'if (plz_plex_playable(id, server_index, key, cap))')
    # Discovery may have reordered the servers while a request was in flight.
    # Re-bind callbacks by server identity, dropping replies for removed servers.
    data=source.read_text()
    field="    int server_index;\n"
    assignment="    ctx->server_index = server_index;\n"
    if data.count(field)!=3 or data.count(assignment)!=4:
        raise ValueError("Review Plex callback contexts")
    data=data.replace(field,field+"    char plz_host[160];\n")
    data=data.replace(assignment,assignment+'    snprintf(ctx->plz_host,sizeof ctx->plz_host,"%s",plex_servers[server_index].id);\n')
    source.write_text(data)
    for name,kind,params in (("libraries","catalog","0,NULL,0,0"),("media_items","catalog","0,NULL,0,0"),
                             ("resolve","resolve","0,NULL,0"),("panel_details","panel","0,NULL,0")):
        data=source.read_text()
        start=data.index("static void plex_on_"+name+"(")
        end=data.index(" *)ud;",start)+len(" *)ud;")
        marker=data[start:end]
        if "plex_"+kind+"_ctx_t *ctx" not in marker:raise ValueError("Check Plex "+name)
        replace(source,marker,marker+"""
    if(!ctx)return;
    ctx->server_index=plz_server_for_id(ctx->plz_host,strlen(ctx->plz_host));
    if(ctx->server_index<0){
        if(ctx->cb)ctx->cb("""+params+""",ctx->ud);
        free(ctx);return;
    }""")
    replace(source,"    plex_server_count = 0;\n    memset(plex_servers, 0, sizeof plex_servers);",
            """    if(!plex_signed_in()){ctx->cb(0,NULL,0,0,ctx->ud);cJSON_Delete(root);free(ctx);return;}
    plz_clear_servers();""")
    replace(source,".resolve = plex_resolve,", ".resolve = plz_plex_resolve,")
    # The library/identity requests use JSON, but the media and direct-play
    # parsers in this revision both consume XML. Specify it per request.
    for tail in ("auth_header,\n        start_header", 'auth_header\n    };\n\n    EVO_LOGI("plex", "playback: resolving'):
        replace(source,"        PLEX_ACCEPT,\n        "+tail,'        "Accept: application/xml",\n        '+tail)
    replace(source,'    snprintf(url, sizeof url, "%s%s", server->uri, path);',"""    int length=snprintf(url,sizeof url,"%s%s",server->uri,path);
    if(length<0 || (size_t)length>=sizeof url){free(ctx);return -1;}""")
    replace(source,'    char url[1200];\n    int length=snprintf', '    char url[2200];\n    int length=snprintf')
    replace(source,'static void plex_on_resolve(int ok, int status,',
            '#include "pleazyng/plex_catalog.h"\nstatic void plex_on_resolve(int ok, int status,')
    replace(source,'(evo_stream_choice_t *)calloc(1, sizeof *choice);',
            '(evo_stream_choice_t *)calloc(PLZ_PLEX_EDITIONS, sizeof *choice);')
    replace(source,'resolved = plex_resolve_xml(body, len,','resolved = plz_plex_editions(body, len,')
    replace(source,'ctx->cb(resolved, resolved ? choice : NULL,\n                resolved ? 1 : 0, ctx->ud);',
            'ctx->cb(resolved > 0, resolved ? choice : NULL, resolved, ctx->ud);')
    replace(source,'.list_catalog = plex_list_catalog,',
            '.list_catalog = plz_plex_browse, .search = plz_plex_search, .item_action = plz_plex_watch,')
    replace(source,'.caps = EVO_PROVIDER_CAP_AUTH | EVO_PROVIDER_CAP_CATALOG |',
            '.caps = EVO_PROVIDER_CAP_AUTH | EVO_PROVIDER_CAP_CATALOG | EVO_PROVIDER_CAP_SEARCH |')
    replace(source,'        int index = plex_server_index(parent_id);',"""        if (!strncmp(parent_id, "sim:", 4)) {
            int server;
            char key[64], path[128];
            if (!plex_parse_media_id(parent_id+4,"video:",&server,key,sizeof key) &&
                !plex_parse_media_id(parent_id+4,"show:",&server,key,sizeof key)) return -1;
            snprintf(path,sizeof path,"/hubs/metadata/%s/related",key);
            return plex_request_media(server,path,page,cb,ud);
        }
        if (!strncmp(parent_id, "plz:", 4)) {
            static const struct { const char *prefix, *path; } homes[] = {
                {"plz:resume:", "/hubs?identifier=home.continue&count=24"},
                {"plz:nextup:", "/hubs?identifier=home.ondeck&count=24"},
                {"plz:latest:", "/library/recentlyAdded"}
            };
            for (size_t i=0; i<sizeof homes/sizeof homes[0]; ++i) {
                size_t length=strlen(homes[i].prefix);
                if (strncmp(parent_id, homes[i].prefix, length)) continue;
                int server=plex_server_index(parent_id+length);
                if (server < 0 || page) return -1;
                return plex_request_media(server, homes[i].path, 0, cb, ud);
            }
            return -1;
        }
        int index = plex_server_index(parent_id);""")
    replace(source, "static int plex_parse_xml_media(", '#include "pleazyng/plex_poster.h"\nstatic int plex_parse_xml_media(')
    replace(source,'        plex_set_media_artwork(it, server_index, thumb, art);',"""        char views[32]={0};
        plex_xml_attribute(tag + prefix_len, tag_end, "summary", it->overview, sizeof it->overview);
        plex_xml_attribute(tag + prefix_len, tag_end, "viewCount", views, sizeof views);
        char plz_leaf_total_text[32]={0}, plz_viewed_leaf_text[32]={0};
        plex_xml_attribute(tag + prefix_len, tag_end, "leafCount", plz_leaf_total_text, sizeof plz_leaf_total_text);
        plex_xml_attribute(tag + prefix_len, tag_end, "viewedLeafCount", plz_viewed_leaf_text, sizeof plz_viewed_leaf_text);
        long long plz_leaf_total=strtoll(plz_leaf_total_text,NULL,10);
        it->played = plz_leaf_total>0 && plz_viewed_leaf_text[0] ? strtoll(plz_viewed_leaf_text,NULL,10)>=plz_leaf_total : strtoll(views,NULL,10)>0;
        if(plz_leaf_total>0 && plz_leaf_total<=2147483647 && *plz_viewed_leaf_text &&
           !plz_viewed_leaf_text[strspn(plz_viewed_leaf_text,"0123456789")]){
            long long viewed=strtoll(plz_viewed_leaf_text,NULL,10);
            if(viewed<plz_leaf_total)it->plz_remaining=(int)(plz_leaf_total-viewed);
        }
        plz_plex_poster(it,tag_end,end);
        plex_set_media_artwork(it, server_index, thumb, art);""")


def integrate(app):
    ui = app.parents[1] / "third_party/ps5-homebrew-ui"
    replace(ui / "src/ui/fonts.hpp",
            "    FontRef semibold; // Inter SemiBold: titles, labels, buttons",
            "    FontRef semibold; // Inter SemiBold: titles, labels, buttons\n"
            "    FontRef bold;     // Inter Bold: heavy product headings")
    kit = app / "ui_kit/src/evo_hui_app.cpp"
    replace(kit, "hui::gfx::Font font_regular, font_semibold, font_display, font_mono;",
            "hui::gfx::Font font_regular, font_semibold, font_bold, font_display, font_mono;")
    replace(kit,
            '!load_font("hui/fonts/inter-semibold.huifont", &font_semibold, &fonts.semibold) ||',
            '!load_font("hui/fonts/inter-semibold.huifont", &font_semibold, &fonts.semibold) ||\n'
            '            !load_font("hui/fonts/inter-bold.huifont", &font_bold, &fonts.bold) ||')
    font_set = "{&font_regular, &font_semibold, &font_display, &font_mono}"
    kit_source = kit.read_text()
    if kit_source.count(font_set) != 2:
        raise ValueError("Unsupported PS5 UI font fallback setup")
    kit.write_text(kit_source.replace(
        font_set, "{&font_regular, &font_semibold, &font_bold, &font_display, &font_mono}"))
    install_pause_audio(app)
    install_tempo(app)
    install_frame_step(app)
    # Patch only the extracted build tree, keeping the pinned archive intact.
    script = app.parents[1] / "scripts/build-ffmpeg.sh"
    anchor = 'need_file "${SRC_DIR}/configure" "FFmpeg source tree looks wrong."'
    lengths = (Path(__file__).parent / "dv_lengths.py").read_text()
    replace(script, anchor, anchor + "\npython3 - \"${SRC_DIR}\" <<'PLZ_DM'\n" + lengths + "PLZ_DM\n")
    plex_home(app)
    if __package__:
        from .connectors import wire
    else:
        from connectors import wire
    wire(app, replace)
    # Ask the server for its source image, including the backdrop. The TV
    # renderer fits artwork to its final bounds after decoding it.
    images=app / "addons/src/addon_emby.c"
    source=images.read_text()
    source,n=re.subn(r'(/Images/(?:Primary|Backdrop|Thumb|Logo))\?max(?:Height|Width)=\d+(?:&quality=\d+&format=jpg)?',r'\1',source)
    if n!=8:raise ValueError("Check native Emby/Jellyfin image routes")
    images.write_text(source)
    shutil.copytree(Path(__file__).parent / "native", app / "include/pleazyng")
    clients=["#pragma once"]
    for service in ("trakt","simkl","mal","mdblist"):
        key=f"PLEAZYNG_{service.upper()}_CLIENT_ID"
        client=os.environ.get(key,"").strip()
        if client and not re.fullmatch(r"[A-Za-z0-9_-]{1,128}",client):
            raise ValueError("Check "+key)
        clients.append(f'inline constexpr char plz_{service}_client[]="{client}";')
    (app / "include/pleazyng/trakt_client.h").write_text("\n".join(clients)+"\n")
    for shared in ("game_shelf.h", "record_ts.h", "record_hls.h", "record_window.h", "resume_ticks.h"):
        shutil.copyfile(Path(__file__).resolve().parents[1] / "console/common" / shared, app / "include/pleazyng" / shared)
    if __package__:
        from .profile_credentials import wire as wire_profile_credentials
    else:
        from ps5.profile_credentials import wire as wire_profile_credentials
    wire_profile_credentials(app, replace)
    shutil.copyfile(Path(__file__).parent / "native/anvil_agc_runtime.cpp",
                    app / "media/src/evo_anvil_agc_runtime.cpp")
    makefile=app / "Makefile"
    replace(makefile,
            "C_SRCS := $(PP_SRCS) $(UI_SRCS) $(MEDIA_SRCS) $(ADDON_SRCS)",
            openagc_makefile_fragment())
    replace(makefile,
            "CORE_OBJS := $(CORE_SRCS:.cpp=.o)",
            "CORE_SRCS += media/src/evo_anvil_agc_runtime.cpp include/pleazyng/profile_credentials.cpp\n"
            "CORE_OBJS := $(CORE_SRCS:.cpp=.o)")
    tabs(app / "include/pleazyng/tabs.hpp")
    if __package__:
        from .tv import generate
        from .localization import generate as generate_localization
    else:
        from ps5.tv import generate
        from ps5.localization import generate as generate_localization
    generate(app / "include/pleazyng/tv_tokens.hpp")
    generate_localization(
        Path(__file__).resolve().parents[1],
        app / "include/pleazyng/localization.hpp",
        extra_roots=(app / "ui_kit/src", app / "core/src/screens/SettingsScreen.cpp",
                     app / "assets/rml"),
    )
    launch = app / "core/src/screens/LaunchScreen.cpp"
    replace(launch, "\nnamespace evo {", '\n#define PLZ_NATIVE_PANE\n#include "pleazyng/hub.hpp"\n\nnamespace evo {')
    replace(launch, "    StatefulScreen::onEnter();", """    StatefulScreen::onEnter();
    plz::hub().returnToHub();""")
    replace(launch, "    StatefulScreen::onExit();", """    plz::hub().leave();
    StatefulScreen::onExit();""")
    replace(launch, "    if (pressed & PadButtons::Triangle) {", """    if (plz::hub().visible) return plz::hub().controller(pressed,held,released,plz::Hub::hdmiClock());
    if (pressed & PadButtons::Square) {
        plz::hub().home();
        return true;
    }
    if (pressed & PadButtons::Triangle) {""")
    replace(launch, "    evo_rmlui_launch_params_t params;", """    if (plz::hub().visible) {
        plz::hub().render(framebuffer, width, height);
        return;
    }
    evo_rmlui_launch_params_t params;""")
    replace(launch, "Pick a server below or press Triangle for files and settings",
            "Square for Pleazyng, Triangle for files and settings")
    replace(app / "Makefile", "-std=c++17 $(EXTRA_CFLAGS)",
            "-std=c++17 $(EXTRA_CFLAGS) -I$(PS5_PAYLOAD_SDK)/target/user/homebrew/include/libxml2")
    # Authenticated calls require a verified, fresh connection, even on a LAN.
    # Do not share a previously unverified socket or follow a redirect with credentials.
    net = app / "addons/src/evo_net.c"
    replace(net, "#include <openssl/x509_vfy.h>", "#include <openssl/x509_vfy.h>\n#include <openssl/x509v3.h>")
    replace(net, "    int redirect_count = 0;", """    extern int pleazyng_private_gateway_route(const char*,char*,size_t,char*,size_t,char*,size_t);
    char private_gateway_url[EVO_NET_MAX_URL] = {0};
    char private_gateway_token[129] = {0};
    char private_gateway_ca[8193] = {0};
    int private_gateway_route = pleazyng_private_gateway_route(url, private_gateway_url,
        sizeof private_gateway_url, private_gateway_token, sizeof private_gateway_token,
        private_gateway_ca, sizeof private_gateway_ca);
    if (private_gateway_route < 0) return EVO_NET_ERR_INVALID_URL;
    if (private_gateway_route > 0) strcpy(current_url, private_gateway_url);
    int no_redirect = 0;
    for (int i = 0; headers && i < header_count; ++i)
        if (headers[i] && !strcmp(headers[i], "X-Pleazyng-No-Redirect: 1")) no_redirect = 1;
    int private_request = private_gateway_route > 0;
    for (int i = 0; headers && i < header_count; ++i)
        if (headers[i] && !strcmp(headers[i], "X-Pleazyng-Private: 1")) private_request = 1;
    int redirect_count = 0;""")
    replace(net, "/* A host on the home network: its certificate is not checked (see above). */", """static int tls_load_gateway_ca(SSL *ssl, const char *pem)
{
    if (!ssl || !pem || !pem[0] || strlen(pem) > 8192) return 0;
    BIO *bio = BIO_new_mem_buf(pem, (int)strlen(pem));
    X509 *cert = bio ? PEM_read_bio_X509(bio, NULL, NULL, NULL) : NULL;
    X509_STORE *store = X509_STORE_new();
    int ok = cert && store && X509_check_ca(cert) > 0 && X509_STORE_add_cert(store, cert) == 1 &&
        SSL_set1_verify_cert_store(ssl, store) == 1;
    X509_free(cert);
    X509_STORE_free(store);
    if (bio) BIO_free(bio);
    if (!ok) ERR_clear_error();
    return ok;
}

/* A host on the home network: its certificate is not checked (see above). */""")
    replace(net, "const int ka = keepalive_on();", """if (private_request && !is_https) return EVO_NET_ERR_INVALID_URL;
        const int ka = !private_request && keepalive_on();""")
    replace(net, "if (!ctx || !g_tls_verify) {", "if (!ctx || (!g_tls_verify && private_gateway_route <= 0)) {")
    replace(net, "const int verify = g_tls_verify && !tls_host_is_local(host);", """const int custom_gateway_ca = private_gateway_route > 0 && tls_load_gateway_ca(ssl, private_gateway_ca);
            if (private_gateway_route > 0 && !custom_gateway_ca) {
                SSL_free(ssl); close(sock); return EVO_NET_ERR_SSL_CONN;
            }
            const int verify = custom_gateway_ca || (g_tls_verify && (private_request || !tls_host_is_local(host)));""")
    replace(net, "tls_session_resume(ssl, host, port);", "if (!private_request) tls_session_resume(ssl, host, port);")
    replace(net, "        if (!build_err) {\n            if (dynbuf_append(&req_buf, \"\\r\\n\", 2) != 0)", """        if (!build_err && private_gateway_route > 0) {
            if (dynbuf_append_fmt(&req_buf, "X-Pleazyng-Gateway: %s\\r\\n", private_gateway_token) != 0)
                build_err = 1;
        }
        if (!build_err) {
            if (dynbuf_append(&req_buf, "\\r\\n", 2) != 0)""")
    replace(net, "            size_t loc_len = 0;", """            if (private_request || no_redirect) {
                free(buf);
                return EVO_NET_ERR_REDIRECTS;
            }
            size_t loc_len = 0;""")
    textures(app)
    package = app.parent.parent / "scripts/package-app.sh"
    copy = '    cp -a "$'+'{EVO}/assets" "$'+'{APPDIR}/assets"'
    replace(package, copy, copy + '''
    cp -an "$REPO_ROOT/streaming/." "$APPDIR/"
    for client in moonlight steam; do
        cmp "$REPO_ROOT/streaming/$client.bin" "$APPDIR/$client.bin"
        "$TOOL" self --inspect --file "$APPDIR/$client.bin" | grep "integrity: valid"
    done''')
    # The IME closes *after* it invokes its callback. Start a follow-up prompt
    # from the next screen update so the closing dialog cannot dismiss it.
    replace(launch, "    m_launchFsm.update(deltaMs);", """    m_launchFsm.update(deltaMs);
    if (plz::hub().visible) plz::hub().update();""")
    keyboard = app / "ui/src/evo_keyboard.c"
    # A subscription access token can exceed the original password limit.
    # Keep the public keyboard limits and the phone input contract unchanged.
    replace(keyboard, "#define KB_MAX_BUF 520", "#define KB_MAX_BUF 2049")
    replace(keyboard, "    g_kb.max_len = (max_len > 0 && max_len < KB_MAX_BUF) ? max_len : (KB_MAX_BUF - 1);",
            """    int capacity = g_pleazyng_secret ? KB_MAX_BUF : 520;
    g_kb.max_len = max_len > 0 && max_len < capacity ? max_len : capacity - 1;""")
    replace(keyboard, "static int                  g_open_number;", """static int g_pleazyng_secret;
static int                  g_open_number;""")
    replace(keyboard, "    if (!g_kb.number) kb_setup_phone();", """    g_kb.secret = g_pleazyng_secret;
    if (!g_kb.number && !g_pleazyng_secret) kb_setup_phone();""")
    replace(keyboard, "if (g_kb_type == EVO_KEYBOARD_TYPE_NATIVE &&",
            "if (!g_pleazyng_secret && g_kb_type == EVO_KEYBOARD_TYPE_NATIVE &&")
    replace(keyboard, "    p.text        = g_kb.buffer;", """    static char mask[KB_MAX_BUF];
    if (g_kb.secret) {
        size_t length = strlen(g_kb.buffer);
        memset(mask, '*', length);
        mask[length] = 0;
    }
    p.text = g_kb.secret ? mask : g_kb.buffer;""")
    replace(keyboard, "    const int was_number = g_kb.number;", """    if (g_kb.secret) memset(g_kb.buffer, 0, sizeof g_kb.buffer);
    const int was_number = g_kb.number;""")
    with keyboard.open("a") as out:
        out.write("""
void pleazyng_secret_input(const char *title, evo_keyboard_cb callback, void *ctx, int limit)
{
    g_pleazyng_secret = 1;
    evo_keyboard_open(title, "", limit, callback, ctx);
    g_pleazyng_secret = 0;
}
""")
    # The fossils mirror has occasionally returned a successful response
    # with the wrong bytes. Keep the original version and SHA-256 check.
    replace(app.parent.parent / "Dockerfile", "https://zlib.net/fossils/zlib-",
            "https://github.com/madler/zlib/releases/download/v${ZLIB_NATIVE_VERSION}/zlib-")
    # Ubuntu 24.04 reserves ID 1000 for its unused default account.
    # Free it inside the build image when the bind mount needs that ID.
    replace(app.parent.parent / "Dockerfile",
            'RUN groupadd --gid ${USER_GID} ${USERNAME}',
            'RUN if [ "${USER_UID}" = 1000 ] || [ "${USER_GID}" = 1000 ]; then '
            'if id ubuntu >/dev/null 2>&1; then userdel ubuntu; fi; fi '
            '&& groupadd --gid ${USER_GID} ${USERNAME}')
    mixer = app / "core/src/services/SoundEffectEngine.cpp"
    replace(mixer, '#include "evo/services/SoundEffectEngine.hpp"',
            '#include "evo/services/SoundEffectEngine.hpp"\n#include "pleazyng/audio.hpp"')
    replace(mixer, "        int effect = m_pendingEffect.exchange(0);", """        int16_t preview[AudioGrain * 2];
        if (plz::previewAudio.take(preview, AudioGrain * 2)) {
            if (sceAudioOutOutput(m_audioHandle, preview) < 0) usleep(2000);
            continue;
        }
        int effect = m_pendingEffect.exchange(0);""")
    # Every provider uses the same opaque ID contract, including IPTV.
    with launch.open("a") as out:
        out.write("""
extern "C" int pleazyng_pin_video(const char* provider,const char* id,const char* title) {
    if (!provider || !id || !*id) return 0;
    auto& hub=plz::hub();
    if (!hub.pin(std::string("evo://")+provider+"/"+id,title?title:"")) return 0;
    hub.home();hub.paneMenu();return 1;
}
extern "C" int pleazyng_channel_locked(const char* provider,const char* id) {
    if (!provider || !id || !*id) return 0;
    return plz::hub().parentalChannelLocked(std::string("evo://")+provider+"/"+id);
}
extern "C" int pleazyng_channel_toggle(const char* provider,const char* id,void(*done)(void*),void* context) {
    if (!provider || !id || !*id) return 0;
    return plz::hub().parentalToggleChannel(std::string("evo://")+provider+"/"+id,[done,context]{
        if (done) done(context);
    });
}
extern "C" int pleazyng_channel_authorize(const char* provider,const char* id,void(*done)(void*),void* context) {
    if (!provider || !id || !*id) return 0;
    return plz::hub().parentalAuthorizeChannel(std::string("evo://")+provider+"/"+id,[done,context]{
        if (done) done(context);
    });
}
""")
    if __package__:
        from .video_policy import wire as wire_video_policy
    else:
        from video_policy import wire as wire_video_policy
    wire_video_policy(app,replace)
    host=app / "core/src/screens/ProviderHostScreen.cpp"
    replace(host, '#include "evo_provider.h"', '''#include "evo_provider.h"
extern "C" int pleazyng_pin_video(const char*,const char*,const char*);
extern "C" int pleazyng_channel_locked(const char*,const char*);
extern "C" int pleazyng_channel_toggle(const char*,const char*,void(*)(void*),void*);
extern "C" int pleazyng_channel_authorize(const char*,const char*,void(*)(void*),void*);''')
    marker='    if ((pressed & PadButtons::Square) && m_providerId != "plex") {'
    replace(host,marker,'''    if ((pressed & PadButtons::L3) && !m_resolving && !m_tunePending && !g_start_running) {
        if (evo_rmlui_provider_get_focused_is_folder())
            toast("MULTIVIEW","Choose a video or channel first");
        else if (pleazyng_pin_video(m_providerId.c_str(),evo_rmlui_provider_get_focused_id(),
                                    evo_rmlui_provider_get_focused_title())) {
            if (sm) sm->navigateTo(ScreenId::MainMenu);
        } else toast("MULTIVIEW","Already selected, no item, or four panes in use");
        return true;
    }
''' + marker)
    replace(host, '''    if (pressed & PadButtons::Cross) {
        if (m_resolving || m_tunePending || g_start_running) return true;      /* one activation at a time */
        evo_feedback(EVO_FB_OPEN);
        return evo_rmlui_provider_key(EvoRmlProviderHost::KeyAccept) != 0;
    }''', '''    if (pressed & PadButtons::Cross) {
        if (m_resolving || m_tunePending || g_start_running) return true;      /* one activation at a time */
        const char* channel=evo_rmlui_provider_get_focused_id();
        if ((m_providerId=="iptv" || m_providerId=="xtream") && channel && channel[0] &&
            !evo_rmlui_provider_get_focused_is_folder()) {
            if (!pleazyng_channel_authorize(m_providerId.c_str(),channel,[](void* raw){
                auto* self=static_cast<ProviderHostScreen*>(raw);
                if (self->m_opened) {
                    evo_feedback(EVO_FB_OPEN);
                    evo_rmlui_provider_key(EvoRmlProviderHost::KeyAccept);
                }
            },this)) toast("PARENTAL","Create a PIN in Settings before tuning this locked channel");
            return true;
        }
        evo_feedback(EVO_FB_OPEN);
        return evo_rmlui_provider_key(EvoRmlProviderHost::KeyAccept) != 0;
    }''')
    replace(host, '''        else if (pressed & PadButtons::Cross)  key = EvoRmlProviderHost::KeyAccept;
        else if (pressed & PadButtons::Circle) key = EvoRmlProviderHost::KeyBack;''', '''        else if (pressed & PadButtons::Cross) {
            const char* channel=evo_rmlui_provider_get_focused_id();
            if ((m_providerId=="iptv" || m_providerId=="xtream") && channel && channel[0] &&
                !evo_rmlui_provider_get_focused_is_folder()) {
                if (!pleazyng_channel_authorize(m_providerId.c_str(),channel,[](void* raw){
                    auto* self=static_cast<ProviderHostScreen*>(raw);
                    if (self->m_opened) {
                        evo_feedback(EVO_FB_OPEN);
                        evo_rmlui_provider_key(EvoRmlProviderHost::KeyAccept);
                    }
                },this)) toast("PARENTAL","Create a PIN in Settings before tuning this locked channel");
                return true;
            }
            key = EvoRmlProviderHost::KeyAccept;
        } else if (pressed & PadButtons::Circle) key = EvoRmlProviderHost::KeyBack;''')
    replace(host, '''    if (id.rfind("item:", 0) == 0) {
        evo_rmlui_provider_hide_panel();''', '''    if (id.rfind("item:", 0) == 0) {
        if (id=="item:parental") {
            if (!pleazyng_channel_toggle(m_providerId.c_str(),m_itemId.c_str(),[](void* raw){
                auto* self=static_cast<ProviderHostScreen*>(raw);
                const auto* provider=evo_provider_find(self->m_providerId.c_str());
                if (self->m_opened && provider) self->openItemMenu(provider);
            },this)) toast("PARENTAL","Create a PIN in Settings before locking channels");
            return;
        }
        evo_rmlui_provider_hide_panel();''')
    replace(host, '''        if (ip && ip->item_action && fid && fid[0] && std::strncmp(fid, "v:", 2) &&''', '''        if (ip && (m_providerId=="iptv" || m_providerId=="xtream") && fid && fid[0] &&
            !evo_rmlui_provider_get_focused_is_folder()) {
            openItemMenu(ip);
            return true;
        }
        if (ip && ip->item_action && fid && fid[0] && std::strncmp(fid, "v:", 2) &&''')
    replace(host, '''    if (!evo_rmlui_provider_get_focused_is_folder()) {
        r = PanelBuild::Row();
        r.id = "item:evofav";''', '''    if ((m_providerId=="iptv" || m_providerId=="xtream") &&
        !evo_rmlui_provider_get_focused_is_folder() && !m_itemId.empty()) {
        r = PanelBuild::Row();
        r.id = "item:parental";
        r.title = pleazyng_channel_locked(m_providerId.c_str(),m_itemId.c_str())
                ? "Unlock channel" : "Lock channel";
        r.detail = "Require a PIN before tuning this channel";
        r.icon = "/assets/icons/icon_power.png";
        pb.rows.push_back(r);
    }

    if (!evo_rmlui_provider_get_focused_is_folder()) {
        r = PanelBuild::Row();
        r.id = "item:evofav";''')
    # Limit authenticated range responses as we read, even if the server
    # ignores Range and returns the entire file with chunked transfer.
    replace(net, "            size_t to_read = cap - total - 1;", """            size_t to_read = cap - total - 1;
            if (private_request && header_count>=2 && headers[header_count-1] &&
                (!strncmp(headers[header_count-1],"Range: bytes=",13) ||
                 !strncmp(headers[header_count-1],"X-Pleazyng-Checkpoint: ",23))) {
                const size_t limit=(2u<<20)+131072;
                if (total>=limit) {
                    free(buf);
#ifndef NO_OPENSSL
                    if (ssl) { SSL_shutdown(ssl); SSL_free(ssl); }
#endif
                    close(sock);
                    return EVO_NET_ERR_BODY_LIMIT;
                }
                if (to_read>limit-total)to_read=limit-total;
            }""")
    # Validate each authenticated book or video range before consuming it. A proxy
    # returning the same first block for every range must not corrupt a file.
    replace(net, "        if (out_status) *out_status = status;\n\n        if (header_end) {",
        """        if (private_request && header_end && status >= 200 && status < 300) {
            for (int i=0; i<header_count; ++i) {
                if (!headers[i] || strncmp(headers[i],"Range: bytes=",13)) continue;
                size_t length=0;
                const char *actual=find_header_val(buf,header_end,"Content-Range",&length);
                const char *wanted=headers[i]+13;
                const size_t n=strlen(wanted);
                const char *marker=headers[header_count-1];
                const char *expected=marker && !strncmp(marker,"X-Pleazyng-Checkpoint: ",23)?marker+23:NULL;
                if (status!=206 || !actual || length<7+n || strncmp(actual,"bytes ",6) ||
                    strncmp(actual+6,wanted,n) || actual[6+n]!='/' ||
                    (expected && (length!=7+n+strlen(expected) || memcmp(actual+7+n,expected,strlen(expected))))) {
                    free(buf);
                    return EVO_NET_ERR_INVALID_URL;
                }
            }
        }
        if (out_status) *out_status = status;

        if (header_end) {""")
    video(app)
    navigation(app)
    text_scaling(app)
    player_localization(app)
    gaming(app)
    replace(app / "addons/src/addon_emby.c", '"Photos (not playable yet)"', '"Photos and home videos"')
    with (app / 'addons/src/addon_emby.c').open('a') as out:
        out.write("""
int pleazyng_media_server(int emby,char *base,size_t n,char *auth,size_t cap,char *user,size_t uid){
    ms_client_t *client=ms_client(emby?MS_EMBY:MS_JELLYFIN);
    if(!client || !client->cfg.use_https || !ms_is_signed_in(client))return 0;
    ms_base(client,base,n);
    ms_auth_header(client,1,auth,cap);
    snprintf(user,uid,"%s",client->cfg.user_id);
    return 1;
}
""")
    replace(package, '    WANT="${TFLAGS[*]} ${APP_DEFS}"', '''    CC="$TCC" AR="$AR" bash "$REPO_ROOT/scripts/pleazyng-unarr.sh" "$REPO_ROOT/third_party/unarr" "$BUILD/unarr"
    CC="$TCC" AR="$AR" bash "$REPO_ROOT/scripts/pleazyng-pdf.sh" "$REPO_ROOT/third_party/wasm3" "$BUILD/pdf" "$REPO_ROOT/scripts/pleazyng-pdf-host.c"
    CC="$TCC" CXX="$TCXX" AR="$AR" bash "$REPO_ROOT/scripts/pleazyng-direct/direct.sh" "$REPO_ROOT/third_party/sunshine" "$REPO_ROOT/third_party/steam" "$BUILD/pc" ps5 "$REPO_ROOT/scripts/pleazyng-direct" "$REPO_ROOT/projects/evoplayer/include/pleazyng" "$HB"
    ARCHIVE_GROUP+=("$BUILD/pc/libdirect.a" "$BUILD/pc/libopus.a" "$BUILD/pc/libmbedtls.a" "$BUILD/pc/libmbedx509.a" "$BUILD/pc/libmbedcrypto.a")
    ARCHIVE_GROUP+=("$BUILD/pdf/libreader.a" "$BUILD/unarr/libunarr.a" "$HB/lib/libarchive.a" "$HB/lib/libwebp.a" "$HB/lib/libsharpyuv.a")
    WANT="${TFLAGS[*]} ${APP_DEFS} -I$BUILD/unarr -I$BUILD/pdf"''')


def dual_track(app):
    demux=app / 'media/src/evo_demux.c'
    controller=app / 'core/src/services/PlaybackController.cpp'
    replace(demux,'#include "evo_demux.h"', """#include "evo_demux.h"
#include "pleazyng/dual.hpp"
extern int pleazyng_fel_enabled(void);
#include "pleazyng/pane_demux.h"
void pleazyng_dual_prepare(void *format,int base){
    if(pleazyng_fel_enabled())plz_find_el((AVFormatContext*)format,base,1);
}""")
    replace(controller,'#include "evo_demux.h"', '''#include "evo_demux.h"
extern "C" void pleazyng_dual_prepare(void *,int);''')
    replace(controller,'        chosen_program = programOfStream(play_fmt, video_stream_index);',
            """        pleazyng_dual_prepare(play_fmt, video_stream_index);
        chosen_program = programOfStream(play_fmt, video_stream_index);""")
    replace(demux,'    while (demux_thread_running) {', """    plz_dual layers;
    plz_dual_begin(&layers,play_fmt,video_stream_index,pleazyng_fel_enabled());
    while (demux_thread_running) {""")
    replace(demux,'        if (prospero_process_seek_request()) {',
            """        if (prospero_process_seek_request()) {
            plz_dual_reset(&layers,0);""")
    replace(demux,"""            av_read_frame(
                play_fmt,
                pkt
            );""","""            plz_dual_read(&layers,play_fmt,pkt);""")
    replace(demux,'                demux_recover(read_result);',"""                plz_dual_reset(&layers,0);
                demux_recover(read_result);""")
    replace(demux,'    av_packet_free(&pkt);', """    plz_dual_reset(&layers,1);
    av_packet_free(&pkt);""")


def video(app):
    dual_track(app)
    decoder = app / 'media/src/evo_vdec_ffmpeg.c'
    replace(decoder, '#include "evo_dovi.h"', '''#include "evo_dovi.h"
#include "pleazyng/fel.hpp"
#include "pleazyng/pane_software.h"
#include <stdatomic.h>
static atomic_int plz_fel_auto=1;
void pleazyng_fel_set(int enabled){atomic_store(&plz_fel_auto,enabled);}
int pleazyng_fel_enabled(void){return atomic_load(&plz_fel_auto);}
extern uint64_t pleazyng_fel_session_begin(void);''')
    replace(decoder, "struct evo_vdec {", """struct evo_vdec {
    plz_fel fel;""")
    replace(decoder, "    int wanted_native =", """    const AVCodecParameters *pc=p->avctx_params;
    const int try_fel=atomic_load(&plz_fel_auto) && pc && p->codec_id==AV_CODEC_ID_HEVC &&
                      plz_p7_layers(pc);
    int wanted_native =""")
    replace(decoder, "    ffmpeg_apply_tuning(v->ctx, p);", """    v->fel.enabled=try_fel;
    v->fel.auto_output=atomic_load(&plz_fel_auto);
    if(try_fel && pc->extradata && pc->extradata_size>=23 && pc->extradata[0]==1)
        v->fel.length_bytes=(pc->extradata[21]&3)+1;
    ffmpeg_apply_tuning(v->ctx, p);
    if(try_fel || (pc && p->codec_id==AV_CODEC_ID_HEVC && v->plz_profile==8 && v->plz_base))
        v->ctx->thread_count=plz_base_threads(pc->width,pc->height,v->ctx->thread_count,v->ctx->thread_type);""")
    replace(decoder, '    /* Drop the borrowed pointer', '''    if(!ret && v->fel.enabled)plz_fel_feed(&v->fel,flush?NULL:v->pkt);
    /* Drop the borrowed pointer''')
    replace(decoder, """    if (pp_map_avframe(frame, out, pts_us) == 0) {
        if (v->dovi_p5) {""", """    int composed=0;
    if(v->dovi){
        v->dovi[next_idx].plz_reconstructed=0;
        v->dovi[next_idx].plz_fel_profile7=0;
    }
    if(v->fel.enabled && v->dovi){
        AVFrame *el=plz_fel_take(&v->fel,pts_us);
        const AVFrameSideData *sd=av_frame_get_side_data(frame,AV_FRAME_DATA_DOVI_METADATA);
        if(el && sd && !plz_single_layer(sd->data,7,&v->dovi[next_idx]) &&
           evo_dovi_params_from_av(sd->data,&v->dovi[next_idx])==0){
            AVBufferRef *metadata=av_buffer_ref(sd->buf);
            if(metadata){
                composed=plz_compose_timed(&v->fel,frame,el,(const AVDOVIMetadata *)sd->data,pts_us);
                av_buffer_unref(&metadata);
            }
        }
        av_frame_free(&el);
    }
    if (pp_map_avframe(frame, out, pts_us) == 0) {
        if(composed){
            // The CPU already applied the base mapping before adding the EL.
            // Retain the RPU colour transform and peak, skip a second reshape.
            for(int c=0;c<3;c++){
                v->dovi[next_idx].lohi[c][0]=0;
                v->dovi[next_idx].lohi[c][1]=1;
                v->dovi[next_idx].lohi[c][2]=0;
            }
            v->dovi[next_idx].plz_reconstructed=1;
            v->dovi[next_idx].plz_fel_profile7=1;
            v->dovi[next_idx].plz_probe_token=v->fel.frameToken;
            out->dovi=&v->dovi[next_idx];
            out->dovi_size=sizeof(evo_dovi_params);
            out->color_trc=AVCOL_TRC_SMPTE2084;
        }else if (v->dovi_p5) {""")
    replace(decoder, "    if (v->ctx)\n        avcodec_flush_buffers", """    plz_fel_reset(&v->fel,0);
    if (v->ctx)
        avcodec_flush_buffers""")
    replace(decoder, "    if (v->ctx)\n        avcodec_free_context", """    plz_fel_reset(&v->fel,1);
    if (v->ctx)
        avcodec_free_context""")
    motion(app, decoder)
    settings_reset(app)
    player_settings_backup(app)
    main10(app,decoder)
    single_layer(app)


def motion(app, decoder):
    service = app / 'core/src/services/SettingsService.cpp'
    settings = app / 'core/src/screens/SettingsScreen.cpp'
    replace(app / "core/include/evo/Common.hpp", "High = 2    // quarter-pel search, full-strength warp",
            "High = 2,   // quarter-pel search, full-strength warp\n    Neural = 3, AnvilS = 4, AnvilM = 5, AnvilFastS = 6, AnvilFastM = 7, NeuralPixel = 8, AnvilCompact = 9")
    replace(service, 'case MotionSmoothing::High: return "HIGH";',
            '''case MotionSmoothing::High: return "HIGH";
        case MotionSmoothing::Neural: return "NEURAL";
        case MotionSmoothing::AnvilS: return "ANVIL-S";
        case MotionSmoothing::AnvilM: return "ANVIL-M";
        case MotionSmoothing::AnvilFastS: return "ANVIL-S FAST";
        case MotionSmoothing::AnvilFastM: return "ANVIL-M FAST";
        case MotionSmoothing::NeuralPixel: return "NEURAL PIXEL";
        case MotionSmoothing::AnvilCompact: return "ANVIL COMPACT";''')
    replace(service, 'rawMotionSmoothing <= 2','rawMotionSmoothing <= 9')
    replace(service, '#include "evo_vdec.h"', '#include "evo_vdec.h"\nextern "C" void pleazyng_neural_set(int);')
    replace(service, 'bool SettingsService::saveSettings() {', '''bool SettingsService::saveSettings() {
    pleazyng_neural_set(int(m_motionSmoothing)>=3 ? int(m_motionSmoothing)-2 : 0);''')
    replace(service, '    if (schema < kSettingsSchema) saveSettings();', '''    pleazyng_neural_set(int(m_motionSmoothing)>=3 ? int(m_motionSmoothing)-2 : 0);
    if (schema < kSettingsSchema) saveSettings();''')
    replace(settings, '24 -> 60 FPS ON THE GPU - SOFT EDGES AND HALOES AROUND FAST MOTION',
            'NEURAL PIXEL BLENDS AT SOURCE SIZE. ANVIL FAST USES A SMALLER INPUT.')
    replace(settings, '''"../icons/icon_wind.png", 3, static_cast<int>(settings->getMotionSmoothing()));
        for (int i = 0; i < 3; ++i)''','''"../icons/icon_wind.png", 10, static_cast<int>(settings->getMotionSmoothing()));
        for (int i = 0; i < 10; ++i)''')
    if __package__:
        from .videoout import wire_videoout
    else:
        from videoout import wire_videoout
    wire_videoout(app,replace)
    # Keep scanout format separate from VideoOut status. The system can
    # convert SDR to HDR, and a mode request is applied on a later flip.
    runtime=app / 'media/src/evo_agc_runtime.c'
    scale="    agc_video_scale(disp_w, disp_h, view_mode, &sx, &sy);"
    replace(runtime,scale,scale+"""
    float zoom=pleazyng_zoom(0)/100.f;
    sx*=zoom;sy*=zoom;""")
    anchor="static void agc_video_scale("
    replace(runtime,anchor,"""int pleazyng_zoom(int value){
    static int percent=100;
    if(value>=50 && value<=200)__atomic_store_n(&percent,value,__ATOMIC_RELAXED);
    return __atomic_load_n(&percent,__ATOMIC_RELAXED);
}

"""+anchor)
    marker="int prospero_subtitle_get_cue_count(int is_secondary) {"
    replace(app / 'media/src/evo_subtitle.c',marker,"""const ProsperoSubtitleCue *pleazyng_external_cue(int i){
    if(!prospero_subtitle_use_external || i<0 || i>=prospero_subtitle_count)return NULL;
    return &prospero_subtitle_cues[i];
}

"""+marker)
    install_subtitle_editor(app)
    replace(runtime, '#include "evo_dovi.h"', '#include "evo_dovi.h"\n#include "pleazyng/dv_output.h"')
    replace(runtime,'int evo_agc_runtime_hdr_output_active(void)\n{','''// UI thread only. Retain the last reading after the player closes.
static int plz_scanout,plz_range,plz_width,plz_height;
static int64_t plz_recheck;
void pleazyng_observe_display(int trc,int automatic){
    if(!trc){plz_recheck=0;return;}
    if(!g_agc_dev.initialized || g_agc_dev.video_handle<0)return;
    const int mode=g_agc_dev.is_hdr?1:(trc==16 || trc==18)?(automatic?2:3):4;
    int64_t now=agc_now_us();
    if(plz_recheck && plz_scanout==mode && now<plz_recheck)return;
    plz_recheck=now+(plz_recheck && plz_scanout==mode?1000000:250000);
    plz_scanout=mode;
    evo_vo_output_status status={0};
    evo_vo_resolution_status size={0};
    plz_range=plz_width=plz_height=0;
    if(!sceVideoOutGetOutputStatus(g_agc_dev.video_handle,&status))
        plz_range=(int)status.dynamic_range;
    if(!sceVideoOutGetResolutionStatus(g_agc_dev.video_handle,&size)){
        plz_width=(int)size.full_width;plz_height=(int)size.full_height;
    }
}
int pleazyng_last_display(int *range,int *width,int *height){
    *range=plz_range;*width=plz_width;*height=plz_height;
    return plz_scanout;
}

int evo_agc_runtime_hdr_output_active(void)
{''')
    application=app / 'core/src/Application.cpp'
    replace(app / 'core/src/screens/LaunchScreen.cpp','#include "pleazyng/hub.hpp"','''#include "pleazyng/hub.hpp"
#include "pleazyng/dv_output.hpp"
#include "pleazyng/subtitle_upload.hpp"
#include "pleazyng/lyric_source.hpp"
#include "pleazyng/music_panel.hpp"
bool pleazyng_music_panel(plztv::MusicPanel& panel,plztv::MusicPanel::Command command){
    auto& h=plz::hub();
    if(command==plztv::MusicPanel::SaveScene || command==plztv::MusicPanel::RestoreScene){
        if(!pleazyng_profile_credentials_is_active(h.profileStore.activeId().c_str()))return false;
        if(command==plztv::MusicPanel::RestoreScene){
            char value[12]{};
            int found=pleazyng_profile_credentials_read("visualizer",nullptr,nullptr,value,sizeof value);
            if(found==1)panel.visualizer.restore(value);
            return found>=0;
        }
        auto data=panel.visualizer.setting();
        return !pleazyng_profile_credentials_write("visualizer",data.c_str(),data.size());
    }
    if(command==plztv::MusicPanel::OpenOutputs || command==plztv::MusicPanel::CloseOutputs ||
       command==plztv::MusicPanel::PickOutput ||
       (command==plztv::MusicPanel::Refresh && panel.outputs.visible)){
        h.playerOutputs(panel,command,evo::Application::getInstance().getPlaybackController());
        if(command==plztv::MusicPanel::CloseOutputs && !panel.videoRef.empty())panel={};
        if(command!=plztv::MusicPanel::Refresh || !panel.videoRef.empty())return true;
    }
    if(command==plztv::MusicPanel::CastPicker){
        auto p=evo::Application::getInstance().getPlaybackController();
        return h.music.bound && h.group.id.empty() && !h.party.bound && !h.companionBlocked() &&
            !h.needsCatalogPin() && !h.musicRevision(p).empty() && h.companion.requestCastPicker();
    }
    if(command==plztv::MusicPanel::ToggleGroup)
        return h.toggleGroup(evo::Application::getInstance().getPlaybackController());
    if(command==plztv::MusicPanel::Refresh){
        panel.group=h.groupLabel();
        panel.cast=h.music.bound && h.group.id.empty() && h.companion.castReady() &&
            h.music.index<h.music.queue.size() && !h.music.queue[h.music.index].scope.empty() &&
            h.music.queue[h.music.index].ref.rfind("evo://subsonic/",0)!=0;
        h.restoreQueueSleep();
        panel.clock.clear();
        if(h.appearance.clock){
            auto now=std::time(nullptr);std::tm local{};
            if(localtime_r(&now,&local))panel.clock=plztv::formatClock(local,h.appearance.clockFormat);
        }
    }
    bool handled=panel.act(h,command);
    if(command==plztv::MusicPanel::Refresh){h.musicThumbnails(panel);h.refreshMusicArt(panel);}
    return handled;
}
plztv::LyricView pleazyng_lyrics(const std::string& provider,const std::string& id){
    return plz::LyricSource::open(plz::hub(),provider,id);
}
plztv::SubtitleUpload pleazyng_upload_target(const std::string& provider,const std::string& id){
    plztv::SubtitleUpload upload;
    upload.resolve<plz::Hub>(provider,id,plz::hub().profileStore.activeId());
    return upload;
}
#include "evo_pt.h"
extern "C" void pleazyng_remote_skip(evo::IPlaybackController*,bool);
extern "C" void pleazyng_background(){
    auto &h=plz::hub();h.syncTick();
    auto &app=evo::Application::getInstance();
    h.partyTick(app.getPlaybackController(),app.isPlaybackStarting());
    h.musicTick(app.getPlaybackController(),app.isPlaybackStarting());
    h.offlineTick(app.getPlaybackController(),app.isPlaybackStarting());
    h.videoTrackingTick(app.getPlaybackController(),app.isPlaybackStarting());
    h.outputTick();h.videoTransfer(app.getPlaybackController());
    using Remote=plz::CompanionHost;
    auto event=h.companionTick();
    if(event.action==Remote::None && !h.companion.enabled() && h.group.id.empty())return;
    auto sm=app.getScreenManager();
    if(!sm)return;
    auto current=sm->getCurrentScreenId();
    auto p=app.getPlaybackController();
    if(h.musicPeerTick(p,event,app.isPlaybackStarting(),current==evo::ScreenId::Player,
                       current==evo::ScreenId::MainMenu && h.visible,!evo_pt_is_active())){
        if(current==evo::ScreenId::Player)sm->returnFromPlayback();
        return;
    }
    if(event.action==Remote::None || event.action==Remote::MusicConnect ||
       event.action==Remote::MusicGroup || event.action==Remote::MusicHistory || app.isPlaybackStarting())return;
    if(current==evo::ScreenId::MainMenu && !h.visible)return;
    if(auto key=h.companionButton(event.action)){
        sm->handleInput(key,key,0);
        sm->handleInput(0,0,key);
        return;
    }
    if(current==evo::ScreenId::MainMenu)h.companionNavigate(event);
    if(!p || !p->isActive())return;
    if(!evo_pt_is_active())h.companionVolume(event);
    if(current!=evo::ScreenId::Player)return;
    if(h.companionTransport(p,event.action)){sm->returnFromPlayback();return;}
    if(p->isScrubbing())return;
    if(event.action==Remote::Subtitles)sm->navigateTo(evo::ScreenId::SubtitlePicker);
    if(event.action==Remote::Audio || event.action==Remote::Quality)
        sm->navigateTo(evo::ScreenId::AudioTrackPicker);
    if(!h.party.bound && (event.action==Remote::Intro || event.action==Remote::Credits))
        pleazyng_remote_skip(p,event.action==Remote::Credits);
}
#include "pleazyng/equalizer.h"
const std::string& pleazyng_audio_profile(){return plz::hub().profileStore.activeId();}
plztv::SubtitleStore pleazyng_subtitles(const std::string& provider,const std::string& id){
    auto& h=plz::hub();
    auto owner=h.profileStore.activeId();
    if(owner.empty() || id.empty())return {};
    std::string scope;
    if(provider=="plex" || provider=="jellyfin" || provider=="emby"){
        scope=h.offlineIdentity(provider,id);
        if(scope.empty())return {};
    }
    return {h.subtitleDirectory(owner),h.serviceScope(provider+"\\n"+scope+"\\n"+id)};
}
bool pleazyng_save_subtitles(const plztv::SubtitleStore& store,const std::string& raw){
    return store.save<plz::Hub>(raw);
}
std::string pleazyng_read_subtitles(const plztv::SubtitleStore& store,const std::string& name){
    return store.read<plz::Hub>(name);
}
PlzParametric pleazyng_correction(){return plz::hub().correction;}
bool pleazyng_save_correction(const std::string& owner,const PlzParametric& value){
    return plz::hub().saveCorrection(owner,value);
}
extern "C" bool pleazyng_profile_curve(int *v,bool save){
    auto &h=plz::hub();
    std::string filename="pleazyng-eq-"+h.profileStore.activeId()+".json";
    std::string path=evo_data_path(filename.c_str());
    if(save){
        if(!plz_valid_curve(v))return false;
        std::string raw="[";
        for(int i=0;i<PLZ_EQ_VALUES;++i){
            if(i)raw+=",";
            raw+=std::to_string(v[i]);
        }
        return h.writeSettingsBackupFile(path,raw+"]",256);
    }
    std::string raw;
    if(!h.readSettingsBackupFile(path,raw,256))return false;
    plz::Json array(cJSON_ParseWithLength(raw.data(),raw.size()),cJSON_Delete);
    if(!cJSON_IsArray(array.get()) || cJSON_GetArraySize(array.get())!=PLZ_EQ_VALUES)return false;
    int result[PLZ_EQ_VALUES]={};
    for(int i=0;i<PLZ_EQ_VALUES;++i){
        auto *n=cJSON_GetArrayItem(array.get(),i);
        if(!cJSON_IsNumber(n) || n->valueint!=n->valuedouble)return false;
        result[i]=n->valueint;
    }
    if(!plz_valid_curve(result))return false;
    std::copy_n(result,PLZ_EQ_VALUES,v);
    return true;
}
extern "C" bool pleazyng_set_auto_next(bool enabled){
    auto &h=plz::hub();
    for(auto& field:h.playerFields(false))if(field.key=="autoPlayNext")return h.changePlayerChoice(field,enabled?1:0);
    return false;
}
extern "C" bool pleazyng_room_bound(){return plz::hub().party.bound;}
extern "C" double pleazyng_bookmark(const char *key,double value){
    return plz::hub().playbackBookmark(key,value);
}
extern "C" int pleazyng_export_srt(const char *key,const char *data,size_t bytes){
    auto &h=plz::hub();
    if(!key || !data || !bytes || bytes>(8u<<20))return -1;
    for(int i=0;i<8;i++){
        if(!h.settingsBackupUsb(i,true))continue;
        std::string path="/mnt/usb"+std::to_string(i)+"/pleazyng-"+h.keyFor(key)+"-"+
            std::to_string(std::chrono::steady_clock::now().time_since_epoch().count())+".srt";
        if(h.writeSettingsBackupFile(path,std::string(data,bytes),8u<<20))return i;
    }
    return -1;
}
extern "C" bool pleazyng_reduce_motion(){return plz::hub().appearance.still;}
extern "C" bool pleazyng_queue_finished(){
    auto &h=plz::hub();
    return h.party.bound || h.musicFinished();
}
extern "C" bool pleazyng_room_input(evo::IPlaybackController *player,double target){
    return plz::hub().partyInput(player,target);
}
extern "C" void pleazyng_stop_background(){
    auto &h=plz::hub();h.stopCompanion();h.flushOffline();h.cancelDownloads();h.recorder.shutdown();h.party.leave();h.party.socket.shutdown();
}''')
    controller=app / 'core/src/services/PlaybackController.cpp'
    replace(controller,'#include "evo/services/PlaybackController.hpp"','''#include "evo/services/PlaybackController.hpp"
extern "C" bool pleazyng_room_input(evo::IPlaybackController*,double);''')
    screen=app / 'core/src/screens/PlayerScreen.cpp'
    # Keep the player's live and chapter guards, seek preview and auto-skip
    # protections. Only adjust the video interval and per-segment policy.
    replace(screen,'playback->moveScrub(-10.0);','playback->moveScrub(playback->isMusicMode()?-10:plz::activeSteps.delta(false));')
    replace(screen,'playback->moveScrub(10.0);','playback->moveScrub(playback->isMusicMode()?10:plz::activeSteps.delta(true));')
    replace(screen,'const SkipSegments mode = st ? st->getSkipSegments() : SkipSegments::Ask;',
            'const auto fallback = st ? st->getSkipSegments() : SkipSegments::Ask;')
    replace(screen,'if (mode == SkipSegments::Off || segs.empty()) return;', 'if (segs.empty()) return;')
    replace(screen,'    SegFlags& f = g_skip.flags[i];','''    const auto mode=static_cast<SkipSegments>(plz::activeSteps.segment(
        segs[i].kind==EVO_SEGMENT_INTRO,static_cast<int>(fallback)));
    if(mode==SkipSegments::Off)return;
    SegFlags& f = g_skip.flags[i];''')
    replace(screen,'#include "evo/screens/PlayerScreen.hpp"','''#include "evo/screens/PlayerScreen.hpp"
#include "pleazyng/playback_tools.hpp"
#include "pleazyng/playback_steps.hpp"
#include "pleazyng/frame_step.h"
#include "evo_subtitle.h"
#include "evo_keyboard.h"
#include "pleazyng/subtitle_store.hpp"
#include "pleazyng/subtitle_upload.hpp"
#include "evo_langpref.h"
bool pleazyng_music_panel(plztv::MusicPanel&,plztv::MusicPanel::Command);
plztv::LyricView pleazyng_lyrics(const std::string&,const std::string&);
plztv::SubtitleUpload pleazyng_upload_target(const std::string&,const std::string&);
extern "C" const ProsperoSubtitleCue *pleazyng_external_cue(int);
extern "C" unsigned pleazyng_subtitle_track(void);
extern "C" int pleazyng_edit_cue(int,const ProsperoSubtitleCue*);
extern "C" int pleazyng_restore_cues(const ProsperoSubtitleCue*,int);
plztv::SubtitleStore pleazyng_subtitles(const std::string&,const std::string&);
bool pleazyng_save_subtitles(const plztv::SubtitleStore&,const std::string&);
std::string pleazyng_read_subtitles(const plztv::SubtitleStore&,const std::string&);
extern "C" int pleazyng_export_srt(const char*,const char*,size_t);
extern "C" int pleazyng_zoom(int);
const std::string& pleazyng_audio_profile();
PlzParametric pleazyng_correction();
bool pleazyng_save_correction(const std::string&,const PlzParametric&);
extern "C" bool pleazyng_profile_curve(int*,bool);
#include "evo_audio_gain.h"
extern "C" double pleazyng_bookmark(const char*,double);
extern "C" bool pleazyng_set_auto_next(bool);\nextern "C" bool pleazyng_room_bound();
extern "C" bool pleazyng_reduce_motion();
extern "C" bool pleazyng_queue_finished();''')
    replace(screen,'void PlayerScreen::setFolderQueue(','''extern "C" void pleazyng_remote_skip(IPlaybackController *p,bool credits){
    if(!p || p->isLiveSource() || p->isMusicMode())return;
    const auto& src=p->getSource();
    const auto key=src.isProvider()?src.item_id:p->getCurrentFilePath();
    if(key!=g_skip.key)return;
    int i=active_segment(p->getPositionSeconds());
    const auto& segments=skip_segments();
    if(i<0 || i>=int(segments.size()) || i>=int(g_skip.flags.size()))return;
    const auto segment=segments[i];
    if(segment.kind!=(credits?EVO_SEGMENT_OUTRO:EVO_SEGMENT_INTRO))return;
    g_skip.shown=-1;g_skip.flags[i].handled=true;
    skip_past(p,src,segment);
}
void PlayerScreen::setFolderQueue(''')
    replace(screen,'void PlayerScreen::onEnter() {','#include "pleazyng/player_input.hpp"\nvoid PlayerScreen::onEnter() {')
    replace(screen,'void PlayerScreen::onExit() {','void PlayerScreen::onExit() {\n    plztv::playbackTools={};plztv::musicPanel={};pleazyng_meter(0);pleazyng_set_speed(100);pleazyng_zoom(100);')
    replace(screen,'    /* #238: a Rewind/Forward double tap on the PS5 Media Remote. */',
            '    if(plz_player_input(playback,pressed))return true;')
    replace(screen,'    playback->tickScrubAutoCommit();','''    playback->tickScrubAutoCommit();
    PlzEngine engine{playback};
    plztv::playbackTools.update(engine,NowMs());
    if(playback->isMusicMode() && !playback->isLiveSource())plz_music_update(engine);
    else if(plztv::musicPanel.outputs.visible && !plztv::musicPanel.videoRef.empty())
        pleazyng_music_panel(plztv::musicPanel,plztv::MusicPanel::Refresh);
    else if(plztv::musicPanel.active){plztv::musicPanel={};pleazyng_meter(0);}''')
    replace(screen,'    bool wantsControls = playback->isMusicMode()',
            '    bool wantsControls = plztv::playbackTools.opened || plztv::musicPanel.outputs.visible || playback->isMusicMode()')
    osd=app/'ui_kit/src/evo_hui_osd.cpp'
    replace(osd,'#include "evo_hui_osd.hpp"','''#include "evo_hui_osd.hpp"
#include "pleazyng/playback_tools.hpp"
#include "pleazyng/tv_tokens.hpp"''')
    replace(osd,'void OsdScreen::draw(DrawList &list, const Context &ctx) const',
            '#include "pleazyng/player_draw.hpp"\nvoid OsdScreen::draw(DrawList &list, const Context &ctx) const')
    replace(osd,'    if (raw_.music_mode)\n        draw_music(list, ctx);','''    if (raw_.music_mode && plztv::musicPanel.active){
        auto art=cover_.empty()?0:ctx.textures.pixels(cover_.data(),cover_w_,cover_h_,cover_gen_);
        auto& panel=plztv::musicPanel;
        int artWidth=cover_w_,artHeight=cover_h_;
        auto pixels=cover_.data();
        unsigned version=cover_gen_;
        if(!art && panel.primary && !panel.primary->pixels.empty()){
            auto& image=*panel.primary;
            art=ctx.textures.pixels(image.pixels.data(),image.width,image.height,image.generation);artWidth=image.width;artHeight=image.height;
            pixels=image.pixels.data();version=unsigned(image.generation);
        }
        std::uint32_t backdrop=0;
        if(art && !plztv::playbackTools.lyrics && !panel.visualizer.visible){
            panel.sample(pixels,artWidth,artHeight,version);
            backdrop=ctx.textures.pixels(panel.backdrop.data(),panel.backdropWidth,panel.backdropHeight,version);
        }
        std::array<uint32_t,4> covers{};
        if(!plztv::playbackTools.lyrics && !panel.visualizer.visible){
            for(size_t i=0;i<covers.size();i++){
                auto& img=panel.thumbnails[i];
                if(img && !img->pixels.empty())covers[i]=ctx.textures.pixels(
                    img->pixels.data(),img->width,img->height,img->generation);
            }
        }
        const std::array<uint32_t,9> glyphs={ctx.textures.icon("../icons/icon_ng_shuffle.png"),
            ctx.textures.icon("../icons/icon_ng_prev.png"),ctx.textures.icon("../icons/icon_ng_pause.png"),
            ctx.textures.icon("../icons/icon_ng_play.png"),ctx.textures.icon("../icons/icon_ng_next.png"),
            ctx.textures.icon("../icons/icon_ng_repeat.png"),ctx.textures.icon("../icons/icon_ng_lyrics.png"),
            ctx.textures.icon("../icons/icon_ng_queue.png"),ctx.textures.icon("../icons/icon_ng_more.png")};
        plz_music_draw(list,ctx,art,artWidth,artHeight,title_,backdrop,covers,glyphs);
        if(plztv::playbackTools.lyrics)return;
    }else if(raw_.music_mode)draw_music(list,ctx);''')
    replace(osd,'    const float chrome = chrome_.value;',
            '    if(!raw_.music_mode && plztv::musicPanel.outputs.visible){auto& out=plztv::musicPanel.outputs;pleazyngSpeakers(list,ctx.fonts,out,out,true);return;}\n    if(plztv::playbackTools.opened){plz_player_draw(list,ctx);return;}\n    const float chrome = raw_.music_mode && plztv::musicPanel.active?0.f:chrome_.value;')
    replace(osd,'    hints[n++] = {ui::Button::square, "Info"};',
            '    hints[n++] = {ui::Button::square, "Info"};\n    hints[n++] = {ui::Button::left_stick, "More"};')
    replace(screen,'        const bool finished = playback_finished(playback->getPositionSeconds(), now);',
            """        const bool atEnd=playback_finished(playback->getPositionSeconds(), now);
        if(atEnd && plztv::playbackTools.atEnd(engine))return;
        const bool finished = atEnd && !pleazyng_queue_finished();""")
    replace(controller,'    setPaused(!isPaused());','    if(!pleazyng_room_input(this,-1))setPaused(!isPaused());')
    replace(controller,'    pb_scrub_hold = 0;\n    seekTo(target);',
            '    pb_scrub_hold = 0;\n    if(!pleazyng_room_input(this,target))seekTo(target);\n    else pp_playback_resume(&g_pp_pb);')
    # This sanitizer also supplies the stream I/O log and diagnostic path.
    # Its upstream implementation removes only credentials in the authority.
    replace(app/'src/evo_error.c','    if (!at) {\n        snprintf(dst, dst_len, "%s", url);',
            """    if (!at) {
        const char *query = strstr(url, "/rest/stream.view?");
        if (query && strstr(query, "apiKey=")) {
            size_t n = (size_t)(strchr(query, '?') - url);
            if (n >= dst_len) n = dst_len - 1;
            memcpy(dst, url, n);
            dst[n] = 0;
            return dst;
        }
        snprintf(dst, dst_len, "%s", url);""")
    # Keep OpenSubsonic stream URLs out of local paths and Recent. Reuse
    # the normal asynchronous worker, spinner, cancellation and failure path.
    signature='startPlaybackAsync(const std::string& path, double resumeOffset, const std::string& name)'
    replace(app/'core/include/evo/Application.hpp',signature,signature[:-1]+', const std::string& subsonicId = {})')
    replace(application,signature,signature[:-1]+', const std::string& subsonicId)')
    replace(application,'struct AsyncStart {','struct AsyncStart {\n    std::string subsonicId;')
    replace(application,'    g_astart.name = name;', '    g_astart.name = name;\n    g_astart.subsonicId = subsonicId;')
    replace(application,'    const bool ok = pb && pb->startPlayback(g_astart.path, g_astart.resume);',"""    bool ok = false;
    if(pb && !g_astart.subsonicId.empty()){
        PlaybackSource source;
        source.url=g_astart.path;source.title=g_astart.name;
        source.provider="subsonic";source.item_id=g_astart.subsonicId;source.no_history=true;
        ok=pb->startPlaybackSource(source,0);
        g_astart.path.clear();
    }else if(pb)ok=pb->startPlayback(g_astart.path,g_astart.resume);""")
    replace(application,'    const int rc = pthread_create(&g_astart.thread, &attr, async_start_worker, nullptr);',
            '    const int rc = pthread_create(&g_astart.thread, &attr, async_start_worker, nullptr);\n    if(rc && !subsonicId.empty()){g_astart.path.clear();pthread_attr_destroy(&attr);return false;}')
    replace(application,'        evo_net_poll();','        evo_net_poll();\n        pleazyng_background();')
    replace(application,'    m_shutdownDone = true;', '    m_shutdownDone = true;\n    pleazyng_stop_background();')
    replace(application,'#include "evo/Application.hpp"','''#include "evo/Application.hpp"
extern "C" void pleazyng_background();
extern "C" void pleazyng_stop_background();
extern "C" void pleazyng_observe_display(int,int);''')
    replace(application,'        }\n\n        /*\n         * 120 Hz, Playback only.','''            pleazyng_observe_display(isPlayer && trc>0?trc:0,setting_on);
        }

        /*
         * 120 Hz, Playback only.''')
    replace(app / 'core/src/Application.cpp', 'evo_agc_motion_smoothing_set_mode(static_cast<int>(m_settingsService->getMotionSmoothing()));',
            '''evo_agc_motion_smoothing_set_mode(m_settingsService->getMotionSmoothing()>=MotionSmoothing::Neural
                    ? 0 : static_cast<int>(m_settingsService->getMotionSmoothing()));''')
    replace(decoder, 'static atomic_int plz_fel_auto=1;', '''#include "pleazyng/postprocess.hpp"
static atomic_int plz_neural;
static atomic_uint plz_generated,plz_anvil_frames;
// The settings view can read the previous sample while a decoder publishes.
// Skip a concurrent sample instead of delaying playback or tearing a record.
static atomic_flag plz_sampling=ATOMIC_FLAG_INIT;
static plz_anvil_stats plz_anvil_measurement;
static plz_source_stats plz_source_measurement;
int pleazyng_source_sample(plz_source_stats *out,plz_anvil_stats *model){
    if(atomic_flag_test_and_set(&plz_sampling))return 0;
    *out=plz_source_measurement;*model=plz_anvil_measurement;
    atomic_flag_clear(&plz_sampling);
    return out->frames>0;
}
int pleazyng_anvil_sample(plz_anvil_stats *out){
    if(atomic_flag_test_and_set(&plz_sampling))return 0;
    *out=plz_anvil_measurement;
    atomic_flag_clear(&plz_sampling);
    return out->frames>0 || out->unavailable>0;
}
unsigned pleazyng_anvil_count(void){return atomic_load(&plz_anvil_frames);}
void pleazyng_neural_set(int mode){atomic_store(&plz_neural,mode);}
unsigned pleazyng_neural_count(void){return atomic_load(&plz_generated);}
static atomic_int plz_fel_auto=1;''')
    replace(decoder, '    plz_fel fel;', '    plz_fel fel;\n    plz_source_stats source;\n    int foreground,fel_session_started;\n    uint64_t fel_session_id,fel_picture_serial;\n    plz_post post;')
    replace(decoder, '    int r = vdec_receive_inner(v, out);', '''    int r=plz_post_pending(&v->post,out);
    if(!r){
        r=vdec_receive_inner(v,out);
        if(r==1 && out->dovi && out->dovi_size==sizeof(evo_dovi_params)){
            evo_dovi_params *meta=(evo_dovi_params*)out->dovi;
            meta->plz_fel_profile7=v->plz_profile==7;
            meta->plz_fel_session=v->fel_session_id;
            if(++v->fel_picture_serial==0)++v->fel_picture_serial;
            meta->plz_fel_picture=v->fel_picture_serial;
            if(v->plz_profile!=7)meta->plz_reconstructed=0;
        }
        // Synthesized midpoints have no authored carrier or presentation token.
        int mode=pleazyng_dv_bridge_active()?0:atomic_load(&plz_neural);
        int measured=v->foreground && r==1;
        int64_t pts=measured?out->pts_us:0;
        const evo_dovi_params *metadata=measured && out->dovi_size==sizeof(evo_dovi_params)?out->dovi:NULL;
        int reconstructed=metadata && metadata->plz_reconstructed;
        int midpoint=0;
        if(r==1 && mode){
            if(v->post.motion.quality!=mode-1)plz_post_reset(&v->post);
            v->post.motion.quality=mode-1;
            const AVFrame *sw=v->backend==EVO_VDEC_BACKEND_NATIVE?NULL:v->frames[v->frame_idx];
            if(plz_post_frame(&v->post,out,sw)){
                atomic_fetch_add(&plz_generated,1);
                if(v->post.motion.anvil_used)atomic_fetch_add(&plz_anvil_frames,1);
                midpoint=1;
            }
        }else if((r || !mode) && v->post.motion.enabled)
            plz_post_reset(&v->post);
        if(measured){
            plz_source_tick(&v->source,out->width,out->height,pts,av_gettime_relative(),
                            reconstructed,midpoint,midpoint && (v->post.motion.anvil_used || v->post.motion.pixel_used));
            if(!atomic_flag_test_and_set(&plz_sampling)){
                plz_source_measurement=v->source;
                plz_anvil_measurement=v->post.metrics;
                atomic_flag_clear(&plz_sampling);
            }
        }else if(v->foreground && (r<0 || r==2))++v->source.breaks;
    }''')
    # The foreground decoder may reconstruct while earlier pictures wait
    # for the presentation clock. Do not change the public receive contract
    # used by panes or external callers.
    replace(decoder, '#define FFMPEG_FRAME_RING 4', '''#include "pleazyng/dv_lookahead.h"
#define FFMPEG_FRAME_RING PLZ_DV_PLANES''')
    replace(decoder, '    plz_post post;', '    plz_post post;\n    plz_lookahead ahead;')
    replace(decoder, '        v->frames[i] = av_frame_alloc();', '''        v->frames[i] = av_frame_alloc();
        if (!v->frames[i]) {
            evo_vdec_close(v);
            return NULL;
        }''')
    replace(decoder, '    int next_idx = (v->frame_idx + 1) % FFMPEG_FRAME_RING;', '''    int ring=(v->ahead.count || pleazyng_dv_bridge_active())?FFMPEG_FRAME_RING:4;
    int next_idx = (v->frame_idx + 1) % ring;''')
    replace(decoder, 'int evo_vdec_receive(evo_vdec *v, pp_frame *out)\n{', '''int plz_movie_receive(evo_vdec *v,pp_frame *out,int more,int64_t now,int64_t margin){
    if(!v)return -1;
    plz_lookahead *q=&v->ahead;
    if(q->count && (q->draining || !more || plz_picture_due(q,now,margin) || !pleazyng_dv_bridge_room()))
        return plz_pop_picture(q,out);
    if(!v->fel_session_started){
        v->fel_session_id=pleazyng_fel_session_begin();
        v->fel_session_started=1;
    }
    v->foreground=1;
    int r=evo_vdec_receive(v,out);
    return plz_stage_picture(q,out,r,more && pleazyng_dv_bridge_active());
}

int evo_vdec_receive(evo_vdec *v, pp_frame *out)
{''')
    movie=app / 'media/src/evo_playback.c'
    replace(movie, '#include "evo_vdec.h"', '''#include "evo_vdec.h"
#include "pleazyng/dv_lookahead.h"
#include "pleazyng/dv_output.h"
extern int plz_movie_receive(evo_vdec *,pp_frame *,int,int64_t,int64_t);''')
    replace(movie, '        int recv_ret = evo_vdec_receive(g_vdec, &pf);   /* job 1 — pure decode */', '''        int more=g_pp_pb.active && !g_pp_pb.seek_discarding &&
                 (pleazyng_dv_bridge_active() || pleazyng_dv_auto_ready()) && !pb_scrub_hold &&
                 (video_video_pending_pkt || packet_queue_count(&video_packet_queue)>0);
        int64_t now=more && g_pp_pb.clock.started?pp_clock_media_us(&g_pp_pb.clock):INT64_MIN;
        int recv_ret=plz_movie_receive(g_vdec,&pf,more,now,g_pp_pb.clock.max_early_us);
        if(recv_ret==PLZ_DV_FILL)continue;''')
    for action in ('flush','close'):
        start=f'void evo_vdec_{action}(evo_vdec *v)\n{{\n    if (!v)\n        return;'
        replace(decoder,start,start+'\n    v->ahead=(plz_lookahead){0};\n    v->source=(plz_source_stats){0};\n    plz_post_reset(&v->post);')


def settings_reset(app):
    interface=app / 'core/include/evo/interfaces/ISettingsService.hpp'
    header=app / 'core/include/evo/services/SettingsService.hpp'
    service=app / 'core/src/services/SettingsService.cpp'
    screen=app / 'core/src/screens/SettingsScreen.cpp'
    replace(screen, 'namespace {\n\nconstexpr int kMaxDefs',
            'namespace {\n\nbool s_resetSettingsArmed=false;\n\nconstexpr int kMaxDefs')
    replace(interface, '    virtual bool saveSettings() = 0;',
            '    virtual bool saveSettings() = 0;\n    virtual bool resetSettings() { return false; }')
    replace(header, '    bool saveSettings() override;',
            '    bool saveSettings() override;\n    bool resetSettings() override;')
    replace(service, '/* Bumped when a release must reset saved values once on upgrade (see loadSettings). */', '''bool SettingsService::resetSettings() {
    const bool browserWasEnabled=m_webBrowser;
    const bool castWasEnabled=m_castReceiverEnabled;
    SettingsService defaults;
#define PLZ_DEFAULT(field) field=defaults.field
    PLZ_DEFAULT(m_resumePlaybackEnabled);PLZ_DEFAULT(m_autoPlayNext);
    PLZ_DEFAULT(m_defaultViewMode);PLZ_DEFAULT(m_autoSubtitlesEnabled);
    PLZ_DEFAULT(m_sortFoldersFirst);PLZ_DEFAULT(m_themeName);
    PLZ_DEFAULT(m_soundFeedbackEnabled);PLZ_DEFAULT(m_lightbarFeedbackEnabled);
    PLZ_DEFAULT(m_subtitleFontFace);PLZ_DEFAULT(m_subtitleSize);
    PLZ_DEFAULT(m_subtitleColor);PLZ_DEFAULT(m_subtitleLift);
    PLZ_DEFAULT(m_subtitleBackground);PLZ_DEFAULT(m_askStream);
    PLZ_DEFAULT(m_secondarySubtitlePosition);PLZ_DEFAULT(m_secondarySubtitleColor);
    PLZ_DEFAULT(m_secondarySubtitleSize);PLZ_DEFAULT(m_secondarySubtitleBackground);
    PLZ_DEFAULT(m_keyboardType);PLZ_DEFAULT(m_decoderPreference);
    PLZ_DEFAULT(m_upscaler);PLZ_DEFAULT(m_aiNetwork);PLZ_DEFAULT(m_aiRestoreEnabled);
    PLZ_DEFAULT(m_motionSmoothing);PLZ_DEFAULT(m_deepBlacks);PLZ_DEFAULT(m_refreshRateMode);
    PLZ_DEFAULT(m_hdrOutputMode);PLZ_DEFAULT(m_audioOutputChannels);PLZ_DEFAULT(m_volumeBoost);
    PLZ_DEFAULT(m_audioDelayMs);PLZ_DEFAULT(m_networkBuffer);PLZ_DEFAULT(m_audioPassthroughEnabled);
    PLZ_DEFAULT(m_stereoUpmixEnabled);PLZ_DEFAULT(m_phoneSpeakerEnabled);
    PLZ_DEFAULT(m_matchVideoRate);PLZ_DEFAULT(m_webBrowser);PLZ_DEFAULT(m_debugOverlayEnabled);
    PLZ_DEFAULT(m_hdrPeak);PLZ_DEFAULT(m_audioLanguage);PLZ_DEFAULT(m_subtitleLanguage);
    PLZ_DEFAULT(m_addonAutoPick);PLZ_DEFAULT(m_skipSegments);PLZ_DEFAULT(m_castReceiverEnabled);
    PLZ_DEFAULT(m_castPort);PLZ_DEFAULT(m_castDeviceName);PLZ_DEFAULT(m_castNativePlayerEnabled);
#undef PLZ_DEFAULT
    setThemeName(m_themeName);setSoundFeedbackEnabled(m_soundFeedbackEnabled);
    setLightbarFeedbackEnabled(m_lightbarFeedbackEnabled);setKeyboardType(m_keyboardType);
    setSubtitleFontFace(m_subtitleFontFace);setSubtitleSize(m_subtitleSize);
    setSubtitleColor(m_subtitleColor);setSubtitleLift(m_subtitleLift);
    setSubtitleBackground(m_subtitleBackground);
    setSecondarySubtitlePosition(m_secondarySubtitlePosition);
    setSecondarySubtitleColor(m_secondarySubtitleColor);
    setSecondarySubtitleSize(m_secondarySubtitleSize);
    setSecondarySubtitleBackground(m_secondarySubtitleBackground);
    setAudioLanguage(m_audioLanguage);setSubtitleLanguage(m_subtitleLanguage);
    setAudioDelayMs(m_audioDelayMs);
    m_webBrowser=browserWasEnabled;setWebBrowserEnabled(defaults.m_webBrowser);
    if(castWasEnabled)evo_cast_receiver_stop();
    m_castReceiverEnabled=false;setCastReceiverEnabled(defaults.m_castReceiverEnabled);
    setCastDeviceName(m_castDeviceName);
    evo_log_server_set_port(EVO_LOG_SERVER_PORT);
    return saveSettings();
}

/* Bumped when a release must reset saved values once on upgrade (see loadSettings). */''')
    replace(screen, '    QuitEvo,', '    QuitEvo,\n    ResetSettings,')
    replace(screen, 'SettingKey::ConsoleModel, SettingKey::MemoryMode, SettingKey::SoftwareUpdate, SettingKey::QuitEvo,',
            'SettingKey::ConsoleModel, SettingKey::MemoryMode, SettingKey::SoftwareUpdate, SettingKey::QuitEvo, SettingKey::ResetSettings,')
    replace(screen, '    case SettingKey::QuitEvo:\n        d = actionDef(key, "QUIT EVO", "RELEASE EVERYTHING, THEN CLOSE FROM THE SWITCHER",', '''    case SettingKey::ResetSettings:
        d = actionDef(key, "RESET SETTINGS",
                      s_resetSettingsArmed ? "PRESS CROSS AGAIN TO RESTORE DEFAULTS" :
                      "RESTORE PLAYER DEFAULTS. ACCOUNTS AND MEDIA ARE KEPT.",
                      "../icons/icon_rotate_ccw.png", s_resetSettingsArmed ? "CONFIRM" : "");
        break;

    case SettingKey::QuitEvo:
        d = actionDef(key, "QUIT EVO", "RELEASE EVERYTHING, THEN CLOSE FROM THE SWITCHER",''')
    replace(screen, '    case SettingKey::QuitEvo:\n        evo_feedback(EVO_FB_OPEN);', '''    case SettingKey::ResetSettings: {
        if(!s_resetSettingsArmed){
            s_resetSettingsArmed=true;
            evo_feedback(EVO_FB_OPEN);
            toast("RESET SETTINGS", "PRESS CROSS AGAIN TO RESTORE DEFAULTS");
            return true;
        }
        s_resetSettingsArmed=false;
        auto* settings=Application::getInstance().getSettingsService();
        if(settings && settings->resetSettings()){
            evo_feedback(EVO_FB_CONFIRM);
            toast("SETTINGS RESET", "PLAYER DEFAULTS RESTORED");
        }else{
            evo_feedback(EVO_FB_BOUNDARY);
            toast("RESET FAILED", "PLAYER SETTINGS COULD NOT BE SAVED");
        }
        return true;
    }
    case SettingKey::QuitEvo:
        evo_feedback(EVO_FB_OPEN);''')
    replace(screen, 'bool SettingsSectionScreen::handleInput(uint32_t pressed, uint32_t held, uint32_t released) {', '''bool SettingsSectionScreen::handleInput(uint32_t pressed, uint32_t held, uint32_t released) {
    if(s_resetSettingsArmed && pressed && !(pressed & PadButtons::Cross))s_resetSettingsArmed=false;''')


def player_settings_backup(app):
    # Only playback, presentation, subtitle, audio and accessibility choices
    # travel with the Hub backup. Cast/browser listeners and diagnostic ports
    # remain device-local.
    interface=app / 'core/include/evo/interfaces/ISettingsService.hpp'
    header=app / 'core/include/evo/services/SettingsService.hpp'
    service=app / 'core/src/services/SettingsService.cpp'
    replace(interface, '    virtual bool saveSettings() = 0;', '''    virtual bool saveSettings() = 0;
    virtual bool validatePortableSettings(const std::string& data) const { (void)data; return false; }
    virtual bool exportPortableSettings(std::string& data) const { (void)data; return false; }
    virtual bool importPortableSettings(const std::string& data) { (void)data; return false; }''')
    replace(header, '    bool saveSettings() override;', '''    bool saveSettings() override;
    bool validatePortableSettings(const std::string& data) const override;
    bool exportPortableSettings(std::string& data) const override;
    bool importPortableSettings(const std::string& data) override;''')
    replace(header, 'private:\n    bool m_resumePlaybackEnabled', 'private:\n    bool importPortableSettingsInternal(const std::string& data, bool apply);\n    bool m_resumePlaybackEnabled')
    replace(service, '#include "evo_langpref.h"', '#include "evo_langpref.h"\n#include "cJSON.h"\n#include <cstdlib>')
    replace(service, '/* Bumped when a release must reset saved values once on upgrade (see loadSettings). */', '''bool SettingsService::exportPortableSettings(std::string& data) const {
    cJSON* root=cJSON_CreateObject();
    if(!root)return false;
    cJSON_AddNumberToObject(root,"schema",1);
    const char* theme=evo_theme_name(evo_theme_index());
    if(!theme || !theme[0])theme=m_themeName.c_str();
    cJSON_AddStringToObject(root,"theme",theme);
#define PLZ_EXPORT_BOOL(key,field) cJSON_AddItemToObject(root,key,cJSON_CreateBool(field))
#define PLZ_EXPORT_INT(key,field) cJSON_AddNumberToObject(root,key,static_cast<int>(field))
    PLZ_EXPORT_BOOL("resumePlayback",m_resumePlaybackEnabled);
    PLZ_EXPORT_BOOL("autoPlayNext",m_autoPlayNext);
    PLZ_EXPORT_INT("viewMode",m_defaultViewMode);
    PLZ_EXPORT_BOOL("autoSubtitles",m_autoSubtitlesEnabled);
    PLZ_EXPORT_BOOL("sortFoldersFirst",m_sortFoldersFirst);
    PLZ_EXPORT_BOOL("soundFeedback",m_soundFeedbackEnabled);
    PLZ_EXPORT_BOOL("lightbarFeedback",m_lightbarFeedbackEnabled);
    PLZ_EXPORT_INT("subtitleFontFace",m_subtitleFontFace);
    PLZ_EXPORT_BOOL("askStream",m_askStream);
    PLZ_EXPORT_BOOL("addonAutoPick",m_addonAutoPick);
    PLZ_EXPORT_INT("secondarySubtitlePosition",m_secondarySubtitlePosition);
    PLZ_EXPORT_INT("secondarySubtitleColor",m_secondarySubtitleColor);
    PLZ_EXPORT_INT("secondarySubtitleSize",m_secondarySubtitleSize);
    PLZ_EXPORT_INT("secondarySubtitleBackground",m_secondarySubtitleBackground);
    PLZ_EXPORT_INT("subtitleSize",m_subtitleSize);
    PLZ_EXPORT_INT("subtitleColor",m_subtitleColor);
    PLZ_EXPORT_INT("subtitleLift",m_subtitleLift);
    PLZ_EXPORT_INT("subtitleBackground",m_subtitleBackground);
    PLZ_EXPORT_INT("decoderPreference",m_decoderPreference);
    PLZ_EXPORT_INT("upscaler",m_upscaler);
    PLZ_EXPORT_INT("aiNetwork",m_aiNetwork);
    PLZ_EXPORT_BOOL("aiRestore",m_aiRestoreEnabled);
    PLZ_EXPORT_INT("motionSmoothing",m_motionSmoothing);
    PLZ_EXPORT_INT("deepBlacks",m_deepBlacks);
    PLZ_EXPORT_BOOL("debugOverlay",m_debugOverlayEnabled);
    PLZ_EXPORT_INT("refreshRateMode",m_refreshRateMode);
    PLZ_EXPORT_INT("hdrOutputMode",m_hdrOutputMode);
    PLZ_EXPORT_INT("audioOutputChannels",m_audioOutputChannels);
    PLZ_EXPORT_INT("networkBuffer",m_networkBuffer);
    PLZ_EXPORT_INT("skipSegments",m_skipSegments);
    PLZ_EXPORT_INT("volumeBoost",m_volumeBoost);
    PLZ_EXPORT_INT("audioDelayMs",m_audioDelayMs);
    PLZ_EXPORT_BOOL("audioPassthrough",m_audioPassthroughEnabled);
    PLZ_EXPORT_BOOL("stereoUpmix",m_stereoUpmixEnabled);
    PLZ_EXPORT_BOOL("phoneSpeaker",m_phoneSpeakerEnabled);
    PLZ_EXPORT_BOOL("matchVideoRate",m_matchVideoRate);
    PLZ_EXPORT_INT("hdrPeak",m_hdrPeak);
    PLZ_EXPORT_INT("audioLanguage",m_audioLanguage);
    PLZ_EXPORT_INT("subtitleLanguage",m_subtitleLanguage);
#undef PLZ_EXPORT_BOOL
#undef PLZ_EXPORT_INT
    char* raw=cJSON_PrintUnformatted(root);
    cJSON_Delete(root);
    if(!raw)return false;
    data=raw;
    std::free(raw);
    return !data.empty() && data.size()<=8192;
}

bool SettingsService::validatePortableSettings(const std::string& data) const {
    SettingsService copy=*this;
    return copy.importPortableSettingsInternal(data,false);
}

bool SettingsService::importPortableSettings(const std::string& data) {
    return importPortableSettingsInternal(data,true);
}

bool SettingsService::importPortableSettingsInternal(const std::string& data,bool apply) {
    if(data.empty() || data.size()>8192)return false;
    cJSON* root=cJSON_ParseWithLength(data.data(),data.size());
    if(!cJSON_IsObject(root)){cJSON_Delete(root);return false;}
    cJSON* schema=cJSON_GetObjectItemCaseSensitive(root,"schema");
    bool valid=cJSON_IsNumber(schema) && schema->valuedouble==1;
    SettingsService next=*this;
    cJSON* theme=cJSON_GetObjectItemCaseSensitive(root,"theme");
    bool knownTheme=false;
    if(!cJSON_IsString(theme) || !theme->valuestring || !theme->valuestring[0] ||
       std::strlen(theme->valuestring)>127)valid=false;
    else{
        for(int i=0;i<evo_theme_count();++i){
            const char* name=evo_theme_name(i);
            if(name && !std::strcmp(name,theme->valuestring)){knownTheme=true;break;}
        }
        if(!knownTheme)valid=false;
        else next.m_themeName=theme->valuestring;
    }
    auto boolean=[&](const char* key,bool& value){
        cJSON* item=cJSON_GetObjectItemCaseSensitive(root,key);
        if(!cJSON_IsBool(item))return false;
        value=cJSON_IsTrue(item);return true;
    };
    auto integer=[&](const char* key,int& value,int low,int high){
        cJSON* item=cJSON_GetObjectItemCaseSensitive(root,key);
        if(!cJSON_IsNumber(item) || item->valuedouble<low || item->valuedouble>high ||
           item->valuedouble!=(double)item->valueint)return false;
        value=item->valueint;return true;
    };
#define PLZ_IMPORT_BOOL(key,field) valid=boolean(key,next.field)&&valid
#define PLZ_IMPORT_INT(key,field,low,high) do{int value=static_cast<int>(next.field);valid=integer(key,value,low,high)&&valid;if(valid)next.field=static_cast<decltype(next.field)>(value);}while(false)
    PLZ_IMPORT_BOOL("resumePlayback",m_resumePlaybackEnabled);
    PLZ_IMPORT_BOOL("autoPlayNext",m_autoPlayNext);
    PLZ_IMPORT_INT("viewMode",m_defaultViewMode,0,2);
    PLZ_IMPORT_BOOL("autoSubtitles",m_autoSubtitlesEnabled);
    PLZ_IMPORT_BOOL("sortFoldersFirst",m_sortFoldersFirst);
    PLZ_IMPORT_BOOL("soundFeedback",m_soundFeedbackEnabled);
    PLZ_IMPORT_BOOL("lightbarFeedback",m_lightbarFeedbackEnabled);
    PLZ_IMPORT_INT("subtitleFontFace",m_subtitleFontFace,0,PROSPERO_SUBTITLE_STYLES-1);
    PLZ_IMPORT_BOOL("askStream",m_askStream);
    PLZ_IMPORT_BOOL("addonAutoPick",m_addonAutoPick);
    PLZ_IMPORT_INT("secondarySubtitlePosition",m_secondarySubtitlePosition,PROSPERO_SECONDARY_POS_STACKED,PROSPERO_SECONDARY_POS_TOP);
    PLZ_IMPORT_INT("secondarySubtitleColor",m_secondarySubtitleColor,0,PROSPERO_SECONDARY_COLORS-1);
    PLZ_IMPORT_INT("secondarySubtitleSize",m_secondarySubtitleSize,0,PROSPERO_SUBTITLE_SIZES-1);
    PLZ_IMPORT_INT("secondarySubtitleBackground",m_secondarySubtitleBackground,0,PROSPERO_SUBTITLE_BACKGROUNDS-1);
    PLZ_IMPORT_INT("subtitleSize",m_subtitleSize,0,PROSPERO_SUBTITLE_SIZES-1);
    PLZ_IMPORT_INT("subtitleColor",m_subtitleColor,0,PROSPERO_SUBTITLE_COLORS-1);
    PLZ_IMPORT_INT("subtitleLift",m_subtitleLift,0,PROSPERO_SUBTITLE_LIFTS-1);
    PLZ_IMPORT_INT("subtitleBackground",m_subtitleBackground,0,PROSPERO_SUBTITLE_BACKGROUNDS-1);
    PLZ_IMPORT_INT("decoderPreference",m_decoderPreference,0,2);
    PLZ_IMPORT_INT("upscaler",m_upscaler,0,2);
    PLZ_IMPORT_INT("aiNetwork",m_aiNetwork,0,static_cast<int>(AiNetwork::Live));
    PLZ_IMPORT_BOOL("aiRestore",m_aiRestoreEnabled);
    PLZ_IMPORT_INT("motionSmoothing",m_motionSmoothing,0,static_cast<int>(MotionSmoothing::AnvilCompact));
    PLZ_IMPORT_INT("deepBlacks",m_deepBlacks,0,2);
    PLZ_IMPORT_BOOL("debugOverlay",m_debugOverlayEnabled);
    PLZ_IMPORT_INT("refreshRateMode",m_refreshRateMode,0,2);
    PLZ_IMPORT_INT("hdrOutputMode",m_hdrOutputMode,0,1);
    PLZ_IMPORT_INT("audioOutputChannels",m_audioOutputChannels,0,1);
    PLZ_IMPORT_INT("networkBuffer",m_networkBuffer,0,3);
    PLZ_IMPORT_INT("skipSegments",m_skipSegments,0,2);
    PLZ_IMPORT_INT("volumeBoost",m_volumeBoost,0,4);
    PLZ_IMPORT_INT("audioDelayMs",m_audioDelayMs,-500,500);
    PLZ_IMPORT_BOOL("audioPassthrough",m_audioPassthroughEnabled);
    PLZ_IMPORT_BOOL("stereoUpmix",m_stereoUpmixEnabled);
    PLZ_IMPORT_BOOL("phoneSpeaker",m_phoneSpeakerEnabled);
    PLZ_IMPORT_BOOL("matchVideoRate",m_matchVideoRate);
    PLZ_IMPORT_INT("hdrPeak",m_hdrPeak,0,5);
    PLZ_IMPORT_INT("audioLanguage",m_audioLanguage,0,kPreferredLanguageCount-1);
    PLZ_IMPORT_INT("subtitleLanguage",m_subtitleLanguage,0,kPreferredLanguageCount-1);
#undef PLZ_IMPORT_BOOL
#undef PLZ_IMPORT_INT
    cJSON_Delete(root);
    if(!valid || next.m_audioDelayMs%50)return false;
    if(!apply)return true;
    SettingsService previous=*this;
    *this=next;
    setThemeName(m_themeName);
    setSoundFeedbackEnabled(m_soundFeedbackEnabled);
    setLightbarFeedbackEnabled(m_lightbarFeedbackEnabled);
    setSubtitleFontFace(m_subtitleFontFace);
    setSubtitleSize(m_subtitleSize);setSubtitleColor(m_subtitleColor);
    setSubtitleLift(m_subtitleLift);setSubtitleBackground(m_subtitleBackground);
    setSecondarySubtitlePosition(m_secondarySubtitlePosition);
    setSecondarySubtitleColor(m_secondarySubtitleColor);
    setSecondarySubtitleSize(m_secondarySubtitleSize);
    setSecondarySubtitleBackground(m_secondarySubtitleBackground);
    setAudioLanguage(m_audioLanguage);setSubtitleLanguage(m_subtitleLanguage);
    setAudioDelayMs(m_audioDelayMs);
    if(saveSettings())return true;
    *this=previous;
    setThemeName(m_themeName);
    setSoundFeedbackEnabled(m_soundFeedbackEnabled);
    setLightbarFeedbackEnabled(m_lightbarFeedbackEnabled);
    setSubtitleFontFace(m_subtitleFontFace);
    setSubtitleSize(m_subtitleSize);setSubtitleColor(m_subtitleColor);
    setSubtitleLift(m_subtitleLift);setSubtitleBackground(m_subtitleBackground);
    setSecondarySubtitlePosition(m_secondarySubtitlePosition);
    setSecondarySubtitleColor(m_secondarySubtitleColor);
    setSecondarySubtitleSize(m_secondarySubtitleSize);
    setSecondarySubtitleBackground(m_secondarySubtitleBackground);
    setAudioLanguage(m_audioLanguage);setSubtitleLanguage(m_subtitleLanguage);
    setAudioDelayMs(m_audioDelayMs);
    saveSettings();
    return false;
}

/* Bumped when a release must reset saved values once on upgrade (see loadSettings). */''')


def textures(app):
    header=app / "ui_kit/include/evo_hui_screens.hpp"
    cache=app / "ui_kit/src/evo_hui_screens.cpp"
    kit=app / "ui_kit/src/evo_hui_app.cpp"
    batch=app / "ui_kit/src/hui_agc_batch.cpp"
    # Four 1080p feeds with four surfaces each need 126.6 MiB. Keep the
    # shared 64 MiB pool available for the UI and small textures. The
    # mapping allocator rounds to 2 MiB and returns GPU-visible memory.
    replace(batch, """    if (bytes > kOwnMappingBytes)
        tex->alloc_base = evo_direct_mem_map_gpu(bytes, &tex->own_len, &tex->own_phys);
    else
        tex->alloc_base = evo_direct_mem_alloc_gpu(bytes + 255u);""", """    const bool large = bytes > kOwnMappingBytes ||
                       (bytes_per_pixel == 4 && bytes >= 2u * 1024u * 1024u);
    if (large)
        tex->alloc_base = evo_direct_mem_map_gpu(bytes, &tex->own_len, &tex->own_phys);
    if (!tex->alloc_base && bytes <= kOwnMappingBytes)
        tex->alloc_base = evo_direct_mem_alloc_gpu(bytes + 255u);
    if (!tex->alloc_base && !large && bytes >= 256u * 1024u)
        tex->alloc_base = evo_direct_mem_map_gpu(bytes, &tex->own_len, &tex->own_phys);""")
    replace(batch,'#include "hui_agc_batch.hpp"', '#include "hui_agc_batch.hpp"\n#include "pleazyng/texture_copy.hpp"')
    # Aligned source and destination pitches allow one contiguous upload.
    # Preserve the per-row copies for odd pitches and partial texture updates.
    replace(batch,"""    for (int y = 0; y < height; ++y)
        std::memcpy(dst + static_cast<std::size_t>(y) * tex->pitch,
                    pixels + static_cast<std::size_t>(y) * row_bytes, row_bytes);""","""    if (row_bytes == static_cast<std::size_t>(tex->pitch))
        plztv::copyTexture(dst, pixels, row_bytes * static_cast<std::size_t>(height));
    else for (int y = 0; y < height; ++y)
        std::memcpy(dst + static_cast<std::size_t>(y) * tex->pitch,
                    pixels + static_cast<std::size_t>(y) * row_bytes, row_bytes);""")
    replace(batch,"""    for (int r = y; r < y + h; ++r)
        std::memcpy(dst + static_cast<std::size_t>(r) * tex->pitch + static_cast<std::size_t>(x) * 4u,""",
            """    if (x == 0 && row == static_cast<std::size_t>(tex->pitch) && row == static_cast<std::size_t>(src_pitch))
        plztv::copyTexture(dst + y * row, src + y * row, h * row);
    else for (int r = y; r < y + h; ++r)
        std::memcpy(dst + static_cast<std::size_t>(r) * tex->pitch + static_cast<std::size_t>(x) * 4u,""")
    # Descriptors can be rejected after a dedicated mapping succeeded.
    replace(batch, "        evo_direct_mem_free(tex->alloc_base);\n        delete tex;", "        destroy(tex);")
    # Retain a direct picture in the real texture descriptor through release.
    # A ring slot can change mappings only once it is safe to update again.
    replace(batch, '#include "pleazyng/texture_copy.hpp"',
            '#include "pleazyng/texture_copy.hpp"\n#include "pleazyng/pane_surface.hpp"')
    replace(batch, "struct AgcBatch::Texture\n{",
            "struct AgcBatch::Texture\n{\n    plztv::PaneLease picture;")
    replace(batch, "    const bool large = bytes > kOwnMappingBytes ||", """    if (bytes_per_pixel == 4 && row_bytes == static_cast<std::size_t>(tex->pitch))
        tex->picture = plztv::PaneVisit::match(pixels, width, height);
    if (tex->picture) {
        tex->pixels = tex->picture->data;
    } else {
    const bool large = bytes > kOwnMappingBytes ||""")
    replace(batch, "    evo_agc_runtime_cache_flush(tex->pixels, bytes);",
            "    evo_agc_runtime_cache_flush(tex->pixels, bytes);\n    }")
    replace(batch, "    evo_agc_build_ssharp(tex->descriptor + EVO_AGC_TSHARP_DWORDS,",
            "    plztv::PaneVisit::confirm(tex->picture);\n    evo_agc_build_ssharp(tex->descriptor + EVO_AGC_TSHARP_DWORDS,")
    replace(batch, "    if (x < 0) { w += x; x = 0; }", """    if (x == 0 && y == 0 && w == tex->width && h == tex->height &&
        src_pitch == tex->pitch && plztv::PaneVisit::match(src, w, h)) {
        // Build before replacing so a rejected descriptor leaves the old
        // texture valid. Only VideoTextures updates retired video handles.
        auto *next = make_texture(w, h, 4, src);
        if (!next) return false;
        textures_[handle - 1] = next;
        destroy(tex);
        return true;
    }
    // Never write a fallback upload into a decoder-owned picture.
    if (tex->picture) return false;
    if (x < 0) { w += x; x = 0; }""")
    replace(header,'#define EVO_HUI_SCREENS_HPP', '#define EVO_HUI_SCREENS_HPP\n#include "pleazyng/video_textures.hpp"')
    replace(header,'    virtual void release_texture(std::uint32_t handle) = 0;', """    virtual void release_texture(std::uint32_t handle) = 0;
    virtual bool update_video(std::uint32_t,int,int,const std::uint8_t*){return false;}""")
    signature = '    std::uint32_t pixels(const std::uint32_t *data, int width, int height, std::uint64_t tag = 0);'
    replace(header,signature,signature+"""
    bool current_video(std::uint32_t id,std::uint64_t tag,int w,int h) const {
        return video_.current(id,tag,w,h);
    }""")
    replace(header,'    TextureHost &host_;','    TextureHost &host_;\n    plztv::VideoTextures video_;')
    replace(kit,'    void release_texture(std::uint32_t handle) override', """    bool update_video(std::uint32_t id,int w,int h,const std::uint8_t* rgba) override
    {
        return batch_.update_texture(id,0,0,w,h,rgba,w*4);
    }
    void release_texture(std::uint32_t handle) override""")
    replace(cache,'void TextureCache::clear()\n{','void TextureCache::clear()\n{\n    video_.clear(host_);')
    replace(cache,'void TextureCache::tick()\n{','void TextureCache::tick()\n{\n    video_.tick(host_);')
    replace(cache,'    /* The cover service decodes',"""    if ((tag >> 48) == 0xf1ee)
        return video_.upload(host_,data,width,height,tag);
    /* The cover service decodes""")
    # Static viewer and gallery pixels use their pointer as a tag. Release
    # these once their screen is gone, independent of texture dimensions.
    replace(cache, '"px:%p:%dx%d:%llx:%llx", static_cast<const void *>(data)',
            'tag == reinterpret_cast<std::uint64_t>(data) ? "px:view:%p:%dx%d:%llx:%llx" : "px:%p:%dx%d:%llx:%llx", static_cast<const void *>(data)')
    replace(cache, "++it->second.idle_frames > 120", """++it->second.idle_frames >
            (it->first.compare(0, 8, "px:view:") == 0 ? 4 : 120)""")


def navigation(app):
    launch=app / 'core/src/screens/LaunchScreen.cpp'
    view=app / 'ui_kit/src/evo_hui_screens.cpp'
    replace(launch, '    if (plz::hub().visible) {\n        plz::hub().render',
            '    if (plz::hub().visible && !plz::hub().rail()) {\n        plz::hub().render')
    replace(launch, 'railFocused = sm->isRailFocused();',
            'railFocused = sm->isRailFocused() || plz::hub().rail();')
    replace(launch, '                sm->setRailFocused(true);', '                plz::hub().home();')
    # Just like NgHeroBand, follow the focused title while browsing recents.
    start=launch.read_text().split("std::string LaunchScreen::heroPathForSelection() const {")[1].split("\n}")[0]
    replace(launch,start,"""
    if(recent_file_count<=0)return {};
    int i=m_selectedRow==1 && m_selectedCol>=0 && m_selectedCol<recent_file_count?m_selectedCol:0;
    return std::string(recent_files[i].path);""")
    replace(launch, "    // Hero - always the most recent file; it does not track the cursor.",
            "    // Focused shelf item or the latest title when the hero itself has focus.")
    replace(launch,"        const auto& r = recent_files[0];", """        const int index=m_selectedRow==1 && m_selectedCol>=0 && m_selectedCol<recent_file_count?m_selectedCol:0;
        const auto& r=recent_files[index];""")
    with launch.open("a") as out:
        out.write("""
extern "C" bool pleazyng_list_active(){return plz::hub().inList;}
extern "C" int pleazyng_screen_fit(bool* editing){
    auto& h=plz::hub();
    *editing=h.page.fitEditing;
    return h.inList && h.visible && h.page.fitScreen && !h.overlay?h.page.pos:-1;
}
extern "C" bool pleazyng_panel_view(plztv::Panel *view){
    auto &h=plz::hub();
    return view && h.inList && h.panelView(*view);
}
extern "C" bool pleazyng_link_view(plztv::LinkView *view){
    auto &h=plz::hub();
    return view && h.inList && h.linkView(*view);
}
extern "C" const plztv::HomeView *pleazyng_dashboard(){
    auto &h=plz::hub();
    return h.inList && h.page.homeFeed && h.dashboard?&h.dashboard->view:nullptr;
}
extern "C" bool pleazyng_theme_access(){return plz::hub().themeAccess();}
extern "C" const plztv::Appearance *pleazyng_appearance(){
    return &plz::hub().appearance;
}
extern "C" float pleazyng_text_scale(){
    return plz::hub().appearance.textScale();
}
extern "C" const char *pleazyng_app_language(){
    return plz::hub().appLanguage.c_str();
}
extern "C" const plztv::Guide *pleazyng_guide(){
    auto &h=plz::hub();
    return h.inList && h.visible && !h.busy && !h.reading && !h.mosaic.active?h.page.guide.get():nullptr;
}
extern "C" const plztv::Gallery *pleazyng_gallery(){
    auto &h=plz::hub();
    return h.inList && h.hasGallery()?&h.gallery:nullptr;
}
extern "C" const plztv::Details *pleazyng_details(){
    auto &h=plz::hub();
    return h.inList?h.page.details.get():nullptr;
}
using PlzPaint=bool(*)(void*,int,const uint32_t*,int,int,int,int,int,int,bool,bool,unsigned,bool);
extern "C" int pleazyng_mosaic(bool book,PlzPaint paint,void* ctx){
    auto& h=plz::hub();
    int left=0;
    if(!h.visible || !h.mosaic.active)return 0;
    if(book){if(!h.bookPane(left))return 0;}
    else if(h.reading || (h.game.live() && h.game.large))return 0;
    h.mosaic.visitChecked([&](int i,const uint32_t* p,int w,int h,int x,int y,int width,int height,
                       bool focus,bool audio,unsigned version,bool ended){
        if(book){
            x=(left?40:1208)+x*672/1920;y=351+y*378/1080;
            width=width*672/1920;height=height*378/1080;
        }
        return paint(ctx,i,p,w,h,x,y,width,height,focus,audio,version,ended);
    });
    return left?-1:1;
}
extern "C" const uint32_t* pleazyng_software_grid(int w,int height){
    auto& h=plz::hub();
    if(!h.visible || h.reading || (h.game.live() && h.game.large))return nullptr;
    return h.mosaic.compose(w,height);
}
extern "C" uint64_t pleazyng_game_frame(const void* pixels){
    auto& h=plz::hub();
    return h.game.live() && h.game.large && pixels && pixels==h.picture.data()
        ?(0xf1ee000400000000ULL|h.gameVersion):reinterpret_cast<uint64_t>(pixels);
}
extern "C" void pleazyng_viewport(const void *pixels,float *x,float *y,float *w,float *h){
    plz::hub().viewport(pixels,*x,*y,*w,*h);
}
extern "C" int pleazyng_drawer(int *cursor,int *selected,const char **titles,const char **icons){
    auto &h=plz::hub();
    int count=h.drawerCount(),n=std::min(16,count);
    int cursorPos=h.overlay?h.railCursor:h.rail()?h.page.pos:-1;
    int start=std::clamp(cursorPos-7,0,count-n);
    *cursor=*selected=-1;
    for(int i=0;i<n;i++){
        int pos=(i==n-1)?count-1:start+i;
        auto &row=h.drawerRow(pos);
        titles[i]=row.label.c_str();
        icons[i]=row.badge.c_str();
        if(pos==cursorPos)*cursor=i;
        if(pos==h.selectedRoute())*selected=i;
    }
    return n;
}
""")
    bridge=app / "ui_rml/src/evo_rmlui_bridge.cpp"
    replace(bridge,'void evo_rmlui_render_image(uint32_t* framebuffer, int width, int height) {',
            """extern "C" const uint32_t* pleazyng_software_grid(int,int);
void evo_rmlui_render_image(uint32_t* framebuffer, int width, int height) {""")
    replace(bridge,'    EvoRmlApp::Instance().RenderImage(framebuffer, width, height);',
            """    if(auto* pixels=pleazyng_software_grid(width,height)){
        EvoImageState view;
        view.title="Multiview";view.loaded=true;view.pixels=pixels;
        view.w=width;view.h=height;view.dims="Multiview";
        EvoRmlApp::Instance().UpdateImageState(view);
    }
    EvoRmlApp::Instance().RenderImage(framebuffer, width, height);""")
    extra=app / "ui_kit/src/evo_hui_extra.cpp"
    replace(extra, 'void ReaderScreen::set(const evo_rmlui_reader_params_t &p)', """
using PlzPaint=bool(*)(void*,int,const uint32_t*,int,int,int,int,int,int,bool,bool,unsigned,bool);
extern "C" int pleazyng_mosaic(bool,PlzPaint,void*);
extern "C" uint64_t pleazyng_game_frame(const void*);
struct PlzScene {DrawList& list;const Context& ctx;};
static bool pleazyngPane(void* user,int i,const uint32_t* pixels,int w,int h,int x,int y,
                         int width,int height,bool focus,bool sound,unsigned version,bool ended){
    auto& scene=*static_cast<PlzScene*>(user);
    auto& list=scene.list;
    Rect box{float(x),float(y),float(width),float(height)};
    auto border=focus?kWhite:Color::rgb(0x262321);
    list.rounded_rect(box,0,ended && !pixels?Color::rgb(0x683329):kBlack);
    bool submitted=false;
    if(pixels && w>0 && h>0){
        // The version identifies a new picture even for small regions of change.
        uint64_t tag=0xf1ee000000000000ULL|(uint64_t(i)<<32)|version;
        auto tex=scene.ctx.textures.pixels(pixels,w,h,tag);
        submitted=scene.ctx.textures.current_video(tex,tag,w,h);
        float scale=std::min(box.w/w,box.h/h);
        Rect fit{box.cx()-w*scale*.5f,box.y+(box.h-h*scale)*.5f,w*scale,h*scale};
        if(tex)list.image(tex,fit,::hui::gfx::kFullUv,kWhite);
    }
    for(float dy:{0.f,box.h-3})list.rounded_rect({box.x,box.y+dy,box.w,3},0,border);
    for(float dx:{0.f,box.w-3})list.rounded_rect({box.x+dx,box.y,3,box.h},0,border);
    if(sound)list.rounded_rect({box.x+10,box.y+box.h-14,box.w/5,8},2,Color::rgb(0xd2eb8c));
    return submitted;
}
static int pleazyngCompanion(DrawList& list,const Context& ctx){
    PlzScene scene{list,ctx};
    return pleazyng_mosaic(true,pleazyngPane,&scene);
}

void ReaderScreen::set(const evo_rmlui_reader_params_t &p)""")
    replace(extra, '    if (loaded_ && pixels_ && w_ > 0 && h_ > 0)', """    PlzScene scene{list,ctx};
    bool grid=pleazyng_mosaic(false,pleazyngPane,&scene)!=0;
    if (grid || (loaded_ && pixels_ && w_ > 0 && h_ > 0))""")
    replace(extra,'uint32_t tex = ctx.textures.pixels(pixels_, w_, h_, reinterpret_cast<uint64_t>(pixels_));',
            """uint32_t tex = grid?0:ctx.textures.pixels(pixels_, w_, h_, pleazyng_game_frame(pixels_));""")
    replace(extra,'std::string t = title_ + "   " + dim;', 'std::string t = grid ? title_ : title_ + "   " + dim;')
    replace(extra,'    Rect card{lx, 220, 1824.0f - lx, 760};',"""    const int pane=pleazyngCompanion(list,ctx);
    if(pane)lx=pane<0?744.f:40.f;
    Rect card{lx, 220, pane?1136.f:1824.0f-lx, 760};""")
    replace(extra,'        float line_height = size * 1.5f;',"""        if(pane)for(const auto& line:lines_){
            float needed=fonts.regular.measure(line,size);
            if(needed>card.w-88)size*=(card.w-88)/needed;
        }
        float line_height = size * 1.5f;""")
    replace(extra,"            list.image(tex, r, ::hui::gfx::kFullUv, kWhite);",
            """            int pane=pleazyngCompanion(list,ctx);
            pleazyng_viewport(pixels_,&r.x,&r.y,&r.w,&r.h);
            if(pane){
                const float x=pane<0?744.f:0.f;
                float scale=std::min(1.f,1176.f/iw);
                r.x=x+588.f+(r.x-960.f)*scale;
                r.y=540.f+(r.y-540.f)*scale;
                r.w*=scale;r.h*=scale;
                list.push_clip({x,0,1176,1080});
            }
            list.image(tex, r, ::hui::gfx::kFullUv, kWhite);
            if(pane)list.pop_clip();""")
    extra.write_text('extern "C" void pleazyng_viewport(const void*,float*,float*,float*,float*);\n'+extra.read_text())
    kit=app / "ui_kit/src/evo_hui_app.cpp"
    replace(kit,"    if (with_rail)", "    if (with_rail && screen!=Screen::home && !(screen==Screen::list && pleazyng_list_active()))")
    kit.write_text('extern "C" bool pleazyng_list_active();\n'+kit.read_text())
    replace(view,'#include "evo_hui_screens.hpp"', '#include "evo_hui_screens.hpp"\n#include "pleazyng/tv.hpp"\n#include "pleazyng/music_panel.hpp"')
    replace(view,'constexpr float kLeft = NavRail::kWidth + 64.0f;', 'constexpr float kLeft = plztv::contentLeft;')
    replace(view,'constexpr float kCardGap = 30.0f;', 'constexpr float kCardGap = plztv::cardGap;')
    replace(view,'constexpr float kRecentY = 636.0f;', 'constexpr float kRecentY = 595.0f;')
    replace(view,'constexpr float kLibraryY = 920.0f;', 'constexpr float kLibraryY = 870.0f;')
    replace(view,'const Rect kHeroAction{kLeft, 452, 260, 64};','const Rect kHeroAction{kLeft, 443, 260, plztv::buttonHeight};')
    replace(view,'hero_fade_.start(0.45f);','hero_fade_.start(plztv::heroCrossfade);')
    replace(view,'void HomeScreen::draw_hero(', '#include "pleazyng/tv_draw.hpp"\n\nvoid HomeScreen::draw_hero(')
    source=view.read_text()
    start=source.index('    /* Artwork, floating')
    source=source[:start]+source[source.index("    const float x = kLeft + slide;",start):]
    source=source.replace("float title_size = 76.0f;", "float title_size = plztv::heroTitleSize;")
    start=source.index('void HomeScreen::draw(DrawList')
    end=source.index('/* -------------------------------------------------------------------- list */',start)
    home=source[start:end].replace('const Context &ctx) const','const Context &original) const')
    home=home.replace('    const ui::Fonts &fonts = ctx.fonts;',"""    Palette colors=pleazyngPalette(original.palette);
    auto highlight=Color::rgb(plztv::accent(hero_.art,hero_.art_w,hero_.art_h));
    Context ctx{original.fonts,original.textures,colors,original.time};
    const ui::Fonts &fonts = ctx.fonts;""")
    home=home.replace("draw_backdrop(list, ctx, hero_tex, 1.0f);","pleazyngBackdrop(list,ctx,hero_tex,hero_.art_w,hero_.art_h,highlight);")
    home=home.replace('"JUMP BACK IN"','"Continue Watching"').replace('"LIBRARY"','"Libraries"')
    home=home.replace('p.accent.with_alpha(0.35f','highlight.with_alpha(0.35f')
    home=home.replace('t.focused ? 1.0f : 0.82f','t.focused ? 1.0f : plztv::restBrightness')
    home=home.replace('r = {r.x - 10, r.y - 10, r.w + 20, r.h + 20};','r = r.inset(-0.5f*r.h*(plztv::focusScale-1.f));')
    home=home.replace('ring.inset(-5), page::kRadiusTile + 5, Color::rgb(0x000000, 0.0f), 4, kWhite',
        'ring.inset(-1.6f*plztv::focusRingGap), plztv::landscapeRadius+2, Color::rgb(0x000000, 0.0f), 1.6f*plztv::focusRingWidth, kWhite.with_alpha(plztv::focusRingAlpha)')
    home=home.rstrip()[:-1]+'    pleazyngRail(list,ctx);\n}\n\n'
    source=source[:start]+home+source[end:]
    start=source.index('void ListScreen::draw(DrawList')
    end=source.index('\n}',start)
    rows=source[start:end].replace('const Context &ctx) const','const Context &original) const')
    rows=rows.replace('    const ui::Fonts &fonts = ctx.fonts;',"""    const bool own=pleazyng_list_active();
    bool editing=false;
    int side=own?pleazyng_screen_fit(&editing):-1;
    if(side>=0){drawScreenFit(list,original.fonts,pleazyng_appearance()->display,side,editing);return;}
    auto home=own?pleazyng_dashboard():nullptr;
    DisplayFrame output(list,own?&pleazyng_appearance()->display:nullptr,home && home->saver,own && pleazyng_theme_access());
    Palette colors=own?pleazyngPalette(original.palette):original.palette;
    Context ctx{original.fonts,original.textures,colors,original.time};
    const ui::Fonts &fonts = ctx.fonts;""")
    rows=rows.replace('    draw_backdrop(list, ctx);','    if(own && pleazyngLink(list,ctx)){output.theme=0;return;}\n    if(own && (pleazyngHome(list,ctx) || pleazyngGuide(list,ctx) || pleazyngTitle(list,ctx) || pleazyngGallery(list,ctx) || pleazyngPanel(list,ctx)))return;\n    if(own)list.rounded_rect({0,0,1920,1080},0,p.bg_top);else draw_backdrop(list,ctx);')
    rows+='\n    if(own)pleazyngRail(list,ctx);'
    view.write_text(source[:start]+rows+source[end:])


def text_scaling(app):
    # The embedded player's UI kit owns the text primitives used by both EVO
    # screens and Pleazyng's native TV canvas. Route those primitives through
    # the persisted Hub scale so every native menu follows the same setting.
    fonts=app.parent.parent / "third_party/ps5-homebrew-ui/src/ui/fonts.hpp"
    replace(fonts,"#include <cstdint>","""#include <cstdint>
#include <cstddef>
#include "pleazyng/localization.hpp"
extern "C" float pleazyng_text_scale();
extern "C" const char *pleazyng_app_language();

namespace hui::ui {
inline float pleazyngTextScale(){
    const float scale=pleazyng_text_scale();
    return scale>=1.3f?1.4f:(scale>=1.1f?1.2f:1.0f);
}
inline const char *pleazyngLocalizedText(const char *value){
    return plz::i18n::text(value,pleazyng_app_language());
}
}
""")
    replace(fonts,"""    float measure(std::string_view text, float size, float tracking = 0.0f) const
    {
        return font->measure(text, size, tracking);
    }
};""","""    float measure(std::string_view text, float size, float tracking = 0.0f) const
    {
        const float scale=pleazyngTextScale();
        return font->measure(text, size*scale, tracking*scale);
    }

    std::string fit(std::string_view text, float size, float width, float tracking = 0.0f) const
    {
        const float scale=pleazyngTextScale();
        return font->fit(text, size*scale, width, tracking*scale);
    }

    template<std::size_t N>
    float measure(const char (&text)[N], float size, float tracking = 0.0f) const
    {
        return measure(std::string_view(pleazyngLocalizedText(text)), size, tracking);
    }

    template<std::size_t N>
    std::string fit(const char (&text)[N], float size, float width, float tracking = 0.0f) const
    {
        return fit(std::string_view(pleazyngLocalizedText(text)), size, width, tracking);
    }

    std::vector<std::string> wrap(std::string_view text, float size, float width) const
    {
        return font->wrap(text, size*pleazyngTextScale(), width);
    }

    template<std::size_t N>
    std::vector<std::string> wrap(const char (&text)[N], float size, float width) const
    {
        return wrap(std::string_view(pleazyngLocalizedText(text)), size, width);
    }
};""")
    replace(fonts,"""inline float text(gfx::DrawList &list, const FontRef &font, std::string_view value, float x,
                  float baseline, float size, gfx::Color color, gfx::Align align = gfx::Align::left,
                  float tracking = 0.0f)
{
    return list.text(*font.font, font.texture, value, x, baseline, size, color, align, tracking);
}""","""inline float text(gfx::DrawList &list, const FontRef &font, std::string_view value, float x,
                  float baseline, float size, gfx::Color color, gfx::Align align = gfx::Align::left,
                  float tracking = 0.0f)
{
    const float scale=pleazyngTextScale();
    return list.text(*font.font, font.texture, value, x, baseline, size*scale, color, align, tracking*scale);
}

template<std::size_t N>
inline float text(gfx::DrawList &list, const FontRef &font, const char (&value)[N], float x,
                  float baseline, float size, gfx::Color color, gfx::Align align = gfx::Align::left,
                  float tracking = 0.0f)
{
    return text(list, font, std::string_view(pleazyngLocalizedText(value)), x, baseline, size, color, align,
                tracking);
}""")
    replace(fonts,"""    const std::vector<std::string> lines = font.font->wrap(value, size, width);""","""    const float scale=pleazyngTextScale();
    const std::vector<std::string> lines = font.wrap(value, size, width);""")
    replace(fonts,"""            text(list, font, font.font->fit(line + " \\xE2\\x80\\xA6", size, width), x, y, size, color,
                 align);""","""            text(list, font, font.fit(line + " \\xE2\\x80\\xA6", size, width), x, y, size, color,
                 align);""")
    replace(fonts,"""        y += line_height;""","""        y += line_height*scale;""")
    replace(fonts,"// Draws word-wrapped text from its first baseline at y, at most max_lines",
            """template<std::size_t N>
inline std::string upper(const char (&value)[N])
{
    return upper(pleazyngLocalizedText(value));
}

// Draws word-wrapped text from its first baseline at y, at most max_lines""")
    replace(fonts,"} // namespace hui::ui","""template<std::size_t N>
inline float paragraph(gfx::DrawList &list, const FontRef &font, const char (&value)[N], float x,
                       float y, float size, float width, float line_height, gfx::Color color,
                       int max_lines = 99, gfx::Align align = gfx::Align::left)
{
    return paragraph(list, font, std::string_view(pleazyngLocalizedText(value)), x, y, size, width,
                     line_height, color, max_lines, align);
}

} // namespace hui::ui""")
    for source in sorted((app/"ui_kit/src").glob("evo_hui_*.cpp")):
        data=source.read_text()
        data=data.replace("return font.font->fit(text, size, width);","return font.fit(text,size,width);")
        data=data.replace("return font.font->fit(text, size, width, tracking);","return font.fit(text,size,width,tracking);")
        data=re.sub(r"((?:[A-Za-z_]\w*\.)+)font->(fit|wrap|measure)\(",r"\1\2(",data)
        fit_pattern=re.compile(
            r"std::string fit\(const ui::FontRef &font, const std::string &text, float size, float width"
            r"(,\s*float tracking = 0\.0f)?\)\s*\{\s*return font\.fit\(text,\s*size,\s*width"
            r"(,\s*tracking)?\);\s*\}"
        )
        def add_literal_fit(match):
            tracking="tracking" in (match.group(1) or "")
            extra=", float tracking = 0.0f" if tracking else ""
            call_extra=", tracking" if tracking else ""
            return match.group(0)+"\n\ntemplate<std::size_t N>\nstd::string fit(const ui::FontRef &font, const char (&text)[N], float size, float width"+extra+") {\n    return font.fit(text,size,width"+call_extra+");\n}"
        data,fit_count=fit_pattern.subn(add_literal_fit,data)
        if source.name in {"evo_hui_extra.cpp","evo_hui_modals.cpp","evo_hui_screens.cpp",
                           "evo_hui_misc.cpp","evo_hui_osd.cpp","evo_hui_browser.cpp",
                           "evo_hui_settings.cpp"} and fit_count!=1:
            raise ValueError(f"Expected one fit helper in {source.name}")
        if re.search(r"\.font->(?:fit|wrap|measure)\(",data):
            raise ValueError(f"Unscaled font measurement remains in {source.name}")
        source.write_text(data)


def player_localization(app):
    rml_app=app / "ui_rml/src/evo_rmlui_app.cpp"
    replace(rml_app,'#include "evo_rmlui_app.h"',
            '#include "evo_rmlui_app.h"\n#include "pleazyng/rml_localization.hpp"')
    data=rml_app.read_text()
    data,app_count=re.subn(
        r'(\b\w+\s*=\s*)(\w+->LoadDocument\([^;\n]*\));',
        r'\1plz::i18n::rml::localize(\2);',data)
    if app_count!=18:
        raise ValueError(f"Expected 18 embedded RML document loads, found {app_count}")
    rml_app.write_text(data)

    rml_provider=app / "ui_rml/src/evo_rmlui_provider.cpp"
    replace(rml_provider,'#include "evo_rmlui_app.h"',
            '#include "evo_rmlui_app.h"\n#include "pleazyng/rml_localization.hpp"')
    data=rml_provider.read_text()
    data,provider_count=re.subn(
        r'(\b\w+\s*=\s*)(\w+->LoadDocument\([^;\n]*\));',
        r'\1plz::i18n::rml::localize(\2);',data)
    if provider_count!=2:
        raise ValueError(f"Expected 2 provider RML document loads, found {provider_count}")
    rml_provider.write_text(data)

    settings=app / "core/src/screens/SettingsScreen.cpp"
    replace(settings,'#include "evo_rmlui_bridge.h"',
            '#include "evo_rmlui_bridge.h"\n#include "pleazyng/localization.hpp"')
    replace(settings,"namespace evo {",'''namespace evo {

extern "C" const char *pleazyng_app_language();
static const char *pleazyng_setting_text(const char *value){
    return plz::i18n::text(value,pleazyng_app_language());
}
''')
    replace(settings,"    return d;\n}\n\nint buildSectionDefs",'''    d.title=pleazyng_setting_text(d.title);
    d.detail=pleazyng_setting_text(d.detail);
    d.badge=pleazyng_setting_text(d.badge);
    d.benefit=pleazyng_setting_text(d.benefit);
    for(int i=0;i<d.opt_count && i<kMaxOptions;++i)
        d.opt_label[i]=pleazyng_setting_text(d.opt_label[i]);
    return d;
}

int buildSectionDefs''')


def gaming(app):
    launch=app / "core/src/screens/LaunchScreen.cpp"
    with launch.open("a") as out:
        out.write("""
extern "C" void pleazyng_feedback_limits(int *motors,int *rgb,int *motion){
    auto &h=plz::hub();
    auto &controls=h.padControls;
    if(*motors>=0){
        int scale=h.game.suspended?0:controls.rumble;
        *motors=(((*motors>>8)*scale/100)<<8)|((*motors&255)*scale/100);
    }
    if(!controls.light && *rgb>=0)*rgb=0x1000000;
    if(!controls.motion && *motion>=0)*motion=0;
}
extern "C" bool pleazyng_game_input(const plz::PcStream::Pad* p){
    return plz::hub().gamePad(p->keys,p->lx,p->ly,p->rx,p->ry,p->lt,p->rt,p);
}
""")
    application=app / "core/src/Application.cpp"
    replace(application,'#include "evo/Application.hpp"','''#include "evo/Application.hpp"
#include "pleazyng/direct.hpp"
extern "C" bool pleazyng_game_input(const plz::PcStream::Pad*);
extern "C" int scePadSetVibrationMode(int,int);
extern "C" int scePadSetVibration(int,const void*);
extern "C" int scePadSetLightBar(int,const void*);
extern "C" int scePadResetLightBar(int);
extern "C" int scePadSetMotionSensorState(int,bool);
extern "C" void pleazyng_feedback_limits(int*,int*,int*);
static void pleazyng_feedback(int handle){
    if(handle<0)return;
    auto& f=plz::PcStream::feedback();
    int motors=f.motors.exchange(-1),rgb=f.light.exchange(-1),motion=f.sensors.exchange(-1);
    if(motors>=0 || rgb>=0 || motion>=0)pleazyng_feedback_limits(&motors,&rgb,&motion);
    if(motors>=0){
        const uint8_t values[]={uint8_t(motors>>8),uint8_t(motors)};
        scePadSetVibrationMode(handle,2);
        scePadSetVibration(handle,values);
    }
    if(rgb==0x1000000)scePadResetLightBar(handle);
    else if(rgb>=0){
        const uint8_t values[]={uint8_t(rgb>>16),uint8_t(rgb>>8),uint8_t(rgb),255};
        scePadSetLightBar(handle,values);
    }
    if(motion>=0)scePadSetMotionSensorState(handle,motion!=0);
}''')
    replace(application,'            if (evo_browser_bps5_owns_pad()) {','''            pleazyng_feedback(m_padHandle);
            plz::PcStream::Pad streamPad{padData.buttons,padData.leftStick.x,padData.leftStick.y,
                padData.rightStick.x,padData.rightStick.y,padData.analogButtons.l2,padData.analogButtons.r2};
            streamPad.count=std::min<unsigned>(2,padData.touchData.touchNum);
            for(unsigned i=0;i<streamPad.count;i++){
                auto& t=padData.touchData.touch[i];
                streamPad.touches[i]={t.x,t.y,t.id};
            }
            std::memcpy(streamPad.gyro,padData.angularVelocity,sizeof(streamPad.gyro));
            std::memcpy(streamPad.acceleration,padData.acceleration,sizeof(streamPad.acceleration));
            if (pleazyng_game_input(&streamPad)) {
                pressed=held=released=0;
            } else if (evo_browser_bps5_owns_pad()) {''')
    # Only game polls opt in. Preserve the gateway's media sequence in the
    # callback so acknowledgments correspond to the decoded picture or clip.
    net=app / "addons/src/evo_net.c"
    marker="            if (out_body) {\n                *out_body = body;"
    replace(net,marker,'''            /* Local response framing for resumable private downloads only.
             * Empty or weak validators never authorize a partial restart. */
            if(private_request && status==206 && header_count>=3 && headers[header_count-1] &&
               !strncmp(headers[header_count-1],"X-Pleazyng-Checkpoint: ",23)){
                size_t n=0;
                const char *v=find_header_val(buf,header_end,"ETag",&n);
                if(!v || n<3 || n>127 || v[0]!=34 || v[n-1]!=34)n=0;
                for(size_t j=1;j+1<n;j++){
                    unsigned char b=(unsigned char)v[j];
                    if(b<33 || b==34 || b==127){n=0;break;}
                }
                if(body_len>(2u<<20)){free(body);free(buf);return EVO_NET_ERR_BODY_LIMIT;}
                char *packet=realloc(body,body_len+n+2);
                if(!packet){free(body);free(buf);return EVO_NET_ERR_MEM;}
                body=packet;
                memmove(body+n+1,body,body_len);
                body[0]=(char)n;
                if(n)memcpy(body+1,v,n);
                body_len+=n+1;body[body_len]=0;
            }
            if(private_request && status==200 && header_count==3 && headers[2] &&
               (!strcmp(headers[2],"X-Pleazyng-Sequence: frame") || !strcmp(headers[2],"X-Pleazyng-Sequence: h264") ||
                !strcmp(headers[2],"X-Pleazyng-Sequence: audio"))){
                size_t n=0;
                const char *name=strstr(headers[2],"audio")?"X-Audio-Sequence":"X-Frame-Sequence";
                const char *v=find_header_val(buf,header_end,name,&n);
                uint64_t seq=0;
                if(v && n && n<=18)for(size_t j=0;j<n;++j){
                    if(v[j]<'0'||v[j]>'9'){seq=0;break;}
                    seq=seq*10+(v[j]-'0');
                }
                if(!seq || body_len>(strstr(headers[2],"h264")?(8u<<20)+4:(512u<<10))){free(body);free(buf);return EVO_NET_ERR_HTTP;}
                char *packet=realloc(body,body_len+9);
                if(!packet){free(body);free(buf);return EVO_NET_ERR_MEM;}
                body=packet;
                memmove(body+8,body,body_len);
                memcpy(body,&seq,8);
                body_len+=8;body[body_len]=0;
            }
''' + marker)


def main10(app, decoder):
    source=app / 'media/src/evo_vdec_native.c'
    parser=app / 'media/src/evo_dovi.c'
    # Keep the original slot for a single player. Grid workers may acquire
    # independent decoder memory for matching codecs. Never reset a running
    # decoder to make room for another stream.
    replace(source, "evo_vdec_native *evo_vdec_native_open(const evo_vdec_open_params *p)\n{",
            """static pthread_mutex_t plz_slots=PTHREAD_MUTEX_INITIALIZER;
static void plz_close_slot(evo_vdec_native *v);
static evo_vdec_native *plz_open_slot(const evo_vdec_open_params *p,struct dec_slot *extra)
{""")
    replace(source, "    if (slot->owned) {", """    if (slot->owned && extra) {
        slot = extra;
    } else if (slot->owned) {""")
    # A temporary slot starts empty. Admit only if the full coded picture
    # fits. The caller owns cleanup, including a partially constructed slot.
    marker = "    if (((uint32_t)w > slot->max_w || (uint32_t)h > slot->max_h) &&"
    replace(source, marker, """    if (slot == extra) {
        const char *stage = "?";
        if ((uint32_t)w > cap_w || (uint32_t)h > cap_h ||
            slot_bringup(slot, d, w, h, &stage) != 0) return NULL;
        slot->ready = 1;
    } else """ + marker.lstrip())
    replace(source, '            evo_vdec_native_close(n);\n            return NULL;', '            plz_close_slot(n);\n            return NULL;')
    replace(source, '        evo_vdec_native_close(n);\n        return NULL;', '        plz_close_slot(n);\n        return NULL;')
    replace(source,"void evo_vdec_native_close(evo_vdec_native *v)\n{","static void plz_close_slot(evo_vdec_native *v)\n{")
    replace(source, "#else /* !EVO_APP_MODULE", """#include "pleazyng/pane_decoder.h"
evo_vdec_native *evo_vdec_native_open(const evo_vdec_open_params *p)
{
    if(pthread_mutex_trylock(&plz_slots))return NULL;
    evo_vdec_native *v=plz_pane_count?NULL:plz_open_slot(p,NULL);
    pthread_mutex_unlock(&plz_slots);
    return v;
}
void evo_vdec_native_close(evo_vdec_native *v)
{
    if(!v)return;
    pthread_mutex_lock(&plz_slots);
    plz_close_slot(v);
    pthread_mutex_unlock(&plz_slots);
}
evo_vdec_native *pleazyng_game_open(const evo_vdec_open_params *p)
{
    evo_vdec_native *v=evo_vdec_native_open(p);
    if(v)v->plz_live=1;
    return v;
}
#else /* !EVO_APP_MODULE""")
    # Direct game hosts send display-ordered low-latency access units. Leave
    # ordinary movie playback's full reordering window unchanged.
    replace(source, 'int threshold = v->flushing ? 0 : EVO_VDEC_REORDER_DEPTH;',
            'int threshold = v->flushing || v->plz_live ? 0 : EVO_VDEC_REORDER_DEPTH;')
    # Keep the source metadata until its decoded picture can be matched by PTS.
    replace(parser,'int evo_dovi_parse_annexb(evo_dovi_parser *p, const uint8_t *au, int size,\n                          evo_dovi_params *out)',
            '''int pleazyng_parse_metadata(evo_dovi_parser *p,const uint8_t *au,int size,
                            evo_dovi_params *out,AVDOVIMetadata **metadata)''')
    replace(parser,'            av_free(md);','''            if(metadata && !rc)*metadata=md;
            else av_free(md);''')
    with parser.open('a') as out:
        out.write("""
int evo_dovi_parse_annexb(evo_dovi_parser *p,const uint8_t *au,int size,evo_dovi_params *out){
    return pleazyng_parse_metadata(p,au,size,out,NULL);
}
""")
    replace(source,'#include "evo_dovi.h"','''#include "evo_dovi.h"
#include "pleazyng/native_video.hpp"
#include "pleazyng/dv_lookahead.h"
extern int pleazyng_fel_enabled(void);
extern int pleazyng_parse_metadata(evo_dovi_parser *,const uint8_t *,int,evo_dovi_params *,AVDOVIMetadata **);''')
    replace(source,'struct dovi_entry {','''struct dovi_entry {
    int pending;
    AVDOVIMetadata *metadata;''')
    replace(source,'struct evo_vdec_native {','''struct evo_vdec_native {
    int plz_live;
    plz_fel fel;
    AVFrame *display;
    AVFrame *plz_surfaces[PLZ_DV_PLANES];
    unsigned plz_surface_index,plz_held_index;
    const uint8_t *plz_held[PLZ_DV_BORROWED];
    int plz_drained;
    evo_dovi_params reconstructed;''')
    replace(source,'    int rc = evo_dovi_parse_annexb(n->dovi, au, size, &e->p);','''    // Reserve a slot for each access unit, including missing/invalid RPUs.
    // Otherwise a reused PTS can silently inherit the previous shot.
    e->pending=1;
    e->pts=pts;
    n->dovi_head++;
    av_freep(&e->metadata);
    if(n->fel.enabled){
        AVPacket input={.data=(uint8_t*)au,.size=size,.pts=pts,.dts=AV_NOPTS_VALUE};
        plz_fel_feed(&n->fel,&input);
    }
    int rc=pleazyng_parse_metadata(n->dovi,au,size,&e->p,n->fel.enabled?&e->metadata:NULL);''')
    replace(source,'            evo_dovi_parser_set_map_only(n->dovi, 1);','''            n->fel.enabled=pleazyng_fel_enabled() && plz_p7_layers(par);
            evo_dovi_parser_set_map_only(n->dovi, 1);''')
    replace(source,'static int decode_one(evo_vdec_native *n, const uint8_t *au, int size,','''static unsigned plz_target(evo_vdec_native *n){
    const uint8_t *busy[RO_SLOTS+PLZ_DV_BORROWED];
    unsigned used=0;
    for(int i=0;i<RO_SLOTS;i++)if(n->ro[i].used && n->ro[i].borrowed)busy[used++]=n->ro[i].data;
    for(unsigned i=0;i<PLZ_DV_BORROWED;i++)if(n->plz_held[i])busy[used++]=n->plz_held[i];
    return plz_pick_target(n->frame_mem,n->frame_size,FRAME_POOL_SLOTS,n->au_ring,busy,used);
}

static int decode_one(evo_vdec_native *n, const uint8_t *au, int size,''')
    replace(source,'    unsigned fslot = n->au_ring % FRAME_POOL_SLOTS;', '''    unsigned fslot=plz_target(n);
    if(fslot==FRAME_POOL_SLOTS)return -1;''')
    replace(source,'        unsigned slot = n->au_ring % FRAME_POOL_SLOTS;','''        if(n->ro_count==RO_SLOTS || n->plz_drained)return;
        unsigned slot=plz_target(n);
        if(slot==FRAME_POOL_SLOTS)return;''')
    replace(source,'''        if (frc != 0)
            break;
        if (!(out.valid && out.picture_count))
            break;''','''        if(frc!=0 || !(out.valid && out.picture_count)){
            n->plz_drained=1;
            break;
        }''')
    # Refill the reorder window as it empties. One Flush loop cannot
    # hold the decoder tail when the output ring was already nearly full.
    replace(source,'    if (v->ro_count <= threshold)','''    if(v->flushing && !v->plz_drained && v->ro_count<RO_SLOTS)drain_decoder(v);
    if (v->ro_count <= threshold)''')
    replace(source,'    v->au_ring        = 0;','''    v->au_ring        = 0;
    v->plz_drained=0;
    memset(v->plz_held,0,sizeof(v->plz_held));''')
    replace(source,'        drain_decoder(v);\n        v->flushing = 1;','''        plz_fel_feed(&v->fel,NULL);
        drain_decoder(v);
        v->flushing = 1;''')
    replace(source,'    best->used = 0;', '''    if(v->fel.enabled){
        AVFrame *el=plz_fel_take(&v->fel,best->pts);
        for(unsigned k=1;el && k<=DOVI_RING;k++){
            struct dovi_entry *e=&v->dovi_ring[(v->dovi_head-k)%DOVI_RING];
            if(!e->valid || e->pts!=best->pts || out->dovi!=&e->p || !e->metadata)continue;
            // Keep published fallback pixels stable through the upload.
            // Previews have their own private display, never this ring.
            unsigned depth=pleazyng_dv_bridge_active()?PLZ_DV_PLANES:3;
            unsigned slot=v->plz_surface_index%depth;
            AVFrame **surface=v->fel.preview?&v->display:&v->plz_surfaces[slot];
            evo_dovi_params *p=&v->reconstructed;
            if(!plz_single_layer(e->metadata,7,p) && evo_dovi_params_from_av(e->metadata,p)==0 &&
               plz_compose_main10(&v->fel,surface,out,el,e->metadata,best->pts)){
                if(!v->fel.preview)v->plz_surface_index=(slot+1)%depth;
                for(int i=0;i<3;i++){
                    p->lohi[i][0]=0;p->lohi[i][1]=1;p->lohi[i][2]=0;
                    out->planes[i]=(*surface)->data[i];
                    out->strides[i]=(*surface)->linesize[i];
                }
                out->format=PP_FRAME_YUV420P10;out->coded_height=0;
                p->plz_reconstructed=1;
                p->plz_probe_token=v->fel.frameToken;
                out->dovi=p;out->dovi_size=sizeof(*p);out->color_trc=AVCOL_TRC_SMPTE2084;
            }
            av_freep(&e->metadata);
            break;
        }
        av_frame_free(&el);
    }
    v->plz_held[v->plz_held_index]=out->format==PP_FRAME_NV12_10?out->planes[0]:NULL;
    v->plz_held_index=(v->plz_held_index+1)%PLZ_DV_BORROWED;
    best->used = 0;''')
    replace(source,'        evo_dovi_parser_flush(v->dovi);','''        plz_fel_reset(&v->fel,0);
        for(int i=0;i<DOVI_RING;i++){
            v->dovi_ring[i].pending=0;
            av_freep(&v->dovi_ring[i].metadata);
        }
        evo_dovi_parser_flush(v->dovi);''')
    replace(source,'    free(v->dovi_ring);','''    plz_fel_reset(&v->fel,1);
    av_frame_free(&v->display);
    for(unsigned i=0;i<PLZ_DV_PLANES;i++)av_frame_free(&v->plz_surfaces[i]);
    if(v->dovi_ring)for(int i=0;i<DOVI_RING;i++)av_freep(&v->dovi_ring[i].metadata);
    free(v->dovi_ring);''')

def single_layer(app):
    """Apply compatible RPU curves in both decoder paths, on exact PTS matches."""
    parser = app / 'media/src/evo_dovi.c'
    decoder = app / 'media/src/evo_vdec_ffmpeg.c'
    native = app / 'media/src/evo_vdec_native.c'
    header = app / 'media/include/evo_dovi.h'
    replace(header, 'int evo_dovi_stream_profile(', '''int plz_p7_layers(const void *);
int plz_base_transfer(const void *);
int plz_single_layer(const void *, int, evo_dovi_params *);
int evo_dovi_stream_profile(''')
    # The pinned FFmpeg default describes YCbCr. Changing its offsets
    # alone leaves an incorrect colour matrix for full-range IPT-PQ-c2.
    replace(parser, """    set_color(p, &ff_dovi_color_default);
    /* FFmpeg's default offsets are not in the 0..1 signal domain the shader
     * works in; Profile 5 RPUs in the wild carry {0, 0.5, 0.5}. */
    p->off[0] = 0.0f;
    p->off[1] = 0.5f;
    p->off[2] = 0.5f;""", """    // Nominal Profile 5 coefficients. Reference and license in ps5/NOTICE.
    // The identity curves are an approximation when a frame has no RPU.
    static const AVDOVIColorMetadata ipt={
        .ycc_to_rgb_matrix={
            {8192,8192},{799,8192},{1681,8192},
            {8192,8192},{-933,8192},{1091,8192},
            {8192,8192},{267,8192},{-5545,8192}},
        .rgb_to_lms_matrix={
            {17081,16384},{-349,16384},{-349,16384},
            {-349,16384},{17081,16384},{-349,16384},
            {-349,16384},{-349,16384},{17081,16384}},
        .ycc_to_rgb_offset={{0,1},{1,2},{1,2}}};
    set_color(p,&ipt);""")
    # A single-layer stream is never an FEL success. A real P7 residual
    # still needs paired pictures. Check all three channels for MEL.
    with parser.open('a') as output:
        output.write(r"""
// Older split-track records may omit the base compatibility ID. Require
// both layers and RPU signalling for reconstruction. Leave transfer tags
// alone unless the compatibility ID positively identifies the base.
int plz_p7_layers(const void *par) {
    const AVDOVIDecoderConfigurationRecord *r=conf_record(par);
    return r && r->dv_profile==7 && r->bl_present_flag && r->el_present_flag &&
           r->rpu_present_flag && (!r->dv_bl_signal_compatibility_id || r->dv_bl_signal_compatibility_id==6);
}
#include "pleazyng/dv_base.h"
int plz_base_transfer(const void *par) {
    int trc=plz_compatible_transfer(conf_record(par));
    return trc==AVCOL_TRC_UNSPECIFIED?0:trc;
}
int plz_single_layer(const void *data, int profile, evo_dovi_params *out) {
    const AVDOVIMetadata *md=data;
    if (!md || !out || (profile!=5 && profile!=7 && profile!=8)) return 0;
    const AVDOVIRpuDataHeader *h=av_dovi_get_header(md);
    const AVDOVIDataMapping *m=av_dovi_get_mapping(md);
    const AVDOVIColorMetadata *color=av_dovi_get_color(md);
    if (h->bl_bit_depth!=10 || h->coef_log2_denom>32 || color->signal_eotf!=65535 ||
        (profile!=5 && color->signal_color_space==2) ||
        (profile==5 && (h->vdr_rpu_profile!=0 || !h->bl_video_full_range_flag ||
                        color->signal_color_space!=2)) ||
        ((profile==5 || profile==8) && !h->disable_residual_flag) ||
        (profile==7 && (h->disable_residual_flag || h->el_bit_depth!=10 || m->nlq_method_idc!=AV_DOVI_NLQ_LINEAR_DZ))) return 0;
    for(int c=0;c<3;c++){
        const AVDOVINLQParams *n=&m->nlq[c];
        if(profile==7 && (n->nlq_offset || n->vdr_in_max!=(1ULL<<h->coef_log2_denom) ||
            n->linear_deadzone_slope || n->linear_deadzone_threshold)) return 0;
        const AVDOVIReshapingCurve *cv=&m->curves[c];
        if(cv->num_pivots<2 || cv->num_pivots>9 || color->ycc_to_rgb_offset[c].den<=0) return 0;
        for(int j=0;j+1<cv->num_pivots;j++){
            if(cv->mapping_idc[j]==AV_DOVI_MAPPING_POLYNOMIAL && cv->poly_order[j]<=2)continue;
            if(cv->mapping_idc[j]==AV_DOVI_MAPPING_MMR && cv->mmr_order[j]>=1 && cv->mmr_order[j]<=3)continue;
            return 0;
        }
        for(int j=1;j<cv->num_pivots;j++)
            if(cv->pivots[j]<=cv->pivots[j-1] || cv->pivots[j]>1023) return 0;
    }
    for(int j=0;j<9;j++)
        if(color->ycc_to_rgb_matrix[j].den<=0 || color->rgb_to_lms_matrix[j].den<=0)return 0;
    return evo_dovi_params_from_av(md,out)==0;
}
""")
    # Profile 5 has no compatible YCbCr base. Keep the neutral IPT transform
    # if the current RPU is damaged. Never claim a carrier without a match.
    replace(decoder, '''            if (sd && evo_dovi_params_from_av(sd->data, &v->dovi[next_idx]) == 0) {
                out->dovi      = &v->dovi[next_idx];
                out->dovi_size = sizeof(evo_dovi_params);
                out->color_trc = AVCOL_TRC_SMPTE2084;   /* the reshaped output is PQ */
            }''', '''            evo_dovi_params *p5=&v->dovi[next_idx];
            if(sd && plz_single_layer(sd->data,5,p5)){
                p5->plz_probe_token=plz_single_carrier(&v->fel,frame,(const AVDOVIMetadata*)sd->data,5,pts_us);
            }else evo_dovi_params_default(p5);
            out->dovi=p5;
            out->dovi_size=sizeof(*p5);
            out->color_trc=AVCOL_TRC_SMPTE2084;''')
    replace(decoder,'    int              dovi_map;', '''    int plz_base, plz_profile;
    int              dovi_map;''')
    replace(decoder,'    v->dovi_map = !v->dovi_p5', '''    v->plz_base = pc ? plz_base_transfer(pc) : 0;
    v->plz_profile = pc ? evo_dovi_stream_profile(pc) : 0;
    v->dovi_map = !v->dovi_p5''')
    replace(decoder,'            if (sd) {\n                evo_dovi_params_map_only', '''            if (v->plz_base) out->color_trc=v->plz_base;
            if (!plz_apply_rpu(&v->fel,v->plz_profile)) sd=NULL;
            if (sd && pts_us!=AV_NOPTS_VALUE && v->plz_base && plz_single_layer(sd->data,v->plz_profile,&v->dovi[next_idx])) {
                v->dovi[next_idx].plz_base_trc=v->plz_base;
                v->dovi[next_idx].plz_probe_token=plz_single_carrier(&v->fel,frame,
                    (const AVDOVIMetadata *)sd->data,v->plz_profile,pts_us);
                out->dovi=&v->dovi[next_idx];
                out->dovi_size=sizeof(evo_dovi_params);
                out->color_trc=AVCOL_TRC_SMPTE2084;
            } else if (sd && v->plz_profile==7 && v->plz_base==AVCOL_TRC_SMPTE2084) {
                evo_dovi_params_map_only''')
    replace(native, '    int plz_live;', '    int plz_live,plz_base,plz_profile;')
    # Select the transfer independently of optional RPU parser allocation.
    base_branch='    } else if (d->idx == NAT_HEVC10 && evo_dovi_stream_has_rpu(par)) {'
    replace(native,base_branch,base_branch+'''
        n->fel.auto_output=pleazyng_fel_enabled();
        n->fel.native_chroma=par->chroma_location;
        n->plz_base=plz_base_transfer(par);
        n->plz_profile=evo_dovi_stream_profile(par);
        if(n->plz_base)n->color_trc=n->plz_base;''')
    replace(native,'    n->dovi_head++;\n    if (n->dovi_parsed++', '    if (n->dovi_parsed++')
    replace(native,'''    for (unsigned k = 1; k <= DOVI_RING; k++) {
        const struct dovi_entry *e = &n->dovi_ring[(n->dovi_head - k) % DOVI_RING];
        if (e->valid && e->pts == pts) {
            n->dovi_shown = &e->p;
            return n->dovi_shown;
        }
    }''','''    struct dovi_entry *match=NULL;
    unsigned matches=0;
    for(unsigned k=0;k<DOVI_RING;k++){
        struct dovi_entry *e=&n->dovi_ring[k];
        if(!e->pending || e->pts!=pts)continue;
        e->pending=0;
        match=e;
        matches++;
    }
    if(matches==1 && match->valid){
        n->dovi_shown=&match->p;
        return n->dovi_shown;
    }''')
    replace(native,'            evo_dovi_params_default(&n->dovi_default);\n','')
    replace(native,'    if (d->idx == NAT_HEVC10 && evo_dovi_stream_needs_reshape(par)) {',
            '''    if (d->idx == NAT_HEVC10 && evo_dovi_stream_needs_reshape(par)) {
        n->fel.auto_output=pleazyng_fel_enabled();
        n->plz_profile=5;
        n->color_trc=AVCOL_TRC_SMPTE2084;
        evo_dovi_params_default(&n->dovi_default);''')
    replace(native,'Dolby Vision RPU setup failed - colours will be wrong',
            'Dolby Vision RPU setup failed - using the default IPT transform')
    replace(native,'''    if (v->dovi) {
        out->dovi      = dovi_for_pts''','''    if (v->dovi || v->plz_profile==5) {
        out->dovi      = dovi_for_pts''')
    replace(native,'n->fel.enabled?&e->metadata:NULL',
            '(n->fel.enabled || n->plz_base || n->plz_profile==5)?&e->metadata:NULL')
    replace(native, '    e->pts   = pts;', '''    if(n->plz_profile==5 && !plz_single_layer(e->metadata,5,&e->p)){
        av_freep(&e->metadata);
        return;
    }
    if(n->plz_base && e->metadata){
        evo_dovi_params mapped;
        if(plz_single_layer(e->metadata,n->plz_profile,&mapped)){
            mapped.plz_base_trc=n->plz_base;
            e->p=mapped;
        }
    }
    e->p.plz_reconstructed=0;
    e->p.plz_fel_profile7=n->plz_profile==7;''')
    replace(native, '    n->dovi_misses++;', '''    // No previous-shot transform or peak on a missing/dropped RPU.
    if(n->plz_profile==5)return &n->dovi_default;
    if(n->plz_profile==7 || n->plz_profile==8)return NULL;
    n->dovi_misses++;''')
    replace(native, '''        out->dovi      = dovi_for_pts(v, best->pts);
        out->dovi_size = sizeof(evo_dovi_params);''','''        const evo_dovi_params *p=!v->dovi || best->pts==AV_NOPTS_VALUE ? NULL : dovi_for_pts(v,best->pts);
        if(!plz_apply_rpu(&v->fel,v->plz_profile))p=NULL;
        if(!p && v->plz_profile==5)p=&v->dovi_default;
        if((v->plz_base || v->plz_profile==5) && p && p!=&v->dovi_default &&
           p->lohi[2][3]==EVO_DOVI_KIND_RESHAPE && (v->fel.preview || plz_single_wanted(&v->fel))){
            for(unsigned k=1;k<=DOVI_RING;k++){
                struct dovi_entry *e=&v->dovi_ring[(v->dovi_head-k)%DOVI_RING];
                if(!e->valid || e->pts!=best->pts || &e->p!=p || !e->metadata)continue;
                if(v->fel.preview){
                    if(!plz_preview_main10(&v->fel,&v->display,out,e->metadata,v->plz_profile))
                        p=v->plz_profile==5?&v->dovi_default:NULL;
                }else e->p.plz_probe_token=plz_single_main10(&v->fel,out,e->metadata,v->plz_profile,best->pts);
                break;
            }
        }
        if(v->plz_profile==8 && (!v->plz_base || !p || p->lohi[2][3]!=EVO_DOVI_KIND_RESHAPE))p=NULL;
        out->dovi=p;
        out->dovi_size=p?sizeof(evo_dovi_params):0;
        if(p && p->lohi[2][3]==EVO_DOVI_KIND_RESHAPE)out->color_trc=AVCOL_TRC_SMPTE2084;''')
    replace(native,'        plz_fel_reset(&v->fel,0);','''        if(v->plz_profile==5 || v->plz_profile==7 || v->plz_profile==8)v->dovi_shown=&v->dovi_default;
        plz_fel_reset(&v->fel,0);''')
    replace(native, 'HDR10 base layer, RPU read for per-shot peak','compatible base layer, frame-matched RPU processing')
