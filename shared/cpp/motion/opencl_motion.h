// SPDX-License-Identifier: LGPL-2.1-or-later
// Optional OpenCL 1.1 motion compensation; no link-time GPU/runtime dependency.
#pragma once
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#define PZ_CL_CALL __stdcall
static void *pz_cl_load(const char *name) {
    (void)name;
    return (void *)LoadLibraryExW(L"OpenCL.dll", NULL, LOAD_LIBRARY_SEARCH_SYSTEM32);
}
static void *pz_cl_symbol(void *lib, const char *name) { return (void *)GetProcAddress((HMODULE)lib, name); }
static void pz_cl_unload(void *lib) { FreeLibrary((HMODULE)lib); }
#else
#include <dlfcn.h>
#define PZ_CL_CALL
static void *pz_cl_load(const char *name) { return dlopen(name, RTLD_NOW | RTLD_LOCAL); }
static void *pz_cl_symbol(void *lib, const char *name) { return dlsym(lib, name); }
static void pz_cl_unload(void *lib) { dlclose(lib); }
#endif
#include "motion_kernels.h"

typedef struct PzMotion {
    int attempted, prepared, width, height, chroma_x, chroma_y, bits, bytes;
    size_t frame_bytes, samples, capacity, flow_capacity;
    unsigned char *host_a, *host_b, *host_out;
    const char *provider;
    void *library, *context, *queue, *program, *estimate, *warp, *buffers[5];
    int (PZ_CL_CALL *platforms)(unsigned, void **, unsigned *);
    int (PZ_CL_CALL *devices)(void *, uint64_t, unsigned, void **, unsigned *);
    void *(PZ_CL_CALL *create_context)(const intptr_t *, unsigned, void *const *, void *, void *, int *);
    void *(PZ_CL_CALL *create_queue)(void *, void *, uint64_t, int *);
    void *(PZ_CL_CALL *create_program)(void *, unsigned, const char **, const size_t *, int *);
    int (PZ_CL_CALL *build_program)(void *, unsigned, void *const *, const char *, void *, void *);
    void *(PZ_CL_CALL *create_kernel)(void *, const char *, int *);
    void *(PZ_CL_CALL *create_buffer)(void *, uint64_t, size_t, void *, int *);
    int (PZ_CL_CALL *set_arg)(void *, unsigned, size_t, const void *);
    int (PZ_CL_CALL *write)(void *, void *, unsigned, size_t, size_t, const void *, unsigned, void *const *, void **);
    int (PZ_CL_CALL *read)(void *, void *, unsigned, size_t, size_t, void *, unsigned, void *const *, void **);
    int (PZ_CL_CALL *enqueue)(void *, void *, unsigned, const size_t *, const size_t *, const size_t *, unsigned, void *const *, void **);
    int (PZ_CL_CALL *finish)(void *);
    int (PZ_CL_CALL *release_buffer)(void *);
    int (PZ_CL_CALL *release_kernel)(void *);
    int (PZ_CL_CALL *release_program)(void *);
    int (PZ_CL_CALL *release_queue)(void *);
    int (PZ_CL_CALL *release_context)(void *);
} PzMotion;

static void pz_motion_close(PzMotion *m) {
    if (m->queue && m->finish) m->finish(m->queue);
    for (int i = 0; i < 5; i++) if (m->buffers[i]) m->release_buffer(m->buffers[i]);
    if (m->estimate) m->release_kernel(m->estimate);
    if (m->warp) m->release_kernel(m->warp);
    if (m->program) m->release_program(m->program);
    if (m->queue) m->release_queue(m->queue);
    if (m->context) m->release_context(m->context);
    if (m->library) pz_cl_unload(m->library);
    free(m->host_a); free(m->host_b); free(m->host_out);
    memset(m, 0, sizeof(*m));
    m->attempted = 1;
}

