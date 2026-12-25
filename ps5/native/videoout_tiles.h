// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stdint.h>
#include <stddef.h>

// Inverse of evo_agc_runtime_read_scanout, without the HDR screenshot
// transform. Each full 512 x 128 tile contains four 128-wide subtiles.
// The right edge ends after two subtiles at UHD and three at 1080p.
typedef unsigned short plz_tile_row[512];

static inline size_t plz_tiled_words(int width,int height){
    if(!((width==3840 && height==2160) || (width==1920 && height==1080)))return 0;
    return (size_t)width*((height+127)&~127);
}

// The table is compiled into the pinned player. Validate its permutation
// and both partial-tile boundaries before accepting it at initialization.
static inline int plz_tile_map_valid(const plz_tile_row *map){
    if(!map)return 0;
    uint8_t seen[8192]={0};
    for(int y=0;y<128;++y)for(int x=0;x<512;++x){
        unsigned n=map[y][x],mask=1u<<(n%8);
        if((x<256 && n>=32768) || (x<384 && n>=49152) || (seen[n/8]&mask))return 0;
        seen[n/8]|=mask;
    }
    return 1;
}

// The output is BGRA8. The carrier stores B,G,R in byte order. Preserve
// every RGB bit, including the parity bits, and force opaque alpha.
static inline int plz_tile_carrier(const plz_tile_row *map,const uint32_t *linear,
                                   int w,int h,uint32_t *tiled,size_t capacity){
    size_t size=plz_tiled_words(w,h);
    if(!size || !linear || !tiled || linear==tiled || capacity<size || !plz_tile_map_valid(map))return 0;
    for(int y=0;y<h;++y){
        const unsigned short *lut=map[y%128];
        const uint32_t *row=linear+(size_t)y*w;
        uint32_t *tiles=tiled+(size_t)(y&~127)*w;
        for(int x=0;x<w;x+=512){
            int n=w-x<512?w-x:512;
            uint32_t *dst=tiles+x*128;
            for(int i=0;i<n;++i)dst[lut[i]]=row[x+i]|UINT32_C(0xff000000);
        }
    }
    return 1;
}
static inline int plz_verify_tiles(const plz_tile_row *map,const uint32_t *linear,
                                   int w,int h,const uint32_t *tiled,size_t capacity){
    size_t size=plz_tiled_words(w,h);
    if(!size || !map || !linear || !tiled || capacity<size)return 0;
    for(int y=0;y<h;++y)for(int x=0;x<w;++x){
        size_t index=(size_t)(y/128)*128*w+(x/512)*65536+map[y%128][x%512];
        if(index>=size || tiled[index]!=(linear[(size_t)y*w+x]|UINT32_C(0xff000000)))return 0;
    }
    return 1;
}
