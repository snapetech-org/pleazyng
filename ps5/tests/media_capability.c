// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/media_capability.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "addon_emby.h"

int main(void) {
    char encoded[32];
    assert(plz_report_text("a\\b\"c",encoded,sizeof encoded) && !strcmp(encoded,"a\\\\b\\\"c"));
    assert(!plz_report_text("long",encoded,4));
    assert(!plz_report_text("bad\n",encoded,sizeof encoded));
    cJSON *rows=cJSON_Parse("[{}, {\"SupportsTranscoding\":null}, {\"SupportsTranscoding\":true},"
        "{\"SupportsTranscoding\":1},{\"SupportsTranscoding\":\"  TRUE \"},{\"SupportsTranscoding\":\"1\"},"
        "{\"SupportsTranscoding\":false},{\"SupportsTranscoding\":0},{\"SupportsTranscoding\":\"0\"},"
        "{\"SupportsTranscoding\":\" false \"},{\"SupportsTranscoding\":\"trueX\"},{\"SupportsTranscoding\":\"\"}]");
    assert(rows && cJSON_GetArraySize(rows)==12);
    for(int i=0;i<12;++i)assert(plz_can_transcode(cJSON_GetArrayItem(rows,i))==(i<6));
    cJSON_Delete(rows);
    const char *body="{\"MediaSources\":[{\"Id\":\"a\",\"SupportsTranscoding\":\"0\",\"MediaStreams\":["
        "{\"Type\":\"Video\",\"IsExternal\":\"1\",\"IsDefault\":true,\"Codec\":\"vp9\"},"
        "{\"Type\":\"Video\",\"Codec\":\"h264\"},"
        "{\"Type\":\"Video\",\"IsDefault\":\"true\",\"Codec\":\"hevc\",\"Width\":3840},"
        "{\"Type\":\"Video\",\"IsDefault\":true,\"Codec\":\"av1\"}]},"
        "{\"Id\":\"b\",\"MediaStreams\":[{\"Type\":\"Video\",\"IsExternal\":true,\"Codec\":\"vp9\"}]}]}";
    for(int kind=MS_EMBY;kind<=MS_JELLYFIN;++kind){
        evo_stream_choice_t choices[2];
        assert(ms_parse_sources(ms_client((ms_kind_t)kind),"i:movie",body,choices,2)==2);
        assert(choices[0].plz_no_transcode && !choices[1].plz_no_transcode);
        assert(choices[0].width==3840 && !strcmp(choices[0].video_codec,"hevc"));
        assert(!choices[1].video_codec[0]);
        ms_client_t *client=ms_client((ms_kind_t)kind);
        const char *opaque="{\"PlaySessionId\":\"a+b&c=1/%\",\"MediaSources\":["
            "{\"Id\":\"edition/1\",\"SupportsDirectPlay\":false},{\"Id\":\"direct\"}]}";
        assert(ms_parse_sources(client,"i:movie",opaque,choices,2)==2);
        for(int i=0;i<2;++i)assert(strstr(choices[i].url,"&PlaySessionId=a%2Bb%26c%3D1%2F%25&"));
        assert(strstr(choices[0].url,"MediaSourceId=edition%2F1&"));
        for(int i=0;i<2;++i)assert(strstr(choices[i].url,"&DeviceId=plz-ps5&"));
        char bounds[512];
        for(int width=127;width<=128;++width) {
            snprintf(bounds,sizeof bounds,"{\"PlaySessionId\":\"%0*d\",\"MediaSources\":[{\"Id\":\"x\"}]}",width,1);
            int count=ms_parse_sources(client,"i:movie",bounds,choices,2);
            if(width==127)assert(count==1 && strstr(choices[0].url,"PlaySessionId="));
            else assert(count<0);
        }
        const char *blocked="{\"MediaSources\":[{\"Id\":\"a\",\"SupportsDirectPlay\":false,\"SupportsTranscoding\":0}]}";
        assert(ms_parse_sources(client,"i:movie",blocked,choices,2)<0);
        assert(ms_parse_sources(client,"i:movie","{}",choices,2)==0);
        const char *mixed="{\"MediaSources\":[{\"Id\":\"a\",\"SupportsDirectPlay\":false,\"SupportsTranscoding\":false},"
            "{\"Id\":\"b/1\",\"SupportsDirectPlay\":\"0\"},{\"Id\":\"c\",\"SupportsDirectPlay\":true}]}";
        assert(ms_parse_sources(client,"i:movie",mixed,choices,2)==2);
        assert(strstr(choices[0].url,"/Videos/movie/master.m3u8?MediaSourceId=b%2F1&"));
        assert(!choices[0].fallback && choices[0].plz_no_transcode);
        assert(strstr(choices[1].url,"Static=true&MediaSourceId=c&"));
    }
    puts("MediaBrowser provider conversion permissions and video selection passed");
}
