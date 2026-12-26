import { createMixer, createCpuMixer } from "./mixer.js";

// The video element remains the playback/audio owner. This controller owns
// only the optional decoder, two input canvases and one smoothing surface.
export function createSmoothingController({
  video,
  output,
  status,
  strength,
  createInput,
  createSink,
  mixerFactory = createMixer,
  cpuMixerFactory = createCpuMixer,
  environment = globalThis,
}) {
  const page = environment.document;
  let session;
  let mediaURL;
  let pageActive = true;
  let frozen = false;
  let disposed = false;
  const listeners = [];

  function showOriginal() {
    video.classList.remove("filtered");
    output.replaceChildren();
  }

  function releaseCanvas(canvas) {
    if (canvas) canvas.width = canvas.height = 0;
  }

  function stop(message = "Original") {
    const previous = session;
    session = null;
    if (previous) {
      environment.cancelAnimationFrame(previous.tick);
      environment.clearInterval(previous.watchdog);
      const iterator = previous.iterator;
      previous.iterator = null;
      // Mediabunny 1.66.2 dispose cancels pending reads and decoder work.
      // Do it before return(), which otherwise waits behind a pending next().
      try { previous.input?.dispose(); } catch {}
      previous.input = null;
      try { previous.mixer?.close(); } catch {}
      previous.mixer = null;
      previous.first = previous.second = null;
      for (const canvas of previous.canvases) releaseCanvas(canvas);
      previous.canvases.clear();
      try {
        Promise.resolve(iterator?.return()).catch(() => {});
      } catch {}
    }
    showOriginal();
    status.textContent = message;
  }

  function canRun() {
    // Video-element PiP presents the native surface, never the sibling
    // smoothing canvas. Release that redundant decoder even in a visible tab.
    const nativePip = page.pictureInPictureElement === video ||
      video.webkitPresentationMode === "picture-in-picture";
    return !disposed && pageActive && !frozen && !page.hidden && !nativePip &&
      mediaURL && strength.value !== "off" && !video.paused && !video.ended &&
      !video.seeking && !video.error;
  }

  async function nextCanvas(current) {
    const result = await current.iterator.next();
    if (session !== current) {
      releaseCanvas(result.value?.canvas);
      return null;
    }
    if (result.value?.canvas) current.canvases.add(result.value.canvas);
    return result.value;
  }

  async function start() {
    if (!canRun()) {
      stop();
      return;
    }
    if (session) return;
    const detail = strength.value === "detail";
    status.textContent = detail ? "Preparing HD detail" : "Preparing smoothing";
    const current = {
      detail,
      input: null, iterator: null, mixer: null, first: null, second: null,
      tick: 0, watchdog: 0, canvases: new Set(),
    };
    session = current;
    function fallback() {
      if (session === current)
        stop(detail ? "HD detail unavailable. Original playback continues." : "Smoothing unavailable. Original playback continues.");
    }
    try {
      current.input = createInput(mediaURL);
      const track = await current.input.getPrimaryVideoTrack();
      if (session !== current) return;
      if (!track || (await track.isLive()) || !(await track.canDecode()))
        return fallback();
      const [color, codec] = await Promise.all([
        track.getColorSpace(),
        track.getCodecParameterString(),
      ]);
      if (session !== current) return;
      // A canvas cannot preserve Dolby Vision/HDR display metadata.
      if (
        /^(?:dvh1|dvhe|dva1|dvav|dav1)(?:[./]|$)/i.test(codec ?? "") ||
        color?.primaries === "bt2020" ||
        ["pq", "hlg", "smpte2084", "arib-std-b67"].includes(color?.transfer)
      ) return fallback();
      const sourceWidth = await track.getDisplayWidth();
      const sourceHeight = await track.getDisplayHeight();
      if (session !== current) return;
      if (!Number.isFinite(sourceWidth) || !Number.isFinite(sourceHeight) ||
        sourceWidth <= 0 || sourceHeight <= 0) return fallback();
      if (detail && (sourceWidth < 1280 || sourceWidth > 1920 || sourceHeight < 540 ||
          sourceHeight > 1080 || color?.primaries !== "bt709")) return fallback();
      const ratio = detail ? 1 : Math.min(1, 960 / sourceWidth, 540 / sourceHeight);
      const width = Math.max(1, Math.round(sourceWidth * ratio));
      const height = Math.max(1, Math.round(sourceHeight * ratio));
      current.mixer = detail ? mixerFactory(width, height, true) : mixerFactory(width, height);
      const sink = createSink(track, { width, height, fit: "contain", poolSize: 2 });
      current.iterator = sink.canvases(video.currentTime);
      current.first = await nextCanvas(current);
      if (session !== current) return;
      current.second = await nextCanvas(current);
      if (session !== current) return;

      current.watchdog = environment.setInterval(() => {
        if (session !== current || !current.second) return;
        const drift = video.currentTime - current.second.timestamp;
        if (drift > 1) fallback();
        else if (drift > 0.25) showOriginal();
      }, 100);

      async function draw() {
        try {
          if (session !== current) return;
          if (!canRun()) return stop();
          if (current.second && video.currentTime - current.second.timestamp > 1)
            return fallback();
          while (current.second && current.second.timestamp <= video.currentTime) {
            current.first = current.second;
            current.second = await nextCanvas(current);
            if (session !== current) return;
          }
          const { first, second } = current;
          if (!first || !second) return stop();
          const interval = second.timestamp - first.timestamp;
          if (interval <= 0 || interval > 0.25 || video.currentTime < first.timestamp) {
            showOriginal();
          } else {
            const phase = Math.min(1, (video.currentTime - first.timestamp) / interval);
            const weight = strength.value === "performance" &&
              (phase < 0.25 || phase > 0.75) ? Math.round(phase) : phase;
            try {
              current.mixer.draw(first, second, detail ? 0 : weight);
            } catch (error) {
              if (detail || current.mixer.provider === "CPU") throw error;
              current.mixer.close();
              current.mixer = cpuMixerFactory(width, height);
              current.mixer.draw(first, second, weight);
            }
            if (output.firstChild !== current.mixer.canvas)
              output.replaceChildren(current.mixer.canvas);
            video.classList.add("filtered");
            status.textContent = detail ? "HD detail · WebGL 2" : current.mixer.provider;
          }
          current.tick = environment.requestAnimationFrame(draw);
        } catch {
          fallback();
        }
      }
      await draw();
    } catch {
      fallback();
    }
  }

  function listen(target, event, handler) {
    target.addEventListener(event, handler);
    listeners.push(() => target.removeEventListener(event, handler));
  }
  const refresh = () => { void start(); };
  listen(strength, "change", () => {
    const detail = strength.value === "detail";
    if (session && session.detail !== detail) stop();
    refresh();
  });
  listen(video, "playing", refresh);
  listen(video, "pause", () => stop());
  listen(video, "seeking", () => stop());
  listen(video, "seeked", refresh);
  listen(video, "ended", () => stop());
  listen(video, "emptied", () => stop());
  listen(video, "error", () => stop("Playback failed."));
  listen(video, "encrypted", () => { strength.value = "off"; stop(); });
  listen(video, "enterpictureinpicture", refresh);
  listen(video, "leavepictureinpicture", refresh);
  listen(video, "webkitpresentationmodechanged", refresh);
  listen(page, "visibilitychange", refresh);
  listen(page, "freeze", () => { frozen = true; stop(); });
  listen(page, "resume", () => { frozen = false; refresh(); });
  listen(environment, "pagehide", () => { pageActive = false; stop(); });
  listen(environment, "pageshow", () => { pageActive = true; refresh(); });

  return {
    start,
    stop,
    setSource(url) { stop(); mediaURL = url; },
    dispose() {
      disposed = true;
      stop();
      mediaURL = null;
      for (const remove of listeners) remove();
      listeners.length = 0;
    },
  };
}
