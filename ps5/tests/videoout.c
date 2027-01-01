// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/videoout.h"
#include "SDL_ps5tilemap.inc"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

static unsigned observed;
void pleazyng_dv_observe_flip(uint64_t token,int64_t pts){
    assert(token==55 && pts==23000);
    ++observed;
}

static void roundtrip(int w,int h){
    size_t words=plz_tiled_words(w,h);
    assert(words==(size_t)w*((h+127)/128)*128);
    uint32_t *linear=malloc((size_t)w*h*4),*out=calloc(words+2,4);
    assert(linear && out);
    for(size_t i=0;i<(size_t)w*h;i++)linear[i]=(i*73+i/257)&0xffffff;
    out[0]=out[words+1]=0xabcd;
    uint32_t *tile=out+1;
    assert(!plz_tile_carrier(PS5_tilemap,linear,w,h,tile,words-1));
    assert(plz_tile_carrier(PS5_tilemap,linear,w,h,tile,words));
    assert(out[0]==0xabcd && out[words+1]==0xabcd);
    assert(tile[0]==0xff000000 && tile[32]==(linear[4]|0xff000000));
    assert(plz_verify_tiles(PS5_tilemap,linear,w,h,tile,words));
    size_t last=(size_t)((h-1)/128)*128*w+(w-1)/512*65536+PS5_tilemap[(h-1)%128][(w-1)%512];
    tile[last]^=1;
    assert(!plz_verify_tiles(PS5_tilemap,linear,w,h,tile,words));
    // A permutation can still put a right-edge pixel beyond the allocation.
    unsigned short first=PS5_tilemap[0][0],lastWord=PS5_tilemap[127][511];
    PS5_tilemap[0][0]=lastWord;
    PS5_tilemap[127][511]=first;
    assert(!plz_tile_carrier(PS5_tilemap,linear,w,h,tile,words));
    PS5_tilemap[0][0]=first;
    PS5_tilemap[127][511]=lastWord;
    free(out);free(linear);
}

int main(void){
    assert(plz_tile_map_valid(PS5_tilemap));
    unsigned short saved=PS5_tilemap[0][0];
    PS5_tilemap[0][0]=PS5_tilemap[0][1];
    assert(!plz_tile_map_valid(PS5_tilemap));
    PS5_tilemap[0][0]=saved;
    assert(!plz_tiled_words(3840,1080));
    roundtrip(1920,1080);
    roundtrip(3840,2160);
    plz_videoout v={0};
    uint64_t session=plz_fel_session_begin(&v);
    assert(!plz_flip_retire(&v,0,0));
    plz_flip_sent(&v,UINT64_C(0x100000007),55,23000,PLZ_FEL_FRAME_NONE,session,0);
    assert(!plz_flip_retire(&v,0,7));
    assert(!plz_flip_retire(&v,-1,v.marker));
    plz_flip_timeout(&v);plz_flip_timeout(&v);
    assert(!observed && v.timeouts==1 && !v.retired);
    assert(plz_flip_retire(&v,0,UINT64_C(0x100000007)));
    assert(!plz_flip_retire(&v,0,UINT64_C(0x100000007)));
    assert(observed==1 && v.late==1 && !v.marker);
    plz_flip_sent(&v,9,0,INT64_MIN,PLZ_FEL_FRAME_NONE,session,0);
    assert(plz_flip_retire(&v,0,9));
    assert(observed==1 && v.retired==2 && v.submitted==2 && v.late==1);
    puts("VideoOut 1080p and 4K tile round trips and late flip retirement passed");
}
