// SPDX-License-Identifier: GPL-3.0-or-later
// Included by the Plex provider. All callbacks run in evo_net_poll.
#include <stdint.h>

static struct {
    uintptr_t generation;
    char id[24], code[5];
    int valid_seconds;
    evo_provider_qc_code_cb start;
    evo_provider_qc_cb poll;
    void *owner;
} link_pin;

int pleazyng_plex_pin_seconds(void) { return link_pin.valid_seconds; }

static const char *plz_link_failure(void) {
    switch (evo_net_callback_error()) {
        case EVO_NET_ERR_DNS: return "DNS could not find plex.tv. Check the console DNS settings.";
        case EVO_NET_ERR_CONNECT: return "Cannot connect to plex.tv. Check network access.";
        case EVO_NET_ERR_SSL_CTX: return "Could not load the app certificate bundle for Plex.";
        case EVO_NET_ERR_SSL_NEW:
        case EVO_NET_ERR_SSL_CONN: return "The secure connection to plex.tv failed. Check the network and certificates.";
        case EVO_NET_ERR_REDIRECTS:
        case EVO_NET_ERR_DOWNGRADE: return "Plex returned an unexpected redirect. Check for a network sign-in page.";
        default: return "Cannot reach plex.tv. Check the network and try again.";
    }
}

static void plex_qc_cancel(void) {
    uintptr_t next = link_pin.generation + 1;
    memset(&link_pin, 0, sizeof link_pin);
    link_pin.generation = next ? next : 1;
}

static int plz_pin_id(const cJSON *value, char *out, size_t cap) {
    if (cJSON_IsNumber(value)) {
        // cJSON's valueint saturates at INT_MAX. Keep the complete integer.
        double n = value->valuedouble;
        if (!(n > 0 && n <= 9007199254740991.0) || (double)(uint64_t)n != n) return 0;
        snprintf(out, cap, "%llu", (unsigned long long)n);
        return 1;
    }
    const char *s = cJSON_GetStringValue(value);
    if (!s || !*s || *s == '0' || strlen(s) >= cap || s[strspn(s, "0123456789")]) return 0;
    snprintf(out, cap, "%s", s);
    return 1;
}

static void on_pin(int ok, int status, const char *body, size_t len, void *ud) {
    if ((uintptr_t)ud != link_pin.generation || !link_pin.start) return;
    evo_provider_qc_code_cb cb = link_pin.start;
    void *owner = link_pin.owner;
    link_pin.start = NULL;
    cJSON *root = ok && status/100 == 2 && body ? cJSON_ParseWithLength(body,len) : NULL;
    const char *code = cJSON_GetStringValue(cJSON_GetObjectItem(root,"code"));
    const cJSON *ttl = cJSON_GetObjectItem(root,"expiresIn");
    int valid = code && strlen(code)==4 &&
        strspn(code,"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")==4 &&
        (!cJSON_IsNumber(ttl) || ttl->valuedouble>0) &&
        plz_pin_id(cJSON_GetObjectItem(root,"id"),link_pin.id,sizeof link_pin.id);
    if (valid) {
        memcpy(link_pin.code,code,5);
        link_pin.valid_seconds=cJSON_IsNumber(ttl) && ttl->valuedouble>=1 && ttl->valuedouble<=86400 ?
            (int)ttl->valuedouble : 870;
    }
    cJSON_Delete(root);
    if (valid) { cb(1,link_pin.code,owner); return; }
    char message[112];
    if (status == 429) snprintf(message,sizeof message,"Plex is rate limiting requests. Wait before retrying.");
    else if (status > 0) snprintf(message,sizeof message,"Plex did not issue a TV code (HTTP %d). Try again.",status);
    else snprintf(message,sizeof message,"%s",plz_link_failure());
    plex_qc_cancel();
    cb(0,message,owner);
}

static int plex_qc_start(evo_provider_qc_code_cb cb, void *owner) {
    if (!cb) return -1;
    plex_qc_cancel();
    if (!plex_device_header[0]) load_plex_device();
    link_pin.start=cb;
    link_pin.owner=owner;
    const char *fields[]={PLEX_HEADERS,PLEX_PRODUCT,PLEX_ACCEPT,
        "Content-Type: application/x-www-form-urlencoded","X-Plex-Platform: PlayStation 5",
        "X-Plex-Device: PS5","X-Pleazyng-Private: 1"};
    int rc=evo_net_request_async("POST","https://plex.tv/api/v2/pins","strong=false",
        fields,sizeof fields/sizeof *fields,on_pin,(void*)link_pin.generation);
    if (rc) plex_qc_cancel();
    return rc;
}

static void on_poll(int ok, int status, const char *body, size_t len, void *ud) {
    if ((uintptr_t)ud != link_pin.generation || !link_pin.poll) return;
    evo_provider_qc_cb cb=link_pin.poll;
    void *owner=link_pin.owner;
    link_pin.poll=NULL;
    if (!status || status==408 || status==429 || status>=500) {
        cb(0,!status?plz_link_failure():status==429?"Plex is busy. Waiting to retry.":"Reconnecting to Plex…",owner);
        return;
    }
    cJSON *root=ok && status/100==2 && body ? cJSON_ParseWithLength(body,len) : NULL;
    char id[sizeof link_pin.id];
    const char *code=cJSON_GetStringValue(cJSON_GetObjectItem(root,"code"));
    const cJSON *ttl=cJSON_GetObjectItem(root,"expiresIn");
    const cJSON *auth=cJSON_GetObjectItem(root,"authToken");
    const char *value=cJSON_GetStringValue(auth);
    const char *message="Plex rejected this link. Request a new code.";
    int state=-1;
    if (status==404 || status==410 || (cJSON_IsNumber(ttl) && ttl->valuedouble<=0)) {
        message="Plex code expired. Request a new code.";
    } else if (plz_pin_id(cJSON_GetObjectItem(root,"id"),id,sizeof id) &&
               !strcmp(id,link_pin.id) && code && !strcmp(code,link_pin.code)) {
        if (!auth || cJSON_IsNull(auth) || (value && !*value)) {
            state=0;message="Waiting for approval at plex.tv/link";
        } else if (value && strlen(value)<sizeof token &&
                   !strpbrk(value," \r\n\t")) {
            plz_clear_servers();
            memcpy(token,value,strlen(value)+1);
            save_token();
            evo_provider_set_enabled("plex",1);
            state=1;message="Plex account linked";
        }
    }
    cJSON_Delete(root);
    if (state) plex_qc_cancel();
    cb(state,message,owner);
}
static int plex_qc_poll(evo_provider_qc_cb cb, void *owner) {
    if (!cb || !link_pin.code[0] || link_pin.start || link_pin.poll) return -1;
    char url[160];
    snprintf(url,sizeof url,"https://plex.tv/api/v2/pins/%s?code=%s",link_pin.id,link_pin.code);
    const char *fields[]={PLEX_HEADERS,PLEX_PRODUCT,PLEX_ACCEPT,"X-Plex-Platform: PlayStation 5",
        "X-Plex-Device: PS5","X-Pleazyng-Private: 1"};
    link_pin.poll=cb;
    link_pin.owner=owner;
    int rc=evo_net_request_async("GET",url,NULL,fields,sizeof fields/sizeof *fields,on_poll,
        (void*)link_pin.generation);
    if (rc) link_pin.poll=NULL;
    return rc;
}
