// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "dv_output.h"

// One owner, the render thread. A successful submission transfers the
// buffer to VideoOut. Only its own completion marker releases the old front.
typedef struct {
    uint64_t marker,probe;
    int64_t pts;
    unsigned submitted,retired,rejected,timeouts,late,fenceTimeouts;
    int timedOut;
} plz_videoout;

static inline void plz_flip_sent(plz_videoout *v,uint64_t marker,uint64_t probe,int64_t pts){
    v->marker=marker;v->probe=probe;v->pts=pts;v->timedOut=0;
    ++v->submitted;
}
static inline void plz_flip_timeout(plz_videoout *v){
    if(v->marker && !v->timedOut){++v->timeouts;v->timedOut=1;}
}
static inline int plz_flip_retire(plz_videoout *v,int status,uint64_t observed){
    if(!v->marker || status!=0 || observed!=v->marker)return 0;
    if(v->timedOut)++v->late;
    ++v->retired;
    if(v->probe)pleazyng_dv_observe_flip(v->probe,v->pts);
    v->marker=v->probe=0;v->timedOut=0;
    return 1;
}
