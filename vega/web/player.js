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

setupLibrary(playVideo, () => {
  ++openSequence;
  smoothing.setSource("");
  video.pause();
  video.removeAttribute("src");
  video.load();
});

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
