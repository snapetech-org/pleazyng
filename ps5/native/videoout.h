// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "dv_output.h"

enum { PLZ_FEL_FRAME_NONE, PLZ_FEL_FRAME_RECONSTRUCTED, PLZ_FEL_FRAME_BASE };

// One owner, the render thread. A successful submission transfers the
// buffer to VideoOut. Only its own completion marker releases the old front.
typedef struct {
    uint64_t marker,probe,session,pendingSession;
    int64_t pts;
    uint64_t lastFelPicture,pendingFelPicture; // Decoded IDs retire in source order.
    unsigned submitted,retired,rejected,timeouts,late,fenceTimeouts;
    unsigned felReconstructed,felBase,pendingFel,lastFelClass;
    int timedOut;
} plz_videoout;

static inline uint64_t plz_fel_session_begin(plz_videoout *v){
    if(++v->session==0)++v->session;
    v->felReconstructed=v->felBase=0;
    v->lastFelPicture=0;
    v->lastFelClass=PLZ_FEL_FRAME_NONE;
    return v->session;
}
static inline void plz_flip_sent(plz_videoout *v,uint64_t marker,uint64_t probe,int64_t pts,unsigned fel,
                                 uint64_t session,uint64_t picture){
    v->marker=marker;v->probe=probe;v->pts=pts;v->pendingSession=session;
    v->pendingFelPicture=picture;
    v->pendingFel=fel<=PLZ_FEL_FRAME_BASE?fel:PLZ_FEL_FRAME_NONE;v->timedOut=0;
    ++v->submitted;
}
static inline void plz_flip_timeout(plz_videoout *v){
    if(v->marker && !v->timedOut){++v->timeouts;v->timedOut=1;}
}
static inline int plz_flip_retire(plz_videoout *v,int status,uint64_t observed){
    if(!v->marker || status!=0 || observed!=v->marker)return 0;
    if(v->timedOut)++v->late;
    ++v->retired;
    if(v->pendingSession==v->session && v->pendingFel!=PLZ_FEL_FRAME_NONE && v->pendingFelPicture){
        if(v->pendingFelPicture>v->lastFelPicture){
            if(v->pendingFel==PLZ_FEL_FRAME_RECONSTRUCTED)++v->felReconstructed;
            else ++v->felBase;
            v->lastFelPicture=v->pendingFelPicture;v->lastFelClass=v->pendingFel;
        }else if(v->pendingFelPicture==v->lastFelPicture &&
                 v->pendingFel==PLZ_FEL_FRAME_RECONSTRUCTED && v->lastFelClass==PLZ_FEL_FRAME_BASE){
            if(v->felBase)--v->felBase;
            ++v->felReconstructed;v->lastFelClass=PLZ_FEL_FRAME_RECONSTRUCTED;
        }
    }
    if(v->probe)pleazyng_dv_observe_flip(v->probe,v->pts);
    v->marker=v->probe=0;v->pendingFelPicture=0;v->pendingFel=PLZ_FEL_FRAME_NONE;v->timedOut=0;
    return 1;
}
