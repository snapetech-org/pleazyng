import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {stripTypeScriptTypes} from "node:module";
import test from "node:test";

// Run the production ArkTS selection logic with only the device and HTTP layer stubbed.
const raw = readFileSync(new URL("../entry/src/main/ets/pages/Library.ets", import.meta.url), "utf8");
const source = stripTypeScriptTypes(raw.replace(/^import .*$/gm, ""));
const {Library, nextAlternate} = await import("data:text/javascript;base64," +
  Buffer.from("const util = {generateRandomUUID: () => 'device'};\n" + source).toString("base64"));

test("Plex chooses one compatible copy per range without mixing cuts or retaining stale copies", async () => {
  const client = new Library("https://host/base", true);
  const path = n => "/library/parts/" + n + "/1/movie.mp4";
  const copy = (id, videoRangeType, videoCodec = "hevc", extra = {}) => ({
    videoCodec, duration: 90000, container: "mp4",
    Part: [{key: path(id), Stream: [{streamType: 1, videoRangeType, ...extra}]}],
  });
  const Media = [copy(1, "DOVIWithHDR10"), copy(2, "HDR10", "hevc", {DOVIProfile: 7}),
    {...copy(25, "HDR10"), Part: [{...copy(25, "HDR10").Part[0], Stream: [
      {streamType: 1, videoRangeType: "HDR10", default: true},
      {streamType: "1", selected: "1", DOVIProfile: 5}]}]},
    copy(28, "SDR", "avc1broken"),
    copy(29, "HDR10", "hvc1", {codecTag: "dvhe.07.06"}),
    copy(26, "HDR", "hevc", {colorTrc: "bt709"}),
    copy(27, "HDR10", "hevc", {colorTrc: " HLG "}),
    copy(11, "HDR10Plus", "hevc", {colorTrc: "arib-std-b67"}),
    copy(12, "HLG", "hevc", {colorTrc: "smpte2084"}),
    copy(13, "SDR", "hevc", {colorTrc: "smpte2084"}),
    copy(14, "HDR10", "hevc", {DOVIBLCompatID: 1}),
    copy(15, "HDR10Plus", "hevc", {DOVIELPresent: true}),
    copy(16, "HDR10", "hevc", {codecTag: "dvh1.08.06"}),
    copy(17, "HDR10", "hevc", {codecID: " DVHE.05.06 "}),
    copy(18, "SDR", "h264", {codecTagString: "dvav.09.05"}),
    copy(19, "HLG", "hevc", {DOVIRPUPresent: "TRUE"}),
    copy(20, "HLG", "hevc", {videoRange: " DoViWithHLG "}),
    copy(21, "HDR10", "hevc", {videoRange: "Dolby Vision"}),
    copy(22, "SDR", "h264", {videoRange: "HDR10"}),
    copy(23, "HDR10", "hevc", {videoRange: "HLG"}),
    copy(24, "Unknown", "hevc", {videoRange: "HLG", colorTrc: "smpte2084"}),
    {...copy(3, "HDR10"), duration: 91001}, copy(4, "Unknown", "hevc", {videoRange: " HLG "}), copy(5, "", " AVC1 ", {codec: " ", videoRange: "SDR"}),
    copy(6, "hdr10", "hevc", {colorTrc: " SMPTE-ST-2084 ", DOVIPresent: "0"}), copy(7, "HDR10Plus"), copy(8, "HDR10"), copy(9, "SDR")];
  client.request = async () => JSON.stringify({MediaContainer: {Metadata: [{title: "Film", Media}]}});
  const {entries: [row]} = await client.browse("/library/sections/1/all", 0);
  const choices = client.fallbackUrls(row);
  assert.deepEqual(choices.map(c => c.signal), ["plus", "pq", "hlg", "sdr", "hevc"]);
  assert.deepEqual(choices.map(c => c.url), [7, 6, 4, 5, 9].map(id => "https://host/base" + path(id)));
  assert.equal(nextAlternate(choices, "", false, false), 3);
  assert.equal(nextAlternate(choices, "", false, true), 2);
  assert.equal(nextAlternate(choices, choices[0].url, true, false), 1);
  assert.equal(nextAlternate(choices.slice(0, 3), "", false, false), -1);
  Media[0].Part.push({key: path(10)});
  await client.browse("/library/sections/1/all", 0);
  assert.deepEqual(client.fallbackUrls(row), []);
});

