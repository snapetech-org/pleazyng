// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the actual integrated provider. Only transport and storage are fake.
#include <assert.h>
#include "provider_plex.c"
int evo_net_callback_error(void){return 0;}
void evo_provider_item_clear(evo_provider_item_t *it){memset(it,0,sizeof *it);}
void evo_provider_stream_choice_clear(evo_stream_choice_t *v){memset(v,0,sizeof *v);}
void evo_provider_set_enabled(const char *id,int enabled){}
int evo_provider_row_limit(void){return 24;}
const char *evo_data_path(const char *name){return name;}
static const char *expected;
static int calls,finished;
int evo_net_request_async(const char *method,const char *url,const char *post,const char **headers,
                          int n,evo_net_cb cb,void *user){
    if(strstr(url,"https://plex.tv/api/v2/resources?")){
        static const char json[]="[{\"name\":\"Office\",\"provides\":\"server\",\"clientIdentifier\":\"first\",\"owned\":true,\"accessToken\":\"example\",\"connections\":[{\"uri\":\"https://plex.example\"}]}]";
        cb(1,200,json,sizeof json-1,user);return 0;
    }
    assert(!strcmp(method,"GET") && !post && strstr(url,expected));
    calls++;
    int xml=0,authorized=0;
    for(int i=0;i<n;i++){
        if(!strcmp(headers[i],"Accept: application/xml"))xml=1;
        if(!strcmp(headers[i],"X-Plex-Token: example"))authorized=1;
    }
    assert(authorized);
    if(strstr(url,":/scrobble") || strstr(url,":/unscrobble")){
        cb(1,204,"",0,user);return 0;
    }
    assert(xml);
    const char *response=strstr(url,"/library/metadata/777")?
        "<MediaContainer><Track><Media container=\"flac\" audioCodec=\"flac\" bitrate=\"950\"><Part size=\"456\" key=\"/library/parts/77/file\"/></Media></Track></MediaContainer>":
        strstr(url,"/library/metadata/42")?
        "<MediaContainer><Video><Media width=\"1280\" height=\"720\"><Part key=\"/library/parts/12/file\"/></Media>"
        "<Media width=\"3840\" height=\"2160\" videoCodec=\"hevc\"><Part key=\"/library/parts/13/file\"/></Media>"
        "</Video></MediaContainer>":
        "<MediaContainer><Hub><Video type=\"movie\" ratingKey=\"42\" title=\"Summit\" duration=\"40000\" viewOffset=\"10000\""
        " viewCount=\"1\" summary=\"Snow &amp; ice\" thumb=\"/library/metadata/42/thumb\"/></Hub></MediaContainer>";
    cb(1,200,response,strlen(response),user);
    return 0;
}
static void items(int ok,const evo_provider_item_t *it,int count,int more,void *arg){
    assert(ok && count==(arg?2:1) && !more && it->played);
    assert(it->plz_movie && !strcmp(it->title,"Summit") && !strcmp(it->overview,"Snow & ice"));
    assert(!strcmp(it->id,"video:@first:42") && it->duration_sec==40 && it->resume_pos_sec==10);
    if(arg)assert(!strcmp(it[1].id,"video:@second:42"));
    char h[64];
    assert(evo_plex_art_auth_header(it->art_url,h,sizeof h) && !strcmp(h,"X-Plex-Token: example"));
    assert(!evo_plex_art_auth_header("https://plex.example.invalid/library/metadata/42/thumb",h,sizeof h));
    ++finished;
}
static void choice(int ok,const evo_stream_choice_t *out,int count,void *arg){
    assert(ok && count==2 && out->width==3840 && out->height==2160 && out[1].width==1280);
    assert(strstr(out->url,"/parts/13/file") && strstr(out[1].url,"/parts/12/file"));
    ++finished;
}
static void track(int ok,const evo_stream_choice_t *out,int count,void *arg){
    assert(ok && count==1 && !strcmp(out->audio_codec,"flac") && out->size_bytes==456);
    assert(strstr(out->url,"/parts/77/file") && strstr(out->label,"950 kbps"));++finished;
}
static void changed(int ok,const char *msg,void *arg){assert(ok);++finished;}
int main(void){
    strcpy(token,"account");
    plex_server_count=2;
    for(int i=0;i<2;i++){
        strcpy(plex_servers[i].access_token,"example");
        strcpy(plex_servers[i].uri,i?"https://second.example":"https://plex.example");
        strcpy(plex_servers[i].id,i?"second":"first");
    }
    const evo_provider_t *p=&evo_provider_plex;
    assert(p->caps&EVO_PROVIDER_CAP_SEARCH);
    expected="/hubs?identifier=home.continue&count=24";
    assert(!p->list_catalog("plz:resume:srv:first",0,items,NULL));
    expected="/hubs?identifier=home.ondeck&count=24";
    assert(!p->list_catalog("plz:nextup:srv:first",0,items,NULL));
    expected="/library/recentlyAdded";
    assert(!p->list_catalog("plz:latest:srv:first",0,items,NULL));
    expected="/hubs/metadata/42/related";
    assert(!p->list_catalog("sim:video:0:42",0,items,NULL));
    assert(p->list_catalog("plz:latest:srv:unknown",0,items,NULL)<0);
    assert(p->list_catalog("sim:video:0:42/extra",0,items,NULL)<0);
    expected="query=Ice%20%26%20Snow%3F";
    assert(!p->search("Ice & Snow?",0,items,&calls));
    expected="/library/metadata/42";
    assert(!p->resolve("video:0:42",choice,NULL));
    expected="/:/scrobble?key=42&identifier=com.plexapp.plugins.library";
    assert(!p->item_action("video:0:42","played",changed,NULL));
    expected="/:/unscrobble?key=42";
    assert(!p->item_action("show:0:42","unplayed",changed,NULL));
    assert(p->item_action("video:0:42&key=99","played",changed,NULL)<0);
    assert(finished==8 && calls==9);
    plex_server_t original=plex_servers[0];
    plex_servers[0]=plex_servers[1];plex_servers[1]=original;
    expected="https://plex.example/library/metadata/42";
    assert(!p->resolve("video:@first:42",choice,NULL));
    assert(p->resolve("video:@missing:42",choice,NULL)<0);
    assert(finished==9 && calls==10);
    plz_clear_servers();
    assert(!p->resolve("video:@first:42",choice,NULL));
    assert(finished==10 && calls==11 && plex_server_count==1);
    assert(pleazyng_plex_download("video:@first:42","https://plex.example/library/parts/13/file"));
    assert(!pleazyng_plex_download("video:@first:42","https://plex.example.bad/library/parts/13/file"));
    assert(!pleazyng_plex_download("video:0:42",NULL));
    char base[512],auth[1536];
    assert(pleazyng_plex_album("first",base,sizeof base,auth,sizeof auth));
    assert(!strcmp(base,"https://plex.example") && !strcmp(auth,"X-Plex-Token: example"));
    assert(!pleazyng_plex_album("other",base,sizeof base,auth,sizeof auth));
    const char *ep="<Video type=\"episode\" grandparentTitle=\"City Limits\" title=\"Opening night\" "
        "ratingKey=\"67\" duration=\"1800000\" index=\"3\" parentIndex=\"0\"/>";
    evo_provider_item_t special;
    assert(plex_parse_xml_media(ep,strlen(ep),0,&special,1)==1);
    assert(!special.plz_movie && !strcmp(special.plz_series,"City Limits") &&
        special.plz_season1==1 && special.plz_episode1==4);
    const char *album="<MediaContainer><Track title=\"One\" grandparentTitle=\"Artist\" parentTitle=\"Album\""
        " duration=\"153000\" ratingKey=\"777\"/><TrackList ratingKey=\"125\" title=\"Ignore\"/></MediaContainer>";
    evo_provider_item_t songs[2];
    assert(plex_parse_xml_media(album,strlen(album),0,songs,2)==1 && songs[0].kind==EVO_MEDIA_AUDIO);
    assert(!strcmp(songs[0].id,"track:@first:777") && !strcmp(songs[0].subtitle,"Artist · Album") && songs[0].duration_sec==153);
    expected="/library/metadata/777";
    assert(!p->resolve(songs[0].id,track,NULL) && finished==11);
    assert(pleazyng_plex_download(songs[0].id,"https://plex.example/library/parts/77/file"));
    plex_servers[0].allow_download=0;
    assert(!pleazyng_plex_download(songs[0].id,NULL));
    assert(!pleazyng_plex_download("video:@first:42",NULL));
}
