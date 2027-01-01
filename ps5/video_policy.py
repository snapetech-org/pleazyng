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
    replace(ms, "        source_url(c, raw_id(item_id), id, session, ch->url, sizeof ch->url);",
            """        source_url(c, raw_id(item_id), id, session, ch->url, sizeof ch->url);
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