test("Jellyfin and Emby keep alternate sources and the final encode on the private route", async () => {
  const proxy = "http://127.0.0.1:8765/lease/";
  const client = new Library("https://host/media", false, {proxy});
  const copy = (Id, RunTimeTicks = 900000000) => ({Id, RunTimeTicks, Container: "mp4",
    MediaStreams: [{Type: "Video", Codec: "hevc", ColorTransfer: "smpte2084"}]});
  const MediaSources = [copy("first"), copy("short", 880000000), copy("bad&id"),
    null, {...copy("disabled"), SupportsDirectPlay:"0"}, {...copy("blocked"), SupportsDirectPlay:" false "},
    copy("stringDuration","900000000"),
    {...copy("external"), MediaStreams: [
      {Type:"Video", IsDefault:true, IsExternal:"1", Codec:"hevc", VideoRangeType:"HDR10"}]},
    {...copy("wrongAngle"), MediaStreams: [
      {Type:"Video", Codec:"hevc", VideoRangeType:"HDR10"},
      {Type:"Video", Codec:"hevc", IsDefault:true, DvProfile:5}]},
    ...[{VideoRange: "DoViWithHDR10"}, {VideoRangeType:"Dolby Vision"}, {DvRpuPresentFlag: true}, {DvElPresentFlag: true}, {CodecTag: "dav1.10.08"}, {DvBlSignalCompatibilityId: 1}, {RpuPresentFlag: true}, {ElPresentFlag: true},
      {DvVersionMajor: 1}, {VideoDoViTitle: "Dolby Vision Profile 8.1"}, {CodecTagString: "dvhe"},
      {VideoRangeType: "SDR", ColorTransfer: "smpte2084"}].map((extra, index) => ({
        ...copy("reject" + index), MediaStreams: [{Type: "Video", Codec: "hevc", VideoRangeType: "HDR10", ...extra}],
      })),
    {...copy("blocked"), SupportsDirectPlay: false}, {...copy("good"), MediaStreams:[{Type:"Video", Codec:" HVC1 ", VideoRangeType:"HDR10"}]},
    {...copy("good"), MediaStreams:[{Type:"Video", Codec:"h265", VideoRangeType:"HLG"}]}];
  client.request = async () => JSON.stringify({Items: [
    {Name: "Film", Id: "movie", MediaType: "Video", MediaSources},
    {Name: "Audio", Id: "music", MediaType: "Audio", MediaSources},
  ]});
  const {entries: [film, audio]} = await client.browse("shelf", 0);
  const choices = client.fallbackUrls(film);
  assert.equal(new URL(client.mediaUrl(film)).searchParams.get("MediaSourceId"), "first");
  assert.equal(new URL(choices[1].url).searchParams.get("MediaSourceId"), "first");
  assert.deepEqual(choices.map(c => c.signal), ["pq", "encode"]);
  assert.equal(choices[0].url, proxy + "media/Videos/movie/stream?static=true&MediaSourceId=good");
  assert.ok(choices[1].url.startsWith(proxy + "media/Videos/movie/master.m3u8?"));
  assert.match(choices[1].url, /AllowVideoStreamCopy=false&AllowAudioStreamCopy=false/);
  assert.deepEqual(client.fallbackUrls(audio), []);
});

