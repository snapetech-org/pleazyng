"""Integrate the TV pairing lifecycle with the pinned native providers."""


def wire(app, replace):
    addons = app / "addons/src"
    plex = addons / "provider_plex.c"
    data = plex.read_text()
    data = (data[:data.index('static const char *headers[]')] +
            'static char token[1024];\nstatic void plex_qc_cancel(void);\n' +
            data[data.index('static void save_token('):])
    data = (data[:data.index('static void on_pin(')] +
            '#include "pleazyng/plex_pairing.h"\n' + data[data.index('static int plex_auth('):])
    if data.count('pending = 0;') != 2:
        raise ValueError("Check Plex cancellation")
    plex.write_text(data.replace('pending = 0;', 'plex_qc_cancel();'))

    net = addons / "evo_net.c"
    # Honor one negotiated response format. The generic wildcard otherwise
    # precedes both the JSON requested by sign-in and Plex's catalog XML.
    replace(net, '                              "Accept: */*\\r\\n"\n', '')
    replace(net, '        int has_content_type = 0;', '''        int have_accept = 0;
        for (int i=0; headers && i<header_count; ++i)
            if (headers[i] && !strncasecmp(headers[i],"Accept:",7)) have_accept=1;
        if (!build_err && !have_accept && dynbuf_append_fmt(&req_buf,"Accept: */*\\r\\n") != 0)
            build_err=1;
        int has_content_type = 0;''')
    replace(net, '                    if (dynbuf_append_fmt(&req_buf, "%s\\r\\n", headers[i]) != 0) {',
            '''                    if (!strcmp(headers[i], "X-Pleazyng-Private: 1")) continue;
                    if (dynbuf_append_fmt(&req_buf, "%s\\r\\n", headers[i]) != 0) {''')

    sa = addons / "evo_stremio_account.c"
    replace(sa,'static char   g_code[16];', '''#include <stdint.h>
static uintptr_t link_generation;
static char   g_code[16];''')
    replace(sa,'void evo_sa_link_cancel(void)\n{','''void evo_sa_link_cancel(void)
{
    ++link_generation;
    g_start_cb = NULL; g_poll_cb = NULL;
    g_start_ud = NULL; g_poll_ud = NULL;''')
    replace(sa,'void evo_sa_sign_out(void)\n{','void evo_sa_sign_out(void)\n{\n    evo_sa_link_cancel();')
    replace(sa,'    g_start_cb = cb;', '    evo_sa_link_cancel();\n    g_start_cb = cb;')
    data = sa.read_text()
    pos = data.index('static void on_link_create(')
    end = data.index('void evo_sa_link_cancel(',pos)
    link = data[pos:end]
    for action in ('create','read'):
        hook = 'on_link_'+action
        if link.count(hook+', NULL)') != 1:
            raise ValueError("Check Stremio "+action)
        link = link.replace(hook+', NULL)',hook+', (void*)link_generation)')
    if link.count('(void)len; (void)ud;') != 2:
        raise ValueError("Check Stremio callback")
    link = link.replace('(void)len; (void)ud;', 'if ((uintptr_t)ud != link_generation) return;')
    link = link.replace('cJSON_Parse(body)', 'cJSON_ParseWithLength(body,len)')
    link = link.replace('status == 200', 'status / 100 == 2')
    link = link.replace('const char *h[1] = { "Accept: application/json" };',
                        'const char *h[2] = { "Accept: application/json", "X-Pleazyng-Private: 1" };')
    link = link.replace('NULL, h, 1,','NULL, h, 2,')
    link = link.replace('strlen(code) < sizeof g_code;', '''strlen(code) < sizeof g_code &&
        !code[strspn(code, "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_-")];''')
    sa.write_text(data[:pos]+link+data[end:])

    ms = addons / "addon_emby.c"
    # Retain the catalogue fields independently of translated subtitles and
    # display prefixes. The all-zero provider struct means "unknown", so
    # encode episode/season as n+1 to preserve actual series specials.
    replace(app / "addons/include/evo_provider.h", "} evo_provider_item_t;", """
    char plz_series[192];
    int plz_movie,plz_year,plz_season1,plz_episode1;
} evo_provider_item_t;""")
    replace(plex, '        /* PLEX_EPISODE_TITLE_PREFIX:', """
        if(strlen(year)==4 && strspn(year,"0123456789")==4)it->plz_year=atoi(year);
        if(!directory && !strcmp(type,"movie")){
            it->plz_movie=1;
        }else if(!directory && !strcmp(type,"episode")){
            char season[32]={0};
            plex_xml_attribute(tag+prefix_len,tag_end,"grandparentTitle",it->plz_series,sizeof it->plz_series);
            plex_xml_attribute(tag+prefix_len,tag_end,"parentIndex",season,sizeof season);
            if(*season && strlen(season)<=5 && !season[strspn(season,"0123456789")])
                it->plz_season1=1+atoi(season);
            if(*episode_index && strlen(episode_index)<=5 && !episode_index[strspn(episode_index,"0123456789")])
                it->plz_episode1=1+atoi(episode_index);
        }
        /* PLEX_EPISODE_TITLE_PREFIX:""")
    replace(ms, '    it->duration_sec = runtime;', """
    if(year>0 && year<=9999)it->plz_year=year;
    if(!strcmp(type,"Movie")){
        it->plz_movie=1;
    }else if(!strcmp(type,"Episode")){
        snprintf(it->plz_series,sizeof it->plz_series,"%s",jstr(o,"SeriesName"));
        const cJSON *s=cJSON_GetObjectItem(o,"ParentIndexNumber"), *e=cJSON_GetObjectItem(o,"IndexNumber");
        if(cJSON_IsNumber(s) && s->valueint>=0 && s->valueint<=99999 && s->valueint==s->valuedouble)
            it->plz_season1=1+s->valueint;
        if(cJSON_IsNumber(e) && e->valueint>=0 && e->valueint<=99999 && e->valueint==e->valuedouble)
            it->plz_episode1=1+e->valueint;
    }
    it->duration_sec = runtime;""")
    jf = addons / "provider_jellyfin.c"
    # Preserve the server's source dimensions. Never request a 1080p rendition
    # for a UHD source or label a server-generated variant as a measured size.
    replace(ms, "H.264 + AAC/AC-3 at up to 1080p,", "H.264 + AAC/AC-3,")
    replace(ms, "&MaxStreamingBitrate=15000000&MaxWidth=1920", "")
    replace(ms, "Server transcode (1080p H.264)", "Server transcode (H.264)")
    replace(ms, "    out->width = 1920; out->height = 1080;\n", "")
    replace(ms, "&AutoOpenLiveStream=true&MaxStreamingBitrate=20000000", "&AutoOpenLiveStream=true")
    replace(ms, r'\"DeviceProfile\":{\"MaxStreamingBitrate\":20000000,', r'\"DeviceProfile\":{')
    replace(ms, r'\"VideoCodec\":\"h264\",\"AudioCodec\":\"aac,ac3\",',
            r'\"VideoCodec\":\"h264,hevc\",\"AudioCodec\":\"aac,ac3,eac3\",')
    replace(ms, '    if (turl[0]) {', '''    /* Only append authentication to a path on the configured server. */
    if (turl[0]=='/' && turl[1]!='/' && !strpbrk(turl,"\\\\\\r\\n#")) {''')
    replace(ms, '        snprintf(ch.url, sizeof ch.url, "%s%s%s%s", base, turl,',
            '        int written=snprintf(ch.url, sizeof ch.url, "%s%s%s%s", base, turl,')
    replace(ms, '        snprintf(ch.container, sizeof ch.container, "hls");', '''        if(written<0 || (size_t)written>=sizeof ch.url){
            if(x->cb)x->cb(0,NULL,0,x->ud);
            cJSON_Delete(root);free(x);return;
        }
        snprintf(ch.container, sizeof ch.container, "hls");''')
    replace(ms,'    char qc_secret[128];','    unsigned sign_generation;\n    char qc_secret[128];')
    replace(ms,'int ms_load(ms_client_t *c)\n{','''void pleazyng_ms_cancel(ms_client_t *c)
{
    ++c->sign_generation;
    c->qc_secret[0]=0;
}

int ms_load(ms_client_t *c)
{
    pleazyng_ms_cancel(c);''')
    for func in ('void ms_sign_out(ms_client_t *c)', 'int ms_set_source(ms_client_t *c, const char *value)'):
        replace(ms,func+'\n{',func+'\n{\n    pleazyng_ms_cancel(c);')
    replace(jf,'static int jf_qc_start(','''extern void pleazyng_ms_cancel(ms_client_t *);
static void jf_cancel(void) { pleazyng_ms_cancel(C); }
static int jf_qc_start(''')
    replace(jf,'.qc_poll         = jf_qc_poll,','.qc_poll         = jf_qc_poll,\n    .qc_cancel       = jf_cancel,')
    emby=addons / "provider_emby.c"
    replace(emby,'static int emby_p_sign_in(', """extern void pleazyng_ms_cancel(ms_client_t *);
static void emby_cancel(void) { pleazyng_ms_cancel(C); }
static int emby_p_sign_in(""")
    replace(emby,'.sign_in         = emby_p_sign_in,','.sign_in         = emby_p_sign_in,\n    .qc_cancel       = emby_cancel,')
    data = ms.read_text()
    start = data.index('    evo_provider_auth_cb cb;')
    end = data.index('/* Items ',start)
    auth = data[start:end]
    auth = auth.replace('    void *ud;', '    void *ud;\n    unsigned generation;')
    for t in ('signin_ctx_t','qc_ctx_t'):
        line = f'    {t} *x = ({t} *)ud;'
        auth = auth.replace(line,line+'\n    if (x->generation != x->c->sign_generation) { free(x); return; }')
    for kind in ('cb', 'code_cb', 'poll_cb'):
        line = f'    x->c = c; x->{kind} = cb; x->ud = ud;'
        auth = auth.replace(line,('' if kind=='poll_cb' else '    pleazyng_ms_cancel(c);\n') +
                            line+' x->generation=c->sign_generation;')
    if auth.count('x->generation !=')!=4 or auth.count('x->generation=c->')!=3:
        raise ValueError("Check Jellyfin / Emby sign-in callbacks")
    auth = auth.replace('cJSON_Parse(body)', 'cJSON_ParseWithLength(body,len)')
    auth = auth.replace('tok && cJSON_IsString(tok) && uid && cJSON_IsString(uid)',
                        '''cJSON_IsString(tok) && tok->valuestring[0] && strlen(tok->valuestring)<sizeof c->cfg.token &&
            !strpbrk(tok->valuestring,"\\r\\n\\\"") && cJSON_IsString(uid) && uid->valuestring[0] &&
            strlen(uid->valuestring)<sizeof c->cfg.user_id && !strpbrk(uid->valuestring,"\\r\\n/?#")''')
    auth = auth.replace('sec && cJSON_IsString(sec) && code && cJSON_IsString(code)',
                        '''cJSON_IsString(sec) && sec->valuestring[0] && strlen(sec->valuestring)<sizeof x->c->qc_secret &&
        !sec->valuestring[strspn(sec->valuestring,"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")] &&
        cJSON_IsString(code) && strlen(code->valuestring)==6 && strspn(code->valuestring,"0123456789")==6''')
    auth = auth.replace('if (!ok || !body) {                 /* a dropped poll: try again next time */',
                        'if (!status || status==408 || status==429 || status>=500) {')
    auth = auth.replace('if (status != 200) {                /* the secret expired or was rejected */',
                        'if (!ok || !body || status != 200) {')
    ms.write_text(data[:start]+auth+data[end:])
    # Send sign-in requests through the same verified HTTPS client on both
    # server types. Keep explicitly configured LAN HTTP and media paths.
    replace(ms, '    ms_auth_header(c, with_token, auth, sizeof auth);', """    ms_auth_header(c, with_token, auth, sizeof auth);
    if (!with_token && c->cfg.use_https) {
        const char *headers[] = {auth, "Accept: application/json", "X-Pleazyng-Private: 1"};
        const char *data=body && !*body && !strcmp(method,"POST") ? "{}" : body;
        return evo_net_request_async(method,url,data,headers,3,cb,ud);
    }""")
    replace(sa,'cb(good, good ? g_code : "Could not reach link.stremio.com", cud);',
            """cb(good, good ? g_code : status==403 ? "Stremio refused pairing (HTTP 403). Try another network or retry later." :
           status==429 ? "Too many requests. Wait before retrying." : "Could not reach link.stremio.com", cud);""")
    replace(sa,'    const char *h[2] = { "Content-Type: application/json", "Accept: application/json" };',
            '    const char *h[3] = { "Content-Type: application/json", "Accept: application/json", "X-Pleazyng-Private: 1" };')
    replace(sa, '"POST", url, body, h, 2, cb, ud', '"POST", url, body, h, 3, cb, ud')
    replace(sa, 'const char *h[1] = { "Content-Type: application/json" };',
            'const char *h[2] = { "Content-Type: application/json", "X-Pleazyng-Private: 1" };')
    replace(sa, 'SA_API "logout", body, h, 1,', 'SA_API "logout", body, h, 2,')
    replace(sa,'void evo_sa_init(void)\n{','void evo_sa_init(void)\n{\n    evo_sa_link_cancel();')
    replace(plex,'        PLEX_ACCEPT,\n        auth_header\n    };\n\n    int rc = evo_net_request_async(\n        "GET",\n        "https://plex.tv/api/v2/resources',
            '        PLEX_ACCEPT,\n        "X-Pleazyng-Private: 1",\n        auth_header\n    };\n\n    int rc = evo_net_request_async(\n        "GET",\n        "https://plex.tv/api/v2/resources')
    replace(plex, 'req_headers, 4,\n        plex_on_resources', 'req_headers, 5,\n        plex_on_resources')


    screen = app / "core/src/screens/ProviderHostScreen.cpp"
    replace(screen,'''    EVO_LOGI("provider", "quick connect code %s for '%s'", code, self->m_providerId.c_str());''',
            '''    EVO_LOGI("provider", "link code received for '%s'", self->m_providerId.c_str());''')
    replace(screen, '        m_qcCode.clear();\n        beginPasswordSignIn();',
            '        if (qp->qc_cancel) qp->qc_cancel();\n        m_qcCode.clear();\n        beginPasswordSignIn();')
    data = screen.read_text()
    start = data.index('            self->m_qcCode = "ERROR";')
    end = data.index('            return;',start)
    data = data[:start]+'''            self->m_signIn = SignIn::None;
            self->m_qcCode.clear();
            toast(provider->name, code && *code ? code : "Pairing failed. Press X to retry.");
'''+data[end:]
    screen.write_text(data.replace('            self->m_signIn = SignIn::QcWait;\n            self->m_signIn = SignIn::None;',
                                   '            self->m_signIn = SignIn::None;'))
    replace(screen,'    else if (id == "addons" && p->qc_start && !signedIn)', '''    else if (id == "plex" && p->qc_start && !signedIn)
        add("signin", "Sign in with Plex", "Get a four-character code for plex.tv/link",
            "../icons/icon_link.png", false);
    else if (id == "addons" && p->qc_start && !signedIn)''')
