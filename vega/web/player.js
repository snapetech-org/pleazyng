import { setupLibrary } from "./library.js";
import { ALL_FORMATS, CanvasSink, Input, UrlSource } from "mediabunny";
import { createSmoothingController } from "./smoothing.js";

const video = document.querySelector("video");
const output = document.querySelector("#output");
const status = document.querySelector("#status");
const strength = document.querySelector("#strength");
let openSequence = 0;

const smoothing = createSmoothingController({
  video, output, status, strength,
  createInput: (url) => new Input({
    source: new UrlSource(url, { maxCacheSize: 8 * 1024 * 1024 }),
    formats: ALL_FORMATS,
  }),
  createSink: (track, options) => new CanvasSink(track, options),
});

document.querySelector("#toggle").onclick = () => {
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
const privateStorage = request => bridgeRequest("privateStore", request);

setupLibrary(playVideo, () => {
  ++openSequence;
  smoothing.setSource("");
  video.pause();
  video.removeAttribute("src");
  video.load();
}, privateRequest, privateStorage);

async function playVideo(mediaURL) {
  const sequence = ++openSequence;
  smoothing.setSource(mediaURL);
  video.src = mediaURL;
  try {
    await video.play();
    if (sequence === openSequence && strength.value !== "off")
      await smoothing.start();
  } catch {
    if (sequence === openSequence) status.textContent = "Playback failed.";
  }
}

document.querySelector("#game").onsubmit = (event) => {
  event.preventDefault();
  const bridge = globalThis.ReactNativeWebView;
  if (!bridge) {
    document.querySelector("#game-status").textContent = "Open this screen in Pleazyng for Vega.";
    return;
  }
  const input = document.querySelector("#game-link");
  bridge.postMessage(JSON.stringify({
    type: "gameInvite",
    protocol: document.querySelector("#game-provider").value,
    url: input.value,
  }));
  input.value = "";
};

const audioLauncher = document.querySelector("#listen");
if (audioLauncher && globalThis.ReactNativeWebView) {
  audioLauncher.hidden = false;
  audioLauncher.addEventListener("click", () => {
    video.pause();
    smoothing.stop();
    globalThis.ReactNativeWebView.postMessage("nativeAudio");
  });
}