test("Plex can convert one Dolby movie and keeps credentials out of HLS paths", async () => {
  const proxy = "http://127.0.0.1:8765/lease/";
  const client = new Library("https://host/plex", true, {proxy});
  const original = {key:"/library/parts/12/3/film.mkv", Stream:[{streamType:1,DOVIProfile:7}]};
  const movie = {title:"Film", type:"movie", ratingKey:"1234", Media:[{Part:[original]}]};
  client.request = async () => JSON.stringify({MediaContainer:{Metadata:[movie]}});
  const browse = async () => (await client.browse("/library/sections/1/all", 0)).entries[0];
  const entry = await browse();
  const choices = client.fallbackUrls(entry);
  assert.deepEqual(choices.map(x => x.signal), ["encode"]);
  assert.equal(nextAlternate(choices, "", false, false), 0);
  assert.ok(choices[0].url.startsWith(proxy + "plex/video/:/transcode/universal/start.m3u8?"));
  const q = new URL(choices[0].url).searchParams;
  assert.equal(q.get("path"), "/library/metadata/1234");
  assert.equal(q.get("X-Plex-Token"), null);
  assert.ok(q.get("session"));
  for (const name of ["mediaIndex","partIndex","directPlay","directStream","directStreamAudio"])
    assert.equal(q.get(name), "0");
  assert.match(q.get("X-Plex-Client-Profile-Extra"), /container=mpegts&videoCodec=h264&audioCodec=aac\)/);
  movie.ratingKey = "9&mediaIndex=1";
  await browse();
  assert.deepEqual(client.fallbackUrls(entry), []);
  movie.ratingKey = "1234";
  movie.Media[0].Part.push(original);
  assert.deepEqual(client.fallbackUrls(await browse()), []);
});

const airing = { Id:"prog", ChannelId:"ch", Name:"News", StartDate:"2027-01-01T12:00:00Z" };
const defaults = { ProgramId:"prog", ChannelId:"ch", StartDate:airing.StartDate,
  EndDate:"2027-01-01T13:00:00Z", PrePaddingSeconds:120 };

function dvrClient() {
  const client = new Library("https://host/base", false);
  client.secret = "x";
  client.userId = "user";
  return client;
}

test("guide changes preserve the server plan, require confirmation and cannot be repeated", async () => {
  const client = dvrClient(), calls = [];
  client.request = async (...args) => {
    calls.push(args);
    return JSON.stringify(args[0].includes("/Defaults") ? defaults :
      { Items:[airing, {...airing, Id:"../timer"}], TotalRecordCount:81 });
  };
  const page = await client.tvPage(false, 40);
  assert.match(calls[0][0], /StartIndex=40/);
  assert.deepEqual(page, {rows:[airing], more:true});
  const change = await client.timerChange(page.rows[0], false);
  assert.match(change.title, /Record News/);
  assert.deepEqual(calls[1], ["/LiveTv/Timers/Defaults?ProgramId=prog"]);
  assert.equal(calls.length, 2);
  await change.commit();
  assert.deepEqual(calls[2], ["/LiveTv/Timers", JSON.stringify(defaults)]);
  await assert.rejects(change.commit());
  assert.equal(calls.length, 3);
});

test("scheduled timers paginate locally and cancellation expires on leaving the screen", async () => {
  const client = dvrClient(), calls = [];
  client.request = async (...args) => {
    calls.push(args);
    return JSON.stringify({Items:Array.from({length:41}, (_, i) => ({...airing, Id:"t" + i}))});
  };
  const {rows, more} = await client.tvPage(true, 40);
  assert.equal(more, false);
  assert.equal(rows.length, 1);
  const stale = await client.timerChange(rows[0], true);
  client.invalidateDvr();
  await assert.rejects(stale.commit());
  const confirm = await client.timerChange(rows[0], true);
  assert.equal(calls.length, 1);
  await confirm.commit();
  assert.deepEqual(calls[1], ["/LiveTv/Timers/t40", undefined, true]);
});

