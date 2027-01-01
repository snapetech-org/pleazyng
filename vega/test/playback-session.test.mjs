import assert from "node:assert/strict";
import test from "node:test";
import {connect} from "../web/library.js";
import {libraryPlayback, reportQueue} from "../web/playback-session.js";
import {playWithRecovery} from "../web/recovery.js";

for (const provider of ["Jellyfin", "Emby"]) {
  test(provider + " reports the active copy across retries using only the private connection", async t => {
    const proxy = "http://127.0.0.1:43123/abcdefghijklmnopqrstuvwxyz/";
    const calls = [];
    t.mock.method(globalThis, "fetch", async (url, options) => {
      assert.ok(url.startsWith(proxy + "jf/"));
      const path = url.slice((proxy + "jf").length).split("?")[0];
      if (path.endsWith("AuthenticateByName")) return Response.json({User:{Id:"viewer"},AccessToken:"secret"});
      if (path.endsWith("Items")) return Response.json({Items:[{Id:"film", Name:"Film", RunTimeTicks:600000000,
        MediaSources:[{Id:"main", RunTimeTicks:600000000}, {Id:"copy", Container:"mp4", RunTimeTicks:600000000,
          MediaStreams:[{Type:"Video",Codec:"h264",VideoRangeType:"SDR"}]}]}]});
      if (path.endsWith("Logout")) return Response.json({});
      calls.push({url, path, method:options.method, body:options.body && JSON.parse(options.body)});
      return Response.json({});
    });
    const client = await connect(provider, "https://host/jf", "user", "pw", proxy);
    const [item] = (await client.videos()).items;
    const playback = client.playbackSession(item);
    const [mediaURL, ...fallbackURL] = playback.urls;
    assert.equal(fallbackURL.length, 2);
    const ids = playback.urls.map(url => new URL(url).searchParams.get("PlaySessionId"));
    assert.equal(new Set(ids).size, 3);
    const video = {duration:60, currentTime:0, play:async () => {}};
    await playWithRecovery({video, mediaURL, fallbackURL, current:()=>true, source(){}, start(){}, message(){}, playback});
    const stale = video.onplaying;
    video.onplaying();
    video.currentTime = 12.25;
    video.ontimeupdate();
    video.error = {code:3};
    await video.onerror();
    video.error = null;
    stale();
    video.onplaying();
    video.currentTime = 18;
    video.onpause();
    video.error = {code:4};
    await video.onerror();
    video.error = null;
    video.onplaying();
    video.ended = true;
    video.onended();
    video.onended();
    playback.stop();
    await client.logout();
    playback.update(mediaURL, 1, 60, "playing");
    const release = calls.pop();
    assert.equal(release.path, "/Videos/ActiveEncodings");
    assert.equal(release.method, "DELETE");
    assert.deepEqual(Object.fromEntries(new URL(release.url).searchParams), {
      deviceId:new URL(playback.urls[2]).searchParams.get("DeviceId"), playSessionId:ids[2],
    });
    assert.equal(calls.length, 7);
    assert.ok(calls.every(c => c.method === "POST" && !c.url.includes("secret") && c.body.ItemId === "film"));
    assert.deepEqual(calls.map(c => c.path.slice("/Sessions/Playing".length)), [
      "", "/Stopped", "", "/Progress", "/Stopped", "", "/Stopped",
    ]);
    assert.deepEqual(calls.map(c => c.body.MediaSourceId), ["main","main","copy","copy","copy","main","main"]);
    assert.deepEqual(calls.map(c => c.body.PlaySessionId), [ids[0],ids[0],ids[1],ids[1],ids[1],ids[2],ids[2]]);
    assert.equal(calls[1].body.PositionTicks, 122500000);
    assert.equal(calls[3].body.IsPaused, true);
    assert.equal(calls[5].body.PlayMethod, "Transcode");
    assert.equal(calls.at(-1).body.PositionTicks, 600000000);
  });
}

test("Plex timeline uses the rating key, never the part path or access token", async t => {
  const calls = [];
  t.mock.method(globalThis, "fetch", async url => {
    if (url.includes("/library/all")) return Response.json({MediaContainer:{Metadata:[
      {title:"Film", type:"movie", ratingKey:"42", duration:60000, Media:[{Part:[{key:"/library/parts/4/5/film.mp4"}]}]},
    ]}});
    calls.push(new URL(url));
    return Response.json({});
  });
  const client = await connect("Plex","https://host/pms","","secret");
  const playback = client.playbackSession((await client.videos()).items[0]);
  playback.update("https://other", 4, 60, "playing");
  const url = playback.urls[0];
  playback.update(url, 0, 60, "playing");
  playback.update(url, 15.125, 60, "paused");
  playback.stop();
  await client.logout();
  assert.deepEqual(calls.map(u => u.searchParams.get("state")), ["playing","paused","stopped"]);
  assert.ok(calls.every(u => u.pathname === "/pms/:/timeline" && u.searchParams.get("ratingKey") === "42" &&
    u.searchParams.get("key") === "/library/metadata/42" && !u.href.includes("secret")));
  assert.equal(calls.at(-1).searchParams.get("time"), "15125");
});

