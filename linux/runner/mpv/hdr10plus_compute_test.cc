// SPDX-License-Identifier: GPL-3.0-or-later
#include <EGL/egl.h>
#include <GLES3/gl31.h>

#include <cassert>
#include <cstdio>
#include <limits>
#include <stdexcept>

// The compute header uses the caller's GL declarations. Supply GLES here
// in place of the player's epoxy bindings before including it.
#include "hdr10plus_compute.h"

namespace {
size_t CheckedProduct(size_t left, size_t right) {
  if (right != 0 && left > std::numeric_limits<size_t>::max() / right)
    throw std::length_error("HDR10+ compute test buffer size overflow");
  return left * right;
}

size_t CheckedSum(size_t left, size_t right) {
  if (left > std::numeric_limits<size_t>::max() - right)
    throw std::length_error("HDR10+ compute test row size overflow");
  return left + right;
}

void CheckCheckedArithmetic() {
  assert(CheckedProduct(7, 9) == 63);
  assert(CheckedSum(8, 3) == 11);
  bool product_overflow_rejected = false;
  try {
    (void)CheckedProduct(std::numeric_limits<size_t>::max(), 2);
  } catch (const std::length_error&) {
    product_overflow_rejected = true;
  }
  assert(product_overflow_rejected);
  bool sum_overflow_rejected = false;
  try {
    (void)CheckedSum(std::numeric_limits<size_t>::max(), 1);
  } catch (const std::length_error&) {
    sum_overflow_rejected = true;
  }
  assert(sum_overflow_rejected);
}

void CompareDv(
    mpv::hdr10plus::Compute& gpu, GLuint texture, pleazyng_standard_dv_frame frame,
    const std::vector<uint16_t>& input) {
  const size_t w = frame.width, h = frame.height, stride = CheckedSum(w, 7);
  const size_t pixels = CheckedProduct(w, h);
  frame.sequence = 41;
  frame.level1[1] = 3079;
  mpv::PreparedStandardDvFrame next{};
  next.sequence = frame.sequence;
  next.source = frame;
  auto& batch = next.packets;
  batch.count = std::min(batch.packets.size(), pixels / batch.kPixelsPerPacket);
  for (size_t p = 0; p < batch.count; ++p)
    for (size_t i = 0; i < batch.packets[p].size(); ++i) batch.packets[p][i] = (p * 77 + i * 93) & 255;
  std::vector<uint32_t> expected(CheckedProduct(h, stride), UINT32_MAX), actual = expected;
  std::array<mpv::StandardDvPlane, 3> planes{};
  for (int i = 0; i < 3; ++i) planes[i] = {input.data() + i, CheckedProduct(w, 4), input.size() - i, 4};
  assert(mpv::PackStandardDvCarrier(planes, w, h, batch, expected.data(), stride, expected.size()));
  auto pack = [&](const mpv::DvTarget& target) {
    return gpu.PackDv(texture, frame, next, target, actual.data(), stride, actual.size());
  };
  assert(pack({}) && actual == expected);
  ++next.source.source_max_pq;
  assert(!pack({}));
  --next.source.source_max_pq;
  ++next.pts_ns;
  assert(!pack({}));
  --next.pts_ns;
  const auto count = batch.count;
  batch.count = batch.packets.size() + 1;
  assert(!pack({}));
  batch.count = count;
  const mpv::DvTarget sink{2700, {1.09f, -.09f, 0, -.15f, 1.15f, 0, .01f, -.04f, 1.03f}};
  auto compare = [&] {
    assert(mpv::low_latency::Pack(
        sink, frame, input.data(), CheckedProduct(w, 4), input.size(), expected.data(), stride, expected.size(),
        next.trim));
    assert(pack(sink));
    for (size_t i = 0; i < actual.size(); ++i) {
      if (i % stride >= w) {
        assert(actual[i] == UINT32_MAX);
        continue;
      }
      // Unpack both 12-bit samples, including the shared low byte.
      auto y = [](uint32_t a) { return int(((a >> 4) & 4080) | (a & 15)); };
      auto c = [](uint32_t a) { return int(((a >> 12) & 4080) | ((a >> 4) & 15)); };
      assert((actual[i] >> 24) == 0);
      assert(std::abs(y(actual[i]) - y(expected[i])) <= 1);
      assert(std::abs(c(actual[i]) - c(expected[i])) <= 1);
    }
  };
  next.trim.slope = .2f;
  next.trim.saturation = .1f;
  next.trim.hue[2] = .2f;
  next.trim.sat[5] = -.25f;
  compare();
  if (w < 1000) {
    next.trim = {};
    compare();
    // Return to Standard with a different packet and ensure no stale curve.
    batch.packets[0][0] ^= 255;
    assert(mpv::PackStandardDvCarrier(planes, w, h, batch, expected.data(), stride, expected.size()));
    assert(pack({}) && expected == actual);
    frame.width -= 2;
    assert(!pack({}));
    frame.width += 2;
  }
  const uint16_t bad[4] = {1, 4096, 2, 0};
  glTexSubImage2D(GL_TEXTURE_2D, 0, w - 1, h - 1, 1, 1, GL_RGBA, GL_UNSIGNED_SHORT, bad);
  assert(!pack({}) && !pack(sink));
}

void Compare(mpv::hdr10plus::Compute& gpu, unsigned width, unsigned height, int version, bool ipt) {
  const size_t w = width, h = height;
  const size_t stride = CheckedSum(w, 3);
  pleazyng_standard_dv_frame frame{};
  frame.width = width;
  frame.height = height;
  frame.source_max_pq = 3079;
  frame.source_min_pq = 16;
  frame.flags = PLEAZYNG_STANDARD_DV_ACTIVE_AREA;
  if (ipt) frame.flags |= PLEAZYNG_STANDARD_DV_IPT;
  frame.active_area[0] = 2;
  frame.active_area[1] = 3;
  frame.active_area[2] = 5;
  frame.active_area[3] = 7;
  const int16_t matrix[] = {9574, 0, 13802, 9574, -1540, -5348, 9574, 17610, 0};
  const int16_t gamut[] = {7222, 8771, 390, 2654, 12430, 1300, 0, 422, 15962};
  std::copy_n(matrix, 9, frame.opponent_to_rgb_q13);
  std::copy_n(gamut, 9, frame.rgb_to_lms_q14);
  std::vector<uint16_t> input(CheckedProduct(CheckedProduct(w, h), 4));
  std::vector<uint32_t> expected(CheckedProduct(h, stride), UINT32_MAX), actual = expected;
  for (size_t i = 0; i < input.size(); i += 4) {
    input[i] = (i / 4 * 293) % 3505 + 256;
    input[i + 1] = 1792 + (i / 4 * 41) % 513;
    input[i + 2] = 1792 + (i / 4 * 89) % 513;
  }
  GLuint texture = 0;
  glGenTextures(1, &texture);
  glBindTexture(GL_TEXTURE_2D, texture);
  constexpr GLenum rgba16 = 0x805B;  // GL_EXT_texture_norm16
  glTexImage2D(GL_TEXTURE_2D, 0, rgba16, width, height, 0, GL_RGBA, GL_UNSIGNED_SHORT, input.data());
  assert(glGetError() == GL_NO_ERROR);
  mpv::Hdr10PlusFrame cpu, result;
  assert(mpv::hdr10plus::Pack(
      version, frame, input.data(), CheckedProduct(w, 4), input.size(), expected.data(), stride, expected.size(), cpu,
      false));
  assert(gpu.Pack(texture, version, frame, actual.data(), stride, actual.size(), result));
  assert(
      result.Valid(version) && result.payload == cpu.payload && result.max_nits == cpu.max_nits &&
      result.min_0001_nits == cpu.min_0001_nits);
  // Fused arithmetic is permitted in the shader. Compare each component at
  // the output precision, and require the exact same transmitted metadata.
  for (size_t i = 0; i < actual.size(); ++i) {
    if (i % stride >= width) {
      assert(actual[i] == UINT32_MAX);
      continue;
    }
    assert(actual[i] >> 30 == 0);
    for (unsigned shift : {0, 10, 20}) {
      int delta = int((actual[i] >> shift) & 1023) - int((expected[i] >> shift) & 1023);
      assert(std::abs(delta) <= 1);
    }
  }
  GLint binding = 0;
  glGetIntegerv(GL_TEXTURE_BINDING_2D, &binding);
  assert(GLuint(binding) == texture);
  if (version == 1) CompareDv(gpu, texture, frame, input);
  input[0] = 4096;
  glTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 1, 1, GL_RGBA, GL_UNSIGNED_SHORT, input.data());
  assert(!gpu.Pack(texture, version, frame, actual.data(), stride, actual.size(), result) && !result.Valid(version));
  glDeleteTextures(1, &texture);
  assert(glGetError() == GL_NO_ERROR);
}
}  // namespace