test("a mismatched channel, program, airtime or existing timer cannot create a recording", async () => {
  const client = dvrClient();
  for (const mismatch of [{ProgramId:"other"}, {ChannelId:"other"}, {StartDate:defaults.EndDate},
                           {EndDate:defaults.StartDate}]) {
    client.request = async () => JSON.stringify({...defaults, ...mismatch});
    await assert.rejects(client.timerChange(airing, false));
  }
  await assert.rejects(client.timerChange({...airing, TimerId:"t"}, false));
  await assert.rejects(client.timerChange({...airing, Id:"../timer"}, true));
  await assert.rejects(client.tvPage(false, -40));
});

test("short clips and multipart items retain the original encode when an alternate is unsafe", async t => {
  const source = (Id, RunTimeTicks) => ({Id, RunTimeTicks, Container:"mp4",
    MediaStreams:[{Type:"Video", Codec:"h264", VideoRangeType:"SDR"}]});
  const Items = [27000000, 20400000, 20000000].map((length,i) => ({
    Id:"film"+i, Name:"Film", MediaType:"Video", PartCount:i === 2 ? 2 : 1,
    MediaSources:[source("original",20000000),source("alt",length)]
  }));

  const client = new Library("https://host", false);
  client.request = async () => JSON.stringify({Items});
  const {entries} = await client.browse("shelf", 0);
  assert.deepEqual(entries.map(row => client.fallbackUrls(row).map(c => c.signal)),
    [["encode"],["sdr","encode"],["encode"]]);
});

test("a conversion refusal keeps eligible direct copies and never borrows another source's permission", async t => {
  const Items = [false, 0, " false ", true, undefined].map((flag, index) => ({
    Id:"item"+index, Name:"Movie", MediaType:"Video", MediaSources:[
      {Id:"original", RunTimeTicks:900000000, SupportsTranscoding:flag},
      {Id:"other", RunTimeTicks:900000000, SupportsTranscoding:true, Container:"mp4",
        MediaStreams:[{Type:"Video", Codec:"h264", VideoRangeType:"SDR"}]}
    ]
  }));

  const client = new Library("https://host", false);
  client.request = async () => JSON.stringify({Items});
  const {entries} = await client.browse("shelf", 0);
  assert.deepEqual(entries.map(row => client.fallbackUrls(row).map(choice => choice.signal)),
    [["sdr"], ["sdr"], ["sdr"], ["sdr","encode"], ["sdr","encode"]]);
});

test("a refused original is never opened, including after a completed playback", async t => {
  const Items = [false, "0", 0, true].map((flag, i) => ({
    Id: "film"+i, Name: "Movie", MediaType: "Video", MediaSources: [
      {Id:"main", SupportsDirectPlay:flag, SupportsTranscoding:i===1, RunTimeTicks:900000000},
      {Id:"alt", SupportsDirectPlay:i===0, Container:"mp4", RunTimeTicks:900000000,
        MediaStreams:[{Type:"Video",Codec:"h264",VideoRangeType:"SDR"}]}
    ]
  }));

  const client = new Library("https://host", false);
  client.request = async () => JSON.stringify({Items});
  const {entries} = await client.browse("shelf", 0);
  for (const row of entries) {
    const watched = client.markComplete(row);
    assert.equal(watched.watched, true);
    assert.equal(watched.sourceId, "main");
    assert.equal(client.mediaUrl(watched), client.mediaUrl(row));
    assert.deepEqual(client.fallbackUrls(watched), client.fallbackUrls(row));
  }
  assert.deepEqual(entries.map(row => client.fallbackUrls(row).map(c => c.signal)), [["sdr"],["encode"],[],[]]);
  assert.deepEqual(entries.map(row => Boolean(client.mediaUrl(row))), [false,false,false,true]);
});

