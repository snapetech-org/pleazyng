import assert from "node:assert/strict";
import test from "node:test";
import { connect, demoServer } from "../web/library.js";

function mockServer(t, ...replies) {
  const calls = [];
  t.mock.method(globalThis, "fetch", async (url, options) => {
    calls.push({url, ...options, headers: {...options.headers}});
    const reply = replies.shift();
    return reply instanceof Response ? reply : Response.json(reply);
  });
  return calls;
}

const login = {User: {Id: "user-1"}, AccessToken: "session-token"};
test("Jellyfin demo supports a base path, blank password, video paging and sign out", async t => {
  const calls = mockServer(t, login, {
    Items: [{Id: "abc", SeriesName: "Series", Name: "Episode"}, {Id: "../bad"}],
    TotalRecordCount: 41,
  }, {Items: [], TotalRecordCount: 41}, {});
  const client = await connect("Jellyfin", demoServer + "/", "demo", "");
  assert.equal(calls[0].url, "https://demo.jellyfin.org/stable/Users/AuthenticateByName");
  assert.deepEqual(JSON.parse(calls[0].body), {Username: "demo", Pw: ""});
  assert.equal(calls[0].redirect, "error");
  assert.equal(calls[0].credentials, "omit");
  const page = await client.videos();
  assert.match(calls[1].headers.Authorization, /Token="session-token"/);
  assert.equal(page.more, true);
  assert.equal(page.items.length, 1);
  assert.equal(page.items[0].title, "Series · Episode");
  assert.equal(client.stream(page.items[0]), demoServer + "/Videos/abc/stream?Static=true&api_key=session-token");
  assert.equal((await client.videos(40)).more, false);
  assert.match(calls[2].url, /StartIndex=40/);
  await client.logout();
  assert.equal(calls[3].url, demoServer + "/Sessions/Logout");
  assert.throws(() => client.stream(page.items[0]));
});

test("invalid addresses never receive credentials", async t => {
  const calls = mockServer(t);
  for (const url of ["http://host", "https://user@host", "https://host/?query", "https://host/#fragment", "file:///tmp"]) {
    await assert.rejects(connect("Jellyfin", url, "alice", "secret"));
  }
  assert.equal(calls.length, 0);
});

test("OpenSubsonic authenticates with an API key and searches playable tracks through its own server", async t => {
  const key = "api+/secret?&";
  const calls = mockServer(t,
    {"subsonic-response":{status:"ok", version:"1.16.1"}},
    {"subsonic-response":{status:"ok", searchResult3:{song:[
      {id:"track/1", title:"Blue Train", artist:"John Coltrane"},
      {id:"", title:"Invalid"}, {id:"bad\nkey", title:"Invalid"},
    ]}}});
  const client = await connect("OpenSubsonic", "https://music.example.test/subsonic", "", key);
  assert.equal(new URL(calls[0].url).pathname, "/subsonic/rest/ping.view");
  assert.equal(new URL(calls[0].url).searchParams.get("apiKey"), key);
  assert.equal(new URL(calls[0].url).searchParams.has("u"), false);
  assert.equal(client.dvr, null);
  const page = await client.music(40, "Blue + Train");
  const request = new URL(calls[1].url);
  assert.equal(request.pathname, "/subsonic/rest/search3.view");
  assert.equal(request.searchParams.get("query"), "Blue + Train");
  assert.equal(request.searchParams.get("songOffset"), "40");
  assert.deepEqual(page, {items:[{kind:"track", title:"John Coltrane — Blue Train", starred:false}], more:false});
  const audio = new URL(client.audio(page.items[0]));
  assert.equal(audio.origin, "https://music.example.test");
  assert.equal(audio.pathname, "/subsonic/rest/stream.view");
  assert.equal(audio.searchParams.get("apiKey"), key);
  assert.equal(audio.searchParams.get("id"), "track/1");
  assert.equal(audio.searchParams.get("format"), "mp3");
  await assert.rejects(client.videos());
  await client.logout();
  assert.equal(calls.length, 2);
  assert.throws(() => client.audio(page.items[0]));
});

