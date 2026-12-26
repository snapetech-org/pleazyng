import assert from "node:assert/strict";
import test from "node:test";
import { createSmoothingController } from "../web/smoothing.js";

const flush = () => new Promise((resolve) => setImmediate(resolve));
function deferred() {
  let resolve, reject;
  const promise = new Promise((yes, no) => { resolve = yes; reject = no; });
  return { promise, resolve, reject };
}
function emit(target, event) { target.dispatchEvent(new Event(event)); }

function harness(t, behaviors = []) {
  const video = Object.assign(new EventTarget(), {
    paused: false, ended: false, seeking: false, error: null, currentTime: 10.02,
    playCalls: 0, pauseCalls: 0,
    play() { this.playCalls++; }, pause() { this.pauseCalls++; },
    classList: new Set(),
  });
  video.classList.remove = video.classList.delete;
  const page = Object.assign(new EventTarget(), { hidden: false, pictureInPictureElement: null });
  const frames = new Map(), watchdogs = new Map();
  let clockId = 0;
  const environment = Object.assign(new EventTarget(), {
    document: page,
    requestAnimationFrame: (callback) => { frames.set(++clockId, callback); return clockId; },
    cancelAnimationFrame: (id) => frames.delete(id),
    setInterval: (callback) => { watchdogs.set(++clockId, callback); return clockId; },
    clearInterval: (id) => watchdogs.delete(id),
  });
  const output = { firstChild: null, replaceChildren(child = null) { this.firstChild = child; } };
  const status = { textContent: "" };
  const strength = Object.assign(new EventTarget(), { value: "quality" });
  const inputs = [], mixers = [], starts = [], options = [], cleanup = [];
  function createInput(url) {
    const behavior = behaviors[inputs.length] ?? {};
    const input = {
      url, disposed: 0, returned: 0, pending: null, behavior, pool: [],
      dispose() {
        this.disposed++;
        cleanup.push("dispose");
        if (!behavior.lateResult) this.pending?.reject(Error("Input disposed"));
      },
    };
    input.track = {
      input,
      isLive: async () => false, canDecode: async () => true,
      getColorSpace: async () => behavior.color ?? {},
      getCodecParameterString: async () => "avc1.4d401e",
      getDisplayWidth: async () => behavior.width ?? 3840, getDisplayHeight: async () => behavior.height ?? 2160,
    };
    input.getPrimaryVideoTrack = async () => input.track;
    inputs.push(input);
    return input;
  }
  function createSink(track, size) {
    const input = track.input;
    options.push(size);
    input.pool = Array.from({ length: size.poolSize }, () => ({ width: size.width, height: size.height }));
    return {
      canvases(time) {
        starts.push(time);
        const origin = Math.floor(time * 25) / 25;
        let index = 0;
        return {
          next() {
            if (index === input.behavior.holdAt) {
              input.pending = deferred();
              index++;
              return input.pending.promise;
            }
            const value = { timestamp: origin + index / 25, canvas: input.pool[index % size.poolSize] };
            index++;
            return Promise.resolve({ value, done: false });
          },
          return() { input.returned++; cleanup.push("return"); return Promise.resolve({ done: true }); },
        };
      },
    };
  }
  function mixerFactory(width, height, provider = "WebGL 2") {
    const mixer = {
      canvas: { width, height }, provider, draws: [], closed: 0,
      draw(a, b, weight) {
        if (provider !== "CPU" && inputs.at(-1).behavior.failGpu) throw Error("GPU failed");
        this.draws.push([a, b, weight]);
      },
      close() { this.closed++; this.canvas.width = this.canvas.height = 0; },
    };
    mixers.push(mixer);
    return mixer;
  }
  const controller = createSmoothingController({
    video, output, status, strength, createInput, createSink, mixerFactory,
    cpuMixerFactory: (width, height) => mixerFactory(width, height, "CPU"), environment,
  });
  controller.setSource("https://media.example/movie.mp4");
  t.after(() => controller.dispose());
  return {
    controller, video, page, environment, output, status, strength, inputs, mixers, starts, options, cleanup,
    frames, watchdogs,
    tick() {
      const [id, callback] = frames.entries().next().value;
      frames.delete(id);
      return callback();
    },
    watchdog() { for (const callback of [...watchdogs.values()]) callback(); },
  };
}