static int pz_motion_open(PzMotion *m, int allow_cpu) {
    if (m->warp) return 1;
    if (m->attempted) return 0;
    m->attempted = 1;
    const char *libraries[] = {"libOpenCL.so.1", "libOpenCL.so", "libmali.so"};
    for (unsigned library = 0; library < sizeof(libraries) / sizeof(libraries[0]); library++) {
        m->library = pz_cl_load(libraries[library]);
        if (!m->library) continue;
#define PZ_LOAD(field, name) do { *(void **)(&m->field) = pz_cl_symbol(m->library, name); if (!m->field) goto next_library; } while (0)
        PZ_LOAD(platforms, "clGetPlatformIDs"); PZ_LOAD(devices, "clGetDeviceIDs");
        PZ_LOAD(create_context, "clCreateContext"); PZ_LOAD(create_queue, "clCreateCommandQueue");
        PZ_LOAD(create_program, "clCreateProgramWithSource"); PZ_LOAD(build_program, "clBuildProgram");
        PZ_LOAD(create_kernel, "clCreateKernel"); PZ_LOAD(create_buffer, "clCreateBuffer");
        PZ_LOAD(set_arg, "clSetKernelArg"); PZ_LOAD(write, "clEnqueueWriteBuffer");
        PZ_LOAD(read, "clEnqueueReadBuffer"); PZ_LOAD(enqueue, "clEnqueueNDRangeKernel");
        PZ_LOAD(finish, "clFinish"); PZ_LOAD(release_buffer, "clReleaseMemObject");
        PZ_LOAD(release_kernel, "clReleaseKernel"); PZ_LOAD(release_program, "clReleaseProgram");
        PZ_LOAD(release_queue, "clReleaseCommandQueue"); PZ_LOAD(release_context, "clReleaseContext");
#undef PZ_LOAD
        void *platforms[16]; unsigned count = 0;
        if (m->platforms(16, platforms, &count)) goto next_library;
        if (count > 16) count = 16;
        for (unsigned p = 0; p < count; p++) {
            void *devices[16]; unsigned count_devices = 0;
            // CPU is solely for reproducible qualification. Production never
            // labels a CPU OpenCL device as hardware acceleration.
            uint64_t kind = 4u | 8u | (allow_cpu ? 2u : 0u);
            if (m->devices(platforms[p], kind, 16, devices, &count_devices)) continue;
            if (count_devices > 16) count_devices = 16;
            for (unsigned d = 0; d < count_devices; d++) {
                m->context = m->create_context(NULL, 1, &devices[d], NULL, NULL, NULL);
                if (!m->context) continue;
                m->queue = m->create_queue(m->context, devices[d], 0, NULL);
                const char *source = pz_motion_kernel_source;
                m->program = m->create_program(m->context, 1, &source, NULL, NULL);
                if (m->queue && m->program && !m->build_program(m->program, 1, &devices[d], "-cl-std=CL1.1", NULL, NULL)) {
                    m->estimate = m->create_kernel(m->program, "pz_motion_estimate", NULL);
                    m->warp = m->create_kernel(m->program, "pz_motion_warp", NULL);
                }
                if (m->estimate && m->warp) {
                    m->provider = allow_cpu ? "OpenCL qualification" : "OpenCL motion vectors";
                    return 1;
                }
                if (m->estimate) m->release_kernel(m->estimate);
                if (m->warp) m->release_kernel(m->warp);
                if (m->program) m->release_program(m->program);
                if (m->queue) m->release_queue(m->queue);
                m->release_context(m->context);
                m->estimate = m->warp = m->program = m->queue = m->context = NULL;
            }
        }
next_library:
        pz_cl_unload(m->library); m->library = NULL;
#ifdef _WIN32
        break;
#endif
    }
    return 0;
}

static int pz_motion_dimensions(int w, int h, int chroma_x, int chroma_y, int bits) {
    return w >= 64 && h >= 64 && w <= 4096 && h <= 2160 &&
           chroma_x >= 0 && chroma_x <= 1 && chroma_y >= 0 && chroma_y <= 1 &&
           bits >= 8 && bits <= 16;
}
static int pz_motion_plane_valid(const unsigned char *data, int stride, int width, int height, int bytes) {
    return data && stride > 0 && width > 0 && height > 0 && stride >= width * bytes &&
           (size_t)stride <= SIZE_MAX / (size_t)height;
}
static int pz_motion_pack(unsigned char *dst, const unsigned char *const planes[3],
                           const int strides[3], int w, int h, int chroma_x, int chroma_y, int bytes) {
    size_t offset = 0;
    for (int p = 0; p < 3; p++) {
        int pw = p ? (w + (1 << chroma_x) - 1) >> chroma_x : w;
        int ph = p ? (h + (1 << chroma_y) - 1) >> chroma_y : h;
        if (!pz_motion_plane_valid(planes[p], strides[p], pw, ph, bytes)) return 0;
        for (int y = 0; y < ph; y++) {
            memcpy(dst + offset, planes[p] + (size_t)y * strides[p], (size_t)pw * bytes);
            offset += (size_t)pw * bytes;
        }
    }
    return 1;
}

