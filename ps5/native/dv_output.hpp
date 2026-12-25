// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "dv_output.h"
#include "dv_carrier.hpp"
#include "dv_hdmi.hpp"
#include <atomic>
#ifdef __SSE2__
#include <emmintrin.h>
#endif
#include <cstdlib>
#include <memory>
#include <mutex>
#include <new>
extern "C" {
#include <libavutil/dovi_meta.h>
#include <libavutil/version.h>
#include <libavutil/mem.h>
}

namespace plzdv {
inline bool coefficient(AVRational value,int scale,int16_t &word){
    const int64_t n=int64_t(value.num)*scale;
    if(value.den<=0 || n%value.den || n/value.den<INT16_MIN || n/value.den>INT16_MAX)return false;
    word=int16_t(n/value.den);
    return true;
}

// Read the authored frame metadata, not the later HDR10 shader parameters.
// The pinned 7.1 FFmpeg exposes DM blocks. Older host test headers do not.
inline bool authored(const AVDOVIMetadata *md,StandardDvMetadata& m){
#if LIBAVUTIL_VERSION_MAJOR >= 59
    if(!md || md->num_ext_blocks<1 || md->num_ext_blocks>AV_DOVI_MAX_EXT_BLOCKS ||
       md->ext_block_size<sizeof(AVDOVIDmData))return false;
    auto h=av_dovi_get_header(md);
    auto c=av_dovi_get_color(md);
    if(h->vdr_bit_depth!=12 || h->disable_residual_flag || h->bl_bit_depth!=10 || h->el_bit_depth!=10 ||
       c->signal_bit_depth!=12 || c->signal_full_range_flag!=1 || c->signal_chroma_format ||
       c->signal_color_space || c->signal_eotf!=UINT16_MAX || c->signal_eotf_param0 ||
       c->signal_eotf_param1 || c->signal_eotf_param2)return false;
    for(int i=0;i<3;i++){
        auto off=c->ycc_to_rgb_offset[i];
        if(off.den<=0 || int64_t(off.num)*(i?2:16)!=off.den)return false;
    }
    m={};
    for(int i=0;i<9;i++)
        if(!coefficient(c->ycc_to_rgb_matrix[i],8192,m.opponent_to_rgb_q13[i]) ||
           !coefficient(c->rgb_to_lms_matrix[i],16384,m.rgb_to_lms_q14[i]))return false;
    m.source_min_pq=c->source_min_pq;m.source_max_pq=c->source_max_pq;
    m.source_diagonal=c->source_diagonal;m.scene_refresh=c->scene_refresh_flag;
    bool brightness=false;
    for(int i=0;i<md->num_ext_blocks;i++){
        auto b=av_dovi_get_ext(md,i);
        pleazyng_standard_dv_block block{};
        block.level=b->level;
        auto byte=[&](uint8_t n){block.data[block.length++]=n;};
        auto word=[&](uint16_t n){byte(n>>8);byte(n&255);};
        auto primaries=[&](const AVColorPrimariesDesc& p){
            for(auto xy:{p.prim.r,p.prim.g,p.prim.b,p.wp}){
                int16_t x,y;
                if(!coefficient(xy.x,32767,x) || !coefficient(xy.y,32767,y))return false;
                word(uint16_t(x));word(uint16_t(y));
            }
            return true;
        };
        switch(b->level){
        case 1:
            if(brightness)return false;
            m.level1={b->l1.min_pq,b->l1.max_pq,b->l1.avg_pq};brightness=true;continue;
        case 2:
            m.level2.push_back({b->l2.target_max_pq,b->l2.trim_slope,b->l2.trim_offset,b->l2.trim_power,
                 b->l2.trim_chroma_weight,b->l2.trim_saturation_gain,uint16_t(b->l2.ms_weight)});
            continue;
        case 3:word(b->l3.min_pq_offset);word(b->l3.max_pq_offset);word(b->l3.avg_pq_offset);break;
        case 4:word(b->l4.anchor_pq);word(b->l4.anchor_power);break;
        case 5:
            if(m.active_area)return false;
            m.active_area=std::array<uint16_t,4>{b->l5.left_offset,b->l5.right_offset,
                                               b->l5.top_offset,b->l5.bottom_offset};
            continue;
        case 6:continue; // Static HDR10 compatibility data.
#ifdef PLZ_DOVI_EXT_LENGTH
        case 8:{
            // Preserve explicit zero-valued trims, including all-zero vectors.
            const auto &v=b->l8;
            int n=b->encoded_length;
            if(n!=10 && n!=12 && n!=13 && n!=19 && n!=25)return false;
            byte(v.target_display_index);word(v.trim_slope);word(v.trim_offset);word(v.trim_power);
            word(v.trim_chroma_weight);word(v.trim_saturation_gain);word(v.ms_weight);
            if(n>=12)word(v.target_mid_contrast);
            if(n>=13)word(v.clip_trim);
            if(n>=19)for(auto value:v.saturation_vector_field)byte(value);
            if(n>=25)for(auto value:v.hue_vector_field)byte(value);
            break;
        }
#endif
        case 9:
#ifdef PLZ_DOVI_EXT_LENGTH
            if(b->encoded_length!=(b->l9.source_primary_index==255?17:1))return false;
#endif
            byte(b->l9.source_primary_index);
            if(b->l9.source_primary_index==255 && !primaries(b->l9.source_display_primaries))return false;
            break;
        case 10:
#ifdef PLZ_DOVI_EXT_LENGTH
            if(b->encoded_length!=(b->l10.target_primary_index==255?21:5))return false;
#endif
            byte(b->l10.target_display_index);word(b->l10.target_max_pq);
            word(b->l10.target_min_pq);byte(b->l10.target_primary_index);
            if(b->l10.target_primary_index==255 && !primaries(b->l10.target_display_primaries))return false;
            break;
        case 11:
            if(b->l11.sharpness || b->l11.noise_reduction || b->l11.mpeg_noise_reduction ||
               b->l11.frame_rate_conversion || b->l11.brightness || b->l11.color)return false;
            byte(b->l11.content_type);byte((b->l11.whitepoint<<4)|(b->l11.reference_mode_flag<<3));
            byte(0);byte(0);break;
        case 254:byte(b->l254.dm_mode);byte(b->l254.dm_version_index);break;
        // Stock host FFmpeg 7.1 omits the encoded length of optional L8 fields.
        // Never infer it from zero-valued trims or silently discard a level.
        default:return false;
        }
        m.extended_blocks.push_back(block);
    }
    return brightness;
#else
    (void)md;(void)m;
    return false;
#endif
}

using Buffer=std::unique_ptr<uint32_t,decltype(&std::free)>;
struct Scanout {
    HdmiFrames infoframes;
    Island aviIsland,vendorIsland;
    std::shared_ptr<const uint32_t> raster;
    int width,height;
    int64_t pts;
    uint64_t ticket;
    size_t packets;
};

struct Transport {
private:
    // Completions can outlive the whole playback session.
    inline static std::atomic<uint64_t> serial{0};
    uint64_t ticket=0;
    // A retained raster protects its bytes, while this lock protects the
    // matching metadata state when completion races with seek or retry.
    mutable std::mutex state;
    friend bool verify(const Transport&);
public:
    Transport()=default;
    Transport(const Transport&)=delete;
    Transport& operator=(const Transport&)=delete;
    StandardDvPacketState presented;
    std::optional<StandardDvPacketBatch> pending;
    int64_t pts=INT64_MIN;
    std::shared_ptr<uint32_t> raster;
    int width=0,height=0;
private:
    void discardLocked(){
        raster.reset();pending.reset();pts=INT64_MIN;width=height=0;ticket=0;
    }