test("OpenSubsonic search requires a query and rejects failed API-key authentication", async t => {
  const calls = mockServer(t,
    {"subsonic-response":{status:"ok", version:"1.16.1"}},
    {"subsonic-response":{status:"failed", error:{code:40}}});
  const client = await connect("OpenSubsonic", "https://music.example.test", "", "test-key");
  assert.deepEqual(await client.music(), {items:[], more:false, queryRequired:true});
  assert.equal(calls.length, 1);
  await assert.rejects(client.music(0, "query"));
  await client.logout();
  assert.throws(() => client.audio({}));

  const failed = mockServer(t, {"subsonic-response":{status:"failed", error:{code:40}}});
  await assert.rejects(connect("OpenSubsonic", "https://music.example.test", "", "bad-key"));
  assert.equal(failed.length, 1);
});

test("OpenSubsonic reports the completed track without putting its API key in the request URL", async t => {
  const key = "private-api-key";
  const calls = mockServer(t,
    {"subsonic-response":{status:"ok", version:"1.16.1"}},
    {"subsonic-response":{status:"ok", searchResult3:{song:[{id:"track/one", title:"Night Drive"}]}}},
    {"subsonic-response":{status:"ok", version:"1.16.1"}});
  const client = await connect("OpenSubsonic", "https://music.example.test", "", key);
  const track = (await client.music(0, "Night Drive")).items[0];
  await client.reportMusicPlaybackCompleted(track);

  const report = calls[2];
  assert.equal(report.url, "https://music.example.test/rest/scrobble.view");
  assert.equal(report.method, "POST");
  const values = new URLSearchParams(report.body);
  assert.equal(values.get("apiKey"), key);
  assert.equal(values.get("id"), "track/one");
  assert.equal(values.get("submission"), "true");
  assert.ok(Number.isSafeInteger(Number(values.get("time"))));
  await assert.rejects(client.reportMusicPlaybackCompleted({title:"foreign track"}));
  await client.logout();
});

test("OpenSubsonic stars and unstars tracks with scoped form POSTs", async t => {
  const key = "api+/secret?&";
  const calls = mockServer(t,
    {"subsonic-response":{status:"ok", version:"1.16.1"}},
    {"subsonic-response":{status:"ok", searchResult3:{song:[{id:"track/one", title:"Night Drive"}]}}},
    new Response(null, {status:204}),
    {"subsonic-response":{status:"ok"}},
    {"subsonic-response":{status:"ok", albumList2:{album:[{id:"album/one", name:"Night Drive"}]}}},
    {"subsonic-response":{status:"ok"}},
    {"subsonic-response":{status:"ok", artists:{index:[{artist:[{id:"artist/one", name:"Artist"}]}]}}},
    {"subsonic-response":{status:"ok"}});
  const client = await connect("OpenSubsonic", "https://music.example.test", "", key);
  const track = (await client.music(0, "Night Drive")).items[0];
  await client.setMusicStarred(track, true);
  assert.equal(track.starred, true);
  await client.setMusicStarred(track, false);
  assert.equal(track.starred, false);

  const album = (await client.music(0, "", "albums")).items[0];
  await client.setMusicStarred(album, true);
  const artist = (await client.music(0, "", "artists")).items[0];
  await client.setMusicStarred(artist, true);

  for (const [call, method, idField, id] of [
    [calls[2], "star", "id", "track/one"], [calls[3], "unstar", "id", "track/one"],
    [calls[5], "star", "albumId", "album/one"], [calls[7], "star", "artistId", "artist/one"],
  ]) {
    assert.equal(call.url, "https://music.example.test/rest/" + method + ".view");
    assert.equal(call.method, "POST");
    const values = new URLSearchParams(call.body);
    assert.equal(values.get("apiKey"), key);
    assert.equal(values.get(idField), id);
  }
  await assert.rejects(client.setMusicStarred({kind:"track", id:"foreign"}, true));
  await client.logout();
});

