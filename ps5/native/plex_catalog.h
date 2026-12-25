// SPDX-License-Identifier: GPL-3.0-or-later
// Included by the native Plex provider. Reuse its authenticated requests,
// catalog ID grammar and XML parser for cross-server search and watch state.
typedef struct {
    evo_provider_items_cb done;
    void *user;
    int server,count,successful,page,more;
    char path[1600];
    evo_provider_item_t *items;
} plz_search;

int pleazyng_plex_album(const char *id,char *base,size_t n,char *auth,size_t cap){
    if(!id || !*id)return 0;
    int index=plz_server_for_id(id,strlen(id));
    if(index<0)return 0;
    const plex_server_t *s=&plex_servers[index];
    if(strncmp(s->uri,"https://",8) || !*s->access_token)return 0;
    int a=snprintf(base,n,"%s",s->uri),b=snprintf(auth,cap,"X-Plex-Token: %s",s->access_token);
    return a>0 && (size_t)a<n && b>0 && (size_t)b<cap;
}

static int plz_plex_playable(const char *id,int *index,char *key,size_t cap){
    return plex_parse_media_id(id,"video:",index,key,cap) ||
           plex_parse_media_id(id,"track:",index,key,cap);
}

// Require permission from the same account and server at resolution time.
int pleazyng_plex_download(const char *id,const char *url){
    int index;
    char key[80];
    if(!plex_signed_in() || !id || (strncmp(id,"video:@",7) && strncmp(id,"track:@",7)) ||
       !plz_plex_playable(id,&index,key,sizeof key))return 0;
    const plex_server_t *server=&plex_servers[index];
    if(!server->allow_download || strncmp(server->uri,"https://",8))return 0;
    if(!url)return 1;
    size_t n=strlen(server->uri);
    return !strncmp(url,server->uri,n) && !strncmp(url+n,"/library/parts/",15);
}

static void plz_plex_search_next(plz_search *s);

static void plz_plex_collect(int ok,const evo_provider_item_t *items,int count,int more,void *arg){
    plz_search *s=arg;
    if(ok){
        s->successful++;
        s->more|=more;
        for(int i=0;items && i<count && s->count<EVO_PROVIDER_PAGE_MAX;i++){
            const char *key=items[i].id;
            if(strncmp(key,"video:",6) && strncmp(key,"show:",5) && strncmp(key,"season:",7) &&
               strncmp(key,"track:",6) && strncmp(key,"folder:",7))continue;
            int j=0;
            for(;j<s->count;j++)if(!strcmp(key,s->items[j].id))break;
            if(j==s->count)s->items[s->count++]=items[i];
        }
    }
    plz_plex_search_next(s);
}

static void plz_plex_search_next(plz_search *s){
    // One outstanding request per search. A slow or offline source cannot
    // exhaust the image and playback queue.
    while(plex_signed_in() && s->server<plex_server_count && s->count<EVO_PROVIDER_PAGE_MAX){
        int i=s->server++;
        if(!plex_request_media(i,s->path,s->page,plz_plex_collect,s))return;
    }
    s->done(s->successful>0,s->items,s->count,s->more && s->count>0,s->user);
    free(s->items);
    free(s);
}

static void plz_plex_discovered(int ok,const evo_provider_item_t *items,int count,int more,void *arg){
    (void)items;(void)count;(void)more;
    plz_search *s=arg;
    if(!ok)s->server=plex_server_count;
    plz_plex_search_next(s);
}

static int plz_plex_search(const char *query,int page,evo_provider_items_cb done,void *user){
    if(!done || !query || !*query || strlen(query)>510 || page<0 || !plex_signed_in())return -1;
    plz_search *s=calloc(1,sizeof *s);
    if(!s)return -1;
    s->items=calloc(EVO_PROVIDER_PAGE_MAX,sizeof *s->items);
    if(!s->items){free(s);return -1;}
    s->done=done;s->user=user;s->page=page;
    char *p=s->path;
    p+=sprintf(p,"/hubs/search?limit=%d&query=",PLEX_CATALOG_PAGE_SIZE);
    for(const unsigned char *q=(const unsigned char*)query;*q;++q){
        if((*q>='a' && *q<='z') || (*q>='A' && *q<='Z') || (*q>='0' && *q<='9') || strchr("-._~",*q))
            *p++=(char)*q;
        else p+=sprintf(p,"%%%02X",(unsigned)*q);
    }
    *p=0;
    if(plex_server_count)plz_plex_search_next(s);
    else if(plex_list_catalog("",0,plz_plex_discovered,s)){
        free(s->items);free(s);return -1;
    }
    return 0;
}

