"""Integrate the TV pairing lifecycle with the pinned native providers."""


def wire(app, replace):
    addons = app / "addons/src"
    library_views(addons, replace)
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

    replace(plex, "static int plex_signed_in(void) { return token[0] != 0; }", r"""
static int plex_signed_in(void) { return token[0] != 0; }
int pleazyng_plex_discover_auth(char *auth, size_t cap, char *device, size_t len) {
    if (!*token || strpbrk(token,"\r\n") || !auth || !device) return 0;
    if (!*plex_device_header) load_plex_device();
    int n = snprintf(auth,cap,"X-Plex-Token: %s",token);
    int m = snprintf(device,len,"%s",plex_device_header);
    return n>0 && (size_t)n<cap && m>0 && (size_t)m<len;
}
""")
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
            '''                    if (!strcmp(headers[i], "X-Pleazyng-Private: 1") ||
                        !strcmp(headers[i], "X-Pleazyng-No-Redirect: 1") ||
                        !strncmp(headers[i], "X-Pleazyng-Checkpoint: ", 23)) continue;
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
    char plz_series[192],plz_series_id[96],plz_entry[96];
    int plz_movie,plz_year,plz_season1,plz_episode1;
    int plz_remaining,plz_height;
    char plz_logo[192];
} evo_provider_item_t;""")
    replace(plex, '        /* PLEX_EPISODE_TITLE_PREFIX:', """
        plex_xml_attribute(tag+prefix_len,tag_end,"playlistItemID",it->plz_entry,sizeof it->plz_entry);
        if(strlen(year)==4 && strspn(year,"0123456789")==4)it->plz_year=atoi(year);
        if(!directory && !strcmp(type,"movie")){
            it->plz_movie=1;
        }else if(!directory && !strcmp(type,"episode")){
            char season[32]={0};
            char series_id[128]={0};
            plex_xml_attribute(tag+prefix_len,tag_end,"grandparentRatingKey",series_id,sizeof series_id);
            if(strlen(series_id)<sizeof it->plz_series_id)strcpy(it->plz_series_id,series_id);
            plex_xml_attribute(tag+prefix_len,tag_end,"grandparentTitle",it->plz_series,sizeof it->plz_series);
            plex_xml_attribute(tag+prefix_len,tag_end,"parentIndex",season,sizeof season);
            if(*season && strlen(season)<=5 && !season[strspn(season,"0123456789")])
                it->plz_season1=1+atoi(season);
            if(*episode_index && strlen(episode_index)<=5 && !episode_index[strspn(episode_index,"0123456789")])
                it->plz_episode1=1+atoi(episode_index);
        }
        /* PLEX_EPISODE_TITLE_PREFIX:""")
    replace(ms,"ParentBackdropItemId&EnableImageTypes=Primary,Backdrop,Thumb&ImageTypeLimit=1",
            "ParentBackdropItemId,ParentLogoItemId,MediaSources&EnableImageTypes=Primary,Backdrop,Thumb,Logo&ImageTypeLimit=1")
    replace(ms, '    it->duration_sec = runtime;', """
    const char *entry=jstr(o,"PlaylistItemId");
    const char *logo_id=*jstr(tags,"Logo")?id:jstr(o,"ParentLogoItemId");
    if(*logo_id && strlen(logo_id)<sizeof it->plz_logo &&
       !logo_id[strspn(logo_id,"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_-")])
        strcpy(it->plz_logo,logo_id);
    cJSON *remaining=cJSON_GetObjectItem(ud,"UnplayedItemCount");
    if(cJSON_IsNumber(remaining) && remaining->valueint==remaining->valuedouble && remaining->valueint>0)
        it->plz_remaining=remaining->valueint;
    cJSON *sources=cJSON_GetObjectItem(o,"MediaSources");
    if(cJSON_IsArray(sources))for(cJSON *v=sources->child;v;v=v->next){
        cJSON *height=cJSON_GetObjectItem(v,"Height");
        if(cJSON_IsNumber(height) && height->valueint>it->plz_height && height->valueint<=16384)
            it->plz_height=height->valueint;
    }
    if(*entry && strlen(entry)<sizeof it->plz_entry)strcpy(it->plz_entry,entry);
    if(year>0 && year<=9999)it->plz_year=year;
    if(!strcmp(type,"Movie")){
        it->plz_movie=1;
    }else if(!strcmp(type,"Episode")){
        const char *series_id=jstr(o,"SeriesId");
        if(strlen(series_id)<sizeof it->plz_series_id)strcpy(it->plz_series_id,series_id);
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


def library_views(addons, replace):
    """Install scoped library queries next to the player's authenticated catalog calls."""
    plex = addons / "provider_plex.c"
    ms = addons / "addon_emby.c"
    # The virtual route has a fixed operation, one escaped argument, and
    # the provider's original library ID. Reject delimiters in untrusted IDs.
    common = r'''
