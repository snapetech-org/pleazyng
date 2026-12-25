// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/dv_output.hpp"
#include <cassert>
#include <thread>
#include "edid.hpp"
#include <cstdio>
#ifdef PLZ_COMPARE_LINUX
#include "../../linux/runner/mpv/standard_dv_carrier.h"
#endif

int main(){
    using namespace plzdv;
    StandardDvMetadata m;
    m.opponent_to_rgb_q13={9574,0,13802,9574,-1540,-5348,9574,17610,0};
    m.rgb_to_lms_q14={7222,8771,390,2654,12430,1300,0,422,15962};
    m.source_min_pq=16;m.source_max_pq=3079;m.source_diagonal=42;
    m.level1={50,2999,1200};
    m.active_area=std::array<uint16_t,4>{0,0,12,12};
    m.level2={{3079,2010,2012,2120,2000,2022,UINT16_MAX},{2099,2030,2020,2080,2040,1980,5}};
    constexpr int w=3840,h=2160,pixels=w*h;
    std::vector<uint16_t> yuv(pixels*3/2);
    for(size_t i=0;i<yuv.size();i++)yuv[i]=(i*47+i/659+23)%4096;
    Transport tx;
    auto pack=[&]{return tx.prepare(m,yuv.data(),yuv.size(),w,h,4294967298LL);};
    assert(pack()==PLZ_DV_PACKED && tx.pending->count==2 && verify(tx));
    assert(tx.pts==4294967298LL && tx.width==w && tx.height==h);
    for(int i=0;i<pixels;i++){
        auto value=tx.raster.get()[i];
        assert(((value>>4&0xff0)|(value&15))==yuv[i]);
    }
#ifdef PLZ_COMPARE_LINUX
    mpv::StandardDvMetadata ref;
    ref.opponent_to_rgb_q13=m.opponent_to_rgb_q13;ref.rgb_to_lms_q14=m.rgb_to_lms_q14;
    ref.source_min_pq=m.source_min_pq;ref.source_max_pq=m.source_max_pq;ref.source_diagonal=m.source_diagonal;
    ref.level1=m.level1;ref.level2=m.level2;ref.active_area=m.active_area;
    auto batch=mpv::PrepareStandardDvPackets(ref,{},true,w,h);
    assert(batch && batch->packets==tx.pending->packets);
    std::vector<uint32_t> prior(pixels);
    std::vector<uint16_t> chroma(pixels*2);
    for(int c=0;c<2;c++)for(int y=0;y<h;y++)for(int x=0;x<w;x++){
        auto in=yuv.data()+pixels+c*(pixels/4)+x/2;
        int row=std::clamp(y/2+((y&1)?1:-1),0,h/2-1);
        chroma[c*pixels+y*w+x]=(3*in[(y/2)*(w/2)]+in[row*(w/2)]+2)/4;
    }
    std::array<mpv::StandardDvPlane,3> planes={{{yuv.data(),w,pixels},{chroma.data(),w,pixels},{chroma.data()+pixels,w,pixels}}};
    assert(mpv::PackStandardDvCarrier(planes,w,h,*batch,prior.data(),w,pixels));
    assert(std::equal(prior.begin(),prior.end(),tx.raster.get()));
    puts("Linux and PS5 carriers match for every packed 4K pixel");
#endif
    // Unaligned row starts, a partial vector and a metadata boundary
    // within a row. Compare both chroma phases against scalar packing.
    {
        constexpr int width=318,height=180,area=width*height;
        Transport small;
        auto prepare=[&]{return small.prepare(m,yuv.data(),area*3/2,width,height,0);};
        assert(prepare()==PLZ_DV_PACKED && verify(small));
        for(int y=0;y<height;y++)for(int x=0;x<width;x++){
            int i=y*width+x;
            int other=std::clamp(y/2+(y%2?1:-1),0,height/2-1);
            auto plane=yuv.data()+area+(x%2)*(area/4)+x/2;
            unsigned c=(3*plane[(y/2)*(width/2)]+plane[other*(width/2)]+2)/4;
            assert(small.raster.get()[i]==CarrierPixel(*small.pending,i,yuv[i],c));
        }
        for(int index:{area-width+3,area-1,area+area/4-width/2,area*3/2-16}){
            auto old=yuv[index];
            yuv[index]=UINT16_MAX;
            assert(prepare()==PLZ_DV_INVALID_FRAME && !small.pending && !small.raster);
            yuv[index]=old;
        }
    }
    auto edid=fixture::standard();
    auto read=[&]{return parseEdid(edid.data(),edid.size());};
    {
        constexpr int cropped=1606;
        constexpr int pad=(h-cropped)/2;
        std::vector<uint16_t> picture(w*cropped*3/2, 2048);
        std::fill_n(picture.begin(), w*cropped, 1400);
        // Different first chroma rows expose phase errors for odd padding.
        std::fill_n(picture.begin()+w*cropped, w/2, 1600);
        Transport placed;
        assert(placed.prepare(m,picture.data(),picture.size(),w,cropped,0)==PLZ_DV_PACKED);
        assert(placed.width==w && placed.height==h && verify(placed));
        auto active=m;
        active.active_area=std::array<uint16_t,4>{0,0,12+pad,12+h-cropped-pad};
        auto expected=PrepareStandardDvPackets(active,{},false,w,h);
        assert(expected && expected->packets==placed.pending->packets);
        assert(placed.scanout(read(),93));
        auto yAt=[&](int row){
            auto word=placed.raster.get()[size_t(row)*w];
            return ((word>>4)&0xff0)|(word&15);
        };
        assert(yAt(0)==256 && yAt(pad-1)==256 && yAt(pad)==1400);
        assert(yAt(pad+cropped-1)==1400 && yAt(pad+cropped)==256 && yAt(h-1)==256);
        auto chroma=placed.raster.get()[size_t(pad)*w];
        assert((((chroma>>12)&0xff0)|((chroma>>4)&15))==1600);
        active.active_area=std::array<uint16_t,4>{0,0,cropped,0};
        assert(placed.prepare(active,picture.data(),picture.size(),w,cropped,0)==PLZ_DV_UNSUPPORTED_METADATA);
        assert(!placed.scanout(read(),93));
    }

    {
        std::array<uint8_t,PLZ_VIDEOOUT_EDID_BYTES> reply{};
        reply[0]=2;
        std::copy(edid.begin(),edid.end(),reply.begin()+1);
        assert(parseVideoOutEdid(reply.data(),reply.size()).allows(93));
        assert(parseVideoOutEdid(reply.data(),256).status==SinkStatus::Invalid);
        auto quirk=edid;
        quirk[0]=9;
        quirk[127]=uint8_t(quirk[127]-9);
        std::copy(quirk.begin(),quirk.end(),reply.begin()+1);
        assert(parseVideoOutEdid(reply.data(),reply.size()).allows(93));
        assert(parseEdid(quirk.data(),quirk.size()).status==SinkStatus::Invalid);
        reply[1]=8;
        reply[128]=uint8_t(reply[128]+1);
        assert(parseVideoOutEdid(reply.data(),reply.size()).status==SinkStatus::Invalid);
        reply[1]=9;reply[128]=uint8_t(reply[128]-1);
        reply[128]^=1;
        assert(parseVideoOutEdid(reply.data(),reply.size()).status==SinkStatus::Invalid);
        reply[1]=0;reply[0]=1;
        assert(parseVideoOutEdid(reply.data(),reply.size()).status==SinkStatus::Invalid);
        reply[0]=5;
        assert(parseVideoOutEdid(reply.data(),reply.size()).status==SinkStatus::Invalid);
    }
    const auto sink=read();
    assert(sink.status==SinkStatus::Standard && sink.allows(93) && sink.allows(97) && sink.allows(16));
    assert(!tx.frames(sink,16) && !tx.frames(sink,94));
    auto frames=tx.frames(sink,93);
    assert(frames && frames->intact());
    const uint8_t expected[]={0x81,1,27,0x4b,0x46,0xd0,0,2};
    assert(std::equal(expected,expected+sizeof(expected),frames->vendor.begin()));
    assert(frames->avi[7]==93 && frames->avi[6]==8 && frames->avi[3]==0xea);
    frames->vendor[7]^=1;assert(!frames->intact());
    auto first=tx.scanout(sink,93);
    assert(first && first->raster.get()==tx.raster.get() && first->pts==tx.pts && first->infoframes.intact());
    // Recover each block independently. Divide the transmitted polynomial
    // (data followed by parity) by x^8+x^7+x^6+1, MSB first.
    auto checkPacket=[](const Island& island,const auto& bytes){
        uint8_t header[4]{},body[4][8]{};
        for(int i=0;i<32;++i){
            assert(island[i]<512);
            header[i/8]|=(island[i]&1)<<(i%8);
            for(int j=0;j<8;j++)
                body[j%4][i/4]|=((island[i]>>(j+1))&1)<<(2*(i%4)+j/4);
        }
        auto check=[](const auto& data){
            unsigned remainder=0;
            for(auto v:data)for(int bit=0;bit<8;bit++){
                remainder=(remainder<<1)|((v>>bit)&1);
                if(remainder&256)remainder^=0x1c1;
            }
            assert(!remainder);
        };
        check(header);assert(std::equal(header,header+3,bytes.begin()));
        for(auto& block:body)check(block);
        for(size_t j=0;j<28;j++)assert(body[j/7][j%7]==(j+3<bytes.size()?bytes[j+3]:0));
    };
    checkPacket(first->vendorIsland,first->infoframes.vendor);
    checkPacket(first->aviIsland,first->infoframes.avi);
    std::array<uint8_t,31> all{};
    for(unsigned i=0;i<all.size();++i)all[i]=i*47+1;
    checkPacket(encodeIsland(all),all);
    const auto original=first->raster.get()[pixels-1];
    std::weak_ptr<const uint32_t> inFlight=first->raster;
    assert(!tx.scanout(sink,16) && !tx.complete(0,true) && tx.pending);
    assert(tx.complete(first->ticket,false) && tx.presented.payload.empty() && !tx.frames(sink,93));
    assert(pack()==PLZ_DV_PACKED);
    auto second=tx.scanout(sink,93);
    assert(second && second->pts==first->pts && second->ticket!=first->ticket);
    assert(first->raster.get()!=second->raster.get() && first->raster.get()[pixels-1]==original);
    assert(!tx.complete(first->ticket,true) && tx.presented.payload.empty());
    assert(tx.complete(second->ticket,true) && !tx.presented.payload.empty());
    auto waiting=[&]{
        assert(pack()==PLZ_DV_PACKED);
        return tx.scanout(sink,93);
    }();
    assert(waiting);
    tx.reset();
    assert(tx.presented.payload.empty() && waiting->raster.get()[pixels-1]==original);
    assert(!tx.complete(waiting->ticket,true) && pack()==PLZ_DV_PACKED);
    assert(!tx.complete(second->ticket,true) && tx.pending && tx.presented.payload.empty());
    {
        Transport replacement;
        assert(replacement.prepare(m,yuv.data(),yuv.size(),w,h,first->pts)==PLZ_DV_PACKED);
        assert(!replacement.complete(first->ticket,true));
        assert(replacement.pending && replacement.presented.payload.empty());
        auto flip=replacement.scanout(sink,93);
        assert(flip);
        std::atomic<bool> start{false};
        std::atomic<int> accepted{0};
        auto acknowledge=[&]{
            while(!start.load())std::this_thread::yield();
            if(replacement.complete(flip->ticket,true))++accepted;
        };
        std::thread a(acknowledge),b(acknowledge);
        start=true;
        a.join();b.join();
        assert(accepted==1 && !replacement.pending && !replacement.presented.payload.empty());
        assert(replacement.prepare(m,yuv.data(),yuv.size(),w,h,first->pts)==PLZ_DV_PACKED);
        flip=replacement.scanout(sink,93);
        assert(flip);
        start=false;
        std::thread callback(acknowledge);
        start=true;
        replacement.reset();
        callback.join();
        assert(!replacement.pending && replacement.presented.payload.empty());
        assert(!replacement.complete(flip->ticket,true) && flip->raster.get()[pixels-1]==original);
    }
    first.reset();
    assert(inFlight.expired());
    for(size_t n=1;n<edid.size();n++)assert(parseEdid(edid.data(),n).status==SinkStatus::Invalid);
    edid[146]=1;assert(read().status==SinkStatus::Invalid);
    fixture::fix(edid);assert(read().status==SinkStatus::LowLatencyOnly && !tx.frames(read(),93));
    edid=fixture::standard();edid[138]=0;fixture::fix(edid);assert(read().status==SinkStatus::NoFullRange);
    edid=fixture::standard();edid[144]=0x28;edid[147]=1;fixture::fix(edid);
    assert(read().allows(93) && !read().allows(97));
    edid[147]=0;fixture::fix(edid);assert(read().status==SinkStatus::Legacy);
    edid=fixture::standard();edid[130]--;fixture::fix(edid);assert(read().status==SinkStatus::Invalid);
    edid=fixture::standard();std::copy_n(edid.begin()+139,12,edid.begin()+151);
    edid[130]+=12;fixture::fix(edid);assert(read().status==SinkStatus::Invalid);
    tx.raster.get()[4096]^=16;assert(!verify(tx));
    const auto lastSample=yuv.back();
    yuv.back()=4096;assert(pack()==PLZ_DV_INVALID_FRAME && !tx.pending && !tx.raster);
    yuv.back()=lastSample;
    assert(tx.prepare(m,yuv.data(),yuv.size()-1,w,h,0)==PLZ_DV_INVALID_FRAME);
    m.level2[0]=m.level2[1];assert(pack()==PLZ_DV_UNSUPPORTED_METADATA);
    m.level2.clear();
    assert(pleazyng_dv_status().state==PLZ_DV_IDLE);
    pleazyng_dv_request();assert(pleazyng_dv_claim() && !pleazyng_dv_claim());
    pleazyng_dv_finish(nullptr,yuv.data(),w,h,100);assert(pleazyng_dv_status().state==PLZ_DV_NO_PAIR);
#if LIBAVUTIL_VERSION_MAJOR >= 59
    struct {
        AVDOVIMetadata md;
        AVDOVIRpuDataHeader head;
        AVDOVIColorMetadata color;
        AVDOVIDmData blocks[4];
    } fixture{};
    auto &md=fixture.md;
    md.header_offset=offsetof(decltype(fixture),head);md.color_offset=offsetof(decltype(fixture),color);
    md.ext_block_offset=offsetof(decltype(fixture),blocks);md.ext_block_size=sizeof(AVDOVIDmData);md.num_ext_blocks=3;
    fixture.head.vdr_bit_depth=12;fixture.head.bl_bit_depth=fixture.head.el_bit_depth=10;
    auto &c=fixture.color;
    c.signal_bit_depth=12;c.signal_full_range_flag=1;c.signal_eotf=UINT16_MAX;
    for(int i=0;i<9;i++){
        c.ycc_to_rgb_matrix[i]={m.opponent_to_rgb_q13[i],8192};c.rgb_to_lms_matrix[i]={m.rgb_to_lms_q14[i],16384};
        if(i<3)c.ycc_to_rgb_offset[i]={1,i?2:16};
    }
    c.source_min_pq=m.source_min_pq;c.source_max_pq=m.source_max_pq;
    fixture.blocks[0].level=1;fixture.blocks[0].l1={50,2999,1200};
    fixture.blocks[1].level=5;fixture.blocks[1].l5={0,0,12,12};
    fixture.blocks[2].level=254;
    pleazyng_dv_request();assert(pleazyng_dv_claim());pleazyng_dv_finish(&md,yuv.data(),w,h,100);
    assert(!pleazyng_dv_status().probeVic);
    requestProbe(sink);assert(pleazyng_dv_claim());
    requestProbe({}); // Re-arming cannot change the claimed sink.
    auto stale=pleazyng_dv_finish(&md,yuv.data(),w,h,100);
    assert(stale && !pleazyng_dv_observed());
    requestProbe(sink);assert(pleazyng_dv_claim());
    auto current=pleazyng_dv_finish(&md,yuv.data(),w,h,100);
    assert(current && stale!=current);
    pleazyng_dv_observe_flip(stale,100);pleazyng_dv_observe_flip(current,99);
    assert(!pleazyng_dv_observed());
    pleazyng_dv_observe_flip(current,100);assert(pleazyng_dv_observed());
    auto result=pleazyng_dv_status();
    assert(result.probeVic==93);
    assert(result.state==PLZ_DV_PACKED && result.width==w && result.height==h && result.packets==1);
    {
        plz_dv_stream stream;
        auto id=pleazyng_dv_epoch(&stream);
        auto send=[&](int64_t time,size_t words){
            auto copy=static_cast<uint16_t*>(av_memdup(yuv.data(),yuv.size()*2));
            assert(copy);
            return pleazyng_dv_queue(&stream,id,&md,copy,words,w,h,time);
        };
        assert(!send(1,yuv.size()-1));
        assert(send(1,yuv.size()) && send(2,yuv.size()) && send(3,yuv.size()));
        assert(!send(4,yuv.size()));
        auto flip=stream.acquire(id,2,sink,93);
        assert(flip && flip->pts==2 && flip->raster.get()[pixels-1]==original);
        assert(!stream.acquire(id,3,sink,93));
        assert(stream.complete(flip->ticket,true));
        assert(!stream.complete(flip->ticket,true));
        auto next=stream.acquire(id,3,sink,93);
        assert(next && next->pts==3);
        pleazyng_dv_flush(&stream);
        assert(!stream.complete(next->ticket,true) && !send(3,yuv.size()));
        assert(next->raster.get()[pixels-1]==original);
        id=pleazyng_dv_epoch(&stream);
        assert(send(3,yuv.size()) && !stream.acquire(id,3,Sink{},93));
        assert(!stream.acquire(id,3,sink,93));
        id=pleazyng_dv_epoch(&stream);
        assert(send(3,yuv.size()));
        auto retry=stream.acquire(id,3,sink,93);
        assert(retry && !stream.complete(next->ticket,true));
        assert(stream.complete(retry->ticket,false));
        assert(send(4,yuv.size()));
        auto beforeModeChange=stream.acquire(id,4,sink,93);
        assert(beforeModeChange && !stream.acquire(id,5,sink,97));
        assert(!stream.complete(beforeModeChange->ticket,true));
        id=stream.epoch();
        assert(send(5,yuv.size()));
        auto waiting=stream.acquire(id,5,sink,93);
        assert(waiting && !send(5,yuv.size()) && !send(4,yuv.size()));
        // A fresh read of the same EDID keeps the current ticket.
        edid=fixture::standard();
        assert(!stream.acquire(id,5,read(),93) && stream.epoch()==id);
        assert(stream.complete(waiting->ticket,true) && !send(5,yuv.size()));
        assert(send(6,yuv.size()));
        auto replacing=stream.acquire(id,6,sink,93);
        assert(replacing && send(7,yuv.size()));
        edid[12]^=1;fixture::fix(edid);
        auto replacement=read();
        assert(replacement.allows(93) && replacement.modes==sink.modes);
        assert(!stream.acquire(id,7,replacement,93) && stream.epoch()!=id);
        assert(!stream.complete(replacing->ticket,true) && !send(8,yuv.size()));
        assert(replacing->raster.get()[pixels-1]==original);
        id=stream.epoch();
        assert(!stream.acquire(id,7,replacement,93));
        assert(send(5,yuv.size()));
        auto fresh=stream.acquire(id,5,replacement,93);
        assert(fresh && !stream.complete(replacing->ticket,true));
        assert(stream.complete(fresh->ticket,false));
        assert(send(5,yuv.size())); // Rejected presentation can retry.

    }
    fixture.blocks[2].level=8;assert(!authored(&md,m));
#ifdef PLZ_DOVI_EXT_LENGTH
    auto& ext=fixture.blocks[2];
    ext.l8.target_display_index=23;ext.l8.trim_power=0x456;
    for(auto sizes:{std::pair<int,int>{10,13},{12,15},{13,17},{19,23},{25,29}}){
        ext.encoded_length=sizes.first;
        assert(authored(&md,m));
        const auto& b=m.extended_blocks.back();
        assert(b.level==8 && b.length==sizes.second && b.data[0]==23 && b.data[5]==4 && b.data[6]==0x56);
        assert(pack()==PLZ_DV_PACKED && verify(tx));
    }
    ext.encoded_length=11;assert(!authored(&md,m));
    ext={};ext.level=9;ext.encoded_length=17;ext.l9.source_primary_index=255;
    auto& prim=ext.l9.source_display_primaries;
    prim.prim.r={{-20,32767},{14770,32767}};prim.prim.g=prim.prim.b=prim.wp=prim.prim.r;
    assert(authored(&md,m) && m.extended_blocks.back().length==17);
    assert(m.extended_blocks.back().data[1]==255 && m.extended_blocks.back().data[2]==236);
    auto saved=prim;
    ext={};ext.level=10;ext.encoded_length=21;ext.l10.target_primary_index=255;
    ext.l10.target_display_primaries=saved;
    assert(authored(&md,m) && m.extended_blocks.back().length==22);
    ext.encoded_length=5;assert(!authored(&md,m));
    ext={};
#endif
    fixture.blocks[2].level=1;assert(!authored(&md,m));
    fixture.blocks[2].level=254;fixture.head.disable_residual_flag=1;assert(!authored(&md,m));
    puts("FFmpeg display metadata validation and full-size carrier readback passed");
#endif
    puts("4K Standard DV carrier, metadata repetition and rejection tests passed");
}
