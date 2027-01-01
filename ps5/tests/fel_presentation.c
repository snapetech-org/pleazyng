// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/videoout.h"
#include <assert.h>

static unsigned observed;
void pleazyng_dv_observe_flip(uint64_t token,int64_t pts){
    assert(token==5 && pts==23);
    ++observed;
}

int main(void){
    plz_videoout v={0};
    uint64_t first=plz_fel_session_begin(&v);

    plz_flip_sent(&v,7,5,23,PLZ_FEL_FRAME_RECONSTRUCTED,first,101);
    assert(!plz_flip_retire(&v,-1,7) && v.felReconstructed==0);
    assert(!plz_flip_retire(&v,0,6) && v.felReconstructed==0);
    assert(plz_flip_retire(&v,0,7) && v.felReconstructed==1 && observed==1);

    plz_flip_sent(&v,8,0,24,PLZ_FEL_FRAME_BASE,first,102);
    assert(plz_flip_retire(&v,0,8) && v.felBase==1);
    // A delayed reconstruction of the same decoded picture refines its class.
    plz_flip_sent(&v,9,0,24,PLZ_FEL_FRAME_RECONSTRUCTED,first,102);
    assert(plz_flip_retire(&v,0,9) && v.felBase==0 && v.felReconstructed==2);
    // Repainting the same source frame does not count it twice.
    plz_flip_sent(&v,10,0,25,PLZ_FEL_FRAME_RECONSTRUCTED,first,102);
    assert(plz_flip_retire(&v,0,10) && v.felReconstructed==2);
    // A late repaint of an older decoded picture is not another presentation.
    plz_flip_sent(&v,14,0,24,PLZ_FEL_FRAME_RECONSTRUCTED,first,101);
    assert(plz_flip_retire(&v,0,14) && v.felReconstructed==2);

    plz_flip_sent(&v,11,0,26,PLZ_FEL_FRAME_BASE,first,103);
    uint64_t second=plz_fel_session_begin(&v);
    assert(second!=first && !v.felBase && !v.felReconstructed);
    // An old playback's delayed completion cannot pollute the new session.
    assert(plz_flip_retire(&v,0,11) && !v.felBase && !v.felReconstructed);
    plz_flip_sent(&v,12,0,27,PLZ_FEL_FRAME_BASE,second,104);
    assert(plz_flip_retire(&v,0,12) && v.felBase==1 && !v.felReconstructed);
    plz_flip_sent(&v,13,0,28,PLZ_FEL_FRAME_BASE,second,104);
    assert(plz_flip_retire(&v,0,13) && v.felBase==1 && !v.felReconstructed);
}
