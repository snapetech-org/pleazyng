// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

typedef struct {int src,skip,dst,relu,w,h,ic,oc,k,stride,weights;} plz_layer;
typedef struct {
    const plz_layer *layers;
    int count,floats;
} plz_spec;