test("authentication failure and malformed sessions cannot start browsing", async t => {
  mockServer(t, new Response("", {status: 401}), {User:{Id:"1"}});
  for (let i = 0; i < 2; i++) await assert.rejects(connect("Jellyfin", demoServer, "demo", ""));
});

test("Emby uses the user-scoped library", async t => {
  const calls = mockServer(t, login, {Items:[], TotalRecordCount:0});
  const client = await connect("Emby", "https://host/emby", "alice", "password");
  await client.videos();
  assert.match(calls[1].url, /^https:\/\/host\/emby\/Users\/user-1\/Items\?/);
  assert.equal(calls[1].headers["X-Emby-Token"], login.AccessToken);
});

test("direct Plex only plays local library parts", async t => {
  const calls = mockServer(t, {MediaContainer:{Metadata:[
    {title:"Movie",Media:[{Part:[{key:"/library/parts/1/2/file.mp4"}]}]},
    {title:"Other",Media:[{Part:[{key:"https://other.invalid/media"}]}]},
  ]}});
  const client = await connect("Plex","https://host","","example");
  const page = await client.videos();
  assert.equal(calls[0].headers["X-Plex-Token"], "example");
  assert.equal(page.items.length,1);
  assert.equal(client.stream(page.items[0]), "https://host/library/parts/1/2/file.mp4?X-Plex-Token=example");
});

test("private route carries sign-in, library and playback without direct fallback", async t => {
  const calls = mockServer(t, login, {
    Items: [{Id:"movie-1", Name:"Movie"}], TotalRecordCount:1,
  });
  const route = "http://127.0.0.1:43123/abcdefghijklmnopqrstuvwxyz/";
  const client = await connect("Jellyfin", "https://media.example.test/jf", "alice", "pw", route);
  await client.videos();
  assert.equal(calls[0].url, route + "jf/Users/AuthenticateByName");
  assert.equal(calls[1].url, route + "jf/Items?UserId=user-1&Recursive=true&IncludeItemTypes=Movie,Episode,Video&Fields=MediaSources,MediaStreams&SortBy=SortName&StartIndex=0&Limit=40");
  assert.equal(client.stream({path:"/Videos/movie-1/stream?Static=true&api_key="}),
    route + "jf/Videos/movie-1/stream?Static=true&api_key=session-token");
  assert.equal(calls.some(call => call.url.includes("media.example.test")), false);
});

test("HTTP media servers stay on the private route and retain their base path", async t => {
  const calls = mockServer(t, login, {Items: [], TotalRecordCount: 0});
  const route = "http://127.0.0.1:43123/abcdefghijklmnopqrstuvwxyz/";
  const client = await connect("Jellyfin", "http://media.example.test:8096/jf", "alice", "pw", route);
  await client.videos();
  assert.equal(calls[0].url, route + "jf/Users/AuthenticateByName");
  assert.equal(calls[1].url, route + "jf/Items?UserId=user-1&Recursive=true&IncludeItemTypes=Movie,Episode,Video&Fields=MediaSources,MediaStreams&SortBy=SortName&StartIndex=0&Limit=40");
  assert.equal(calls.some(call => call.url.includes("media.example.test")), false);
});

test("private route accepts only the native loopback capability URL", async t => {
  const calls = mockServer(t);
  for (const route of [
    "https://127.0.0.1:43123/abcdefghijklmnopqrstuvwxyz/",
    "http://localhost:43123/abcdefghijklmnopqrstuvwxyz/",
    "http://127.0.0.1:43123/short/",
    "http://127.0.0.1:43123/abcdefghijklmnopqrstuvwxyz/?to=https://evil.test",
    "http://user@127.0.0.1:43123/abcdefghijklmnopqrstuvwxyz/",
  ]) await assert.rejects(connect("Jellyfin", "https://media.example.test", "alice", "pw", route));
  assert.equal(calls.length, 0);
});

