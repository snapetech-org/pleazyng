// Serialize reports per connection, including a stop followed by another
// title's start. Collapse unsent heartbeats when the server is slow.
export function reportQueue(request) {
  let tail = Promise.resolve(), pending;
  function enqueue(key, ...args) {
    if (key && pending?.key === key) {
      pending.args = args;
      return tail;
    }
    const job = {key, args};
    pending = job;
    tail = tail.then(async () => {
      if (pending === job) pending = undefined;
      await request(...job.args);
    }).catch(() => {}); // A failed report must never interrupt playback.
    return tail;
  }
  return {enqueue, drained: () => tail};
}

// Only routes constructed by the connected library can issue reports.
// Each attempt owns its own session, including an alternate direct file.
export function libraryPlayback({urls, id, plex, device, randomId, queue, connected, now = Date.now}) {
  if (!id || !urls.length) return {urls};
  const routes = new Map();
  for (const raw of urls) {
    const url = new URL(raw);
    const session = plex ? url.searchParams.get("session") : randomId();
    if (!plex) {
      url.searchParams.set("PlaySessionId", session);
      url.searchParams.set("DeviceId", device);
    }
    routes.set(url.href, {
      session, source: url.searchParams.get("MediaSourceId"),
      method: url.pathname.endsWith("/master.m3u8") ? "Transcode" : "DirectPlay",
    });
  }
  let route, position = 0, duration = 0, lastSent = 0, paused = false;
  function send(event) {
    lastSent = now();
    const heartbeat = event === "Progress" ? route : null;
    if (plex) {
      const params = new URLSearchParams({
        ratingKey: id, key: "/library/metadata/" + id, time: String(position),
        duration: String(duration), state: event === "Stopped" ? "stopped" : paused ? "paused" : "playing",
      });
      return queue.enqueue(heartbeat, "/:/timeline?" + params);
    }
    const body = {
      ItemId: id, MediaSourceId: route.source || undefined, PlaySessionId: route.session,
      PlayMethod: route.method, PositionTicks: position * 10000, IsPaused: paused, CanSeek: true,
    };
    return queue.enqueue(heartbeat, "/Sessions/Playing" + (event ? "/" + event : ""), "POST", JSON.stringify(body));
  }
  function stop() {
    if (route && connected()) send("Stopped");
    route = undefined;
  }
  function update(url, seconds, length, state) {
    const next = routes.get(url);
    if (!connected() || !next || !Number.isFinite(seconds) || !Number.isFinite(length) ||
        length <= 0 || seconds < 0 || length > Number.MAX_SAFE_INTEGER / 10000000) return;
    if (route !== next) {
      if (state !== "playing") return;
      stop();
    }
    position = Math.round(Math.min(seconds, length) * 1000);
    duration = Math.round(length * 1000);
    if (!route) {
      route = next;
      paused = false;
      send("");
    } else if (state === "ended") {
      position = duration;
      stop();
    } else {
      const changed = paused !== (state === "paused" || state === "pausedSeek");
      paused = state === "paused" || state === "pausedSeek";
      if (changed || state === "seek" || state === "pausedSeek" || now() - lastSent >= 10000) send("Progress");
    }
  }
  return {urls: [...routes.keys()], update, stop};
}