test("pause releases all smoothing surfaces and resume keeps time and preference", async (t) => {
  const h = harness(t);
  await h.controller.start();
  assert.deepEqual(h.options[0], { width: 960, height: 540, fit: "contain", poolSize: 2 });
  assert.ok(h.output.firstChild);
  h.video.paused = true;
  emit(h.video, "pause");
  assert.equal(h.inputs[0].disposed, 1);
  assert.equal(h.inputs[0].returned, 1);
  assert.deepEqual(h.cleanup, ["dispose", "return"]);
  assert.equal(h.mixers[0].closed, 1);
  assert.ok(h.inputs[0].pool.every((canvas) => canvas.width === 0 && canvas.height === 0));
  assert.equal(h.frames.size + h.watchdogs.size, 0);
  assert.equal(h.output.firstChild, null);
  assert.equal(h.video.classList.has("filtered"), false);
  h.video.currentTime = 25.02;
  h.video.paused = false;
  emit(h.video, "playing");
  await flush();
  assert.deepEqual(h.starts, [10.02, 25.02]);
  assert.equal(h.strength.value, "quality");
  assert.equal(h.video.currentTime, 25.02);
  assert.equal(h.video.playCalls + h.video.pauseCalls, 0);
});

test("hidden, frozen and cached pages release only smoothing and resume once", async (t) => {
  const h = harness(t);
  await h.controller.start();
  h.page.hidden = true;
  emit(h.page, "visibilitychange");
  assert.equal(h.inputs[0].disposed, 1);
  assert.equal(h.video.paused, false);
  emit(h.video, "playing");
  assert.equal(h.inputs.length, 1);
  h.page.hidden = false;
  emit(h.page, "visibilitychange");
  emit(h.video, "playing");
  await flush();
  assert.equal(h.inputs.length, 2);
  emit(h.page, "freeze");
  assert.equal(h.inputs[1].disposed, 1);
  emit(h.page, "resume");
  await flush();
  assert.equal(h.inputs.length, 3);
  emit(h.environment, "pagehide");
  assert.equal(h.inputs[2].disposed, 1);
  emit(h.page, "visibilitychange");
  assert.equal(h.inputs.length, 3);
  emit(h.environment, "pageshow");
  await flush();
  assert.equal(h.inputs.length, 4);
  assert.equal(h.video.playCalls + h.video.pauseCalls, 0);
});

test("native PiP keeps original playback without a redundant decoder", async (t) => {
  const h = harness(t);
  await h.controller.start();
  h.page.pictureInPictureElement = h.video;
  emit(h.video, "enterpictureinpicture");
  assert.equal(h.inputs[0].disposed, 1);
  assert.equal(h.output.firstChild, null);
  assert.equal(h.video.classList.has("filtered"), false);
  h.page.hidden = true;
  emit(h.page, "visibilitychange");
  h.page.pictureInPictureElement = null;
  emit(h.video, "leavepictureinpicture");
  assert.equal(h.inputs.length, 1);
  h.page.hidden = false;
  emit(h.page, "visibilitychange");
  await flush();
  assert.equal(h.inputs.length, 2);
  h.video.webkitPresentationMode = "picture-in-picture";
  emit(h.video, "webkitpresentationmodechanged");
  assert.equal(h.inputs[1].disposed, 1);
  assert.equal(h.video.playCalls + h.video.pauseCalls, 0);
});

test("pause cancels a pending next before returning the iterator", async (t) => {
  const h = harness(t, [{ holdAt: 1 }]);
  const starting = h.controller.start();
  await flush();
  assert.ok(h.inputs[0].pending);
  h.video.paused = true;
  emit(h.video, "pause");
  await starting;
  assert.deepEqual(h.cleanup, ["dispose", "return"]);
  assert.equal(h.mixers[0].closed, 1);
  assert.equal(h.frames.size + h.watchdogs.size, 0);
  assert.equal(h.status.textContent, "Original");
});

test("a late canceled frame cannot restore or overwrite a newer session", async (t) => {
  const h = harness(t, [{ holdAt: 0, lateResult: true }]);
  const firstStart = h.controller.start();
  await flush();
  const pending = h.inputs[0].pending;
  h.controller.setSource("https://media.example/next.mp4");
  await h.controller.start();
  const latestCanvas = h.output.firstChild;
  const lateCanvas = { width: 960, height: 540 };
  pending.resolve({ value: { timestamp: 10, canvas: lateCanvas }, done: false });
  await firstStart;
  assert.equal(lateCanvas.width * lateCanvas.height, 0);
  assert.equal(h.output.firstChild, latestCanvas);
  assert.equal(h.inputs[1].disposed, 0);
  assert.equal(h.frames.size, 1);
});