static int plz_view_parts(const char *route, char op[24], char arg[400], const char **library) {
    const char *first = strchr(route, ':');
    if (!first || first == route || first - route >= 24) return 0;
    const char *second = strchr(first+1, ':');
    if (!second || second-first >= 400) return 0;
    memcpy(op, route, first-route); op[first-route] = 0;
    memcpy(arg, first+1, second-first-1); arg[second-first-1] = 0;
    if (arg[strspn(arg, "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_-.~%")]) return 0;
    for (const char *p=arg; *p; ++p) if (*p=='%') {
        if (strspn(p+1,"0123456789abcdefABCDEF")<2) return 0;
        p+=2;
    }
    *library = second+1;
    return !strncmp(*library, "lib:", 4);
}
'''
    marker = 'static int plex_list_catalog(const char *parent_id, int page,'
    replace(plex, marker, common + marker)
    marker = '        if (!strncmp(parent_id, "sim:", 4)) {'
    replace(plex, marker, r'''        if (!strncmp(parent_id, "plzview:", 8)) {
            char op[24],arg[400],key[80],path[640];
            const char *library;
            int server;
            if (!plz_view_parts(parent_id+8,op,arg,&library) ||
                !plex_parse_media_id(library,"lib:",&server,key,sizeof key)) return -1;
            if (!strcmp(op,"episodes") && !*arg)
                snprintf(path,sizeof path,"/library/sections/%s/all?type=4&sort=addedAt:desc",key);
            else if (!strcmp(op,"history") && *arg && !arg[strspn(arg,"0123456789")])
                snprintf(path,sizeof path,"/library/metadata/%s/allLeaves",arg);
            else if (!strcmp(op,"artists") || !strcmp(op,"albums") || !strcmp(op,"songs") ||
                !strcmp(op,"mix") || !strcmp(op,"newmusic") || !strcmp(op,"popular")) {
                int type=!strcmp(op,"artists")?8:!strcmp(op,"albums") || !strcmp(op,"newmusic")?9:10;
                const char *order=!strcmp(op,"mix")?"random":!strcmp(op,"newmusic")?"addedAt:desc":
                                  !strcmp(op,"popular")?"viewCount:desc":"titleSort:asc";
                snprintf(path,sizeof path,"/library/sections/%s/all?type=%d&sort=%s",key,type,order);
            } else if (!strcmp(op,"audiolists"))
                snprintf(path,sizeof path,"/playlists?playlistType=audio");
            else if (!strcmp(op,"collections"))
                snprintf(path,sizeof path,"/library/sections/%s/collections",key);
            else if (!strcmp(op,"playlists"))
                snprintf(path,sizeof path,"/playlists?playlistType=video&sectionID=%s",key);
            else if (!strcmp(op,"genres"))
                snprintf(path,sizeof path,"/library/sections/%s/genre",key);
            else if (!strcmp(op,"genre") && arg[0] && !arg[strspn(arg,"0123456789")])
                snprintf(path,sizeof path,"/library/sections/%s/all?genre=%s",key,arg);
            else if (!strcmp(op,"rated"))
                snprintf(path,sizeof path,"/library/sections/%s/all?sort=rating:desc",key);
            else if (!strcmp(op,"recent"))
                snprintf(path,sizeof path,"/library/sections/%s/all?sort=addedAt:desc",key);
            else if (!strcmp(op,"search") && arg[0])
                snprintf(path,sizeof path,"/library/sections/%s/all?title=%s",key,arg);
            else return -1;
            return plex_request_media(server,path,page,cb,ud);
        }
        if (!strncmp(parent_id,"plzcollection:",14) || !strncmp(parent_id,"plzplaylist:",12)) {
            int server;
            char key[80],path[160];
            if (plex_parse_media_id(parent_id,"plzcollection:",&server,key,sizeof key))
                snprintf(path,sizeof path,"/library/collections/%s/children",key);
            else if (plex_parse_media_id(parent_id,"plzplaylist:",&server,key,sizeof key))
                snprintf(path,sizeof path,"/playlists/%s/items",key);
            else return -1;
            return plex_request_media(server,path,page,cb,ud);
        }
