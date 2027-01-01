import { setupReader } from "../../browser/reader.js";
import { captions } from "../../browser/captions.js";
import { setupGames } from "./games.js";
import { setupPanes } from "./panes.js";
import { setupRoom } from "./room.js";
import { playWithRecovery } from "./recovery.js";
import { openFiles, setupOffline } from "./offline.js";
import { setupPodcasts } from "./podcasts.js";
import { setupSources } from "./sources.js";
import { setupLibrary } from "./library.js";
import { ALL_FORMATS, CanvasSink, Input, UrlSource } from "mediabunny";
import { createSmoothingController } from "./smoothing.js";

const video = document.querySelector("video");
const toggleRoom = setupRoom(video);
const output = document.querySelector("#output");
const status = document.querySelector("#status");
const strength = document.querySelector("#strength");
let openSequence = 0;
let objectURL = "", finishOffline, currentPlayback;
window.addEventListener("pagehide", () => currentPlayback?.stop?.());
function retireFile() {
  currentPlayback?.stop?.();
  currentPlayback = undefined;
  video.onplaying = video.onpause = video.onseeked = null;
  finishOffline?.();
  finishOffline = undefined;
  if (objectURL) URL.revokeObjectURL(objectURL);
  objectURL = "";
}
const browserEdition = document.documentElement.dataset.edition === "browser";

setupPanes(video, browserEdition);
const smoothing = createSmoothingController({
  video, output, status, strength,
  createInput: (url) => new Input({
    source: new UrlSource(url, { maxCacheSize: 8 * 1024 * 1024 }),
    formats: ALL_FORMATS,
  }),
  createSink: (track, options) => new CanvasSink(track, options),
});

document.querySelector("#toggle").onclick = () => {
  if (toggleRoom()) return;
  if (video.paused)
    video.play().catch(() => {
      status.textContent = "Playback failed.";
    });
  else video.pause();
};
document.querySelector("#open").onsubmit = (event) => {
  event.preventDefault();
  let uri;
  try {
    uri = new URL(document.querySelector("#url").value);
  } catch {
    status.textContent = "Enter a valid media URL.";
    return;
  }
  if (uri.protocol !== "https:" || uri.username || uri.password) {
    status.textContent = "Enter an HTTPS media URL.";
    return;
  }
  playVideo(uri.href);
};

const pendingPrivate = new Map();
window.addEventListener("pleazyng-private-result", event => {
  const {id, result, error} = event.detail || {};
  const pending = pendingPrivate.get(id);
  if (!pending) return;
  pendingPrivate.delete(id);
  if (error) pending.reject(new Error("Private connection unavailable"));
  else pending.resolve(result);
});
function bridgeRequest(type, request) {
  const bridge = globalThis.ReactNativeWebView;
  if (!bridge) return Promise.reject(new Error("Private connections require Pleazyng for Vega"));
  const id = crypto.randomUUID();
  return new Promise((resolve, reject) => {
    const timeout = setTimeout(() => {
      pendingPrivate.delete(id);
      reject(new Error("Private connection timed out"));
    }, 30000);
    pendingPrivate.set(id, {
      resolve: value => { clearTimeout(timeout); resolve(value); },
      reject: error => { clearTimeout(timeout); reject(error); },
    });
    bridge.postMessage(JSON.stringify({type, id, request}));
  });
}
function privateRequest(request) {
  const bridge = globalThis.ReactNativeWebView;
  if (request?.op === "openExternal") {
    if (typeof request.url !== "string" || !/^https:\/\/[^\s]+$/i.test(request.url))
      return Promise.reject(new Error("Invalid approval link"));
    bridge?.postMessage(JSON.stringify({type:"openExternal",url:request.url}));
    return bridge ? Promise.resolve("opened") : Promise.reject(new Error("Private connections require Pleazyng for Vega"));
  }
  return bridgeRequest("privateNetwork", request);
}
const privateStorage = request => browserEdition ? Promise.resolve(null) : bridgeRequest("privateStore", request);
async function sourceStorage(request) {
  if (!browserEdition) return bridgeRequest("sourceStore", request);
  const key = "pleazyng.public-sources.v1";
  if (request.op === "get") return localStorage.getItem(key);
  if (request.op === "set") localStorage.setItem(key, request.value);
}

setupSources(playVideo, sourceStorage).then(async sources => {
  const offline = await setupOffline(sources, (url, watch) => {
    playVideo(url);
    finishOffline = watch(video, url);
  });
  if (offline) setupPodcasts(sources, offline, browserEdition);
});
setupLibrary(playVideo, () => {
  ++openSequence;
  retireFile();
  smoothing.setSource("");
  video.onended = video.onerror = video.ontimeupdate = video.onloadedmetadata = null;
  video.pause();
  video.removeAttribute("src");
  video.load();
}, privateRequest, privateStorage);

function playVideo(mediaURL, onComplete, fallbackURL, resumeSeconds, onProgress, playback) {
  retireFile();
  currentPlayback = playback;
  if (mediaURL.startsWith("blob:")) objectURL = mediaURL;
  const sequence = ++openSequence;
  return playWithRecovery({
    mediaURL, fallbackURL, video, onComplete, resumeSeconds, onProgress, playback,
    current: () => sequence === openSequence,
    source: url => smoothing.setSource(url),
    start: () => { if (strength.value !== "off") smoothing.start().catch(() => {}); },
    message: text => { status.textContent = text; },
  });
}

if (browserEdition) {
  document.querySelector("#private-panel").hidden = true;
  document.querySelector("#server").placeholder = "https://";
  video.controls = true;
  document.querySelector("#file-label").hidden = false;
  document.querySelector("#local-file").onchange = event => {
    const file = event.target.files[0];
    if (file) playVideo(URL.createObjectURL(file));
    event.target.value = "";
  };
}
if (!browserEdition) {
  const panel = document.getElementById("documents");
  captions(panel, video, document.getElementById("screen"), false);
  setupReader(panel, video, false, openFiles);
}
setupGames(browserEdition, bridgeRequest);

const audioLauncher = document.querySelector("#listen");
if (audioLauncher && globalThis.ReactNativeWebView) {
  audioLauncher.hidden = false;
  audioLauncher.addEventListener("click", () => {
    video.pause();
    smoothing.stop();
    globalThis.ReactNativeWebView.postMessage("nativeAudio");
  });
}
