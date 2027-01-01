import assert from "node:assert/strict";
import test from "node:test";
import {playWithRecovery} from "../web/recovery.js";

test("one local alternate on decoder rejection, preserving resume and completion", async () => {
  const opened = [];
  let complete = 0;
  const video = {play: async () => {}, currentTime: 32, duration: 80};
  await playWithRecovery({video, mediaURL: "direct", fallbackURL: "safe", current: () => true,
    source: u => opened.push(u), onComplete: () => ++complete, start() {}, message() {}});
  const stale = video.onerror;
  video.error = {code: 3};
  await stale();
  await stale();
  video.currentTime = 0;
  video.onloadedmetadata();
  assert.equal(video.currentTime, 32);
  await video.onerror();
  assert.deepEqual(opened, ["direct", "safe"]);
  video.ended = true;
  video.onended();
  assert.equal(complete, 1);
});

test("network failures and replaced opens cannot trigger conversion", async () => {
  let current = true;
  const video = {play: async () => {}, error: {code: 2}};
  await playWithRecovery({video, mediaURL: "direct", fallbackURL: "safe", current: () => current,
    source() {}, start() {}, message() {}});
  video.onerror();
  current = false;
  video.error.code = 4;
  video.onerror();
  assert.equal(video.src, "direct");
});

test("sequential format rejection preserves the last position and exhausts each URL once", async () => {
  const opened = [];
  const video = {play: async () => {}, error:{code:4}, currentTime:51, duration:95};
  await playWithRecovery({video, mediaURL:"dv", fallbackURL:["dv","plus","plus","pq","safe"],
    current:()=>true, source:u=>opened.push(u), start(){}, message(){}});
  const stale = video.onerror;
  await stale();
  video.currentTime=0;
  await video.onerror();
  await stale();
  await video.onerror();
  video.onloadedmetadata();
  assert.equal(video.currentTime,51);
  await video.onerror();
  assert.deepEqual(opened,["dv","plus","pq","safe"]);
});

test("server checkpoint survives a failed open and yields to later user seeks", async () => {
  const video = {play: async () => {}, currentTime: 0, duration: 60, error: {code: 3}};
  await playWithRecovery({video, mediaURL: "direct", fallbackURL: ["copy", "encode"], resumeSeconds: 12.5,
    current: () => true, source() {}, start() {}, message() {}});
  const stale = video.onloadedmetadata;
  await video.onerror();
  stale();
  assert.equal(video.currentTime, 0);
  video.onloadedmetadata();
  assert.equal(video.currentTime, 12.5);
  video.currentTime = 5;
  await video.onerror();
  video.currentTime = 0;
  video.onloadedmetadata();
  assert.equal(video.currentTime, 5);
});

test("only active, settled playback can update a checkpoint", async () => {
  const seen = [];
  let active = true;
  const video = {play: async () => {}, currentTime: 3, duration: 60, error: {code: 3}};
  await playWithRecovery({video, mediaURL: "direct", fallbackURL: "copy", current: () => active,
    source() {}, start() {}, message() {}, onProgress: t => seen.push(t), onComplete: () => seen.push("end")});
  const old = video.ontimeupdate;
  old();
  await video.onerror();
  old();
  video.seeking = true;
  video.ontimeupdate();
  video.seeking = false;
  video.currentTime = 10;
  video.ontimeupdate();
  video.ended = true;
  video.onended();
  video.ontimeupdate();
  video.onended();
  video.ended = false;
  active = false;
  video.ontimeupdate();
  assert.deepEqual(seen, [3, 10, "end"]);
});
