"""Install foreground-only video preferences in the pinned provider player."""


def wire(app, replace):
    include = app / "addons/include/evo_provider.h"
    replace(include, "} evo_stream_choice_t;", """    int plz_media_index;
    int plz_no_transcode;
    int plz_route; /* 0 infer from URL, 1 local, 2 remote */
} evo_stream_choice_t;""")
    plex = app / "addons/src/provider_plex.c"
    replace(plex, "    char uris[PLEX_URI_MAX][256];",
            "    char uris[PLEX_URI_MAX][256];\n    int plz_route[PLEX_URI_MAX];")
    replace(plex, "            memcpy(server->uris[c], cand[c].uri, sizeof server->uris[c]);",
            """        {
            memcpy(server->uris[c], cand[c].uri, sizeof server->uris[c]);
            /* Discovery ranks local endpoints 300/40, their HTTP twins
             * five lower, WAN 200 and relay 10. Follow the working route. */
            server->plz_route[c]=(cand[c].score==200 || cand[c].score==10)?2:1;
        }""")
    ms = app / "addons/src/addon_emby.c"
    replace(ms, '#include "cJSON.h"', '#include "cJSON.h"\n#include "pleazyng/media_capability.h"')
    replace(ms, 'if (!strcmp(type, "Video") && !vs) vs = s;',
            'if (!strcmp(type, "Video") && plz_video_priority(s)>plz_video_priority(vs)) vs = s;')
    # Use the same bounded identifier width in direct URLs, conversion and
    # reporting. Each byte can occupy three characters on the wire.
    for field, width in (("play_session", 64), ("chosen_session", 64), ("chosen_source", 96)):
        replace(ms, f"char {field}[{width}];", f"char {field}[128];")
    replace(ms, "char base[200], src[200], ses[128];", "char base[200], src[384], ses[384], device[144];")
    replace(ms, '    snprintf(out, cap, "%s/Videos/%s/stream?Static=true&MediaSourceId=%s%s%s&api_key=%s",',
            """    if (evo_provider_url_escape(c->cfg.device_id[0] ? c->cfg.device_id : MS_DEVICE_ID,
                                device, sizeof device) < 0) device[0] = 0;
    snprintf(out, cap, "%s/Videos/%s/stream?Static=true&MediaSourceId=%s&DeviceId=%s%s%s&api_key=%s",""")
    replace(ms, 'base, item, src, ses[0] ?', 'base, item, src, device, ses[0] ?')
    replace(ms, "char base[200], msid[200], ses[128], srcesc[200], dev[96];",
            "char base[200], msid[128], ses[128], srcesc[384], sessionesc[384], dev[144];")
    replace(ms, '    url_param(src->url, "PlaySessionId", ses, sizeof ses);',
            '''    url_param(src->url, "PlaySessionId", ses, sizeof ses);
    if (evo_provider_url_escape(ses, sessionesc, sizeof sessionesc) < 0) sessionesc[0] = 0;''')
    replace(ms, 'base, item, srcesc, dev, ses[0] ? "&PlaySessionId=" : "", ses,',
            'base, item, srcesc, dev, sessionesc[0] ? "&PlaySessionId=" : "", sessionesc,')
    replace(ms, "    char body[640];", "    char body[1280];")
    replace(ms, "    if (state == EVO_PROVIDER_PLAY_START) {\n        snprintf(body, sizeof body,",
            """    char source_json[256], session_json[256];
    if (!plz_report_text(source, source_json, sizeof source_json) ||
        !plz_report_text(c->play_session, session_json, sizeof session_json)) return;
    if (state == EVO_PROVIDER_PLAY_START) {
        snprintf(body, sizeof body,""")
    report = ms.read_text()
    args = "item, source, c->play_session, pos"
    if report.count(args) != 3:
        raise ValueError("Expected start, progress and stop reports")
    ms.write_text(report.replace(args, "item, source_json, session_json, pos"))
    # A refusal is distinct from an empty negotiation. The latter has a
    # legacy static fallback which must never reopen a rejected source.
    replace(ms, "int ms_parse_sources(ms_client_t *c,", """static void add_transcode(ms_client_t *, const char *, const evo_stream_choice_t *, evo_stream_choice_t *);

int ms_parse_sources(ms_client_t *c,""")
    replace(ms, "    for (int i = 0; arr && cJSON_IsArray(arr) && i < cJSON_GetArraySize(arr) && n < max; ++i) {",
            """    int denied = 0;
    for (int i = 0; arr && cJSON_IsArray(arr) && i < cJSON_GetArraySize(arr) && n < max; ++i) {""")
    replace(ms, '        label_facts(ch);', """        label_facts(ch);
        if (!strncmp(item_id, "i:", 2) && !plz_media_flag(ms, "SupportsDirectPlay", 1)) {
            denied = 1;
            if (ch->plz_no_transcode) continue;
            evo_stream_choice_t converted;
            add_transcode(c, raw_id(item_id), ch, &converted);
            converted.fallback = 0;
            converted.plz_no_transcode = 1;
            *ch = converted;
        }""")
    replace(ms, "    return n;\n}\n\ntypedef struct {\n    ms_client_t *c;",
            "    return !n && denied ? -1 : n;\n}\n\ntypedef struct {\n    ms_client_t *c;")
    replace(ms, "    if (n <= 0) {", """    if (n < 0) {
        if (x->cb) x->cb(0, NULL, 0, x->ud);
    } else if (n == 0) {""")
    replace(ms, "        source_url(c, raw_id(item_id), id, session, ch->url, sizeof ch->url);",
            """        if (strlen(id) >= sizeof c->chosen_source || strlen(session) >= sizeof c->chosen_session) {
            denied = 1;
            continue;
        }
        source_url(c, raw_id(item_id), id, session, ch->url, sizeof ch->url);
        ch->plz_no_transcode=!plz_can_transcode(ms);""")
    replace(ms,"    if (n > 0) {\n        evo_stream_choice_t tc;",
            "    if (n > 0 && !ch[0].plz_no_transcode) {\n        evo_stream_choice_t tc;")
    launch = app / "core/src/screens/LaunchScreen.cpp"
    with launch.open("a") as out:
        out.write("""
plz::VideoPolicy pleazyng_video_policy() { return plz::hub().videoPolicy; }
std::string pleazyng_video_owner() { return plz::hub().profileStore.activeId(); }
std::string pleazyng_last_video(const std::string& key) {
    return plz::hub().profileStore.videoVersion(key);
}
void pleazyng_opened_video(const std::string& key,const std::string& version) {
    auto& hub=plz::hub();
    if(hub.profileStoreReady)hub.profileStore.rememberVersion(key,version);
}
""")
    header = app / "core/include/evo/screens/ProviderHostScreen.hpp"
    replace(header, "double resumeSeconds);", "double resumeSeconds, bool chooseVersion=false);")
    host = app / "core/src/screens/ProviderHostScreen.cpp"
    replace(host, "double resumeSeconds)\n{","double resumeSeconds, bool chooseVersion)\n{")
    replace(host, "struct RecentProviderRequest {","struct RecentProviderRequest {\n    bool versions=false;")
    replace(host, "    g_recentProviderRequest.active = true;",
            "    g_recentProviderRequest.active = true;\n    g_recentProviderRequest.versions=chooseVersion;")
    replace(host, "        g_pending.resume_sec = (long long)g_recentProviderRequest.resume;",
            """        g_pending.resume_sec = (long long)g_recentProviderRequest.resume;
        g_pending.ask=g_recentProviderRequest.versions;""")
    replace(host, "namespace evo {", """#include "pleazyng/video_choice.hpp"
plz::VideoPolicy pleazyng_video_policy();
std::string pleazyng_video_owner();
std::string pleazyng_last_video(const std::string&);
void pleazyng_opened_video(const std::string&,const std::string&);
namespace evo {""")
    replace(host, "PendingPlay g_pending;", """PendingPlay g_pending;
static plz::video::Edition g_video;
static std::string g_video_owner;
static bool g_limited=false;""")
    replace(host, "    pp->active_choice = 0;", """    pp->active_choice = 0;
    if(!pp->is_live && pp->choice_count>1){
        auto first=plz::video::edition(pp->provider,pp->item_id,pp->choices[0]);
        if(first){
            const auto last=pleazyng_video_policy().last?pleazyng_last_video(first.key):std::string{};
            int pick=plz::video::preferred(pp->provider,pp->item_id,pp->choices,pp->choice_count,last);
            if(pick)std::swap(pp->choices[0],pp->choices[pick]);
        }
    }""")
    replace(host, "int launch_choice(int idx)", "int launch_choice(int idx,bool original=false)")
    replace(host, "    const evo_stream_choice_t& c = g_pending.choices[idx];",
            """    auto c=g_pending.choices[idx];
    g_video=g_pending.is_live?plz::video::Edition{}:plz::video::edition(g_pending.provider,g_pending.item_id,c);
    g_video_owner=g_video?pleazyng_video_owner():std::string{};
    g_limited=!original && g_video && plz::video::cap(c,g_video,pleazyng_video_policy());""")
    replace(host, "        if (g_start_success) {", """        if (g_start_success) {
            if(g_video && g_pending.choice_count>1 && g_video_owner==pleazyng_video_owner())
                pleazyng_opened_video(g_video.key,g_video.version);""")
    replace(host, "            if (g_pending.picked) {", """            if(g_limited && g_video_owner==pleazyng_video_owner()){
                toast("PLAYBACK","Server conversion unavailable. Trying original quality.");
                if(launch_choice(g_pending.active_choice,true)==0)return;
            }
            if (g_pending.picked) {""")
    # Keep signed stream URLs out of the picker diagnostics.
    replace(host, '"stream %d chosen for %s: %s", index, g_pending.title,\n           g_pending.choices[index].url',
            '"stream %d chosen", index')
    replace(host, '"chosen stream %d failed (%s) - back to the list",\n                       g_pending.active_choice, bad.url',
            '"chosen stream %d failed - back to the list", g_pending.active_choice')
    replace(host, '"stream choice %d failed, falling back to choice %d: %s",\n                       g_pending.active_choice - 1, g_pending.active_choice,\n                       g_pending.choices[g_pending.active_choice].url',
            '"stream choice %d failed, falling back to choice %d",\n                       g_pending.active_choice - 1, g_pending.active_choice')

    # Capture only choices made by this provider host. Grid, live, local
    # and cast sources do not inherit the foreground encoder.
    interface = app / "core/include/evo/interfaces/IPlaybackController.hpp"
    replace(interface, '#include <vector>', '#include <vector>\n#include "pleazyng/encoder_release.hpp"')
    replace(interface, '    std::string subtitleUrl;', '''    std::string subtitleUrl;
    plz::video::Encoder encoder{};
    bool retainingEncoder = false;''')
    replace(host, '    src.subtitleUrl = c.sub_url;', '''    src.subtitleUrl = c.sub_url;
    if (!src.is_live) src.encoder = plz::video::encoderFor(src.provider,src.item_id,c);''')
    replace(host, '    g_start_success = ok;', '''    g_start_src.encoder.reset();
    g_start_success = ok;''')
    controller = app / "core/src/services/PlaybackController.cpp"
    replace(controller, '    stopPlayback();\n    /* #350:', '''    const bool continuing = plz::video::retainEncoder(m_source.encoder, source.encoder);
    m_source.retainingEncoder = continuing;
    stopPlayback();
    /* #350:''')
    replace(controller, '    m_source = source;', '''    m_source = source;
    plz::video::EncoderOpening opening{m_source.encoder};''')
    replace(controller, '    m_playbackFsm.postEvent(PlaybackEvent::Play);\n    return true;\n}\n\ndouble PlaybackController::clampScrubTarget',
            '''    m_playbackFsm.postEvent(PlaybackEvent::Play);
    opening.accepted = true;
    return true;
}

double PlaybackController::clampScrubTarget''')
    replace(controller, '    m_source = PlaybackSource{};', '''    if (m_source.encoder) m_source.encoder->finish();
    m_source = PlaybackSource{};''')
    replace(controller, '    if (m_source.isProvider()) {\n        const evo_provider_t* prov = evo_provider_find(m_source.provider.c_str());\n        if (prov && (prov->caps & EVO_PROVIDER_CAP_PROGRESS) && prov->report_progress)\n            prov->report_progress(m_source.item_id.c_str(),\n',
            '''    if (m_source.isProvider() && !m_source.retainingEncoder) {
        const evo_provider_t* prov = evo_provider_find(m_source.provider.c_str());
        if (prov && (prov->caps & EVO_PROVIDER_CAP_PROGRESS) && prov->report_progress)
            prov->report_progress(m_source.item_id.c_str(),
''')
    replace(controller, '    /* Let the provider know a session started, if it tracks them. */\n    if (m_source.isProvider()) {',
            '''    /* Track and quality reopens continue the same provider timeline. */
    if (!continuing && m_source.isProvider()) {''')
