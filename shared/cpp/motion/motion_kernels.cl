// SPDX-License-Identifier: LGPL-2.1-or-later
// Full-resolution, native-depth YUV motion compensation. Only motion search
// uses a block grid; output pixels are sampled from the original frames.
#ifdef PZ_MOTION_HOST_TEST
#include <math.h>
#define __global
#define __kernel
#define PZ_SQRT sqrtf
#define PZ_INLINE static
#else
#define PZ_SQRT sqrt
#define PZ_INLINE
#endif

typedef struct PzFlow { float x, y, error; } PzFlow;
PZ_INLINE int pz_clampi(int value, int lo, int hi) { return value < lo ? lo : value > hi ? hi : value; }
PZ_INLINE float pz_clampf(float value, float lo, float hi) { return value < lo ? lo : value > hi ? hi : value; }
PZ_INLINE float pz_abs(float value) { return value < 0 ? -value : value; }
PZ_INLINE unsigned pz_read(__global const unsigned char *image, int index, int bytes) {
    return bytes == 1 ? image[index] : (unsigned)image[index * 2] | ((unsigned)image[index * 2 + 1] << 8);
}
PZ_INLINE float pz_sample(__global const unsigned char *image, int offset, int w, int h,
                       int bytes, float x, float y) {
    x = pz_clampf(x, 0.0f, (float)(w - 1));
    y = pz_clampf(y, 0.0f, (float)(h - 1));
    int ix = (int)x, iy = (int)y;
    int nx = pz_clampi(ix + 1, 0, w - 1), ny = pz_clampi(iy + 1, 0, h - 1);
    float fx = x - ix, fy = y - iy;
    float a = pz_read(image, offset + iy * w + ix, bytes);
    float b = pz_read(image, offset + iy * w + nx, bytes);
    float c = pz_read(image, offset + ny * w + ix, bytes);
    float d = pz_read(image, offset + ny * w + nx, bytes);
    return (a + (b - a) * fx) * (1.0f - fy) + (c + (d - c) * fx) * fy;
}
PZ_INLINE float pz_cost(__global const unsigned char *a, __global const unsigned char *b,
                     int width, int height, int bytes, int bits, int bx, int by, int dx, int dy) {
    float sum = 0;
    // A 4x4 sparse sample within the 32x32 block keeps search independent of
    // source area. The final warp never uses these reduced samples as pixels.
    for (int sy = 0; sy < 4; sy++) {
        int y = pz_clampi(by * 32 + sy * 8 + 4, 0, height - 1);
        for (int sx = 0; sx < 4; sx++) {
            int x = pz_clampi(bx * 32 + sx * 8 + 4, 0, width - 1);
            int rx = x + dx, ry = y + dy;
            if (rx < 0 || ry < 0 || rx >= width || ry >= height) return 1.0e20f;
            float av = pz_read(a, y * width + x, bytes);
            float bv = pz_read(b, ry * width + rx, bytes);
            sum += pz_abs(av - bv) / (float)(1u << (bits - 8));
        }
    }
    return sum / 16.0f + 0.025f * (pz_abs((float)dx) + pz_abs((float)dy));
}
PZ_INLINE PzFlow pz_find(__global const unsigned char *a, __global const unsigned char *b,
                       int width, int height, int bytes, int bits, int bx, int by) {
    int dx = 0, dy = 0;
    float best = pz_cost(a, b, width, height, bytes, bits, bx, by, 0, 0);
    // A complete coarse search avoids the local minima of a single diamond
    // walk (periodic textures and camera pans otherwise stall at zero motion).
    for (int ty = -64; ty <= 64; ty += 8) {
        for (int tx = -64; tx <= 64; tx += 8) {
            float cost = pz_cost(a, b, width, height, bytes, bits, bx, by, tx, ty);
            if (cost < best) { best = cost; dx = tx; dy = ty; }
        }
    }
    for (int step = 4; step >= 1; step /= 2) {
        int cx = dx, cy = dy;
        for (int sy = -1; sy <= 1; sy++) {
            for (int sx = -1; sx <= 1; sx++) {
                int tx = cx + sx * step, ty = cy + sy * step;
                float cost = pz_cost(a, b, width, height, bytes, bits, bx, by, tx, ty);
                if (cost < best) { best = cost; dx = tx; dy = ty; }
            }
        }
    }
    PzFlow flow = {(float)dx, (float)dy, best};
    return flow;
}
__kernel void pz_motion_estimate(__global const unsigned char *a, __global const unsigned char *b,
                                  __global PzFlow *forward, __global PzFlow *backward,
                                  int width, int height, int bytes, int bits) {
    int bw = (width + 31) / 32, bh = (height + 31) / 32;
    int i = (int)get_global_id(0);
    if (i >= bw * bh) return;
    forward[i] = pz_find(a, b, width, height, bytes, bits, i % bw, i / bw);
    backward[i] = pz_find(b, a, width, height, bytes, bits, i % bw, i / bw);
}
PZ_INLINE PzFlow pz_flow_at(__global const PzFlow *field, int bw, int bh, float x, float y) {
    // Bilinear flow removes hard 32-pixel block boundaries in the warp.
    float gx = pz_clampf(x / 32.0f - 0.5f, 0, (float)(bw - 1));
    float gy = pz_clampf(y / 32.0f - 0.5f, 0, (float)(bh - 1));
    int ix = (int)gx, iy = (int)gy;
    int nx = pz_clampi(ix + 1, 0, bw - 1), ny = pz_clampi(iy + 1, 0, bh - 1);
    float fx = gx - ix, fy = gy - iy;
    PzFlow a = field[iy * bw + ix], b = field[iy * bw + nx];
    PzFlow c = field[ny * bw + ix], d = field[ny * bw + nx];
    PzFlow out;
    out.x = (a.x + (b.x - a.x) * fx) * (1 - fy) + (c.x + (d.x - c.x) * fx) * fy;
    out.y = (a.y + (b.y - a.y) * fx) * (1 - fy) + (c.y + (d.y - c.y) * fx) * fy;
    out.error = (a.error + (b.error - a.error) * fx) * (1 - fy) + (c.error + (d.error - c.error) * fx) * fy;
    return out;
}
__kernel void pz_motion_warp(__global const unsigned char *a, __global const unsigned char *b,
                             __global unsigned char *output, __global const PzFlow *forward,
                             __global const PzFlow *backward, int width, int height,
                             int chroma_x, int chroma_y, int bytes, int bits, float alpha) {
    int i = (int)get_global_id(0), luma = width * height;
    int cw = (width + (1 << chroma_x) - 1) >> chroma_x;
    int ch = (height + (1 << chroma_y) - 1) >> chroma_y;
    int chroma = cw * ch;
    if (i >= luma + 2 * chroma) return;
    int plane = i < luma ? 0 : i < luma + chroma ? 1 : 2;
    int offset = plane == 0 ? 0 : luma + (plane - 1) * chroma;
    int w = plane ? cw : width, h = plane ? ch : height;
    int x = (i - offset) % w, y = (i - offset) / w;
    float sx = plane ? (float)(1 << chroma_x) : 1.0f;
    float sy = plane ? (float)(1 << chroma_y) : 1.0f;
    int bw = (width + 31) / 32, bh = (height + 31) / 32;
    PzFlow f = pz_flow_at(forward, bw, bh, x * sx, y * sy);
    PzFlow r = pz_flow_at(backward, bw, bh, x * sx, y * sy);
    float ax = x - alpha * f.x / sx, ay = y - alpha * f.y / sy;
    float bx = x - (1 - alpha) * r.x / sx, by = y - (1 - alpha) * r.y / sy;
    float av = pz_sample(a, offset, w, h, bytes, ax, ay);
    float bv = pz_sample(b, offset, w, h, bytes, bx, by);
    // Occlusion/poor matches use the nearer original source. Never invent a
    // confident warp across incompatible motion fields.
    float disagreement = pz_abs(f.x + r.x) + pz_abs(f.y + r.y);
    float value;
    if (disagreement > 8.0f || f.error > 40.0f || r.error > 40.0f)
        value = alpha < 0.5f ? pz_read(a, i, bytes) : pz_read(b, i, bytes);
    else
        value = av * (1 - alpha) + bv * alpha;
    unsigned result = (unsigned)pz_clampf(value + 0.5f, 0.0f, (float)((1u << bits) - 1u));
    if (bytes == 1) output[i] = (unsigned char)result;
    else { output[i * 2] = (unsigned char)result; output[i * 2 + 1] = (unsigned char)(result >> 8); }
}
