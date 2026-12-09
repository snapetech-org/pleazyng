import assert from "node:assert/strict";
import test from "node:test";
import { createMixer, createCpuMixer } from "../web/mixer.js";

function installCanvas(t, gl = null) {
  const previous = globalThis.document;
  const canvases = [];
  globalThis.document = {
    createElement() {
      const canvas = {
        width: 0, height: 0, writes: [],
        getContext(kind) {
          if (kind === "webgl2") return gl;
          return {
            createImageData: (width, height) => ({ data: new Uint8ClampedArray(width * height * 4) }),
            putImageData: (image) => canvas.writes.push([...image.data]),
          };
        },
      };
      canvases.push(canvas);
      return canvas;
    },
  };
  t.after(() => { globalThis.document = previous; });
  return canvases;
}

function frame(values) {
  const result = { reads: 0 };
  result.canvas = {
    getContext: () => ({
      getImageData: () => {
        result.reads++;
        return { data: Uint8ClampedArray.from(values) };
      },
    }),
  };
  return result;
}

test("CPU mixing keeps only current pixels and releases its surface on close", (t) => {
  installCanvas(t);
  const mixer = createCpuMixer(1, 1);
  const a = frame([0, 40, 80, 255]);
  const b = frame([100, 140, 180, 255]);
  const c = frame([200, 220, 240, 255]);
  mixer.draw(a, b, 0.25);
  assert.deepEqual(mixer.canvas.writes[0], [25, 65, 105, 255]);
  mixer.draw(b, c, 0.5);
  mixer.draw(a, c, 0.5);
  assert.equal(a.reads, 2, "pixels for frames outside the current pair are evicted");
  assert.equal(b.reads, 1);
  assert.equal(c.reads, 1);
  mixer.close();
  mixer.close();
  assert.equal(mixer.canvas.width, 0);
  assert.equal(mixer.canvas.height, 0);
  mixer.draw(a, b, 0.5);
  assert.equal(a.reads, 2, "a retired mixer must not recreate pixel buffers");
  assert.equal(mixer.canvas.writes.length, 3);
});

function fakeGl({ compile = true } = {}) {
  const gl = {
    deletedTextures: [], deletedPrograms: [], uploads: [], lost: 0,
    VERTEX_SHADER: 1, FRAGMENT_SHADER: 2, COMPILE_STATUS: 3, LINK_STATUS: 4,
    TEXTURE0: 10, TEXTURE_2D: 11, TEXTURE_MIN_FILTER: 12, TEXTURE_MAG_FILTER: 13,
    TEXTURE_WRAP_S: 14, TEXTURE_WRAP_T: 15, LINEAR: 16, CLAMP_TO_EDGE: 17,
    RGBA: 18, UNSIGNED_BYTE: 19, TRIANGLES: 20, NO_ERROR: 0,
    createProgram: () => ({}), createShader: () => ({}), createTexture: () => ({}),
    getShaderParameter: () => compile, getProgramParameter: () => true,
    getUniformLocation: () => 1, isContextLost: () => false, getError: () => 0,
    deleteTexture: (value) => gl.deletedTextures.push(value),
    deleteProgram: (value) => gl.deletedPrograms.push(value),
    texImage2D: (...args) => gl.uploads.push(args.at(-1)),
    getExtension: () => ({ loseContext: () => gl.lost++ }),
  };
  for (const method of ["shaderSource", "compileShader", "attachShader", "deleteShader", "linkProgram",
    "useProgram", "activeTexture", "bindTexture", "texParameteri", "uniform1i", "uniform1f", "drawArrays"])
    gl[method] = () => {};
  return gl;
}

test("WebGL cleanup deletes textures/program and drops the drawing buffer once", (t) => {
  const gl = fakeGl();
  installCanvas(t, gl);
  const mixer = createMixer(8, 4);
  const a = frame([1, 2, 3, 255]), b = frame([4, 5, 6, 255]);
  mixer.draw(a, b, 0.5);
  mixer.draw(a, b, 0.75);
  assert.equal(gl.uploads.length, 2);
  mixer.close();
  mixer.close();
  assert.equal(gl.deletedTextures.length, 2);
  assert.equal(gl.deletedPrograms.length, 1);
  assert.equal(gl.lost, 1);
  assert.equal(mixer.canvas.width * mixer.canvas.height, 0);
  mixer.draw(a, b, 0.5);
  assert.equal(gl.uploads.length, 2);
});

test("failed WebGL initialization releases its allocation before CPU fallback", (t) => {
  const gl = fakeGl({ compile: false });
  const canvases = installCanvas(t, gl);
  const mixer = createMixer(8, 4);
  assert.equal(mixer.provider, "CPU");
  assert.equal(gl.deletedPrograms.length, 1);
  assert.equal(gl.lost, 1);
  assert.equal(canvases[0].width * canvases[0].height, 0);
  mixer.close();
});