for (const plex of [true, false]) {
  test((plex ? "Plex" : "MediaBrowser") + " restores a video checkpoint once and clears it on completion", async () => {
    const client = new Library("https://host", plex);
    const offsets = [12500, -1, 60000, 12500, "12500"];
    client.request = async () => JSON.stringify(plex ? {MediaContainer: {Metadata: offsets.map((viewOffset, i) => ({
      type: "movie", title: "Film", viewOffset, duration: 60000,
      Media: [{Part: Array(i === 3 ? 2 : 1).fill({key: "/library/parts/" + i + "/1/movie.mp4"})}],
    }))}} : {Items: offsets.map((ms, i) => ({
      Id: "m" + i, Name: "Film", MediaType: "Video", RunTimeTicks: 600000000, PartCount: i === 3 ? 2 : 1,
      UserData: {PlaybackPositionTicks: typeof ms === "string" ? ms : ms * 10000},
    }))});
    const load = async () => (await client.browse("shelf", 0)).entries;
    const entries = await load();
    assert.deepEqual(entries.map(e => e.resumeMs ?? 0), [12500, 0, 0, 0, 0]);
    client.savePosition(entries[0], 23000, 60000);
    client.savePosition(entries[0], 8000, 60000);
    client.savePosition(entries[0], 60000, 60000);
    client.savePosition(entries[3], 7000, 60000);
    assert.equal(client.resumePosition(entries[0]), 8000);
    assert.equal((await load())[0].resumeMs, 8000);
    assert.equal(client.resumePosition(entries[3]), 0);
    const completed = client.markComplete(entries[0]);
    assert.equal(completed.resumeMs, undefined);
    assert.equal(client.resumePosition(entries[0]), 0);
    assert.equal((await load())[0].resumeMs, undefined);
    client.savePosition(completed, 9000, 60000);
    const replay = (await load())[0];
    assert.equal(replay.resumeMs, 9000);
    assert.equal(replay.watched, false);
  });
}

test("progress and completion follow the selected MediaBrowser source", async () => {
  const client = new Library("https://host", false);
  let source = "original";
  client.request = async () => JSON.stringify({Items: [{Id: "id", Name: "Film", MediaType: "Video",
    MediaSources: [{Id: source}], RunTimeTicks: 600000000, UserData: {PlaybackPositionTicks: 10000000}}]});
  const load = async () => (await client.browse("shelf", 0)).entries[0];
  client.savePosition(await load(), 34000, 60000);
  source = "alternate";
  assert.equal((await load()).resumeMs, 1000);
  client.markComplete(await load());
  assert.equal((await load()).watched, true);
  source = "original";
  assert.equal((await load()).resumeMs, 34000);
});

test("a reused MediaBrowser source ID does not transfer progress across cuts", async () => {
  const client = new Library("https://host", false);
  let length = 600000000;
  let runtime = length;
  client.request = async () => JSON.stringify({Items: [{Id: "id", Name: "Movie", MediaType: "Video",
    MediaSources: [{Id: "A", RunTimeTicks: length}], RunTimeTicks: runtime, UserData: {PlaybackPositionTicks: 30000000}}]});
  const load = async () => (await client.browse("shelf", 0)).entries[0];
  const film = await load();
  client.savePosition(film, 15000, 60000);
  client.savePosition(film, 25000, 45000);
  assert.equal(client.resumePosition(film), 15000);
  length = 605000000;
  assert.equal(client.resumePosition(await load()), 15000);
  length = 450000000;
  assert.equal(client.resumePosition(await load()), 0);
  client.markComplete(film);
  runtime = length;
  const replacement = await load();
  assert.equal(replacement.watched, false);
  assert.equal(client.resumePosition(replacement), 3000);
});