typedef struct {evo_provider_done_cb done;void *user;} plz_plex_action;
static void plz_plex_watch_done(int ok,int status,const char *body,size_t length,void *arg){
    (void)body;(void)length;
    plz_plex_action *a=arg;
    int success=ok && status>=200 && status<300;
    a->done(success,success?"Updated":"Plex declined the change",a->user);
    free(a);
}
static int plz_plex_watch(const char *id,const char *action,evo_provider_done_cb done,void *user){
    int server;
    char key[64],url[800],auth[1200];
    if(!done || !action || !plex_signed_in() ||
       (strcmp(action,"played") && strcmp(action,"unplayed")) ||
       (!plz_plex_playable(id,&server,key,sizeof key) &&
        !plex_parse_media_id(id,"show:",&server,key,sizeof key)))return -1;
    const plex_server_t *host=&plex_servers[server];
    int n=snprintf(url,sizeof url,"%s/:/%sscrobble?key=%s&identifier=com.plexapp.plugins.library",
                   host->uri,!strcmp(action,"played")?"":"un",key);
    if(n<=0 || (size_t)n>=sizeof url)return -1;
    snprintf(auth,sizeof auth,"X-Plex-Token: %s",host->access_token);
    const char *headers[]={PLEX_HEADERS,PLEX_PRODUCT,auth};
    plz_plex_action *a=malloc(sizeof *a);
    if(!a)return -1;
    a->done=done;a->user=user;
    int rc=evo_net_request_async("GET",url,NULL,headers,3,plz_plex_watch_done,a);
    if(rc)free(a);
    return rc;
}

// Plex can return multiple editions in one metadata response. Keep each
// Media element paired with its own Part and order choices by pixel count.
#define PLZ_PLEX_EDITIONS 32
static int plz_plex_editions(const char *body,size_t len,int server,evo_stream_choice_t *out){
    const char *end=body+len,*p=body;
    int count=0;
    while((p=strstr(p,"<Media")) && p+6<end){
        const char *start=p;
        p+=6;
        if(!strchr(" \t\r\n>",*p))continue;
        const char *close=strchr(p,'>');
        if(!close || close>=end)break;
        if(close[-1]=='/')continue;
        const char *stop=strstr(close,"</Media>");
        if(!stop || stop>end)break;
        p=stop+8;
        evo_stream_choice_t edition;
        if(!plex_resolve_xml(start,(size_t)(stop-start),server,&edition))continue;
        if(edition.width<0 || edition.height<0)continue;
        int64_t area=(int64_t)edition.width*edition.height;
        int at=count;
        while(at>0 && area>(int64_t)out[at-1].width*out[at-1].height)at--;
        if(at==PLZ_PLEX_EDITIONS)continue;
        if(count<PLZ_PLEX_EDITIONS)count++;
        memmove(out+at+1,out+at,(size_t)(count-at-1)*sizeof *out);
        if(area>0)snprintf(edition.label,sizeof edition.label,"%d x %d  %s  %s",
                           edition.width,edition.height,edition.video_codec,edition.container);
        else if(*edition.audio_codec)
            snprintf(edition.label,sizeof edition.label,"%s  %s  %lld kbps",edition.audio_codec,edition.container,
                     (long long)(edition.bitrate_bps/1000));
        out[at]=edition;
    }
    return count;
}

// A saved layout can be restored before Home has ever run. In that case
// discover the signed-in account's resources once, then resolve the exact ID.
static int plex_resolve(const char *,evo_provider_resolve_cb,void *);
typedef struct {
    char item[EVO_PROVIDER_MAX_ITEM_ID];
    evo_provider_resolve_cb resolve;
    evo_provider_items_cb browse;
    int page;
    void *user;
} plz_reconnect;

static void plz_plex_ready(int ok,const evo_provider_item_t *items,int count,int more,void *arg){
    (void)items;(void)count;(void)more;
    plz_reconnect *r=arg;
    if(r->resolve){
        if(!ok || plex_resolve(r->item,r->resolve,r->user))r->resolve(0,NULL,0,r->user);
    }else if(!ok || plex_list_catalog(r->item,r->page,r->browse,r->user)){
        r->browse(0,NULL,0,0,r->user);
    }
    free(r);
}
static int plz_plex_connect(const char *id,int page,evo_provider_resolve_cb resolve,evo_provider_items_cb browse,void *user){
    if(!id || !*id || strlen(id)>=EVO_PROVIDER_MAX_ITEM_ID || !plex_signed_in() || (!resolve && !browse))return -1;
    plz_reconnect *r=calloc(1,sizeof *r);
    if(!r)return -1;
    memcpy(r->item,id,strlen(id)+1);
    r->page=page;r->resolve=resolve;r->browse=browse;r->user=user;
    int rc=plex_list_catalog("",0,plz_plex_ready,r);
    if(rc)free(r);
    return rc;
}
static int plz_plex_resolve(const char *id,evo_provider_resolve_cb done,void *user){
    if(!done || !plex_signed_in())return -1;
    if(!plex_server_count)return plz_plex_connect(id,0,done,NULL,user);
    return plex_resolve(id,done,user);
}
static int plz_plex_browse(const char *id,int page,evo_provider_items_cb done,void *user){
    if(id && *id && !plex_server_count)return plz_plex_connect(id,page,NULL,done,user);
    return plex_list_catalog(id,page,done,user);
}