test("Plex marks completed movies, preserves a rewatch and scopes local finishes to the connection", async t => {
  const movie = (id, viewCount, viewOffset) => ({
    title: "Title", viewCount, viewOffset, duration: 1000,
    Media: [{Part: [{key: "/library/parts/" + id + "/1/file.mp4"}]}],
  });
  const reply = {MediaContainer: {Metadata: [movie(1, 1, 0), movie(2, 2, 45), movie(3)]}};
  mockServer(t, reply, reply, reply, reply);
  const client = await connect("Plex", "https://media.example.test", "", "token");
  const {items} = await client.videos();
  assert.deepEqual(items.map(item => item.watched), [true, false, false]);
  assert.equal(items[1].resumeSeconds, 0.045);
  client.complete(items[1]);
  assert.equal(items[1].resumeSeconds, undefined);
  assert.equal((await client.videos()).items[1].resumeSeconds, undefined);
  assert.deepEqual((await client.videos()).items.map(item => item.watched), [true, true, false]);
  const other = await connect("Plex", "https://media.example.test", "", "other");
  assert.equal((await other.videos()).items[1].watched, false);
});

for (const provider of ["Jellyfin", "Emby"]) {
  test(provider + " keeps resume, unknown and explicitly unplayed entries unchecked", async t => {
    const rows = [{Played:true}, {Played:true, PlaybackPositionTicks:3}, undefined,
      {Played:false, PlayCount:1}, {PlayCount:2}, {Played:true, PlaybackPositionTicks:100}];
    mockServer(t, login, {Items: rows.map((UserData, i) => ({
      Id: "m" + i, Name: "Title", RunTimeTicks: 100, UserData,
    })), TotalRecordCount: rows.length});
    const client = await connect(provider, "https://media.example.test", "alex", "pw");
    assert.deepEqual((await client.videos()).items.map(item => item.watched), [true, false, false, false, true, true]);
  });
}

test("compatibility encode stays on the private route and expires on logout", async t => {
  mockServer(t, login, {Items: [{Id: "movie"}], TotalRecordCount: 1}, {});
  const proxy = "http://127.0.0.1:43123/abcdefghijklmnopqrstuvwxyz/";
  const client = await connect("Jellyfin", "https://host/media", "alice", "pw", proxy);
  const {items} = await client.videos();
  assert.ok(client.fallback(items[0]).startsWith(proxy + "media/Videos/movie/master.m3u8?"));
  assert.ok(client.fallback(items[0]).includes("AllowVideoStreamCopy=false"));
  await client.logout();
  assert.equal(client.fallback(items[0]), null);
});

test("Plex alternate excludes stacked, foreign and different-length movies", async t => {
  const version = (key, duration = 90000) => ({container: "mp4", videoCodec: "h264", duration, Part: [{key}]});
  const part = id => "/library/parts/" + id + "/2/title.mp4";
  mockServer(t, {MediaContainer:{Metadata:[{title:"Movie", Media:[
    version(part(1)), version("https://bad/"), version(part(3), 1000),
    {...version(part(4)), Part: [{key: part(4)}, {key: part(5)}]}, version(part(6)),
  ]}]}});
  const client = await connect("Plex", "https://host", "", "secret");
  const {items} = await client.videos();
  assert.equal(client.fallback(items[0]), "https://host" + part(6) + "?X-Plex-Token=secret");
});