    // The pending raster and signalling belong to the same flip. A
    // rejected flip, cancellation or unplug cannot advance metadata IDs.
    std::optional<HdmiFrames> framesLocked(const Sink& sink,unsigned vic)const{
        if(!pending || !raster)return {};
        return signal(sink,vic,width,height);
    }
public:
    void discard(){std::lock_guard<std::mutex> guard(state);discardLocked();}
    void reset(){std::lock_guard<std::mutex> guard(state);discardLocked();presented={};}
    std::optional<HdmiFrames> frames(const Sink& sink,unsigned vic)const{
        std::lock_guard<std::mutex> guard(state);
        return framesLocked(sink,vic);
    }
    // The backend retains this snapshot until it releases the flip.
    // Cancelling the ticket invalidates completion but leaves its pixels alive.
    std::optional<Scanout> scanout(const Sink& sink,unsigned vic)const{
        std::lock_guard<std::mutex> guard(state);
        auto info=framesLocked(sink,vic);
        if(!info)return {};
        return Scanout{*info,encodeIsland(info->avi),encodeIsland(info->vendor),raster,width,height,pts,ticket,pending->count};
    }
    bool complete(uint64_t completed,bool displayed){
        std::lock_guard<std::mutex> guard(state);
        if(!pending || completed!=ticket)return false;
        if(displayed)presented=std::move(pending->next_state);
        discardLocked();
        return true;
    }
    // Input planes are 12-bit reconstruction *before* compatibility quantization.
    // The first plane is full size. Each chroma row maps to two luma rows,
    // with a co-sited horizontal pair and vertically centred chroma.
    int prepare(const StandardDvMetadata& m,const uint16_t *yuv,size_t words,int w,int h,int64_t time){
        std::lock_guard<std::mutex> guard(state);
        discardLocked();
        if(!yuv || time==INT64_MIN || w<2 || w>4096 || h<2 || h>2160 || ((w|h)&1) ||
           words!=size_t(w)*h*3/2)return PLZ_DV_INVALID_FRAME;
        const int rasterHeight=w==3840?2160:w==1920 && h<1080?1080:h;
        const int top=(rasterHeight-h)/2;
        StandardDvMetadata placed;
        const auto *metadata=&m;
        if(rasterHeight!=h){
            auto area=m.active_area.value_or(std::array<uint16_t,4>{});
            if(area[0]+area[1]>=w || area[2]+area[3]>=h)return PLZ_DV_UNSUPPORTED_METADATA;
            area[2]+=top;
            area[3]+=rasterHeight-h-top;
            placed=m;
            placed.active_area=area;
            metadata=&placed;
        }
        auto batch=PrepareStandardDvPackets(*metadata,presented,false,w,rasterHeight);
        if(!batch)return PLZ_DV_UNSUPPORTED_METADATA;
        const size_t pixels=size_t(w)*h;
        Buffer dest(static_cast<uint32_t*>(std::malloc(size_t(w)*rasterHeight*4)),std::free);
        if(!dest)return PLZ_DV_NO_MEMORY;
        // Place full-width cropped pictures without scaling, keeping metadata
        // parity across the black bars and the original 12-bit samples.
        const unsigned black=m.space==StandardDvColorSpace::kIpt?0:256;
        for(int row=0;row<rasterHeight;row++){
            const int y=row-top;
            const size_t first=size_t(row)*w;
            if(y<0 || y>=h){
                for(int x=0;x<w;x++)dest.get()[first+x]=CarrierPixel(*batch,first+x,black,2048);
                continue;
            }
            // Chroma phase stays relative to the decoded picture, even
            // when placement starts on an odd output row.
            auto luma=yuv+size_t(y)*w;
            int neighbor=std::clamp(y/2+(y%2?1:-1),0,h/2-1);
            auto cb=yuv+pixels;
            const auto offset=(y/2)*(w/2),other=neighbor*(w/2);
            int x=0;
#ifdef __SSE2__
            // Keep parity embedding scalar. After the packet prefix each
            // eight-sample chroma pair produces sixteen RGB8 carrier pixels.
            if(first>=batch->count*StandardDvPacketBatch::kPixelsPerPacket){
                __m128i seen=_mm_setzero_si128();
                auto load=[&](const uint16_t *src){
                    auto v=_mm_loadu_si128(reinterpret_cast<const __m128i*>(src));
                    seen=_mm_or_si128(seen,v);
                    return v;
                };
                auto filter=[&](const uint16_t *plane){
                    auto a=load(plane+offset),b=load(plane+other);
                    auto sum=_mm_add_epi16(_mm_mullo_epi16(a,_mm_set1_epi16(3)),b);
                    return _mm_srli_epi16(_mm_add_epi16(sum,_mm_set1_epi16(2)),2);
                };
                auto store=[&](int col,__m128i c){
                    auto v=load(luma+col);
                    auto mask=_mm_set1_epi16(15);
                    auto low=_mm_or_si128(_mm_and_si128(v,mask),_mm_slli_epi16(_mm_and_si128(c,mask),4));
                    auto gy=_mm_or_si128(low,_mm_slli_epi16(_mm_srli_epi16(v,4),8));
                    auto red=_mm_srli_epi16(c,4);
                    auto out=reinterpret_cast<__m128i*>(dest.get()+first+col);
                    _mm_storeu_si128(out,_mm_unpacklo_epi16(gy,red));
                    _mm_storeu_si128(out+1,_mm_unpackhi_epi16(gy,red));
                };
                for(;x+16<=w;x+=16){
                    auto u=filter(cb+x/2),v=filter(cb+pixels/4+x/2);
                    store(x,_mm_unpacklo_epi16(u,v));
                    store(x+8,_mm_unpackhi_epi16(u,v));
                }
                if(_mm_movemask_epi8(_mm_cmpeq_epi16(_mm_srli_epi16(seen,12),_mm_setzero_si128()))!=65535)
                    return PLZ_DV_INVALID_FRAME;
            }
#endif
            for(;x<w;x++){
                auto plane=cb+(x%2)*(pixels/4);
                unsigned hi=plane[offset+x/2],lo=plane[other+x/2],value=luma[x];
                if((hi|lo|value)>4095)return PLZ_DV_INVALID_FRAME;
                const size_t i=first+x;
                dest.get()[i]=CarrierPixel(*batch,i,value,(3*hi+lo+2)/4);
            }
        }
        std::shared_ptr<uint32_t> owned;
        try {
            owned=std::move(dest);
        } catch(const std::bad_alloc&) {
            return PLZ_DV_NO_MEMORY;
        }
        // A repeated PTS after seek or retry must not alias an old flip.
        do {ticket=serial.fetch_add(1,std::memory_order_relaxed)+1;} while(!ticket);
        width=w;height=rasterHeight;pts=time;raster=std::move(owned);pending=std::move(batch);
        return PLZ_DV_PACKED;
    }
};
} // namespace plzdv

