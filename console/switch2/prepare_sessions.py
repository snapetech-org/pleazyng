# SPDX-License-Identifier: GPL-3.0-or-later
"""Keep foreground, live and audio conversion reports scoped to their own sessions."""
from pathlib import Path
from shutil import copy


def prepare_sessions(src, edit):
    copy(Path(__file__).resolve().parents[2] / "ps5/native/encoder_session.h", src)
    edit("jellyfin.h", "#define JF_ID_MAX 40", '#include "encoder_session.h"\n#define JF_ID_MAX 40')
    for name, count in (("jellyfin.h", 1), ("jfsync.c", 2)):
        file = src / name
        data = file.read_text()
        old = "char play_session[JF_ID_MAX + 24];"
        if data.count(old) != count:
            raise ValueError(f"Review session storage in {name}")
        file.write_text(data.replace(old, "char play_session[PLZ_SESSION_CAP];"))

    edit("jellyfin.c", "bool jfPlanParse(const char *json, JfPlan *out)", r'''static bool planSession(json_t *root, const char *url, JfPlan *out)
{
    const char *id = textOf(root, "PlaySessionId");
    char query[PLZ_SESSION_CAP];
    int found = plz_query_value(url, "PlaySessionId", query, sizeof(query));
    if (found < 0 || (found && *id && strcmp(id, query))) return false;
    if (found) id = query;
    if (strlen(id) >= sizeof(out->play_session)) return false;
    strcpy(out->play_session, id);
    return true;
}

bool jfPlanParse(const char *json, JfPlan *out)''')
    edit("jellyfin.c", '''        snprintf(out->transcode_url, sizeof(out->transcode_url), "%s", url);
        snprintf(out->play_session, sizeof(out->play_session), "%s", textOf(root, "PlaySessionId"));
        snprintf(out->live_stream_id, sizeof(out->live_stream_id), "%s", textOf(source, "LiveStreamId"));''',
         '''        const char *live = textOf(source, "LiveStreamId");
        if (strlen(live) >= sizeof(out->live_stream_id) ||
            !planSession(root, out->direct ? "" : url, out)) {
            memset(out, 0, sizeof(*out));
            json_decref(root);
            return false;
        }
        if (strlen(url) < sizeof(out->transcode_url)) strcpy(out->transcode_url, url);
        strcpy(out->live_stream_id, live);''')
    edit("jellyfin.c", '        snprintf(out->play_session, sizeof(out->play_session), "%s", textOf(root, "PlaySessionId"));',
         '        ok = planSession(root, "", out);')
    data = (src / "jellyfin.c").read_text()
    start = data.index("    bool live =", data.index("void jfReportBody("))
    end = data.index("\n}", start)
    edit("jellyfin.c", data[start:end], '''    if (!size) return;
    out[0] = 0;
    bool live = !strcmp(r->source, "live");
    json_t *obj = json_pack("{s:s,s:I,s:b,s:b,s:s,s:s}",
        "ItemId", r->item, "PositionTicks", (json_int_t)(r->position_ns / REPORT_NS_PER_TICK),
        "IsPaused", (int)r->paused, "CanSeek", !live,
        "PlayMethod", r->converted ? "Transcode" : "DirectPlay", "PlaySessionId", r->play_session);
    if (!obj) return;
    if ((!live || r->live_stream[0]) &&
        json_object_set_new(obj, live ? "LiveStreamId" : "MediaSourceId",
                            json_string(live ? r->live_stream : r->source)) != 0) {
        json_decref(obj);
        return;
    }
    size_t n = json_dumpb(obj, out, size, JSON_COMPACT);
    out[n < size ? n : 0] = 0;
    json_decref(obj);''')

    edit("jfsync.c", "path[256], body[320];", "path[768], body[2560];")
    edit("jfsync.c", "part[PLEX_ID_MAX], path[320];", "part[PLEX_ID_MAX], path[512];")
    edit("jfsync.c", '''    else if (job->type == JOB_END_CONVERSION)
        snprintf(path, sizeof(path), "/video/:/transcode/universal/stop?session=%s", job->play_session);''',
         '''    else if (job->type == JOB_END_CONVERSION) {
        if (!plz_encoder_path(path, sizeof(path), "/video/:/transcode/universal/stop?session=",
                              job->play_session, NULL, NULL)) return true;
    }''')
    edit("jfsync.c", '''        snprintf(path, sizeof(path), "/Videos/ActiveEncodings?deviceId=%s&playSessionId=%s", s.device_id,
                 job->play_session);''',
         '''        if (!plz_stop_encoding(path, sizeof(path), s.device_id, job->play_session)) return true;''')
    edit("jfsync.c", '        snprintf(path, sizeof(path), "/LiveStreams/Close?liveStreamId=%s", job->live_stream);',
         '''        if (!plz_encoder_path(path, sizeof(path), "/LiveStreams/Close?liveStreamId=",
                              job->live_stream, NULL, NULL)) return true;''')
    edit("jfsync.c", "    jfReportBody(body, sizeof(body), &report);",
         "    jfReportBody(body, sizeof(body), &report);\n    if (!body[0]) return true;")
    edit("jfsync.c", '''    char url[JF_URL_MAX], auth[JF_AUTH_MAX];
    snprintf(url, sizeof(url), "%s%s", s.server, path);
    jfAuthHeader(&s, g.version, auth, sizeof(auth));
    NetRequest request = {.url = url, .authorization = auth, .post_json = body,''',
         '''    char url[JF_URL_MAX + JF_SERVER_MAX], auth[JF_AUTH_MAX];
    int n = snprintf(url, sizeof(url), "%s%s", s.server, path);
    if (n < 0 || (size_t)n >= sizeof(url)) return true;
    jfAuthHeader(&s, g.version, auth, sizeof(auth));
    NetRequest request = {.url = url, .authorization = auth, .post_json = body,''')
    edit("jfsync.c", "    snprintf(job.play_session, sizeof(job.play_session), \"%s\", play_session);",
         '''    if (!play_session || !*play_session || strlen(play_session) >= sizeof(job.play_session)) return;
    strcpy(job.play_session, play_session);''')
    edit("main.c", '''        jfSyncSetPlayback(app->open_plan.play_session, true, NULL);  // This opening's, not the last video's.
        jfSyncEndConversion(app->playing_path);''',
         '''        jfSyncEndConversionOf(app->playing_path, app->open_plan.play_session);
        app->open_plan.play_session[0] = 0;''')
    edit("main.c", '''    if (app->playing_converted)
        jfSyncEndConversion(app->playing_path);''', '''    if (app->playing_converted)
        jfSyncEndConversionOf(app->playing_path, app->open_plan.play_session);''')
    data = (src / "jfsync.c").read_text()
    start = data.index("    bool merged = false;", data.index("static void addJob("))
    end = data.index("    pthread_cond_broadcast", start)
    edit("jfsync.c", data[start:end], '''    // A stop or a new title is a boundary, even at the same position.
    Job *last = g.job_count ? &g.jobs[g.job_count - 1] : NULL;
    if (progress && last && last->type == JOB_REPORT && last->kind == JF_REPORT_PROGRESS &&
        last->flag == job->flag && !strcmp(last->location, job->location) &&
        !strcmp(last->play_session, job->play_session)) {
        *last = *job;
    } else {
        if (!progress && g.job_count == REPORTS_MAX) {
            for (int i = 0; i < g.job_count; ++i) {
                if (g.jobs[i].type != JOB_REPORT || g.jobs[i].kind != JF_REPORT_PROGRESS) continue;
                --g.job_count;
                memmove(g.jobs+i, g.jobs+i+1, (size_t)(g.job_count-i)*sizeof(Job));
                break;
            }
        }
        if (g.job_count < REPORTS_MAX) g.jobs[g.job_count++] = *job;
    }
''')
    edit("jfsync.h", """// The server can stop converting the video that was playing.
void jfSyncEndConversion(const char *location);
""", "")
    edit("jfsync.c", """void jfSyncEndConversion(const char *location)
{
    Job job = {.type = JOB_END_CONVERSION};
    snprintf(job.location, sizeof(job.location), "%s", location);
    addJob(&job);
}
""", "")