test("Plex retries one explicit non-Dolby encode per range and preserves the server", async t => {
  const copy = (n, type, codec = "hevc", extra = {}) => ({
    container: "mp4", videoCodec: codec, duration: 92000,
    Part: [{key: "/library/parts/" + n + "/2/movie.mp4",
      Stream: [{streamType: 1, videoRangeType: type, ...extra}]}],
  });
  mockServer(t, {MediaContainer:{Metadata:[{title:"Film", Media:[
    copy(1,"DOVIWithHDR10"), copy(2,"HDR10","hevc",{DOVIProfile:7}),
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
    copy(3,"SDR"," AVC1 ",{codec:" "}), copy(4,"hlg","hevc",{colorTrc:" HLG ", DOVIPresent: "0"}), copy(5,"Unknown","hevc",{videoRange:" HDR 10 "}), copy(6,"","hevc",{videoRange:"HDR10+"}),
    copy(7,"HDR10"), {...copy(8,"HDR10Plus"),duration:93001},
  ]}]}});
  const client = await connect("Plex","https://host","","secret");
  const {items:[item]} = await client.videos();
  const path = n => "https://host/library/parts/" + n + "/2/movie.mp4?X-Plex-Token=secret";
  assert.deepEqual(client.fallbacks(item,true),[6,5,4,3].map(path));
  assert.deepEqual(client.fallbacks(item),[path(3)]);
  await client.logout();
  assert.deepEqual(client.fallbacks(item,true),[]);
});

test("Jellyfin alternatives require the same cut and a local source ID", async t => {
  const copy = (Id, RunTimeTicks=900000000) => ({Id,RunTimeTicks,Container:"mp4",
    MediaStreams:[{Type:"Video",Codec:"hevc",VideoRangeType:"HDR10"}]});
  mockServer(t, login, {Items:[{Id:"film",MediaSources:[
    copy("first"),copy("short",800000000),copy("bad&device"),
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
    {...copy("usable"), MediaStreams:[{Type:"Video", Codec:" HVC1 ", VideoRangeType:"HDR10"}]},
    {...copy("usable"), MediaStreams:[{Type:"Video", Codec:"h265", VideoRangeType:"HLG"}]},
  ]}]});
  const client = await connect("Jellyfin","https://host","user","pass");
  const {items:[item]} = await client.videos();
  assert.equal(new URL(client.stream(item)).searchParams.get("MediaSourceId"), "first");
  assert.equal(new URL(client.fallbacks(item,false)[0]).searchParams.get("MediaSourceId"), "first");
  assert.equal(client.fallbacks(item,true).length,2);
  assert.match(client.fallbacks(item,true)[0], /MediaSourceId=usable&api_key=/);
  assert.match(client.fallbacks(item,false)[0], /AllowVideoStreamCopy=false/);
});

test("Plex keeps the original part for an HLS encode on a private route", async t => {
  const proxy = "http://127.0.0.1:8765/abcdefghijklmnopqrstuv/";
  const version = (id, codec) => ({container:"mp4", videoCodec:codec, duration:12345,
    Part:[{key:"/library/parts/" + id + "/2/movie.mp4"}]});
  const original = version(1, "hevc");
  const film = {title:"Film", type:"movie", ratingKey:"301", Media:[original, version(2,"h264")]};
  mockServer(t, {MediaContainer:{Metadata:[film, {...film, Media:[original]},
    {...film, ratingKey:"302&mediaIndex=2", Media:[original]},
    {...film, Media:[{...original, Part:[...original.Part, ...original.Part]}]}]}});
  const client = await connect("Plex", "https://host/plex", "", "secret+token", proxy);
  const {items} = await client.videos();
  const choices = client.fallbacks(items[0]);
  assert.equal(choices.length, 2);
  assert.ok(choices[0].includes("/parts/2/"));
  const url = new URL(choices[1]);
  assert.ok(url.href.startsWith(proxy + "plex/video/:/transcode/universal/start.m3u8?"));
  const q = url.searchParams;
  assert.equal(q.get("path"), "/library/metadata/301");
  for (const name of ["mediaIndex","partIndex","directPlay","directStream","directStreamAudio"])
    assert.equal(q.get(name), "0");
  assert.match(q.get("X-Plex-Client-Profile-Extra"), /container=mpegts&videoCodec=h264&audioCodec=aac\)/);
  assert.equal(q.get("X-Plex-Token"), "secret+token");
  assert.ok(q.get("session"));
  assert.notEqual(new URL(client.fallbacks(items[0])[1]).searchParams.get("session"), q.get("session"));
  assert.equal(client.fallbacks(items[1]).length, 1);
  assert.deepEqual(client.fallbacks(items[2]), []);
  assert.deepEqual(client.fallbacks(items[3]), []);
  await client.logout();
  assert.deepEqual(client.fallbacks(items[0]), []);
});

