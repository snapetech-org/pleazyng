// SPDX-License-Identifier: GPL-3.0-or-later
// Link the actual provider registry. Only network replies and OS services
// are simulated. Run in a temporary directory to exercise session storage.
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "evo_provider.h"
#include "evo_net.h"
#include "evo_stremio_account.h"
static evo_net_cb pending;
static void *user;
static char path[2048],payload[4096],fields[4096],method[20];
static int result,count;
static char message[256];
const char *evo_data_path(const char *name){return name;}
int pleazyng_plex_pin_seconds(void);
static int transport_error;
int evo_net_callback_error(void){return transport_error;}
int evo_net_request_async(const char *m,const char *url,const char *post,const char **hdr,
                          int n,evo_net_cb cb,void *ud){
    assert(!pending);
    snprintf(path,sizeof path,"%s",url);
    snprintf(method,sizeof method,"%s",m);
    snprintf(payload,sizeof payload,"%s",post?post:"");
    fields[0]=0;
    for(int i=0;i<n;i++){
        assert(strlen(hdr[i])+strlen(fields)+2<sizeof fields);
        strcat(fields,hdr[i]);strcat(fields,"\n");
    }
    pending=cb;user=ud;
    return 0;
}
int evo_net_request_async_avio(const char *m,const char *url,const char *post,const char **hdr,
                              int n,evo_net_cb cb,void *ud){
    return evo_net_request_async(m,url,post,hdr,n,cb,ud);
}
static void reply(int status,const char *bytes){
    evo_net_cb cb=pending;void *owner=user;assert(cb);pending=NULL;user=NULL;
    cb(status>=200 && status<300,status,bytes,strlen(bytes),owner);
}
static void finish(int ok,const char *msg,void *arg){
    ++count;result=ok;snprintf(message,sizeof message,"%s",msg?msg:"");
}
static void plex(void){
    const evo_provider_t* p=evo_provider_find("plex");
    assert(p && p->needs_sign_in() && p->qc_start && p->qc_poll && p->qc_cancel);
    assert(!p->qc_start(finish,NULL));
    assert(!strcmp(method,"POST") && !strcmp(path,"https://plex.tv/api/v2/pins") && !strcmp(payload,"strong=false"));
    assert(strstr(fields,"X-Plex-Client-Identifier: pleazyng-ps5-") && strstr(fields,"Accept: application/json"));
    evo_net_cb old=pending;void *old_data=user;pending=NULL;
    p->qc_cancel();assert(!p->qc_start(finish,NULL));
    old(1,201,"{\"code\":\"ABCD\",\"id\":12}",23,old_data);assert(!count);
    transport_error=EVO_NET_ERR_DNS;
    reply(0,"");assert(!result && strstr(message,"DNS"));
    transport_error=EVO_NET_ERR_SSL_CONN;
    assert(!p->qc_start(finish,NULL));reply(0,"");assert(!result && strstr(message,"secure connection"));
    transport_error=0;
    assert(!p->qc_start(finish,NULL));
    reply(201,"{\"id\":3345678901,\"code\":\"too-long\"}");assert(!result && !p->is_signed_in());
    assert(!p->qc_start(finish,NULL));
    reply(201,"{\"id\":3345678901,\"code\":\"Q9TZ\",\"expiresIn\":900}");
    assert(result==1 && !strcmp(message,"Q9TZ") && pleazyng_plex_pin_seconds()==900);
    assert(!p->qc_poll(finish,NULL) && p->qc_poll(finish,NULL));
    assert(!strcmp(method,"GET") && !strcmp(path,"https://plex.tv/api/v2/pins/3345678901?code=Q9TZ"));
    reply(503,"");assert(!result);
    assert(!p->qc_poll(finish,NULL));reply(200,"{\"id\":3345678901,\"code\":\"Q9TZ\",\"authToken\":null}");
    assert(!result && !p->is_signed_in());
    assert(!p->qc_poll(finish,NULL));p->qc_cancel();
    reply(200,"{\"id\":3345678901,\"code\":\"Q9TZ\",\"authToken\":\"cancelled\"}");
    assert(!p->is_signed_in() && !pleazyng_plex_pin_seconds());
    for(int i=0;i<3;++i){
        assert(!p->qc_start(finish,NULL));reply(201,"{\"id\":\"900\",\"code\":\"3G7R\"}");
        assert(!p->qc_poll(finish,NULL));
        if(i==0)reply(410,"");
        if(i==1)reply(200,"{\"id\":901,\"code\":\"3G7R\",\"authToken\":\"wrong\"}");
        if(i==2)reply(200,"{\"id\":900,\"code\":\"3G7R\",\"authToken\":\"test-token\"}");
        assert(result==(i==2?1:-1) && p->is_signed_in()==(i==2));
    }
    assert(!p->init() && p->is_signed_in());p->sign_out();assert(!p->is_signed_in());
}
static int tested_sources;
static void rendition(int ok,const evo_stream_choice_t *ch,int n,void *arg){
    if(!arg){
        assert(ok && n==2 && ch[0].width==3840 && ch[0].height==2160);
        assert(strstr(ch[0].url,"Static=true") && !ch[0].fallback && ch[1].fallback);
        assert(!strstr(ch[1].url,"MaxWidth") && !strstr(ch[1].url,"MaxStreamingBitrate"));
        assert(!strstr(ch[1].label,"1080") && !ch[1].width && !ch[1].height);
    }else if(arg==&tested_sources){
        assert(ok && n==1 && ch->is_live && strstr(ch->url,"/Videos/239/master.m3u8?api_key=session"));
        assert(!strstr(ch->url,"/emby/emby/"));
    }else assert(!ok && !n);
    ++tested_sources;
}
static void room_titles(int ok,const evo_provider_item_t *items,int n,int more,void *done){
    assert(ok && n==3 && items[0].plz_movie && items[0].plz_year==2010);
    assert(!items[1].plz_movie && !strcmp(items[1].plz_series,"Series") &&
           items[1].plz_year==2011 && items[1].plz_season1==1 && items[1].plz_episode1==3);
    assert(!items[2].plz_year && !items[2].plz_season1 && !items[2].plz_episode1);
    *(int*)done=1;
}
static void media(void){
    const evo_provider_t *jf=evo_provider_find("jellyfin"),*em=evo_provider_find("emby");
    assert(jf && em && jf->qc_cancel && em->qc_cancel);
    assert(!jf->set_source("https://host.example/jellyfin"));
    assert(!jf->qc_start(finish,NULL) && strstr(path,"/jellyfin/QuickConnect/Initiate"));
    assert(strstr(fields,"Authorization: MediaBrowser") && !strcmp(method,"POST"));
    reply(401,"");assert(!result && !jf->is_signed_in());
    for(int i=0;i<3;++i){
        assert(!jf->qc_start(finish,NULL));reply(200,"{\"Code\":\"003417\",\"Secret\":\"test-secret\"}");
        assert(result==1 && !strcmp(message,"003417"));
        assert(!jf->qc_poll(finish,NULL) && strstr(path,"/QuickConnect/Connect?Secret=test-secret"));
        if(!i){reply(404,"");assert(result<0);continue;}
        reply(200,"{\"Authenticated\":true}");
        assert(strstr(path,"/Users/AuthenticateWithQuickConnect") && strstr(payload,"test-secret"));
        if(i==1)jf->qc_cancel();
        reply(200,"{\"AccessToken\":\"test-session\",\"User\":{\"Id\":\"12\",\"Name\":\"A\"}}");
        assert(jf->is_signed_in()==(i==2));
    }
    jf->sign_out();
    assert(!em->set_source("https://media.example/proxy/emby"));
    for(int i=0;i<2;i++){
        const evo_provider_t *p=i?em:jf;
        assert(!p->sign_in("user","sample",finish,NULL));
        assert(strstr(fields,i?"X-Emby-Authorization: MediaBrowser":"Authorization: MediaBrowser"));
        assert(strstr(path,i?"/proxy/emby/Users/AuthenticateByName":"/jellyfin/Users/AuthenticateByName"));
        assert(strstr(payload,"\"Pw\":\"sample\""));
        reply(200,"{\"AccessToken\":\"\",\"User\":{\"Id\":\"name\"}}");assert(!result);
        assert(!p->sign_in("user","sample",finish,NULL));
        reply(200,"{\"AccessToken\":\"session\",\"User\":{\"Id\":\"1\"}}");assert(result && p->is_signed_in());
        assert(!p->init() && p->is_signed_in());
        int checked=0;
        assert(!p->list_catalog("v:resume",0,room_titles,&checked));
        reply(200,"{\"Items\":[{\"Id\":\"7\",\"Name\":\"One\",\"Type\":\"Movie\",\"ProductionYear\":2010},"
            "{\"Id\":\"8\",\"Name\":\"Two\",\"Type\":\"Episode\",\"ProductionYear\":2011,\"SeriesName\":\"Series\",\"ParentIndexNumber\":0,\"IndexNumber\":2},"
            "{\"Id\":\"9\",\"Name\":\"Three\",\"Type\":\"Episode\",\"IndexNumber\":-1}]}");
        assert(checked);
        assert(!p->resolve("i:24",rendition,NULL));
        reply(200,"{\"MediaSources\":[{\"Id\":\"source\",\"MediaStreams\":[{\"Type\":\"Video\",\"Width\":3840,\"Height\":2160}]}]}");
        assert(!p->resolve("tv:239",rendition,&tested_sources));
        assert(strstr(path,"AutoOpenLiveStream=true") && !strstr(path,"MaxStreamingBitrate"));
        assert(!strstr(payload,"MaxStreamingBitrate") && strstr(payload,"h264,hevc"));
        reply(200,"{\"MediaSources\":[{\"TranscodingUrl\":\"/emby/Videos/239/master.m3u8\"}]}");
        assert(!p->resolve("tv:239",rendition,&count));
        reply(200,"{\"MediaSources\":[{\"TranscodingUrl\":\"https://other.example/Videos/239\"}]}");
        assert(tested_sources==3*(i+1));
        p->sign_out();assert(p->needs_sign_in());
    }
}
static void addons(void){
    const evo_provider_t *p=evo_provider_find("addons");
    assert(p && p->qc_start && p->qc_poll && p->qc_cancel);
    for(int i=0;i<2;i++){
        assert(!p->qc_start(finish,NULL));assert(strstr(path,"link.stremio.com/api/v2/create"));
        reply(200,"{\"result\":{\"code\":\"TE5T\"}}");assert(result && !strcmp(message,"TE5T"));
        assert(!p->qc_poll(finish,NULL));assert(strstr(path,"type=Read&code=TE5T"));
        if(!i)p->qc_cancel();
        reply(200,"{\"result\":{\"authKey\":\"example-test-key\"}}");
        assert(!!p->is_signed_in()==i);
    }
    if(pending)reply(200,"{\"result\":{}}");
    p->sign_out();assert(!p->is_signed_in());
}
int main(void){
    assert(evo_provider_mgr_init()==7);
    const char *names[]={"iptv","xtream","nuvio","addons","jellyfin","emby","plex"};
    for(int i=0;i<7;i++){
        const evo_provider_t *p=evo_provider_find(names[i]);
        assert(p && p->is_configured && p->list_catalog && p->resolve);
        if(i<4)assert(p->set_source && p->get_source);
    }
    plex();media();addons();
    const evo_provider_t *nv=evo_provider_find("nuvio"), *ip=evo_provider_find("iptv"), *xt=evo_provider_find("xtream");
    assert(!nv->set_source("https://media.example:443") && !nv->init());
    assert(!strcmp(nv->get_source(),"https://media.example:443"));
    assert(!ip->set_source("https://media.example/list.m3u") && ip->is_configured());
    assert(!strcmp(ip->get_source(),"https://media.example/list.m3u"));
    assert(!xt->set_source("https://media.example:8443/get.php?username=viewer&password=sample"));
    assert(xt->is_configured() && !xt->auth(finish,NULL));
    assert(!strcmp(path,"https://media.example:8443/player_api.php?username=viewer&password=sample"));
    reply(200,"{\"user_info\":{\"auth\":0}}");assert(!result);
    assert(!xt->auth(finish,NULL));
    reply(200,"{\"user_info\":{\"auth\":1,\"status\":\"Active\"}}");assert(result);
    puts("Seven provider registrations, Plex TV, Jellyfin, Emby and Stremio sign-in passed");
}
#include "evo_readdir.h"
int evo_mkdir(const char *path){return 0;}
evo_dir_t *evo_opendir(const char *path){return NULL;}
struct dirent *evo_readdir(evo_dir_t *dir){return NULL;}
void evo_closedir(evo_dir_t *dir){}
void evo_osubs_begin(const char *key){}
void evo_osubs_add(const char *key,const char *url,const char *lang,const char *source){}
void evo_osubs_pending(const char *key,int delta){}
int favorites_is_favorite(const char *path){return 0;}
void evo_net_describe_failure(int error,int status,const char *url,char *out,size_t cap){if(cap)*out=0;}
int evo_net_request_async_slow(const char *m,const char *url,const char *post,const char **hdr,
                              int n,evo_net_cb cb,void *ud){
    return evo_net_request_async(m,url,post,hdr,n,cb,ud);
}