test("slow or rejected reports coalesce without losing the stop or reordering titles", async () => {
  const sent = [];
  let now = 0;
  const queue = reportQueue(async (path, method, body) => {
    sent.push([path,JSON.parse(body).PositionTicks]);
    if (sent.length === 1) throw Error("unavailable");
  });
  const play = libraryPlayback({urls:["https://host/Videos/x/stream?Static=true"], id:"x",
    device:"d", randomId:()=>"s", queue, connected:()=>true, now:()=>now});
  const url = play.urls[0];
  play.update(url, 0, Infinity, "playing");
  for (let i = 0; i < 24; i++) {
    now = i*1000;
    play.update(url, i, 60, "playing");
  }
  play.stop();
  await queue.drained();
  assert.deepEqual(sent, [["/Sessions/Playing",0],["/Sessions/Playing/Progress",200000000],
    ["/Sessions/Playing/Stopped",230000000]]);
});

test("opaque source IDs round-trip once and malformed IDs cannot reopen an unpinned edition", async t => {
  const opaque = "version+/1?x=y&z=%2F#id";
  t.mock.method(globalThis, "fetch", async url => url.includes("AuthenticateByName")
    ? Response.json({User:{Id:"viewer"},AccessToken:"secret"})
    : Response.json({Items:[opaque,"broken\nkey","a".repeat(129)].map((Id,i) => ({
      Id:"f"+i,Name:"Film",MediaSources:[{Id}],
    }))}));
  const client = await connect("Jellyfin", "https://host", "user","pw");
  const {items} = await client.videos();
  const [main, ...invalid] = items.map(item => client.playbackSession(item));
  assert.equal(main.urls.length, 2);
  for (const address of main.urls) {
    const url = new URL(address);
    assert.equal(url.searchParams.get("MediaSourceId"), opaque);
    assert.equal(url.searchParams.has("z"), false);
    assert.equal(url.hash, "");
  }
  assert.deepEqual(invalid.map(plan => plan.urls), [[],[]]);
});

for (const plex of [false, true]) {
  test("failed manifest releases only the attempted encoder before any frame, plex=" + plex, async () => {
    const calls = [];
    const queue = reportQueue(async (path, method = "GET") => {
      calls.push([path, method]);
      throw Error("unavailable");
    });
    const urls = ["https://host/media/master.m3u8", plex
      ? "https://host/base/video/:/transcode/universal/start.m3u8?session=a%2Bb%26c"
      : "https://host/base/Videos/id/master.m3u8"];
    const playback = libraryPlayback({urls, id:"film", plex, device:"device", randomId:()=>"a+b&c",
      queue, connected:()=>true});
    playback.begin(playback.urls[0]);
    playback.stop();
    playback.begin("https://other/Videos/id/master.m3u8");
    playback.stop();
    const video = {play:async () => { throw Error("bad manifest"); }};
    await playWithRecovery({video, mediaURL:playback.urls[1], current:()=>true, source(){}, message(){}, playback});
    video.onerror();
    playback.stop();
    await queue.drained();
    assert.deepEqual(calls, [plex ? ["/video/:/transcode/universal/stop?session=a%2Bb%26c", "GET"]
      : ["/Videos/ActiveEncodings?deviceId=device&playSessionId=a%2Bb%26c", "DELETE"]]);
  });
}

test("delayed cleanup cannot cancel a replacement conversion on the same device", async () => {
  const jobs = new Set();
  const events = [];
  let serial = 0;
  const delayed = Promise.withResolvers();
  const arrived = Promise.withResolvers();
  const queue = reportQueue(async (path, method, body) => {
    if (method === "DELETE") {
      const query = new URL(path, "https://host").searchParams;
      assert.equal(query.get("deviceId"), "same-device");
      const id = query.get("playSessionId");
      if (id === "1") {
        arrived.resolve();
        await delayed.promise;
      }
      jobs.delete(id);
      events.push("release " + id);
    } else {
      events.push(path + " " + JSON.parse(body).PlaySessionId);
    }
  });
  function open() {
    const attempt = libraryPlayback({urls:["https://host/Videos/film/master.m3u8"], id:"film",
      device:"same-device", randomId:()=>String(++serial), queue, connected:()=>true});
    const url = attempt.urls[0];
    jobs.add(new URL(url).searchParams.get("PlaySessionId"));
    attempt.begin(url);
    attempt.update(url, 0, 60, "playing");
    return attempt;
  }
  const first = open();
  first.stop();
  await arrived.promise;
  const second = open();
  first.stop();
  delayed.resolve();
  await queue.drained();
  assert.deepEqual([...jobs], ["2"]);
  second.stop();
  await queue.drained();
  assert.equal(jobs.size, 0);
  assert.deepEqual(events, ["1", "2"].flatMap(id =>
    ["/Sessions/Playing " + id, "/Sessions/Playing/Stopped " + id, "release " + id]));
});
