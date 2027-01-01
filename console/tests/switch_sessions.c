// SPDX-License-Identifier: GPL-3.0-or-later
// Include the prepared queue to exercise its internal state without a worker or network.
#include "jfsync.c"
#include <assert.h>

const char *langText(const char *s) { return s; }

int main(void) {
    JfPlan p;
    assert(jfPlanParse("{\"MediaSources\":[{\"TranscodingUrl\":\"/v?playsessionid=a%2Bb%26c%3D1\"}]}",&p));
    assert(!strcmp(p.play_session,"a+b&c=1"));
    assert(!jfPlanParse("{\"PlaySessionId\":\"a\",\"MediaSources\":[{\"TranscodingUrl\":\"/v?PlaySessionId=b\"}]}",&p));
    assert(!*p.play_session);
    char data[1024];
    for(int i=127;i<=128;++i) {
        snprintf(data,sizeof data,"{\"PlaySessionId\":\"%0*d\",\"MediaSources\":[{\"TranscodingUrl\":\"/v\"}]}",i,1);
        assert(jfPlanParse(data,&p)==(i==127));
    }
    JfReport r={.item="a",.source="live",.live_stream="live\"name",.play_session="x\\y",.position_ns=3600000000000LL};
    jfReportBody(data,sizeof data,&r);
    json_t *body=json_loads(data,0,NULL);
    assert(body && !strcmp(json_string_value(json_object_get(body,"LiveStreamId")),r.live_stream));
    assert(!strcmp(json_string_value(json_object_get(body,"PlaySessionId")),r.play_session));
    assert(json_integer_value(json_object_get(body,"PositionTicks"))==36000000000LL);
    assert(!json_object_get(body,"MediaSourceId"));
    json_decref(body);
    jfReportBody(data,12,&r);
    assert(!data[0]);

    pthread_mutex_init(&g.lock,NULL);
    pthread_cond_init(&g.wake,NULL);
    g.running=true;
    jfSyncSetPlayback("one",true,NULL);
    jfSyncReport(JF_REPORT_PROGRESS,"a",1,false);
    jfSyncReport(JF_REPORT_PROGRESS,"a",2,false);
    jfSyncReport(JF_REPORT_PROGRESS,"a",3,true);
    jfSyncReport(JF_REPORT_STOP,"a",4,false);
    jfSyncEndConversionOf("a","audio");
    jfSyncEndConversionOf("a","");
    jfSyncSetPlayback("two",true,NULL);
    jfSyncReport(JF_REPORT_PROGRESS,"a",5,false);
    jfSyncReport(JF_REPORT_PROGRESS,"b",6,false);
    assert(g.job_count==6 && g.jobs[0].position_ns==2 && g.jobs[1].flag);
    assert(!strcmp(g.jobs[2].play_session,"one") && !strcmp(g.jobs[3].play_session,"audio"));
    assert(!strcmp(g.jobs[4].play_session,"two") && !strcmp(g.jobs[5].location,"b"));
    Job start={.type=JOB_REPORT,.kind=JF_REPORT_START};
    retryJob(start);
    Job next;
    assert(takeJob(&next) && next.kind==JF_REPORT_START && next.tries==1);
    retryJob((Job){.type=JOB_REPORT,.kind=JF_REPORT_PROGRESS});
    assert(g.job_count==6);
    while(g.job_count<REPORTS_MAX) jfSyncReport(JF_REPORT_START,"b",7,false);
    jfSyncEndConversionOf("b","two");
    assert(g.job_count==REPORTS_MAX && g.jobs[REPORTS_MAX-1].type==JOB_END_CONVERSION);
    assert(g.jobs[1].kind==JF_REPORT_STOP);
    g.job_count=0;
    JfPlan replacement={.play_session="same",.live_stream_id="tuner"};
    jfSyncReleaseReplaced("a","same","tuner",&replacement);
    assert(!g.job_count);
    jfSyncReleaseReplaced("a","old","tuner",&replacement);
    assert(takeJob(&next) && next.type==JOB_END_CONVERSION && !strcmp(next.play_session,"old"));
    assert(!g.job_count);
    jfSyncReleaseReplaced("a","same","prior",&replacement);
    assert(takeJob(&next) && next.type==JOB_CLOSE_LIVE && !strcmp(next.live_stream,"prior"));
    assert(!g.job_count);
    jfSyncReleaseReplaced("a","old","prior",&(JfPlan){0});
    assert(takeJob(&next) && next.type==JOB_END_CONVERSION);
    assert(takeJob(&next) && next.type==JOB_CLOSE_LIVE);
    replacement.direct=true;
    jfSyncReleaseReplaced("a","same","tuner",&replacement);
    assert(takeJob(&next) && next.type==JOB_END_CONVERSION && !g.job_count);
    pthread_cond_destroy(&g.wake);
    pthread_mutex_destroy(&g.lock);
    puts("Switch 2 prepared plans, report JSON, queue boundaries and conversion ownership passed");
}
