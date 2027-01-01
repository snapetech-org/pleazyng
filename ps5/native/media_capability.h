// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "cJSON.h"
#include <ctype.h>
#include <stddef.h>

// Older servers omit this flag. Newer plugins also serialize booleans
// as numbers or strings. Use the same rule for playback and casting.
static inline int plz_media_flag(const cJSON *source,const char *key,int fallback) {
    const cJSON *flag=cJSON_GetObjectItemCaseSensitive(source,key);
    if(!flag || cJSON_IsNull(flag))return fallback;
    if(cJSON_IsNumber(flag))return flag->valuedouble==1;
    if(!cJSON_IsString(flag))return cJSON_IsTrue(flag);
    const unsigned char *s=(const unsigned char *)flag->valuestring;
    while(isspace(*s))++s;
    if(*s=='1')++s;
    else {
        for(const char *word="true";*word;++word)
            if(tolower(*s++)!=*word)return 0;
    }
    while(isspace(*s))++s;
    return !*s;
}

static inline int plz_can_transcode(const cJSON *source) {
    return plz_media_flag(source,"SupportsTranscoding",1);
}

static inline int plz_video_priority(const cJSON *stream) {
    if(!stream || plz_media_flag(stream,"IsExternal",0))return 0;
    return plz_media_flag(stream,"IsDefault",0)?2:1;
}

// Report payloads embed these values inside JSON strings. URL decoding has
// already happened, so quote literal backslashes and double quotes exactly once.
static inline int plz_report_text(const char *value,char *out,size_t cap) {
    while(*value) {
        if((unsigned char)*value<32)return 0;
        if(*value=='"' || *value=='\\') {
            if(cap<3)return 0;
            *out++='\\';
            --cap;
        }
        if(cap<2)return 0;
        *out++=*value++;
        --cap;
    }
    if(!cap)return 0;
    *out=0;
    return 1;
}