for (const provider of ["Jellyfin", "Emby"]) {
  test(provider + " music uses account-bound, paged audio routes", async t => {
    const calls = mockServer(t, login, {Items: [
      {Type:"Audio", Id:"safe", Name:"Title", AlbumArtist:"Artist"},
      {Type:"Audio", Id:"../bad", Name:"Wrong"}, {Type:"Video", Id:"v", Name:"Video"},
    ], TotalRecordCount:81}, {});
    const client = await connect(provider, "https://host/media", "demo", "password");
    const page = await client.music(40);
    assert.match(calls[1].url, /IncludeItemTypes=Audio.*StartIndex=40/);
    assert.deepEqual(page, {items:[{kind:"track", title:"Artist — Title", starred:false}], more:true});
    assert.match(client.audio(page.items[0]), /^https:\/\/host\/media\/Audio\/safe\/stream.mp3\?.*api_key=session-token$/);
    assert.throws(() => client.audio({...page.items[0]}));
    await client.logout();
    assert.throws(() => client.audio(page.items[0]));
    await assert.rejects(client.music());
  });
}
test("Plex tracks reject remote and malformed parts", async t => {
  const keys = ["https://example.org/file.mp3", "/library/parts/1/2/file.mp3?x", "/library/parts/1/2/file.flac"];
  mockServer(t, {MediaContainer:{Metadata:keys.map(key => ({type:"track", title:"Track", Media:[{Part:[{key}]}]}))}});
  const client = await connect("Plex", "https://host", "", "example");
  const page = await client.music();
  assert.deepEqual(page.items, [{title:"Track"}]);
  assert.equal(client.audio(page.items[0]), "https://host/library/parts/1/2/file.flac?X-Plex-Token=example");
});

test("short clips and multipart items retain the original encode when an alternate is unsafe", async t => {
  const source = (Id, RunTimeTicks) => ({Id, RunTimeTicks, Container:"mp4",
    MediaStreams:[{Type:"Video", Codec:"h264", VideoRangeType:"SDR"}]});
  const Items = [27000000, 20400000, 20000000].map((length,i) => ({
    Id:"film"+i, Name:"Film", MediaType:"Video", PartCount:i === 2 ? 2 : 1,
    MediaSources:[source("original",20000000),source("alt",length)]
  }));

  mockServer(t, login, {Items});
  const client = await connect("Jellyfin","https://host","user","pass");
  const {items} = await client.videos();
  assert.deepEqual(items.map(row => client.fallbacks(row).map(url => new URL(url).searchParams.get("MediaSourceId"))),
    [["original"],["alt","original"],["original"]]);
});

test("a conversion refusal keeps eligible direct copies and never borrows another source's permission", async t => {
  const Items = [false, 0, " false ", true, undefined].map((flag, index) => ({
    Id:"item"+index, Name:"Movie", MediaType:"Video", MediaSources:[
      {Id:"original", RunTimeTicks:900000000, SupportsTranscoding:flag},
      {Id:"other", RunTimeTicks:900000000, SupportsTranscoding:true, Container:"mp4",
        MediaStreams:[{Type:"Video", Codec:"h264", VideoRangeType:"SDR"}]}
    ]
  }));

  mockServer(t, login, {Items});
  const client = await connect("Jellyfin","https://host","user","pass");
  const {items} = await client.videos();
  assert.deepEqual(items.map(row => client.fallbacks(row).map(url => new URL(url).searchParams.get("MediaSourceId"))),
    [["other"], ["other"], ["other"], ["other","original"], ["other","original"]]);
});

