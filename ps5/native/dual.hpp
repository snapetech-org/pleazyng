// SPDX-License-Identifier: GPL-3.0-or-later
// Demux adapter for explicitly tagged, separate Profile 7 enhancement tracks.
// Return the original base packet untouched whenever a pair cannot be proven.
#pragma once
#include <libavformat/avformat.h>
#include <libavcodec/bsf.h>
#include <libavutil/dovi_meta.h>
#include <libavutil/mathematics.h>
#include <string.h>

static const AVDOVIDecoderConfigurationRecord *plz_dv_config(const AVCodecParameters *p){
    const AVPacketSideData *sd=av_packet_side_data_get(p->coded_side_data,
        p->nb_coded_side_data,AV_PKT_DATA_DOVI_CONF);
    return sd && sd->data && sd->size>=sizeof(AVDOVIDecoderConfigurationRecord)?(const void*)sd->data:NULL;
}

// Older split tracks may omit the compatibility ID. An explicit ID must
// describe the Profile 7 HDR10 base, even when both tracks agree.
static int plz_split_p7(const AVDOVIDecoderConfigurationRecord *r){
    return r && r->dv_profile==7 &&
           (!r->dv_bl_signal_compatibility_id || r->dv_bl_signal_compatibility_id==6);
}

// Do not guess from resolution alone. Alternate encodes and adaptive
// playlists often contain several HEVC renditions of the same material.
static int plz_find_el(AVFormatContext *fmt,int video,int attach){
    if(!fmt || video<0 || (unsigned)video>=fmt->nb_streams || fmt->nb_programs>1)return -1;
    AVCodecParameters *bl=fmt->streams[video]->codecpar;
    if(bl->codec_id!=AV_CODEC_ID_HEVC || bl->width<2 || bl->height<2 ||
       ((bl->width|bl->height)&1) || bl->width>4096 || bl->height>2160)return -1;
    const AVDOVIDecoderConfigurationRecord *bc=plz_dv_config(bl);
    if(!bc && av_packet_side_data_get(bl->coded_side_data,bl->nb_coded_side_data,AV_PKT_DATA_DOVI_CONF))return -1;
    if(bc && (!plz_split_p7(bc) || !bc->bl_present_flag))return -1;
    int index=-1;
    for(unsigned i=0;i<fmt->nb_streams;i++){
        AVStream *st=fmt->streams[i];
        if((int)i==video || st->disposition&AV_DISPOSITION_ATTACHED_PIC)continue;
        const AVCodecParameters *p=st->codecpar;
        if(p->codec_id!=AV_CODEC_ID_HEVC)continue;
        const AVDOVIDecoderConfigurationRecord *ec=plz_dv_config(p);
        if(index!=-1 || !plz_split_p7(ec) || !ec->el_present_flag ||
           ec->bl_present_flag || !ec->rpu_present_flag ||
           ((p->width|p->height)&1))return -1;
        int full=p->width==bl->width && p->height==bl->height;
        int half=p->width==bl->width/2 && p->height==bl->height/2;
        if(!full && !half)return -1;
        index=(int)i;
    }
    if(index<0)return -1;
    // The decoder sees a single, joined packet stream. A base-only dvcC
    // may already exist, in which case preserve its level and compatibility.
    if(attach){
        const AVDOVIDecoderConfigurationRecord *ec=plz_dv_config(fmt->streams[index]->codecpar);
        AVDOVIDecoderConfigurationRecord joined=bc?*bc:*ec;
        joined.bl_present_flag=joined.el_present_flag=joined.rpu_present_flag=1;
        if(!joined.dv_bl_signal_compatibility_id)
            joined.dv_bl_signal_compatibility_id=ec->dv_bl_signal_compatibility_id;
        if(bc){
            memcpy((void*)bc,&joined,sizeof(joined));
            return index;
        }
        AVPacketSideData *sd=av_packet_side_data_new(&bl->coded_side_data,&bl->nb_coded_side_data,
            AV_PKT_DATA_DOVI_CONF,sizeof(AVDOVIDecoderConfigurationRecord),0);
        if(!sd)return -1;
        memcpy(sd->data,&joined,sizeof(joined));
    }
    return index;
}