// Prepare once per decoded frame pair, retain GPU-resident source pixels and
// both motion fields across all generated display phases.
static int pz_motion_prepare(PzMotion *m, const unsigned char *const a[3], const int as[3],
                              const unsigned char *const b[3], const int bs[3], int w, int h,
                              int chroma_x, int chroma_y, int bits) {
    m->prepared = 0;
    if (!pz_motion_dimensions(w, h, chroma_x, chroma_y, bits) || !pz_motion_open(m, 0)) return 0;
    int bytes = bits > 8 ? 2 : 1;
    size_t cw = (size_t)(w + (1 << chroma_x) - 1) >> chroma_x;
    size_t ch = (size_t)(h + (1 << chroma_y) - 1) >> chroma_y;
    size_t samples = (size_t)w * h + 2 * cw * ch, frame_bytes = samples * bytes;
    size_t flow_bytes = (size_t)((w + 31) / 32) * ((h + 31) / 32) * 3 * sizeof(float);
    if (frame_bytes > m->capacity || flow_bytes > m->flow_capacity) {
        if (m->queue) m->finish(m->queue);
        for (int i = 0; i < 5; i++) {
            if (m->buffers[i]) m->release_buffer(m->buffers[i]);
            m->buffers[i] = m->create_buffer(m->context, 1, i < 3 ? frame_bytes : flow_bytes, NULL, NULL);
            if (!m->buffers[i]) goto fail;
        }
        free(m->host_a); free(m->host_b); free(m->host_out);
        m->host_a = (unsigned char *)malloc(frame_bytes);
        m->host_b = (unsigned char *)malloc(frame_bytes);
        m->host_out = (unsigned char *)malloc(frame_bytes);
        if (!m->host_a || !m->host_b || !m->host_out) goto fail;
        m->capacity = frame_bytes; m->flow_capacity = flow_bytes;
    }
    if (!pz_motion_pack(m->host_a, a, as, w, h, chroma_x, chroma_y, bytes) ||
        !pz_motion_pack(m->host_b, b, bs, w, h, chroma_x, chroma_y, bytes)) return 0;
    // Blocking uploads let callers retire their source references on return.
    if (m->write(m->queue, m->buffers[0], 1, 0, frame_bytes, m->host_a, 0, NULL, NULL) ||
        m->write(m->queue, m->buffers[1], 1, 0, frame_bytes, m->host_b, 0, NULL, NULL)) goto fail;
    void *args[] = {m->buffers[0], m->buffers[1], m->buffers[3], m->buffers[4]};
    for (unsigned i = 0; i < 4; i++) if (m->set_arg(m->estimate, i, sizeof(void *), &args[i])) goto fail;
    int numbers[] = {w, h, bytes, bits};
    for (unsigned i = 0; i < 4; i++) if (m->set_arg(m->estimate, i + 4, sizeof(int), &numbers[i])) goto fail;
    size_t work = flow_bytes / (3 * sizeof(float));
    if (m->enqueue(m->queue, m->estimate, 1, NULL, &work, NULL, 0, NULL, NULL)) goto fail;
    m->width = w; m->height = h; m->chroma_x = chroma_x; m->chroma_y = chroma_y;
    m->bits = bits; m->bytes = bytes; m->samples = samples; m->frame_bytes = frame_bytes;
    m->prepared = 1;
    return 1;
fail:
    pz_motion_close(m);
    return 0;
}

static int pz_motion_render(PzMotion *m, unsigned char *const output[3], const int strides[3], float alpha) {
    if (!m->prepared || !isfinite(alpha) || alpha < 0 || alpha > 1) return 0;
    for (int p = 0; p < 3; p++) {
        int w = p ? (m->width + (1 << m->chroma_x) - 1) >> m->chroma_x : m->width;
        int h = p ? (m->height + (1 << m->chroma_y) - 1) >> m->chroma_y : m->height;
        if (!pz_motion_plane_valid(output[p], strides[p], w, h, m->bytes)) return 0;
    }
    for (unsigned i = 0; i < 5; i++) if (m->set_arg(m->warp, i, sizeof(void *), &m->buffers[i])) goto fail;
    int numbers[] = {m->width, m->height, m->chroma_x, m->chroma_y, m->bytes, m->bits};
    for (unsigned i = 0; i < 6; i++) if (m->set_arg(m->warp, i + 5, sizeof(int), &numbers[i])) goto fail;
    if (m->set_arg(m->warp, 11, sizeof(float), &alpha) ||
        m->enqueue(m->queue, m->warp, 1, NULL, &m->samples, NULL, 0, NULL, NULL) ||
        m->read(m->queue, m->buffers[2], 1, 0, m->frame_bytes, m->host_out, 0, NULL, NULL)) goto fail;
    size_t offset = 0;
    for (int p = 0; p < 3; p++) {
        int w = p ? (m->width + (1 << m->chroma_x) - 1) >> m->chroma_x : m->width;
        int h = p ? (m->height + (1 << m->chroma_y) - 1) >> m->chroma_y : m->height;
        for (int y = 0; y < h; y++) {
            memcpy(output[p] + (size_t)y * strides[p], m->host_out + offset, (size_t)w * m->bytes);
            offset += (size_t)w * m->bytes;
        }
    }
    return 1;
fail:
    pz_motion_close(m);
    return 0;
}
