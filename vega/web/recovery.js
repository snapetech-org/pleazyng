// A bounded list for format and decoder failures. The library owns every
// alternate URL. An arbitrary address never gets sent to a media server.
function safeMediaURL(value) {
  if (typeof value !== "string" || !value) return "";
  try {
    const base = globalThis.location?.href;
    const parsed = base ? new URL(value, base) : new URL(value);
    if (!["http:", "https:", "blob:"].includes(parsed.protocol) || parsed.username || parsed.password)
      return "";
    return parsed.href;
  } catch {
    return "";
  }
}

export function playWithRecovery({video, mediaURL, fallbackURL, resumeSeconds = 0, current, source, onComplete, onProgress, playback, start, message}) {
  const initial = safeMediaURL(mediaURL);
  if (!initial) {
    message("Invalid video URL.");
    return;
  }
  const choices = Array.isArray(fallbackURL) ? fallbackURL : [fallbackURL];
  const pending = [...new Set(choices.map(safeMediaURL).filter(url => url && url !== initial))].slice(0, 6);
  let attempt = 0;
  async function open(url, resume = 0) {
    const serial = ++attempt;
    const active = () => current() && serial === attempt;
    function fail(error) {
      if (!active()) return;
      playback?.stop?.();
      const code = video.error?.code;
      if (pending.length &&
          (code === 3 || code === 4 || error?.name === "NotSupportedError")) {
        const position = video.currentTime;
        message("Trying compatible video…");
        return open(pending.shift(), Number.isFinite(position) && position > 0 ? position : resume);
      }
      message("Playback failed.");
    }
    let completed = false, playing = false;
    function report(state) {
      if (playing && active() && !video.seeking && !video.ended && !video.error)
        playback?.update?.(url, video.currentTime, video.duration, state);
    }
    video.onplaying = () => { playing = true; report("playing"); };
    video.onpause = () => report("paused");
    video.onseeked = () => report(video.paused ? "pausedSeek" : "seek");
    video.ontimeupdate = () => {
      if (!active() || video.ended || video.seeking || !(video.currentTime > 0) ||
          !Number.isFinite(video.duration) || video.currentTime >= video.duration) return;
      completed = false;
      report(video.paused ? "paused" : "playing");
      onProgress?.(video.currentTime, video.duration);
    };
    video.onended = () => {
      if (!active() || !video.ended || completed) return;
      completed = true;
      playing = false;
      playback?.update?.(url, video.currentTime, video.duration, "ended");
      playback?.stop?.();
      onComplete?.();
    };
    video.onerror = fail;
    video.onloadedmetadata = () => {
      if (active() && resume > 0 && video.duration > resume && Number.isFinite(video.duration))
        video.currentTime = resume;
    };
    source(url);
    playback?.begin?.(url);
    try {
      video.src = url;
      await video.play();
    } catch (error) {
      return fail(error);
    }
    if (active()) {
      if (serial > 1) message("Using compatibility playback.");
      start();
    }
  }
  return open(initial, resumeSeconds);
}
