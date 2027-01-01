// SPDX-License-Identifier: GPL-3.0-or-later
// Keep the generated provider and app HTTP worker. Route only Plex requests to the fixture.
#include <assert.h>
#include <unistd.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
#include "evo_net.h"
static char *server;
static int remap(const char *method,const char *url,const char *post,const char **headers,int count,evo_net_cb done,void *ctx){
    const char *expected="https://plex.tv";
    assert(strncmp(url,expected,strlen(expected))==0 && url[strlen(expected)]=='/');
    char local[512];
    snprintf(local,sizeof local,"%s%s",server,url+strlen(expected));
    return evo_net_request_async(method,local,post,headers,count,done,ctx);
}
#define evo_net_request_async remap
#include "provider_plex.c"
#undef evo_net_request_async
void evo_provider_item_clear(evo_provider_item_t *it){memset(it,0,sizeof *it);}
void evo_provider_stream_choice_clear(evo_stream_choice_t *v){memset(v,0,sizeof *v);}
void evo_provider_set_enabled(const char *id,int enabled){}
int evo_provider_row_limit(void){return 24;}
const char *evo_data_path(const char *name){return name;}
static int state=-1;
static void issue(int ok,const char *msg,void *ctx){
    assert(ok && !strcmp(msg,"B9ZZ") && pleazyng_plex_pin_seconds()==75);state=1;
}
static void poll(int status,const char *msg,void *ctx){
    assert(state==1 && status==0 && msg && strstr(msg,"Waiting for approval"));state=2;
}
static void approved(int status,const char *msg,void *ctx){
    assert(state==2 && status==1 && msg && !strcmp(msg,"Plex account linked"));
    state=3;
}
static void timer(int ok,int status,const char *data,size_t len,void *ctx){
    assert(ok && status==204 && !len);
    ++state;
}
static void wait_for(int target){
    for(int i=0;i<500 && state!=target;i++){evo_net_poll();usleep(10000);}
    assert(state==target);
}
void test_encoder_transport(const char*,const char*);
int main(int argc,char **argv){
    assert(argc==3);server=argv[1];
    assert(!evo_net_init());
    const evo_provider_t *p=&evo_provider_plex;
    assert(!p->qc_start(issue,NULL));wait_for(1);
    assert(!p->qc_poll(poll,NULL));wait_for(2);
    assert(!p->is_signed_in() && !p->qc_poll(approved,NULL));wait_for(3);
    assert(p->is_signed_in() && !pleazyng_plex_pin_seconds());
    assert(!p->init() && p->is_signed_in());
    p->sign_out();assert(!p->init() && !p->is_signed_in());
    test_encoder_transport(server,argv[2]);
    const char *auth[]={"X-Pleazyng-Private: 1","X-Emby-Token: test","Accept: application/json"};
    char endpoint[512];
    snprintf(endpoint,sizeof endpoint,"%s/LiveTv/Timers",server);
    assert(!evo_net_request_async("POST",endpoint,"{}",auth,3,timer,NULL));wait_for(4);
    snprintf(endpoint,sizeof endpoint,"%s/LiveTv/Timers/Sample",server);
    assert(!evo_net_request_async("DELETE",endpoint,NULL,auth,3,timer,NULL));wait_for(5);
    const char *h[]={"X-Pleazyng-Private: 1","X-Plex-Token: test","Range: bytes=24-27"};
    for(int n=0;n<4;++n){
        char url[512];snprintf(url,sizeof url,"%s/media/%d",server,n);
        char *data=NULL;size_t bytes=0;int code=0;
        int rc=evo_net_http_get_sync(url,h,3,&data,&bytes,&code);
        if(n==0)assert(!rc && code==206 && bytes==4 && !memcmp(data,"ABCD",4));
        else assert(rc!=0);
        free(data);
    }
    for(int i=4;i<=6;i++){
        const char *fields[]={h[0],h[1],h[2],i==6?"X-Pleazyng-Checkpoint: 41":"X-Pleazyng-Checkpoint: 40"};
        char url[512];snprintf(url,sizeof url,"%s/media/%d",server,i);
        char *data=NULL;size_t bytes=0;int code=0;
        int rc=evo_net_http_get_sync(url,fields,4,&data,&bytes,&code);
        if(i==4)assert(!rc && code==206 && bytes==13 && data[0]==8 && !memcmp(data+1,"\"strong\"ABCD",12));
        if(i==5)assert(!rc && code==206 && bytes==5 && !data[0] && !memcmp(data+1,"ABCD",4));
        if(i==6)assert(rc!=0);
        free(data);
    }
    evo_net_shutdown();
    puts("Plex pairing, DVR and range transport passed on local TLS");
}
