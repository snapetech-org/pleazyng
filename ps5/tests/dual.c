// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/dual.hpp"
#include "../native/fel.hpp"
static int enabled;
static int pleazyng_fel_enabled(void){return enabled;}
#include "../native/pane_demux.h"
#include <assert.h>
#include <stdio.h>
static AVPacket *packet(int64_t pts,const uint8_t *data,int n){
    AVPacket *p=av_packet_alloc();
    assert(p && !av_new_packet(p,n));
    memcpy(p->data,data,n);p->pts=pts;return p;
}
int main(int argc,char **argv){
    assert(argc==2);
    AVFormatContext *ctx=NULL;
    assert(avformat_open_input(&ctx,argv[1],NULL,NULL)>=0 && ctx->nb_streams==2);
    AVCodecParameters *ec=ctx->streams[1]->codecpar;
    assert(plz_find_el(ctx,0,0)==-1);
    AVPacketSideData *sd=av_packet_side_data_new(&ec->coded_side_data,&ec->nb_coded_side_data,
        AV_PKT_DATA_DOVI_CONF,sizeof(AVDOVIDecoderConfigurationRecord),0);
    assert(sd);
    AVDOVIDecoderConfigurationRecord *dv=(void*)sd->data;
    *dv=(AVDOVIDecoderConfigurationRecord){.dv_profile=7,.dv_version_major=1,.el_present_flag=1,.rpu_present_flag=1};
    // An incomplete base record must not be replaced as though absent.
    AVCodecParameters *base=ctx->streams[0]->codecpar;
    AVPacketSideData *shortRecord=av_packet_side_data_new(&base->coded_side_data,&base->nb_coded_side_data,
        AV_PKT_DATA_DOVI_CONF,1,0);
    assert(shortRecord);
    assert(plz_find_el(ctx,0,1)<0 && shortRecord->size==1);
    av_packet_side_data_remove(base->coded_side_data,&base->nb_coded_side_data,AV_PKT_DATA_DOVI_CONF);
    dv->dv_bl_signal_compatibility_id=4;
    assert(plz_find_el(ctx,0,1)<0 && !plz_dv_config(base));
    dv->dv_bl_signal_compatibility_id=0;
    dv->bl_present_flag=1;assert(plz_find_el(ctx,0,1)==-1);dv->bl_present_flag=0;
    assert(plz_find_el(ctx,0,1)==1 && plz_dv_config(ctx->streams[0]->codecpar)->bl_present_flag);
    AVDOVIDecoderConfigurationRecord *bc=(void*)plz_dv_config(ctx->streams[0]->codecpar);
    bc->el_present_flag=bc->rpu_present_flag=0;
    bc->dv_level=9;
    bc->dv_bl_signal_compatibility_id=dv->dv_bl_signal_compatibility_id=4;
    assert(plz_find_el(ctx,0,1)<0 && !bc->el_present_flag);
    bc->dv_bl_signal_compatibility_id=0;
    dv->dv_bl_signal_compatibility_id=6;
    assert(plz_find_el(ctx,0,0)==1 && !bc->el_present_flag && !bc->rpu_present_flag);
    assert(plz_find_el(ctx,0,1)==1 && bc->el_present_flag && bc->rpu_present_flag);
    assert(bc->dv_level==9 && bc->dv_bl_signal_compatibility_id==6);
    dv->dv_bl_signal_compatibility_id=4;
    assert(plz_find_el(ctx,0,1)<0 && bc->dv_bl_signal_compatibility_id==6);
    dv->dv_bl_signal_compatibility_id=6;
    int w=ec->width,h=ec->height;
    ec->width=ctx->streams[0]->codecpar->width;
    ec->height=ctx->streams[0]->codecpar->height;
    assert(plz_find_el(ctx,0,0)==1);
    ec->height=h;assert(plz_find_el(ctx,0,0)==-1);
    ec->width=w;
    plz_dual d;
    plz_dual_begin(&d,ctx,0,0);assert(d.enhance<0);
    plz_dual_begin(&d,ctx,0,1);assert(d.enhance==1 && d.prefix==4);
    plz_dual_reset(&d,1);
    bc->rpu_present_flag=bc->el_present_flag=0;
    assert(!pleazyng_pane_tracks(ctx,0) && !bc->el_present_flag);
    enabled=1;
    plz_dual *tracks=pleazyng_pane_tracks(ctx,0);
    assert(tracks && tracks->enhance==1 && bc->el_present_flag && bc->rpu_present_flag);
    AVPacket *p=av_packet_alloc();
    assert(p && !pleazyng_pane_read(tracks,ctx,p) && !p->stream_index);
    AVPacket *nested=plz_el_packet(p->data,p->size,4);
    assert(nested && nested->size>50);av_packet_free(&nested);
    av_packet_unref(p);
    assert(pleazyng_pane_read(tracks,ctx,p)==AVERROR_EOF);
    pleazyng_pane_flush(tracks,0);
    assert(!tracks->eof && !tracks->nb && !tracks->ne && tracks->enhance==1);
    pleazyng_pane_flush(tracks,1);
    avformat_close_input(&ctx);
    // Earlier BL must go out first even if its partner never arrives.
    const uint8_t bl[]={0,0,1,2,1,128};
    const uint8_t el[]={0,0,0,1,2,1,128,0,0,1,124,1,128};
    d=(plz_dual){.nb=2,.ne=1,.bt={1,90000},.et={1,1000},.bytes=2*sizeof(bl)+sizeof(el)};
    d.bl[0]=packet(45000,bl,sizeof(bl));d.bl[1]=packet(90000,bl,sizeof(bl));
    d.el[0]=packet(1000,el,sizeof(el));
    assert(!plz_pop_base(&d,p,0));
    assert(plz_pop_base(&d,p,1) && p->size==sizeof(bl) && p->pts==45000);av_packet_unref(p);
    assert(plz_pop_base(&d,p,0) && p->size>sizeof(bl) && p->pts==90000 && !d.bytes);av_packet_unref(p);
    // Never promote a decode-only EL to visible output. When the base
    // is also preroll, preserve the pair for decoder reference state.
    for(int preroll=0;preroll<=1;preroll++){
        d.nb=d.ne=1;
        d.bytes=sizeof(bl)+sizeof(el);
        d.bl[0]=packet(90000,bl,sizeof(bl));
        d.el[0]=packet(1000,el,sizeof(el));
        d.el[0]->flags=AV_PKT_FLAG_DISCARD;
        if(preroll)d.bl[0]->flags=AV_PKT_FLAG_DISCARD;
        assert(plz_pop_base(&d,p,0) && !d.bytes && !d.ne && !d.nb);
        assert(preroll ? p->size>sizeof(bl) : p->size==sizeof(bl));
        assert(!!(p->flags&AV_PKT_FLAG_DISCARD)==preroll);
        assert(!memcmp(p->data,bl,sizeof(bl)));
        av_packet_unref(p);
    }
    for(int duplicate_base=0;duplicate_base<2;duplicate_base++){
        d.nb=1+duplicate_base;d.ne=3-duplicate_base;
        d.bytes=d.nb*sizeof(bl)+d.ne*sizeof(el);
        for(int i=0;i<d.nb;i++)d.bl[i]=packet(90000,bl,sizeof(bl));
        for(int i=0;i<d.ne;i++)d.el[i]=packet(i==1?2000:1000,el,sizeof(el));
        assert(plz_pop_base(&d,p,0) && p->size==sizeof(bl));
        av_packet_unref(p);
        assert(d.ne==1 && d.el[0]->pts==2000 && d.nb==duplicate_base);
        assert(d.bytes==sizeof(el)+duplicate_base*sizeof(bl));
        plz_dual_reset(&d,0);
    }
    d.ne=1;d.el[0]=packet(0,el,sizeof(el)-1);
    assert(!plz_pack_el(d.el[0],0,NULL));
    plz_dual_reset(&d,0);assert(!d.ne && !d.nb && !d.bytes);
    av_packet_free(&p);
    puts("Profile 7 pairing, layer extraction, base fallback and flush passed");
}