''' + marker)
    marker = '        if ((size_t)(end - tag) > 10 &&\n            !memcmp(tag, "<Directory", 10)) {'
    replace(plex, marker, '''        if ((size_t)(end - tag) > 9 && !memcmp(tag, "<Playlist", 9)) {
            prefix_len = 9;
            directory = 1;
        } else ''' + marker.lstrip())
    marker = "        int numeric_key = key[0] != '\\0';"
    replace(plex, marker, '''        if (directory && !key[0] && !type[0]) {
            plex_xml_attribute(tag + prefix_len, tag_end, "key", key, sizeof key);
            snprintf(type,sizeof type,"plzgenre");
        }
''' + marker)
    marker = '                !strcmp(type, "show") ? "show" :'
    replace(plex, marker, '''                !strcmp(type, "collection") ? "plzcollection" :
                !strcmp(type, "playlist") || prefix_len==9 ? "plzplaylist" :
                !strcmp(type, "plzgenre") ? "plzgenre" :
''' + marker)
    marker = "int ms_list_catalog(ms_client_t *c, const char *parent_id, int page,"
    replace(ms, marker, common + marker)
    marker = '    if (!strcmp(parent_id, "v:resume")) {'
    replace(ms, marker, r'''    if (!strncmp(parent_id,"plzview:",8)) {
        const char *library;
        char op[24],arg[400];
        if (!plz_view_parts(parent_id+8,op,arg,&library)) return -1;
        const char *id = strchr(library+4,':');
        const char *valid="0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_-";
        if (!id) return -1;
        ++id;
        if (!*id || id[strspn(id,valid)]) return -1;
        const char *type = !strncmp(library,"lib:tvshows:",12) ? "Series" :
                           !strncmp(library,"lib:movies:",11) ? "Movie" : NULL;
        int music=!strncmp(library,"lib:music:",10);
        int ctx = CTX_MIXED, written;
        if (!strcmp(op,"episodes") && !*arg) {
            written=snprintf(path,sizeof path,
                "/Users/%s/Items?ParentId=%s&Recursive=true&IncludeItemTypes=Episode&SortBy=DateCreated&SortOrder=Descending&Limit=100&%s",
                uid,id,MS_FIELDS);
        } else if (!strcmp(op,"history") && *arg && !arg[strspn(arg,valid)]) {
            written=snprintf(path,sizeof path,
                "/Shows/%s/Episodes?UserId=%s&StartIndex=%d&Limit=%d&%s",arg,uid,start,limit,MS_FIELDS);
        } else if (music && !strcmp(op,"artists")) {
            written=snprintf(path,sizeof path,"/Artists?UserId=%s&ParentId=%s&Recursive=true&SortBy=SortName&StartIndex=%d&Limit=%d&%s",
                             uid,id,start,limit,MS_FIELDS);
        } else if (music && !strcmp(op,"audiolists")) {
            written=snprintf(path,sizeof path,
                "/Items?UserId=%s&IncludeItemTypes=Playlist&Recursive=true%s&StartIndex=%d&Limit=%d&%s",
                uid,c->kind==MS_JELLYFIN?"&MediaTypes=Audio":"",start,limit,MS_FIELDS);
        } else if (music) {
            const char *sort="SortName";
            if (!strcmp(op,"albums") || !strcmp(op,"newmusic") || !strcmp(op,"artist")) type="MusicAlbum";
            else if (!strcmp(op,"songs") || !strcmp(op,"popular") || !strcmp(op,"mix")) type="Audio";
            else return -1;
            if (!strcmp(op,"mix")) sort="Random";
            if (!strcmp(op,"newmusic")) sort="DateCreated&SortOrder=Descending";
            if (!strcmp(op,"popular")) sort="PlayCount&SortOrder=Descending";
            int artist=!strcmp(op,"artist");
            if (artist && (!*arg || arg[strspn(arg,valid)])) return -1;
            written=snprintf(path,sizeof path,
                "/Users/%s/Items?ParentId=%s&Recursive=true&IncludeItemTypes=%s&SortBy=%s%s%s&StartIndex=%d&Limit=%d&%s",
                uid,id,type,sort,artist?"&ArtistIds=":"",artist?arg:"",start,limit,MS_FIELDS);
        } else if (!type) return -1;
        else if (!strcmp(op,"genres")) {
            written=snprintf(path,sizeof path,"/Genres?UserId=%s&ParentId=%s&Recursive=true&IncludeItemTypes=%s&StartIndex=%d&Limit=%d",
                             uid,id,type,start,limit);
            ctx=CTX_PLZ_GENRE;
        } else if (!strcmp(op,"playlists")) {
            written=snprintf(path,sizeof path,
                "/Items?UserId=%s&IncludeItemTypes=Playlist&Recursive=true%s&StartIndex=%d&Limit=%d&%s",
                uid,c->kind==MS_JELLYFIN?"&MediaTypes=Video":"",start,limit,MS_FIELDS);
        } else {
            const char *filter="";
            if (!strcmp(op,"collections")) type="BoxSet";
            else if (!strcmp(op,"genre") && arg[0] && !arg[strspn(arg,valid)]) filter="&GenreIds=";
            else if (!strcmp(op,"search") && arg[0]) filter="&SearchTerm=";
            else if (!strcmp(op,"rated")) filter="&SortBy=CommunityRating,SortName&SortOrder=Descending";
            else if (!strcmp(op,"recent")) filter="&SortBy=DateCreated,SortName&SortOrder=Descending";
            else return -1;
            written=snprintf(path,sizeof path,
                "/Users/%s/Items?ParentId=%s&Recursive=true&IncludeItemTypes=%s%s%s&StartIndex=%d&Limit=%d&%s",
                uid,id,type,filter,(!strcmp(op,"genre")||!strcmp(op,"search"))?arg:"",start,limit,MS_FIELDS);
        }
        if (written<0 || (size_t)written>=sizeof path) return -1;
        return items_request(c,path,ctx,start,0,cb,ud);
    }
    if (!strncmp(parent_id,"plzplaylist:",12)) {
        const char *id=parent_id+12;
        if (!*id || id[strspn(id,"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_-")]) return -1;
        int written=snprintf(path,sizeof path,"/Playlists/%s/Items?UserId=%s&StartIndex=%d&Limit=%d&%s",
            id,uid,start,limit,MS_FIELDS);
        if (written<0 || (size_t)written>=sizeof path) return -1;
        return items_request(c,path,CTX_MIXED,start,0,cb,ud);
    }
''' + marker)
    replace(ms, 'CTX_MIXED = 2 };', 'CTX_MIXED = 2, CTX_PLZ_GENRE = 3 };')
    marker = '    if (!strcmp(type, "Series")) {\n        snprintf(it->id, sizeof it->id, "ser:%s", id);'
    replace(ms, marker, '''    if (ctx==CTX_PLZ_GENRE || !strcmp(type,"BoxSet") || !strcmp(type,"Playlist") ||
        !strcmp(type,"MusicAlbum") || !strcmp(type,"MusicArtist")) {
        const char *prefix=ctx==CTX_PLZ_GENRE?"plzgenre":!strcmp(type,"Playlist")?"plzplaylist":
            !strcmp(type,"MusicArtist")?"plzartist":"fol";
        if (!*id || id[strspn(id,"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_-")]) return;
        snprintf(it->id,sizeof it->id,"%s:%s",prefix,id);
        it->kind=EVO_MEDIA_FOLDER;
        it->is_folder=1;
        if (has_primary) art_url(c,id,it->art_url,sizeof it->art_url);
    } else ''' + marker.lstrip())