test("seeking cancels old work and paused seeks allocate nothing", async (t) => {
  const h = harness(t);
  await h.controller.start();
  h.video.seeking = true;
  emit(h.video, "seeking");
  assert.equal(h.inputs[0].returned, 1);
  h.video.paused = true;
  h.video.currentTime = 80.02;
  h.video.seeking = false;
  emit(h.video, "seeked");
  assert.equal(h.inputs.length, 1);
  h.video.paused = false;
  emit(h.video, "playing");
  await flush();
  assert.equal(h.starts.at(-1), 80.02);
});

test("strength changes preserve active decoder and Off survives visibility changes", async (t) => {
  const h = harness(t);
  h.strength.value = "performance";
  h.video.currentTime = 10.005;
  await h.controller.start();
  assert.equal(h.mixers[0].draws[0][2], 0);
  h.strength.value = "quality";
  emit(h.strength, "change");
  await h.tick();
  assert.equal(h.inputs.length, 1);
  assert.ok(h.mixers[0].draws.at(-1)[2] > 0);
  h.strength.value = "off";
  emit(h.strength, "change");
  assert.equal(h.inputs[0].disposed, 1);
  h.page.hidden = true;
  emit(h.page, "visibilitychange");
  h.page.hidden = false;
  emit(h.page, "visibilitychange");
  assert.equal(h.inputs.length, 1);
  assert.equal(h.strength.value, "off");
});

test("a stalled independent decoder is canceled while native time advances", async (t) => {
  const h = harness(t, [{ holdAt: 2 }]);
  await h.controller.start();
  h.video.currentTime = 10.05;
  const drawing = h.tick();
  await flush();
  assert.ok(h.inputs[0].pending);
  h.video.currentTime = 12;
  h.watchdog();
  await drawing;
  assert.equal(h.inputs[0].disposed, 1);
  assert.equal(h.inputs[0].returned, 1);
  assert.equal(h.output.firstChild, null);
  assert.equal(h.frames.size + h.watchdogs.size, 0);
  assert.match(h.status.textContent, /Original playback continues/);
  assert.equal(h.video.playCalls + h.video.pauseCalls, 0);
});

test("GPU fallback retires old buffers and CPU buffers retire on stop", async (t) => {
  const h = harness(t, [{ failGpu: true }]);
  await h.controller.start();
  assert.equal(h.mixers[0].closed, 1);
  assert.equal(h.mixers[1].provider, "CPU");
  assert.equal(h.output.firstChild, h.mixers[1].canvas);
  h.controller.stop();
  assert.equal(h.mixers[1].closed, 1);
  assert.equal(h.mixers[0].closed, 1);
});

test("unsupported HDR keeps native playback and dispose prevents future allocations", async (t) => {
  const h = harness(t, [{ color: { primaries: "bt2020" } }]);
  await h.controller.start();
  assert.equal(h.inputs[0].disposed, 1);
  assert.equal(h.mixers.length, 0);
  assert.equal(h.strength.value, "quality");
  h.controller.dispose();
  emit(h.video, "playing");
  emit(h.page, "visibilitychange");
  await h.controller.start();
  assert.equal(h.inputs.length, 1);
  assert.equal(h.video.playCalls + h.video.pauseCalls, 0);
});

test("HD detail preserves source dimensions and never blends successive frames", async (t) => {
  const hd = { width: 1920, height: 960, color: { primaries: "bt709" } };
  const h = harness(t, [hd]);
  h.strength.value = "detail";
  await h.controller.start();
  assert.equal(h.options[0].width, 1920);
  assert.equal(h.options[0].height, 960);
  assert.equal(h.mixers[0].draws[0][2], 0);
  for (const behavior of [{}, { ...hd, failGpu: true }, { ...hd, color: { transfer: "pq" } }]) {
    const f = harness(t, [behavior]);
    f.strength.value = "detail";
    await f.controller.start();
    assert.equal(f.output.firstChild, null);
  }
});

test("switching into and out of HD detail rebuilds its decoder and mixer", async (t) => {
  const hd = { width: 1920, height: 1080, color: { primaries: "bt709" } };
  const h = harness(t, [{}, hd, {}]);
  await h.controller.start();
  assert.equal(h.options[0].width, 960);
  assert.equal(h.options[0].height, 540);

  h.strength.value = "detail";
  emit(h.strength, "change");
  await flush();
  assert.equal(h.inputs[0].disposed, 1);
  assert.equal(h.options[1].width, 1920);
  assert.equal(h.options[1].height, 1080);
  assert.equal(h.mixers[1].draws[0][2], 0);

  h.strength.value = "quality";
  emit(h.strength, "change");
  await flush();
  assert.equal(h.inputs[1].disposed, 1);
  assert.equal(h.options[2].width, 960);
  assert.equal(h.options[2].height, 540);
  assert.ok(h.mixers[2].draws[0][2] > 0);
});
