// SPDX-License-Identifier: GPL-3.0-or-later
// A Plex rating key identifies media only within one server. A resource-list
// index is not stable when a server goes offline or account ordering changes.
static int plz_server_for_id(const char *id,size_t n){
    if(!plex_signed_in() || !n || n>=sizeof plex_servers[0].id)return -1;
    for(int i=0;i<plex_server_count;i++){
        if(strlen(plex_servers[i].id)==n && !memcmp(plex_servers[i].id,id,n))return i;
    }
    return -1;
}

static void plz_clear_servers(void){
    plex_server_count=0;
    memset(plex_servers,0,sizeof plex_servers);
}

static int plz_media_id(char *out,size_t cap,const char *prefix,int server,const char *key){
    if(server<0 || server>=plex_server_count || !key || !*key ||
       strspn(key,"0123456789")!=strlen(key))return 0;
    const char *id=plex_servers[server].id;
    if(!*id || strspn(id,"-_.0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")!=strlen(id))return 0;
    int n=snprintf(out,cap,"%s:@%s:%s",prefix,id,key);
    return n>0 && (size_t)n<cap;
}