test("library playback reports each private route in order and stops rejected copies", async () => {
  const proxy = "http://127.0.0.1:9000/route/";
  const client = new Library("https://host/media", false, {proxy});
  const rows = [];
  const id = "a+/b&x=1%2F";
  client.request = async (path, body, remove) => {
    if (remove) { rows.push({path, remove}); return ""; }
    if (!body) return JSON.stringify({Items:[{Id:"movie", MediaType:"Video", Name:"Film", MediaSources:[
      {Id:id, RunTimeTicks:600000000},
      {Id:"alternate", Container:"mp4", RunTimeTicks:600000000, MediaStreams:[{Type:"Video",Codec:"h264",VideoRangeType:"SDR"}]},
    ]}]});
    rows.push({path, ...JSON.parse(body)});
    if (rows.length === 1) throw Error("unavailable");
    return "";
  };
  const entry = (await client.browse("shelf",0)).entries[0];
  const plan = client.playbackPlan(entry);
  const urls = [plan.url, ...plan.fallback.map(c => c.url)];
  assert.equal(urls.length,3);
  for (const [index,url] of urls.entries()) {
    assert.ok(url.startsWith(proxy));
    const query = new URL(url).searchParams;
    assert.equal(query.get("MediaSourceId"),index === 1 ? "alternate" : id);
    assert.equal(query.has("x"),false);
    assert.ok(query.get("PlaySessionId"));
    plan.report(url,"playing",1000,60000);
    plan.report(url,"playing",2000,60000);
    plan.report(url,"paused",3500,60000);
    plan.report(url,index === 2 ? "completed" : "stopped",4000,60000);
    plan.report(url,"stopped",5000,60000);
  }
  await client.reportTail;
  const release = rows.pop();
  const encoded = new URL(urls[2]).searchParams;
  assert.deepEqual(release, {remove:true, path:"/Videos/ActiveEncodings?deviceId=" + encoded.get("DeviceId") +
    "&playSessionId=" + encoded.get("PlaySessionId")});
  assert.deepEqual(rows.map(r=>r.path),Array(3).fill(["/Sessions/Playing","/Sessions/Playing/Progress","/Sessions/Playing/Stopped"]).flat());
  assert.deepEqual(rows.filter(r=>r.IsPaused).map(r=>r.MediaSourceId),[id,"alternate",id]);
  assert.equal(rows.at(-1).PlayMethod,"Transcode");
  assert.equal(rows.at(-1).PositionTicks,600000000);
});

test("Plex progress stays with the item and expires at account change", async () => {
  const client = new Library("https://host",true);
  const rows = [];
  client.request = async path => {
    if (path.startsWith("/:/timeline")) { rows.push(new URL("https://host" + path)); return ""; }
    return JSON.stringify({MediaContainer:{Metadata:[{title:"Film",type:"movie",ratingKey:"42",duration:60000,
      Media:[{Part:[{key:"/library/parts/1/1/movie.mp4"}]}]}]}});
  };
  const plan = client.playbackPlan((await client.browse("shelf",0)).entries[0]);
  plan.report(plan.url,"playing",0,60000);
  plan.report(plan.url,"completed",59000,60000);
  await client.reportTail;
  await client.login("","other");
  plan.report(plan.url,"playing",10,60000);
  await client.reportTail;
  assert.deepEqual(rows.map(row=>row.searchParams.get("state")),["playing","stopped"]);
  assert.equal(rows[1].searchParams.get("time"),"60000");
  assert.equal(rows[1].searchParams.get("key"),"/library/metadata/42");
});

test("failed Plex preparation releases the exact manifest session once and ignores stale callbacks", async () => {
  const client = new Library("https://host", true);
  const entry = {id:"/library/parts/1/1/movie.mp4", reportId:"42"};
  client.fallbackUrls = () => [{url:"https://host/video/:/transcode/universal/start.m3u8?session=owned-42",signal:"encode"}];
  const rows = [];
  client.request = async (path, body, remove) => { rows.push([path,body,remove]); throw Error("offline"); };
  const plan = client.playbackPlan(entry);
  const address = plan.fallback[0].url;
  plan.report(plan.url,"stopped",0,0);
  plan.report(address + "x","stopped",0,0);
  plan.report(address,"stopped",0,0);
  plan.report(address,"playing",1,5000);
  plan.report(address,"stopped",0,0);
  await client.reportTail;
  assert.deepEqual(rows,[["/video/:/transcode/universal/stop?session=owned-42",undefined,false]]);
  const stale = client.playbackPlan(entry);
  await client.login("","new");
  stale.report(address,"stopped",0,0);
  await client.reportTail;
  assert.equal(rows.length,1);
});
