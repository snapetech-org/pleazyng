// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stddef.h>
#include <stdint.h>

// Keep the TV More sheet order. Integer percentages give integral analysis
// hops, so even a long session needs no fractional clock correction.
static const int plz_speeds[]={50,75,100,125,150,175,200,225,250,300,350,400,500,600,700};
#define PLZ_SPEED_COUNT ((int)(sizeof plz_speeds / sizeof *plz_speeds))

#ifdef __cplusplus
extern "C" {
#endif
int pleazyng_speed(void);
int pleazyng_volume(void);
unsigned pleazyng_meter(int enabled);
void pleazyng_set_volume(int percent);
void pleazyng_set_speed(int percent);
void pleazyng_audio_reset(void);
#ifdef __cplusplus
}
#endif

#ifdef PLZ_TEMPO_IMPLEMENTATION
#include <string.h>
enum { PLZ_HOP=512, PLZ_FADE=256, PLZ_SEARCH=256, PLZ_GRAIN=2048, PLZ_CHANNELS=8 };
typedef struct {
    int cursor, channels, history, waiting;
    int16_t overlap[PLZ_FADE*PLZ_CHANNELS];
    int16_t input[8*PLZ_GRAIN*PLZ_CHANNELS];
    int16_t output[PLZ_GRAIN*PLZ_CHANNELS];
} PlzTempo;

// Find the best continuation across all channels together. Sample the
// comparison every fourth frame but retain single-frame offset precision.
static int plz_match(const PlzTempo *s,const int16_t *src,int limit){
    int best=0;
    int64_t minimum=INT64_MAX;
    for(int shift=0;shift<=limit;shift++){
        int64_t loss=0;
        for(int i=0;i<PLZ_FADE && loss<minimum;i+=4){
            for(int c=0;c<s->channels;c++){
                int64_t delta=(int)s->overlap[i*s->channels+c]-src[(i+shift)*s->channels+c];
                loss+=delta*delta;
            }
        }
        if(loss<minimum){minimum=loss;best=shift;}
        if(!loss)break;
    }
    return best;
}

// Waveform similarity overlap-add. Advance by source frames even when
// searching for a splice. The audio device always receives one full grain.
static int plz_stretch(PlzTempo *s,int available,int rate){
    int ch=s->channels,step=PLZ_HOP*rate/100;
    int consumed=step*4;
    if(consumed>available)consumed=available;
    for(int part=0;part<4;part++){
        int left=available-part*step;
        int16_t *out=s->output+(size_t)part*PLZ_HOP*(size_t)ch;
        if(left<=0){
            memset(out,0,(size_t)PLZ_HOP*(size_t)ch*sizeof(*out));
            s->history=0;
            continue;
        }
        const int16_t *src=s->input+(size_t)part*(size_t)step*(size_t)ch;
        int limit=left-PLZ_HOP-PLZ_FADE;
        if(limit>PLZ_SEARCH)limit=PLZ_SEARCH;
        if(s->history && limit>0 && rate!=100){
            int shift=plz_match(s,src,limit);
            src+=(size_t)shift*(size_t)ch;
            left-=shift;
        }
        int n=left<PLZ_HOP?left:PLZ_HOP;
        const size_t samples=(size_t)n*(size_t)ch;
        memcpy(out,src,samples*sizeof(*out));
        if(n<PLZ_HOP)
            memset(out+samples,0,(size_t)(PLZ_HOP-n)*(size_t)ch*sizeof(*out));
        if(s->history){
            for(int i=0;i<PLZ_FADE && i<n;i++){
                for(int c=0;c<ch;c++){
                    int j=i*ch+c;
                    out[j]=(int16_t)(((PLZ_FADE-i)*s->overlap[j]+i*src[j])/PLZ_FADE);
                }
            }
        }
        s->history=left>=PLZ_HOP+PLZ_FADE && rate!=100;
        if(s->history)
            memcpy(s->overlap,src+(size_t)PLZ_HOP*(size_t)ch,
                   (size_t)PLZ_FADE*(size_t)ch*sizeof(*src));
    }
    return consumed;
}

// Audio thread only. Allow bounded prebuffering for fast playback. Drain
// short final queues even if the demuxer never signals end-of-file.
static int plz_render_audio(PlzTempo *s,int16_t (*queue)[PLZ_GRAIN*PLZ_CHANNELS],
                            int capacity,int read,int count,int ch,int rate,int *released){
    if(!s || !queue || !released)return 0;
    *released=0;
    if(ch<1 || ch>PLZ_CHANNELS || capacity<=0 || read<0 || read>=capacity ||
       count<=0 || count>capacity || rate<50 || rate>700)return 0;
    if(ch!=s->channels){
        s->channels=ch;
        s->cursor=s->history=s->waiting=0;
    }
    int needed=PLZ_GRAIN*rate/100;
    int window=3*(PLZ_HOP*rate/100)+PLZ_HOP+PLZ_FADE+PLZ_SEARCH;
    if(window<needed)window=needed;
    const int64_t queuedFrames=(int64_t)count*PLZ_GRAIN-s->cursor;
    if(queuedFrames<needed && s->waiting++<2)return 0;
    s->waiting=0;
    int frames=0;
    for(int i=0;i<count && frames<window;i++){
        int start=i?0:s->cursor;
        int n=PLZ_GRAIN-start;
        if(n>window-frames)n=window-frames;
        const size_t samples=(size_t)n*(size_t)ch;
        const size_t offset=(size_t)frames*(size_t)ch;
        const int toEnd=capacity-read;
        const int queueIndex=i>=toEnd?i-toEnd:read+i;
        memcpy(s->input+offset,queue[queueIndex]+(size_t)start*(size_t)ch,
               samples*sizeof(int16_t));
        frames+=n;
    }
    int used=plz_stretch(s,frames,rate);
    s->cursor+=used;
    *released=s->cursor/PLZ_GRAIN;
    s->cursor%=PLZ_GRAIN;
    return used;
}
#endif
