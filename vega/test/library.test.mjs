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
  assert.equal(calls[1].url, route + "jf/Items?UserId=user-1&Recursive=true&IncludeItemTypes=Movie,Episode,Video&SortBy=SortName&StartIndex=0&Limit=40");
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
  assert.equal(calls[1].url, route + "jf/Items?UserId=user-1&Recursive=true&IncludeItemTypes=Movie,Episode,Video&SortBy=SortName&StartIndex=0&Limit=40");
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