enum {PLZ_PENDING=12, PLZ_WINDOW_BYTES=32<<20};
typedef struct {
    AVPacket *bl[PLZ_PENDING],*el[PLZ_PENDING];
    int base,enhance,nb,ne,prefix,eof;
    int64_t bytes;
    AVBSFContext *bsf;
    AVRational bt,et;
} plz_dual;

static void plz_dual_reset(plz_dual *d,int close){
    for(int i=0;i<d->nb;i++)av_packet_free(&d->bl[i]);
    for(int i=0;i<d->ne;i++)av_packet_free(&d->el[i]);
    d->nb=d->ne=d->bytes=d->eof=0;
    if(close){av_bsf_free(&d->bsf);d->enhance=-1;}
    else if(d->bsf)av_bsf_flush(d->bsf);
}
static void plz_dual_begin(plz_dual *d,AVFormatContext *fmt,int base,int enabled){
    *d=(plz_dual){.base=base,.enhance=-1};
    int e=enabled?plz_find_el(fmt,base,0):-1;
    if(e<0)return;
    AVStream *b=fmt->streams[base],*s=fmt->streams[e];
    if(!plz_dv_config(b->codecpar) || b->time_base.den<=0 || s->time_base.den<=0 ||
       b->time_base.num<=0 || s->time_base.num<=0)return;
    d->bt=b->time_base;d->et=s->time_base;
    const AVCodecParameters *bp=b->codecpar;
    if(bp->extradata && bp->extradata_size>=23 && bp->extradata[0]==1)
        d->prefix=1+(bp->extradata[21]&3);
    const AVBitStreamFilter *filter=av_bsf_get_by_name("hevc_mp4toannexb");
    if(!filter || av_bsf_alloc(filter,&d->bsf)<0)return;
    d->bsf->time_base_in=d->et;
    if(avcodec_parameters_copy(d->bsf->par_in,s->codecpar)<0 || av_bsf_init(d->bsf)<0){
        plz_dual_reset(d,1);return;
    }
    d->enhance=e;
}
static int plz_find_code(const uint8_t *p,int n,int pos){
    for(int i=pos;i<=n-3;i++)if(!p[i] && !p[i+1] && p[i+2]==1)return i;
    return n;
}
// Keep type 62 metadata in the outer stream. Wrap each ordinary enhancement
// NAL in type 63 for the existing native and software decode paths.
static int plz_pack_el(const AVPacket *el,int prefix,uint8_t *out){
    if(!el->data || el->size<5 || el->size>PLZ_WINDOW_BYTES || prefix<0 || prefix>4)return 0;
    int total=0,n=el->size,off=plz_find_code(el->data,n,0),hasRpu=0,hasSlice=0;
    while(off<n){
        int begin=off+3;
        off=plz_find_code(el->data,n,begin);
        int end=off;
        while(end>begin && !el->data[end-1])end--;
        const uint8_t *p=el->data+begin;
        if(end-begin<3 || (p[0]&128) || !(p[1]&7))return 0;
        int type=p[0]>>1,wrap=type!=62 && type!=63,len=end-begin+2*wrap;
        if(type==62 && ++hasRpu>1)return 0;
        if(type==63 && (end-begin<5 || (p[2]&128) || !(p[3]&7)))return 0;
        if(type<=31 || (type==63 && end-begin>=5 && (p[2]>>1)<=31))hasSlice=1;
        if((prefix && prefix<4 && len>=(1<<(prefix*8))) || total>PLZ_WINDOW_BYTES-len-4)return 0;
        if(out){
            if(prefix)for(int j=0;j<prefix;j++)out[total+j]=(uint8_t)(len>>(8*(prefix-j-1)));
            else memcpy(out+total,"\0\0\0\1",4);
            uint8_t *dst=out+total+(prefix?prefix:4);
            if(wrap){*dst++=126;*dst++=1;}
            memcpy(dst,p,end-begin);
        }
        total+=len+(prefix?prefix:4);
    }
    return hasRpu && hasSlice?total:0;
}
static AVPacket *plz_take_packet(plz_dual *d,AVPacket **q,int *n,int i){
    AVPacket *p=q[i];d->bytes-=p->size;
    memmove(q+i,q+i+1,(size_t)(--*n-i)*sizeof(*q));
    return p;
}
static int plz_pop_base(plz_dual *d,AVPacket *out,int force){
    if(!d->nb)return 0;
    AVPacket *base=d->bl[0],*el=NULL;
    int matches=0;
    if(base->pts!=AV_NOPTS_VALUE)for(int i=d->ne-1;i>=0;i--){
        int64_t pts=d->el[i]->pts;
        if(pts==AV_NOPTS_VALUE || av_compare_ts(base->pts,d->bt,pts,d->et)!=0)continue;
        AVPacket *match=plz_take_packet(d,d->el,&d->ne,i);
        if(!matches++)el=match;
        else av_packet_free(&match);
    }
    if(!el && !force && base->pts!=AV_NOPTS_VALUE && d->nb<PLZ_PENDING && d->bytes<PLZ_WINDOW_BYTES)return 0;
    // A duplicate PTS on either side makes pairing ambiguous. Preserve
    // every base packet in decode order and discard only the ambiguous EL.
    if(el)for(int i=1;i<d->nb;i++)if(d->bl[i]->pts==base->pts)matches++;
    base=plz_take_packet(d,d->bl,&d->nb,0);
    if(matches==1){
        // The joined packet carries only the base flags. Do not strip
        // a discard marker from a decode-only enhancement picture.
        int visibleMismatch=(el->flags&AV_PKT_FLAG_DISCARD) && !(base->flags&AV_PKT_FLAG_DISCARD);
        if(!visibleMismatch && !((el->flags|base->flags)&AV_PKT_FLAG_CORRUPT)){
            int size=plz_pack_el(el,d->prefix,NULL),old=base->size;
            if(size && old>0 && old<=PLZ_WINDOW_BYTES-size && av_grow_packet(base,size)>=0)
                plz_pack_el(el,d->prefix,base->data+old);
        }
    }
    av_packet_free(&el);
    av_packet_move_ref(out,base);av_packet_free(&base);
    return 1;
}
static int plz_dual_read(plz_dual *d,AVFormatContext *fmt,AVPacket *pkt){
    if(d->enhance<0)return av_read_frame(fmt,pkt);
    for(;;){
        if(plz_pop_base(d,pkt,d->eof))return 0;
        if(d->eof)return AVERROR_EOF;
        int rc=av_read_frame(fmt,pkt);
        if(rc==AVERROR_EOF){d->eof=1;continue;}
        if(rc<0)return rc;
        if(pkt->stream_index!=d->base && pkt->stream_index!=d->enhance)return 0;
        if(pkt->stream_index==d->base){
            AVPacket *p=av_packet_alloc();
            if(!p){plz_dual_reset(d,1);return 0;}
            av_packet_move_ref(p,pkt);d->bl[d->nb++]=p;
            d->bytes+=p->size;
        }else{
            if(pkt->size>PLZ_WINDOW_BYTES || av_bsf_send_packet(d->bsf,pkt)<0){av_packet_unref(pkt);continue;}
            while(av_bsf_receive_packet(d->bsf,pkt)==0){
                if(pkt->size<=PLZ_WINDOW_BYTES && pkt->pts!=AV_NOPTS_VALUE){
                    while(d->ne && (d->ne==PLZ_PENDING || d->bytes>PLZ_WINDOW_BYTES-pkt->size)){
                        AVPacket *stale=plz_take_packet(d,d->el,&d->ne,0);av_packet_free(&stale);
                    }
                    AVPacket *p=av_packet_alloc();
                    if(p){av_packet_move_ref(p,pkt);d->el[d->ne++]=p;d->bytes+=p->size;}
                }
                av_packet_unref(pkt);
            }
        }
    }
}
