"""Install the Pleazyng controller and library into the pinned player."""
from pathlib import Path
import shutil
import re


def replace(path, needle, replacement):
    data = path.read_text()
    if data.count(needle) != 1:
        raise ValueError(f"Unsupported {path.name} at {needle}")
    path.write_text(data.replace(needle, replacement))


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
    replace(source,'        plex_set_media_artwork(it, server_index, thumb, art);',"""        char views[32]={0};
        plex_xml_attribute(tag + prefix_len, tag_end, "summary", it->overview, sizeof it->overview);
        plex_xml_attribute(tag + prefix_len, tag_end, "viewCount", views, sizeof views);
        it->played = strtoll(views,NULL,10)>0;
        plex_set_media_artwork(it, server_index, thumb, art);""")


def integrate(app):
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
    tabs(app / "include/pleazyng/tabs.hpp")
    if __package__:
        from .tv import generate
    else:
        from tv import generate
    generate(app / "include/pleazyng/tv_tokens.hpp")
    launch = app / "core/src/screens/LaunchScreen.cpp"
    replace(launch, "\nnamespace evo {", '\n#define PLZ_NATIVE_PANE\n#include "pleazyng/hub.hpp"\n\nnamespace evo {')
    replace(launch, "    StatefulScreen::onEnter();", """    StatefulScreen::onEnter();
    plz::hub().returnToHub();""")
    replace(launch, "    StatefulScreen::onExit();", """    plz::hub().leave();
    StatefulScreen::onExit();""")
    replace(launch, "    if (pressed & PadButtons::Triangle) {", """    if (plz::hub().visible) return plz::hub().input(pressed);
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
    replace(net, "            size_t loc_len = 0;", """            if (private_request) {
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
void pleazyng_secret_input(const char *title, evo_keyboard_cb callback, void *ctx)
{
    g_pleazyng_secret = 1;
    evo_keyboard_open(title, "", 256, callback, ctx);
    g_pleazyng_secret = 0;
}
""")
    # The fossils mirror has occasionally returned a successful response
    # with the wrong bytes. Keep the original version and SHA-256 check.
    replace(app.parent.parent / "Dockerfile", "https://zlib.net/fossils/zlib-",
            "https://github.com/madler/zlib/releases/download/v${ZLIB_NATIVE_VERSION}/zlib-")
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
""")
    host=app / "core/src/screens/ProviderHostScreen.cpp"
    replace(host, '#include "evo_provider.h"', '''#include "evo_provider.h"
extern "C" int pleazyng_pin_video(const char*,const char*,const char*);''')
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
    # Limit authenticated range responses as we read, even if the server
    # ignores Range and returns the entire file with chunked transfer.
    replace(net, "            size_t to_read = cap - total - 1;", """            size_t to_read = cap - total - 1;
            if (private_request && header_count>=2 && headers[header_count-1] &&
                !strncmp(headers[header_count-1],"Range: bytes=",13)) {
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
                if (status!=206 || !actual || length<7+n || strncmp(actual,"bytes ",6) ||
                    strncmp(actual+6,wanted,n) || actual[6+n]!='/') {
                    free(buf);
                    return EVO_NET_ERR_INVALID_URL;
                }
            }
        }
        if (out_status) *out_status = status;

        if (header_end) {""")
    video(app)
    navigation(app)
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
#include <stdatomic.h>
static atomic_int plz_fel_auto=1;
static atomic_uint plz_composed, plz_compat;
void pleazyng_fel_set(int enabled){atomic_store(&plz_fel_auto,enabled);}
unsigned pleazyng_fel_count(int used){return used?atomic_load(&plz_composed):atomic_load(&plz_compat);}''')
    replace(decoder, "struct evo_vdec {", """struct evo_vdec {
    plz_fel fel;""")
    replace(decoder, "    int wanted_native =", """    const AVCodecParameters *pc=p->avctx_params;
    const int try_fel=atomic_load(&plz_fel_auto) && pc && p->codec_id==AV_CODEC_ID_HEVC &&
                      evo_dovi_stream_profile(pc)==7;
    int wanted_native =""")
    replace(decoder, "    ffmpeg_apply_tuning(v->ctx, p);", """    v->fel.enabled=try_fel;
    if(try_fel && pc->extradata && pc->extradata_size>=23 && pc->extradata[0]==1)
        v->fel.length_bytes=(pc->extradata[21]&3)+1;
    ffmpeg_apply_tuning(v->ctx, p);""")
    replace(decoder, '    /* Drop the borrowed pointer', '''    if(!ret && v->fel.enabled)plz_fel_feed(&v->fel,flush?NULL:v->pkt);
    /* Drop the borrowed pointer''')
    replace(decoder, """    if (pp_map_avframe(frame, out, pts_us) == 0) {
        if (v->dovi_p5) {""", """    int composed=0;
    if(v->fel.enabled){
        AVFrame *el=plz_fel_take(&v->fel,pts_us);
        const AVFrameSideData *sd=av_frame_get_side_data(frame,AV_FRAME_DATA_DOVI_METADATA);
        if(el && sd && evo_dovi_params_from_av(sd->data,&v->dovi[next_idx])==0){
            AVBufferRef *metadata=av_buffer_ref(sd->buf);
            if(metadata){
                composed=plz_compose_timed(&v->fel,frame,el,(const AVDOVIMetadata *)sd->data,pts_us);
                av_buffer_unref(&metadata);
            }
        }
        av_frame_free(&el);
        if(composed)atomic_fetch_add(&plz_composed,1);
        else atomic_fetch_add(&plz_compat,1);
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
    main10(app,decoder)


def motion(app, decoder):
    service = app / 'core/src/services/SettingsService.cpp'
    settings = app / 'core/src/screens/SettingsScreen.cpp'
    replace(app / "core/include/evo/Common.hpp", "High = 2    // quarter-pel search, full-strength warp",
            "High = 2,   // quarter-pel search, full-strength warp\n    Neural = 3, AnvilS = 4, AnvilM = 5, AnvilFastS = 6, AnvilFastM = 7")
    replace(service, 'case MotionSmoothing::High: return "HIGH";',
            'case MotionSmoothing::High: return "HIGH";\n        case MotionSmoothing::Neural: return "NEURAL";\n        case MotionSmoothing::AnvilS: return "ANVIL-S";\n        case MotionSmoothing::AnvilM: return "ANVIL-M";\n        case MotionSmoothing::AnvilFastS: return "ANVIL-S FAST";\n        case MotionSmoothing::AnvilFastM: return "ANVIL-M FAST";')
    replace(service, 'rawMotionSmoothing <= 2','rawMotionSmoothing <= 7')
    replace(service, '#include "evo_vdec.h"', '#include "evo_vdec.h"\nextern "C" void pleazyng_neural_set(int);')
    replace(service, 'bool SettingsService::saveSettings() {', '''bool SettingsService::saveSettings() {
    pleazyng_neural_set(int(m_motionSmoothing)>=3 ? int(m_motionSmoothing)-2 : 0);''')
    replace(service, '    if (schema < kSettingsSchema) saveSettings();', '''    pleazyng_neural_set(int(m_motionSmoothing)>=3 ? int(m_motionSmoothing)-2 : 0);
    if (schema < kSettingsSchema) saveSettings();''')
    replace(settings, '24 -> 60 FPS ON THE GPU - SOFT EDGES AND HALOES AROUND FAST MOTION',
            'ANVIL FOR SDR. FAST USES A SMALLER MODEL INPUT. HDR USES NEURAL.')
    replace(settings, '''"../icons/icon_wind.png", 3, static_cast<int>(settings->getMotionSmoothing()));
        for (int i = 0; i < 3; ++i)''','''"../icons/icon_wind.png", 8, static_cast<int>(settings->getMotionSmoothing()));
        for (int i = 0; i < 8; ++i)''')
    if __package__:
        from .videoout import wire_videoout
    else:
        from videoout import wire_videoout
    wire_videoout(app,replace)
    # Keep scanout format separate from VideoOut status. The system can
    # convert SDR to HDR, and a mode request is applied on a later flip.
    runtime=app / 'media/src/evo_agc_runtime.c'
    replace(runtime, '#include "evo_dovi.h"', '#include "evo_dovi.h"\n#include "pleazyng/dv_output.h"')
    replace(runtime,'int evo_agc_runtime_hdr_output_active(void)\n{','''int sceKernelDlsym(int module, const char *name, void **result);
int sceKernelLoadStartModule(const char *name, size_t argc, const void *argv,
                             unsigned int flags, void *opt, int *res);

// Diagnostics only. Resolve the optional export without opening another
// VideoOut port. An unavailable or denied read leaves playback alone.
int pleazyng_read_videoout_edid(uint8_t reply[PLZ_VIDEOOUT_EDID_BYTES]){
    typedef int (*read_edid_fn)(void *, size_t);
    static int looked_up;
    static read_edid_fn read_edid;
    if(!looked_up){
        int res=0;
        int mod=sceKernelLoadStartModule("libSceVideoOut.sprx",0,NULL,0,NULL,&res);
        if(mod<=0)
            mod=sceKernelLoadStartModule("/system/common/lib/libSceVideoOut.sprx",0,NULL,0,NULL,&res);
        if(mod>0){
            void *symbol=NULL;
            if(sceKernelDlsym(mod,"sceVideoOutGetHdmiRawEdid_",&symbol)!=0 || !symbol){
                symbol=NULL;
                if(sceKernelDlsym(mod,"+sXvR1JH9Aw",&symbol)!=0)symbol=NULL;
            }
            read_edid=(read_edid_fn)symbol;
        }
        looked_up=1;
    }
    memset(reply,0,PLZ_VIDEOOUT_EDID_BYTES);
    if(!read_edid)return PLZ_EDID_UNAVAILABLE;
    return read_edid(reply,PLZ_VIDEOOUT_EDID_BYTES)==0?PLZ_EDID_READ:PLZ_EDID_READ_FAILED;
}

// UI thread only. Retain the last reading after the player closes.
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
extern "C" void pleazyng_background(){
    auto &h=plz::hub();h.syncTick();
    auto &app=evo::Application::getInstance();
    h.partyTick(app.getPlaybackController(),app.isPlaybackStarting());
    h.musicTick(app.getPlaybackController(),app.isPlaybackStarting());
}
extern "C" bool pleazyng_queue_finished(){
    auto &h=plz::hub();
    return h.party.bound || h.musicFinished();
}
extern "C" bool pleazyng_room_input(evo::IPlaybackController *player,double target){
    return plz::hub().partyInput(player,target);
}
extern "C" void pleazyng_stop_background(){
    auto &h=plz::hub();h.cancelDownloads();h.party.leave();h.party.socket.shutdown();
}''')
    controller=app / 'core/src/services/PlaybackController.cpp'
    replace(controller,'#include "evo/services/PlaybackController.hpp"','''#include "evo/services/PlaybackController.hpp"
extern "C" bool pleazyng_room_input(evo::IPlaybackController*,double);''')
    screen=app / 'core/src/screens/PlayerScreen.cpp'
    replace(screen,'#include "evo/screens/PlayerScreen.hpp"','''#include "evo/screens/PlayerScreen.hpp"
extern "C" bool pleazyng_queue_finished();''')
    replace(screen,'        const bool finished = playback_finished(playback->getPositionSeconds(), now);',
            '        const bool finished = playback_finished(playback->getPositionSeconds(), now) && !pleazyng_queue_finished();')
    replace(controller,'    setPaused(!isPaused());','    if(!pleazyng_room_input(this,-1))setPaused(!isPaused());')
    replace(controller,'    pb_scrub_hold = 0;\n    seekTo(target);',
            '    pb_scrub_hold = 0;\n    if(!pleazyng_room_input(this,target))seekTo(target);\n    else pp_playback_resume(&g_pp_pb);')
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
int pleazyng_anvil_sample(plz_anvil_stats *out){
    if(atomic_flag_test_and_set(&plz_sampling))return 0;
    *out=plz_anvil_measurement;
    atomic_flag_clear(&plz_sampling);
    return out->frames>0;
}
unsigned pleazyng_anvil_count(void){return atomic_load(&plz_anvil_frames);}
void pleazyng_neural_set(int mode){atomic_store(&plz_neural,mode);}
unsigned pleazyng_neural_count(void){return atomic_load(&plz_generated);}
static atomic_int plz_fel_auto=1;''')
    replace(decoder, '    plz_fel fel;', '    plz_fel fel;\n    plz_post post;')
    replace(decoder, '    int r = vdec_receive_inner(v, out);', '''    int r=plz_post_pending(&v->post,out);
    if(!r){
        r=vdec_receive_inner(v,out);
        int mode=atomic_load(&plz_neural);
        if(r==1 && mode){
            if(v->post.motion.quality!=mode-1)plz_post_reset(&v->post);
            v->post.motion.quality=mode-1;
            const AVFrame *sw=v->backend==EVO_VDEC_BACKEND_NATIVE?NULL:v->frames[v->frame_idx];
            if(plz_post_frame(&v->post,out,sw)){
                atomic_fetch_add(&plz_generated,1);
                if(v->post.motion.anvil_used)atomic_fetch_add(&plz_anvil_frames,1);
                if(v->post.motion.anvil_used || v->post.motion.anvil_deadline || v->post.motion.anvil_skipped){
                    if(!atomic_flag_test_and_set(&plz_sampling)){
                        plz_anvil_measurement=v->post.metrics;
                        atomic_flag_clear(&plz_sampling);
                    }
                }
            }
        }else if((r || !mode) && v->post.motion.enabled)
            plz_post_reset(&v->post);
    }''')
    for action in ('flush','close'):
        start=f'void evo_vdec_{action}(evo_vdec *v)\n{{\n    if (!v)\n        return;'
        replace(decoder,start,start+'\n    plz_post_reset(&v->post);')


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
extern "C" bool pleazyng_link_view(plztv::LinkView *view){
    auto &h=plz::hub();
    return view && h.inList && h.linkView(*view);
}
extern "C" const plztv::HomeView *pleazyng_dashboard(){
    auto &h=plz::hub();
    return h.inList && h.page.homeFeed && h.dashboard?&h.dashboard->view:nullptr;
}
extern "C" const plztv::Appearance *pleazyng_appearance(){
    return &plz::hub().appearance;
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
        if(pos==h.drawerPosition(h.section))*selected=i;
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
    replace(view,'#include "evo_hui_screens.hpp"', '#include "evo_hui_screens.hpp"\n#include "pleazyng/tv.hpp"')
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
    Palette colors=own?pleazyngPalette(original.palette):original.palette;
    Context ctx{original.fonts,original.textures,colors,original.time};
    const ui::Fonts &fonts = ctx.fonts;""")
    rows=rows.replace('    draw_backdrop(list, ctx);','    if(own && (pleazyngLink(list,ctx) || pleazyngHome(list,ctx) || pleazyngTitle(list,ctx) || pleazyngGallery(list,ctx)))return;\n    if(own)list.rounded_rect({0,0,1920,1080},0,p.bg_top);else draw_backdrop(list,ctx);')
    rows+='\n    if(own)pleazyngRail(list,ctx);'
    view.write_text(source[:start]+rows+source[end:])


def gaming(app):
    launch=app / "core/src/screens/LaunchScreen.cpp"
    with launch.open("a") as out:
        out.write("""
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
static void pleazyng_feedback(int handle){
    if(handle<0)return;
    auto& f=plz::PcStream::feedback();
    int motors=f.motors.exchange(-1),rgb=f.light.exchange(-1),motion=f.sensors.exchange(-1);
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
    replace(net,marker,'''            if(private_request && status==200 && header_count==3 && headers[2] &&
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
    replace(decoder,'static atomic_uint plz_composed, plz_compat;','''static atomic_uint plz_composed, plz_compat;
int pleazyng_fel_enabled(void){return atomic_load(&plz_fel_auto);}
void pleazyng_fel_note(int active){
    if(active)atomic_fetch_add(&plz_composed,1);
    else atomic_fetch_add(&plz_compat,1);
}''')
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
    # Keep a separate per-frame metadata object only for the Profile 7 path.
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
extern int pleazyng_fel_enabled(void);
extern void pleazyng_fel_note(int);
extern int pleazyng_parse_metadata(evo_dovi_parser *,const uint8_t *,int,evo_dovi_params *,AVDOVIMetadata **);''')
    replace(source,'struct dovi_entry {','''struct dovi_entry {
    AVDOVIMetadata *metadata;''')
    replace(source,'struct evo_vdec_native {','''struct evo_vdec_native {
    int plz_live;
    plz_fel fel;
    AVFrame *display;
    evo_dovi_params reconstructed;''')
    replace(source,'    int rc = evo_dovi_parse_annexb(n->dovi, au, size, &e->p);','''    av_freep(&e->metadata);
    if(n->fel.enabled){
        AVPacket input={.data=(uint8_t*)au,.size=size,.pts=pts,.dts=AV_NOPTS_VALUE};
        plz_fel_feed(&n->fel,&input);
    }
    int rc=pleazyng_parse_metadata(n->dovi,au,size,&e->p,n->fel.enabled?&e->metadata:NULL);''')
    replace(source,'            evo_dovi_parser_set_map_only(n->dovi, 1);','''            n->fel.enabled=pleazyng_fel_enabled() && evo_dovi_stream_profile(par)==7;
            evo_dovi_parser_set_map_only(n->dovi, 1);''')
    replace(source,'        drain_decoder(v);\n        v->flushing = 1;','''        plz_fel_feed(&v->fel,NULL);
        drain_decoder(v);
        v->flushing = 1;''')
    replace(source,'    best->used = 0;', '''    if(v->fel.enabled){
        AVFrame *el=plz_fel_take(&v->fel,best->pts);
        int used=0;
        for(unsigned k=1;el && k<=DOVI_RING;k++){
            struct dovi_entry *e=&v->dovi_ring[(v->dovi_head-k)%DOVI_RING];
            if(!e->valid || e->pts!=best->pts || !e->metadata)continue;
            evo_dovi_params *p=&v->reconstructed;
            if(evo_dovi_params_from_av(e->metadata,p)==0 &&
               plz_copy_main10(&v->display,out) && plz_compose_timed(&v->fel,v->display,el,e->metadata,best->pts)){
                for(int i=0;i<3;i++){
                    p->lohi[i][0]=0;p->lohi[i][1]=1;p->lohi[i][2]=0;
                    out->planes[i]=v->display->data[i];
                    out->strides[i]=v->display->linesize[i];
                }
                out->format=PP_FRAME_YUV420P10;out->coded_height=0;
                p->plz_probe_token=v->fel.frameToken;
                out->dovi=p;out->dovi_size=sizeof(*p);out->color_trc=AVCOL_TRC_SMPTE2084;
                used=1;
            }
            av_freep(&e->metadata);
            break;
        }
        av_frame_free(&el);
        pleazyng_fel_note(used);
    }
    best->used = 0;''')
    replace(source,'        evo_dovi_parser_flush(v->dovi);','''        plz_fel_reset(&v->fel,0);
        for(int i=0;i<DOVI_RING;i++)av_freep(&v->dovi_ring[i].metadata);
        evo_dovi_parser_flush(v->dovi);''')
    replace(source,'    free(v->dovi_ring);','''    plz_fel_reset(&v->fel,1);
    av_frame_free(&v->display);
    if(v->dovi_ring)for(int i=0;i<DOVI_RING;i++)av_freep(&v->dovi_ring[i].metadata);
    free(v->dovi_ring);''')