int main() {
  EGLDisplay display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
  assert(eglInitialize(display, nullptr, nullptr));
  const EGLint attrs[] = {EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_NONE};
  EGLConfig config{};
  EGLint count = 0;
  assert(eglChooseConfig(display, attrs, &config, 1, &count) && count);
  const EGLint options[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
  auto context = eglCreateContext(display, config, EGL_NO_CONTEXT, options);
  assert(context && eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, context));
  std::printf("%s (%s)\n", glGetString(GL_VERSION), glGetString(GL_RENDERER));
  CheckCheckedArithmetic();
  mpv::hdr10plus::Compute gpu;
  GLuint buffer = 0;
  glGenBuffers(1, &buffer);
  glBindBuffer(GL_SHADER_STORAGE_BUFFER, buffer);
  glBufferData(GL_SHADER_STORAGE_BUFFER, 4096, nullptr, GL_STREAM_READ);
  glBindBufferRange(GL_SHADER_STORAGE_BUFFER, 1, buffer, 1024, 256);
  glActiveTexture(GL_TEXTURE2);
  for (int version : {1, 0, -1}) {
    Compare(gpu, 126, 98, version, false);
    Compare(gpu, 512, 288, version, true);
  }
  Compare(gpu, 3840, 2160, 1, false);
  GLint start = 0, length = 0, binding = 0;
  glGetIntegeri_v(GL_SHADER_STORAGE_BUFFER_BINDING, 1, &binding);
  glGetIntegeri_v(GL_SHADER_STORAGE_BUFFER_START, 1, &start);
  glGetIntegeri_v(GL_SHADER_STORAGE_BUFFER_SIZE, 1, &length);
  assert(GLuint(binding) == buffer && start == 1024 && length == 256);
  glDeleteBuffers(1, &buffer);
  assert(eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT));
  assert(eglDestroyContext(display, context) && eglTerminate(display));
  std::puts("Standard DV, player-led DV, HDR10+ v0/v1, static HDR10, bounds and state restoration passed");
}