// A decoder thread owns each request. Report a completed raster only after
// extracting and comparing all three repetitions of every metadata bit.
// A packed raster is never sent to a generic RGB or HDR10 framebuffer.
namespace plzdv {
static std::atomic<uint64_t> report{PLZ_DV_IDLE};
inline bool verify(const Transport& tx){
    std::lock_guard<std::mutex> guard(tx.state);
    if(!tx.raster || !tx.pending || !tx.pending->count)return false;
    for(size_t n=0;n<tx.pending->count;n++){
        const auto &packet=tx.pending->packets[n];
        for(unsigned j=0;j<StandardDvPacketBatch::kPixelsPerPacket;j++){
            unsigned word=tx.raster.get()[n*StandardDvPacketBatch::kPixelsPerPacket+j];
            unsigned y=((word>>4)&0xff0)|(word&15),chroma=((word>>12)&0xff0)|((word>>4)&15);
            unsigned bit=j%(8*packet.size());
            if(unsigned(__builtin_parity(y^chroma))!=((packet[bit/8]>>(7-bit%8))&1u))return false;
        }
    }
    return true;
}
// One embedded output session. Decode can run ahead of presentation. Keep
// raw 12-bit pictures until the presenter picks an exact timestamp, so
// skipped frames never enter the metadata history. The renderer must use
// the compatibility picture if acquire() returns empty. All callbacks
// retain the session and a Scanout by value through the hardware fence.
class Stream {
    struct Picture {
        StandardDvMetadata metadata;
        std::shared_ptr<const uint16_t> pixels;
        int width,height;
        int64_t pts;
    };
    std::mutex lock;
    Transport tx;
    std::array<Picture,3> queue{};
    unsigned count=0;
    uint64_t generation=1;
    bool pending=false;
    unsigned timing=0;
    std::vector<uint8_t> display;
    int64_t presentedPts=INT64_MIN;
    int64_t pendingPts=INT64_MIN;
    void clear(){
        queue={};count=0;pending=false;timing=0;tx.reset();
        display.clear();presentedPts=pendingPts=INT64_MIN;
        if(!++generation)++generation;
    }
public:
    uint64_t epoch(){
        std::lock_guard<std::mutex> guard(lock);
        return generation;
    }
    void reset(){
        std::lock_guard<std::mutex> guard(lock);
        clear();
    }
    bool enqueue(uint64_t id,StandardDvMetadata m,std::shared_ptr<const uint16_t> pixels,
                 size_t words,int w,int h,int64_t pts){
        std::lock_guard<std::mutex> guard(lock);
        if(id!=generation || !pixels || pts==INT64_MIN || (w!=1920 && w!=3840) ||
           words!=size_t(w)*h*3/2 || h<2 || h%2 || h>(w==1920?1080:2160))return false;
        if(pts<=presentedPts || pts<=pendingPts || (count && pts<=queue[count-1].pts))return false;
        if(count==queue.size())return false;
        queue[count++]={std::move(m),std::move(pixels),w,h,pts};
        return true;
    }
    std::optional<Scanout> acquire(uint64_t id,int64_t pts,const Sink& live,unsigned vic){
        std::lock_guard<std::mutex> guard(lock);
        if(id!=generation)return {};
        // Check for replacement before the in-flight guard. A late
        // completion from the old link must never advance the new one.
        if(!live.allows(vic) || (timing && (timing!=vic || display!=live.edid))){
            clear();return {};
        }
        if(pending)return {};
        while(count && queue[0].pts<=pts){
            auto pic=std::move(queue[0]);
            --count;
            for(unsigned i=0;i<count;i++)queue[i]=std::move(queue[i+1]);
            if(pic.pts!=pts)continue;
            if(!signal(live,vic,pic.width,pic.width==3840?2160:1080))return {};
            if(tx.prepare(pic.metadata,pic.pixels.get(),size_t(pic.width)*pic.height*3/2,
                          pic.width,pic.height,pts)!=PLZ_DV_PACKED)return {};
            if(!verify(tx)){tx.discard();return {};}
            auto frame=tx.scanout(live,vic);
            if(!frame){tx.discard();return {};}
            if(!timing)display=live.edid;
            pending=true;pendingPts=pts;timing=vic;
            return frame;
        }
        return {};
    }
    bool complete(uint64_t ticket,bool displayed){
        std::lock_guard<std::mutex> guard(lock);
        if(!pending || !tx.complete(ticket,displayed))return false;
        if(displayed)presentedPts=pendingPts;
        pendingPts=INT64_MIN;pending=false;
        return true;
    }
};

}
struct plz_dv_stream : plzdv::Stream {};
extern "C" uint64_t pleazyng_dv_epoch(plz_dv_stream *stream){
    return stream->epoch();
}
extern "C" void pleazyng_dv_flush(plz_dv_stream *stream){
    stream->reset();
}
extern "C" int pleazyng_dv_queue(plz_dv_stream *stream,uint64_t epoch,const void *raw,
                                  uint16_t *yuv,size_t words,int w,int h,int64_t pts){
    try {
        std::shared_ptr<const uint16_t> pixels(yuv,av_free);
        plzdv::StandardDvMetadata m;
        if(!stream || !pixels || !raw || !plzdv::authored(static_cast<const AVDOVIMetadata*>(raw),m))return 0;
        return stream->enqueue(epoch,std::move(m),std::move(pixels),words,w,h,pts);
    } catch(const std::bad_alloc&){return 0;}
}
namespace plzdv {
static std::mutex probeLock;
static Sink probeSink;
static uint64_t probeSerial,awaitingFlip;
static int64_t probeTime;
static bool observed;
static std::atomic<const plz_tile_row*> tileMap{nullptr};
static std::atomic<int> tiled{0};

void requestProbe(const Sink& connected){
    std::lock_guard<std::mutex> guard(probeLock);
    if(report.load()==PLZ_DV_PROCESSING)return;
    awaitingFlip=0;
    observed=false;
    tiled.store(0);
    probeSink=connected;
    report.store(PLZ_DV_ARMED);
}
}
extern "C" void pleazyng_dv_set_tilemap(const plz_tile_row *map){
    plzdv::tileMap.store(plz_tile_map_valid(map)?map:nullptr);
}
extern "C" int pleazyng_dv_tiled(){return plzdv::tiled.load();}
extern "C" void pleazyng_dv_request(){plzdv::requestProbe({});}
extern "C" int pleazyng_dv_claim(){
    if(plzdv::report.load()!=PLZ_DV_ARMED)return 0;
    std::lock_guard<std::mutex> guard(plzdv::probeLock);
    uint64_t armed=PLZ_DV_ARMED;
    return plzdv::report.compare_exchange_strong(armed,PLZ_DV_PROCESSING);
}
extern "C" plz_dv_report pleazyng_dv_status(){
    auto value=plzdv::report.load();
    return {int(value&255),int((value>>8)&65535),int((value>>24)&65535),int((value>>40)&255),int((value>>48)&255)};
}
extern "C" void pleazyng_dv_observe_flip(uint64_t token,int64_t pts){
    using namespace plzdv;
    std::lock_guard<std::mutex> guard(probeLock);
    if(token && token==awaitingFlip && pts==probeTime){
        observed=true;
        awaitingFlip=0;
    }
}
extern "C" void pleazyng_dv_revoke(uint64_t token){
    using namespace plzdv;
    std::lock_guard<std::mutex> guard(probeLock);
    if(token==awaitingFlip)awaitingFlip=0;
}
extern "C" int pleazyng_dv_observed(){
    std::lock_guard<std::mutex> guard(plzdv::probeLock);
    return plzdv::observed;
}
extern "C" uint64_t pleazyng_dv_finish(const void *raw,const uint16_t *yuv,int w,int h,int64_t time){
    using namespace plzdv;
    StandardDvMetadata m;
    if(!raw){report.store(PLZ_DV_NO_PAIR);return 0;}
    if(!yuv){report.store(PLZ_DV_NO_MEMORY);return 0;}
    try {
        if(!authored(static_cast<const AVDOVIMetadata*>(raw),m)){report.store(PLZ_DV_UNSUPPORTED_METADATA);return 0;}
        Sink connected;
        {
            std::lock_guard<std::mutex> guard(probeLock);
            connected=probeSink;
        }
        // Inspect a compatible candidate from the live EDID. The current
        // timing is unknown. Never submit the probe or mark it displayed.
        for(unsigned vic:{93,94,95,96,97,32,33,34,31,16}){
            if(!signal(connected,vic,w,w==3840?2160:1080))continue;
            Stream probe;
            // The caller keeps its allocation through this synchronous test.
            std::shared_ptr<const uint16_t> borrowed(std::shared_ptr<const uint16_t>{},yuv);
            if(!probe.enqueue(probe.epoch(),m,borrowed,size_t(w)*h*3/2,w,h,time))break;
            auto frame=probe.acquire(probe.epoch(),time,connected,vic);
            if(!frame)break; // Use the carrier path for a specific error code.
            // Exercise actual VideoOut byte layout in isolated memory.
            // The ordinary SDR/HDR swap chain never receives this data.
            if(auto map=tileMap.load()){
                size_t words=plz_tiled_words(frame->width,frame->height);
                Buffer dest(static_cast<uint32_t*>(std::calloc(words,sizeof(uint32_t))),std::free);
                if(!dest){report.store(PLZ_DV_NO_MEMORY);return 0;}
                if(!plz_tile_carrier(map,frame->raster.get(),frame->width,frame->height,dest.get(),words) ||
                   !plz_verify_tiles(map,frame->raster.get(),frame->width,frame->height,dest.get(),words)){
                    report.store(PLZ_DV_INVALID_FRAME);return 0;
                }
                tiled.store(1);
            }
            probe.complete(frame->ticket,false);
            std::lock_guard<std::mutex> guard(probeLock);
            if(!++probeSerial)++probeSerial;
            awaitingFlip=probeSerial;probeTime=time;
            report.store(PLZ_DV_PACKED|(uint64_t(frame->width)<<8)|(uint64_t(frame->height)<<24)|
                         (uint64_t(frame->packets)<<40)|(uint64_t(vic)<<48));
            return awaitingFlip;
        }
        Transport tx;
        int state=tx.prepare(m,yuv,size_t(w)*h*3/2,w,h,time);
        if(state!=PLZ_DV_PACKED){report.store(state);return 0;}
        if(!verify(tx)){report.store(PLZ_DV_INVALID_FRAME);return 0;}
        report.store(PLZ_DV_PACKED|(uint64_t(tx.width)<<8)|(uint64_t(tx.height)<<24)|(uint64_t(tx.pending->count)<<40));
    } catch(const std::bad_alloc&){report.store(PLZ_DV_NO_MEMORY);}
    return 0;
}