test("a refused original is never opened, including after a completed playback", async t => {
  const Items = [false, "0", 0, true].map((flag, i) => ({
    Id: "film"+i, Name: "Movie", MediaType: "Video", MediaSources: [
      {Id:"main", SupportsDirectPlay:flag, SupportsTranscoding:i===1, RunTimeTicks:900000000},
      {Id:"alt", SupportsDirectPlay:i===0, Container:"mp4", RunTimeTicks:900000000,
        MediaStreams:[{Type:"Video",Codec:"h264",VideoRangeType:"SDR"}]}
    ]
  }));

  mockServer(t, login, {Items});
  const client = await connect("Jellyfin","https://host","user","pass");
  const {items} = await client.videos();
  for (const row of items) client.complete(row);
  assert.deepEqual(items.map(row => client.playbackUrls(row).map(url => {
    const uri = new URL(url);
    return [uri.pathname.split("/").pop(), uri.searchParams.get("MediaSourceId")];
  })), [[["stream","alt"]],[["master.m3u8","main"]],[],[["stream","main"]]]);
});

for (const provider of ["Jellyfin", "Emby"]) {
  test(provider + " resumes only valid single-file checkpoints", async t => {
    const Items = [125000000, 0, -1, 600000000, "10000000", 125000000, 125000000].map((ticks, i) => ({
      Id: "m" + i, Name: "Film", RunTimeTicks: i === 5 ? undefined : 600000000, PartCount: i === 6 ? 2 : 1,
      UserData: {PlaybackPositionTicks: ticks},
    }));
    mockServer(t, login, {Items});
    const client = await connect(provider, "https://host", "alex", "pw");
    const {items} = await client.videos();
    assert.deepEqual(items.map(item => item.resumeSeconds ?? 0), [12.5, 0, 0, 0, 0, 0, 0]);
  });
}

test("local rewatch checkpoints survive page reloads until completion or disconnect", async t => {
  const movie = {title: "Film", viewOffset: 1000, duration: 60000,
    Media: [{Part: [{key: "/library/parts/1/1/movie.mp4"}]}]};
  const reply = {MediaContainer: {Metadata: [movie]}};
  mockServer(t, reply, reply, reply, reply, reply);
  const client = await connect("Plex", "https://host", "", "token");
  const load = async () => (await client.videos()).items[0];
  const row = await load();
  client.progress(row, 26.5, 60);
  client.progress(row, 14, 60);
  for (const invalid of [0, NaN, Infinity, 60, 61]) client.progress(row, invalid, 60);
  const refreshed = await load();
  assert.equal(refreshed.resumeSeconds, 14);
  client.complete(row);
  assert.equal((await load()).resumeSeconds, undefined);
  client.progress(row, 7, 60);
  assert.equal(client.resumePosition(refreshed), 7);
  const replay = await load();
  assert.equal(replay.watched, false);
  assert.equal(replay.resumeSeconds, 7);
  await client.logout();
  client.progress(row, 25, 60);
  assert.equal(row.resumeSeconds, 7);
  const other = await connect("Plex", "https://host", "", "other");
  assert.equal((await other.videos()).items[0].resumeSeconds, 1);
});

test("a replacement cut cannot inherit a seek or completion for a reused Plex path", async t => {
  const movie = (duration, mediaDuration) => ({MediaContainer: {Metadata: [{
    title: "Film", viewOffset: 3000, duration,
    Media: [{duration: mediaDuration, Part: [{key: "/library/parts/1/1/movie.mp4"}]}],
  }]}});
  mockServer(t, movie(60000, 60000), movie(60000, 60500), movie(60000, 45000), movie(45000, 45000));
  const client = await connect("Plex", "https://host", "", "token");
  const load = async () => (await client.videos()).items[0];
  const film = await load();
  client.progress(film, 15, 60);
  client.progress(film, 25, 45);
  assert.equal(client.resumePosition(film), 15);
  assert.equal(client.resumePosition(await load()), 15);
  const changed = await load();
  assert.equal(changed.resumeSeconds, undefined);
  assert.equal(client.resumePosition(changed), undefined);
  client.complete(film);
  const replacement = await load();
  assert.equal(replacement.watched, false);
  assert.equal(client.resumePosition(replacement), 3);
});
