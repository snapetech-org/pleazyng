// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <atomic>
#include <emmintrin.h>
#include <d3d11.h>
#include "plz_compose.h"
#include <mutex>
#include <winrt/Windows.Media.MediaProperties.h>
extern "C" {
#include <libavformat/avformat.h>
#include <libavutil/hwcontext.h>
#include <libswresample/swresample.h>
#include "fel.h"
}
#include "../common/motion_pool.h"
#include "Pictures.h"
#include "PictureStats.h"
#include "routes.h"

namespace embedded {
using namespace Windows::Media::Core;
using namespace Windows::Media::MediaProperties;
using namespace Windows::Storage::Streams;
constexpr AVRational ticks{1,10000000};
inline void require(bool ok) {if(!ok)throw hresult_error(E_FAIL);}
#include "Gpu.h"
#include "Hardware.h"
#include "Tracks.h"
struct Packet {
    AVPacket *p=av_packet_alloc();
    Packet(){require(p!=nullptr);}
    Packet(const Packet&)=delete;
    ~Packet(){av_packet_free(&p);}
};
struct Track {
    int stream=-1;
    AVCodecContext *codec{};
    AVFrame *frame=av_frame_alloc();
    std::deque<std::unique_ptr<Packet>> queue;
    bool draining{};
    ~Track(){av_frame_free(&frame);avcodec_free_context(&codec);}
    void reset() {
        queue.clear();draining=false;
        if(codec)avcodec_flush_buffers(codec);
    }
    void init(AVFormatContext *fmt,AVMediaType type,bool accelerate=false,int preferred=-1) {
        const AVCodec *decoder=nullptr;
        stream=av_find_best_stream(fmt,type,preferred,-1,&decoder,0);
        if(stream==AVERROR_STREAM_NOT_FOUND && type==AVMEDIA_TYPE_AUDIO)return;
        require(stream>=0&&decoder&&frame);
        auto st=fmt->streams[stream];
        codec=avcodec_alloc_context3(decoder);
        require(codec && avcodec_parameters_to_context(codec,st->codecpar)>=0);
        codec->pkt_timebase=st->time_base;
        codec->thread_count=type==AVMEDIA_TYPE_VIDEO?4:1;
        codec->max_pixels=3840*2160;
        bool useDevice=accelerate && Hardware::setup(codec,decoder);
        if(avcodec_open2(codec,decoder,nullptr)<0) {
            require(useDevice);
            avcodec_free_context(&codec);
            init(fmt,type,false);
        }
    }
};
// One seekable input. FFmpeg cannot initiate secondary network requests. A server
// that ignores Range falls back to the system player before any large download.
struct Reader {
    Windows::Storage::Streams::IRandomAccessStream file{nullptr};
    HttpClient client{nullptr};
    S url;
    int64_t offset{},size{};
    IBuffer bytes{nullptr};
    int64_t first{};
    std::atomic<bool> stopped{};
    void fetch() {
        require(!stopped);
        uint32_t amount=1<<20;
        if(size)amount=uint32_t(std::min<int64_t>(amount,size-offset));
        if(file) {
            file.Seek(offset);
            bytes=file.ReadAsync(Buffer(amount),amount,InputStreamOptions::None).get();
        } else {
            HttpRequestMessage req(HttpMethod::Get(),Uri(url));
            req.Headers().TryAppendWithoutValidation(L"Range",L"bytes="+std::to_wstring(offset)+L"-"+std::to_wstring(offset+amount-1));
            auto reply=client.SendRequestAsync(req,HttpCompletionOption::ResponseHeadersRead).get();
            require(reply.StatusCode()==HttpStatusCode::PartialContent);
            auto range=reply.Content().Headers().ContentRange();
            require(range&&range.FirstBytePosition()&&range.LastBytePosition()&&range.Length());
            auto length=range.Length().Value();
            require(length>0 && length<(1ull<<50) && (!size||uint64_t(size)==length));
            size=int64_t(length);
            auto last=range.LastBytePosition().Value();
            require(range.FirstBytePosition().Value()==uint64_t(offset)&&last>=uint64_t(offset)&&
                    last<uint64_t(offset)+amount && last<length);
            amount=uint32_t(last-offset+1);
            auto input=reply.Content().ReadAsInputStreamAsync().get();
            bytes=input.ReadAsync(Buffer(amount),amount,InputStreamOptions::None).get();
        }
        require(bytes&&bytes.Length()>0&&bytes.Length()<=amount);
        first=offset;
    }
    static int read(void *context,uint8_t *dst,int capacity) noexcept {
        auto &r=*static_cast<Reader*>(context);
        try {
            if(r.stopped)return AVERROR_EXIT;
            if(r.offset>=r.size)return AVERROR_EOF;
            if(!r.bytes||r.offset<r.first||r.offset>=r.first+r.bytes.Length())r.fetch();
            auto at=uint32_t(r.offset-r.first);
            int count=std::min(capacity,int(r.bytes.Length()-at));
            memcpy(dst,r.bytes.data()+at,count);r.offset+=count;return count;
        }catch(...){return AVERROR(EIO);}
    }
    static int64_t seek(void *context,int64_t distance,int whence) noexcept {
        auto &r=*static_cast<Reader*>(context);
        whence&=~AVSEEK_FORCE;
        if(whence==AVSEEK_SIZE)return r.size;
        int64_t base=whence==SEEK_SET?0:whence==SEEK_CUR?r.offset:whence==SEEK_END?r.size:-1;
        if(base<0||distance< -base||distance>r.size-base)return AVERROR(EINVAL);
        return r.offset=base+distance;
    }
};
struct Decoder {
    std::mutex guard;
    Reader input;
    AVFormatContext *fmt{};
    AVIOContext *io{};
    PlzLayers layers{};
    Track video,audio;
    std::vector<AudioChoice> choices;
    std::vector<CaptionTrack> captions;
    int64_t audioTarget{},audioEnd{},videoEnd{};
    SwrContext *mix{};
    unsigned queued{},width{},height{},late{};
    bool eof{},motion{},haveFrame{},toneMap{};
    unsigned profile{};
    Hardware hardware;
    PictureProgress pictures;
    pleazyng::MotionBudget motionBudget;
    bool usedDevice{};
    std::unique_ptr<Compute> gpu;
    std::unique_ptr<plz_curve[]> tables;
    int64_t origin{},duration{},target{},period{},previousStamp{};
    std::unique_ptr<PlzMotionPool> motionWorkers;
    IBuffer previous{nullptr};
    MediaStreamSample pending{nullptr};
    ~Decoder() {
        plz_layers_clear(&layers);swr_free(&mix);avformat_close_input(&fmt);
        if(io){av_freep(&io->buffer);avio_context_free(&io);}
    }
    void open(bool autoFEL,bool neural,bool accelerate=true,bool pane=false,bool sdr=false) {
        if(input.file)input.size=input.file.Size();
        input.fetch();
        auto buffer=static_cast<uint8_t*>(av_malloc(65536));
        require(buffer!=nullptr);
        io=avio_alloc_context(buffer,65536,0,&input,Reader::read,nullptr,Reader::seek);
        if(!io)av_free(buffer);
        fmt=avformat_alloc_context();
        require(io&&fmt);
        fmt->pb=io;fmt->flags|=AVFMT_FLAG_CUSTOM_IO;
        fmt->max_streams=96;fmt->probesize=8<<20;fmt->max_analyze_duration=3000000;
        fmt->io_open=[](AVFormatContext*,AVIOContext**,const char*,int,AVDictionary**){return AVERROR(EPERM);};
        AVDictionary *opts=nullptr;
        av_dict_set(&opts,"format_whitelist","matroska,webm,mov,mp4,m4a,3gp,3g2,mj2",0);
        int result=avformat_open_input(&fmt,nullptr,nullptr,&opts);av_dict_free(&opts);
        require(result>=0 && avformat_find_stream_info(fmt,nullptr)>=0);
        require(fmt->duration>0 && fmt->duration<86400LL*AV_TIME_BASE);
        duration=fmt->duration*10;
        if(fmt->start_time!=AV_NOPTS_VALUE) {
            require(fmt->start_time>-86400LL*AV_TIME_BASE&&fmt->start_time<86400LL*AV_TIME_BASE);
            origin=fmt->start_time*10;
        }
        int selected=av_find_best_stream(fmt,AVMEDIA_TYPE_VIDEO,-1,-1,nullptr,0);
        require(selected>=0);
        auto params=fmt->streams[selected]->codecpar;
        bool tagged=av_packet_side_data_get(params->coded_side_data,params->nb_coded_side_data,
                                            AV_PKT_DATA_DOVI_CONF)!=nullptr;
        require(tagged || !plz_dolby_sample_entry(params->codec_tag));
        if(tagged) {
            auto side=av_packet_side_data_get(params->coded_side_data,params->nb_coded_side_data,AV_PKT_DATA_DOVI_CONF);
            require(side->data && side->size>=sizeof(AVDOVIDecoderConfigurationRecord));
            profile=reinterpret_cast<const AVDOVIDecoderConfigurationRecord*>(side->data)->dv_profile;
        }
        bool basePQ=autoFEL&&sdr&&!tagged&&params->codec_id==AV_CODEC_ID_HEVC&&
            params->format==AV_PIX_FMT_YUV420P10LE&&params->color_trc==AVCOL_TRC_SMPTE2084&&
            params->color_primaries==AVCOL_PRI_BT2020&&params->color_space==AVCOL_SPC_BT2020_NCL&&
            params->color_range==AVCOL_RANGE_MPEG;
        video.init(fmt,AVMEDIA_TYPE_VIDEO,accelerate && (basePQ || (autoFEL && tagged) || ((neural||pane) && !tagged && params->format==AV_PIX_FMT_YUV420P)));
        usedDevice=video.codec->hw_device_ctx!=nullptr;
        auto st=fmt->streams[video.stream];
        auto p=st->codecpar;
        width=p->width;height=p->height;
        require(width>=32&&height>=32&&width<=3840&&height<=2160&&!((width|height)&1));
        auto fps=av_guess_frame_rate(fmt,st,nullptr);
        require(fps.num>0&&fps.den>0);
        period=av_rescale_q(1,av_inv_q(fps),ticks);
        require(period>=((pane||tagged||basePQ)?160000:300000)&&period<=520000);
        auto sd=av_packet_side_data_get(p->coded_side_data,p->nb_coded_side_data,AV_PKT_DATA_DOVI_CONF);
        if(sd) {
            require(sd->data && sd->size>=sizeof(AVDOVIDecoderConfigurationRecord));
            auto dv=reinterpret_cast<const AVDOVIDecoderConfigurationRecord*>(sd->data);
            profile=dv->dv_profile;
            require(autoFEL&&p->codec_id==AV_CODEC_ID_HEVC&&
                    (plz_profile5(dv)||plz_compatible_transfer(dv)==AVCOL_TRC_SMPTE2084) &&
                    (p->color_trc==AVCOL_TRC_UNSPECIFIED||p->color_trc==AVCOL_TRC_SMPTE2084));
            toneMap=sdr;
            plz_layers_clear(&layers);layers.enabled=profile==7;
            tables=std::make_unique<plz_curve[]>(3);
            if(p->extradata_size>=23&&p->extradata[0]==1)layers.lengths=1+(p->extradata[21]&3);
        } else if(basePQ) {
            toneMap=true;
        } else {
            require((neural||pane)&&p->format==AV_PIX_FMT_YUV420P&&p->color_trc==AVCOL_TRC_BT709&&
                    p->color_space==AVCOL_SPC_BT709 && p->color_range!=AVCOL_RANGE_JPEG);
        }
        if(profile||toneMap) {
            try{
                gpu=std::make_unique<Compute>();gpu->init(width,height,D3D_DRIVER_TYPE_HARDWARE,toneMap);
            }catch(...){gpu.reset();}
        }
        if(!profile||toneMap) {
            motion=neural&&period>=300000;
            // Grid decoders already run concurrently. Never multiply their worker counts.
            if(motion && !pane && width*height>=1920*1080) {
                try { motionWorkers=std::make_unique<PlzMotionPool>(); } catch(...) { motionWorkers.reset(); }
            }
        }
        audio.init(fmt,AVMEDIA_TYPE_AUDIO);
        if(audio.codec) {
            configureAudio();
            choices.emplace_back(fmt->streams[audio.stream]);
        }
        for(unsigned i=0;i<fmt->nb_streams;i++) {
            auto stream=fmt->streams[i];
            auto codec=stream->codecpar;
            try {
                if(audio.codec && codec->codec_type==AVMEDIA_TYPE_AUDIO && stream->index!=audio.stream &&
                   choices.size()<8 && avcodec_find_decoder(codec->codec_id))choices.emplace_back(stream);
                if(codec->codec_type==AVMEDIA_TYPE_SUBTITLE && captions.size()<8 &&
                   CaptionTrack::supports(codec->codec_id))captions.emplace_back(stream);
            }catch(hresult_error const&) {} // Skip malformed optional track labels.
        }
    }
    void configureAudio() {
        AVChannelLayout stereo=AV_CHANNEL_LAYOUT_STEREO;
        swr_free(&mix);
        require(audio.codec->sample_rate>0&&
            swr_alloc_set_opts2(&mix,&stereo,AV_SAMPLE_FMT_S16,48000,&audio.codec->ch_layout,
                audio.codec->sample_fmt,audio.codec->sample_rate,0,nullptr)>=0&&swr_init(mix)>=0);
    }
    void selectAudio(IMediaStreamDescriptor const& selected) {
        for(auto const& choice:choices) {
            if(choice.descriptor.as<IMediaStreamDescriptor>()!=selected)continue;
            if(choice.index==audio.stream)return;
            const auto resumeVideo=videoEnd,resumeAudio=audioEnd;
            audio.reset();
            avcodec_free_context(&audio.codec);
            audio.init(fmt,AVMEDIA_TYPE_AUDIO,false,choice.index);
            require(audio.stream==choice.index);
            configureAudio();
            // Refill from the preceding keyframe. Discard up to the end of
            // each stream's own submitted buffers to avoid repeating video.
            seek(std::min(resumeAudio,resumeVideo));
            target=videoEnd=resumeVideo;
            audioTarget=audioEnd=resumeAudio;
            return;
        }
        throw hresult_invalid_argument();
    }
    void seek(int64_t at) {
        require(at>=0&&at<=duration);
        if(!at&&!haveFrame&&!queued&&!eof)return;
        require(av_seek_frame(fmt,-1,(origin+at)/10,AVSEEK_FLAG_BACKWARD)>=0);
        audio.reset();video.reset();plz_layers_clear(&layers);layers.enabled=profile==7;
        if(mix){swr_close(mix);require(swr_init(mix)>=0);}
        pending=nullptr;previous=nullptr;queued=0;target=audioTarget=audioEnd=videoEnd=at;eof=false;late=0;motionBudget={};
    }
    bool receive(Track &track) {
        for(;;) {
            require(!input.stopped);
            int result=avcodec_receive_frame(track.codec,track.frame);
            if(!result)return true;
            if(result==AVERROR_EOF)return false;
            require(result==AVERROR(EAGAIN)&&!track.draining);
            while(track.queue.empty()&&!eof) {
                auto packet=std::make_unique<Packet>();
                int error=av_read_frame(fmt,packet->p);
                if(error==AVERROR_EOF){eof=true;break;}
                require(error>=0 && !input.stopped);
                int index=packet->p->stream_index;
                if(index!=video.stream&&index!=audio.stream) {
                    for(auto &caption:captions)if(index==caption.index) {
                        try{caption.add(packet->p,fmt->streams[index]->time_base,origin,duration);}
                        catch(hresult_error const&) {} // Invalid text must not stop playback.
                        break;
                    }
                    continue;
                }
                auto &dest=index==video.stream?video:audio;
                require(packet->p->size>=0&&unsigned(packet->p->size)<=(32u<<20)-queued&&dest.queue.size()<512);
                queued+=packet->p->size;
                dest.queue.push_back(std::move(packet));
            }
            AVPacket *p=track.queue.empty()?nullptr:track.queue.front()->p;
            require(avcodec_send_packet(track.codec,p)>=0);
            if(&track==&video&&profile==7)plz_layers_send(&layers,p,track.codec->pkt_timebase);
            if(!p)track.draining=true;
            else {queued-=p->size;track.queue.pop_front();}
        }
    }
    static MediaStreamSample sample(IBuffer const& data,int64_t stamp,int64_t length) {
        auto s=MediaStreamSample::CreateFromBuffer(data,TimeSpan{stamp});s.Duration(TimeSpan{length});return s;
    }
    MediaStreamSample next(bool sound) {
        if(!sound&&pending) {
            auto frame=pending;
            pending=nullptr;
            videoEnd=std::min(duration,frame.Timestamp().count()+1);
            return frame;
        }
        auto &track=sound?audio:video;
        require(track.codec!=nullptr);
        auto start=std::chrono::steady_clock::now();
        while(receive(track)) {
            auto f=track.frame;
            require(f->best_effort_timestamp!=AV_NOPTS_VALUE);
            auto pts=av_rescale_q(f->best_effort_timestamp,track.codec->pkt_timebase,ticks);
            require(pts>=-86400LL*10000000&&pts<=2*86400LL*10000000);
            int64_t stamp=pts-origin;
            haveFrame=true;
            if(stamp<(sound?audioTarget:target)) {
                if(!sound&&profile==7) {
                    while(layers.count && layers.picture[0]->pts<=f->pts) {
                        av_frame_free(&layers.picture[0]);--layers.count;
                        memmove(layers.picture,layers.picture+1,layers.count*sizeof(AVFrame*));
                    }
                }
                continue;
            }
            if(sound) {
                require(f->sample_rate==track.codec->sample_rate&&f->format==track.codec->sample_fmt&&
                    av_channel_layout_compare(&f->ch_layout,&track.codec->ch_layout)==0);
                int cap=swr_get_out_samples(mix,f->nb_samples);
                require(cap>0&&cap<=48000);
                Buffer buf(cap*4);auto ptr=buf.data();
                int count=swr_convert(mix,&ptr,cap,(const uint8_t **)f->extended_data,f->nb_samples);
                require(count>=0);if(!count)continue;
                buf.Length(count*4);
                int64_t length=int64_t(count)*10000000/48000;
                audioEnd=std::min(duration,stamp+length);
                return sample(buf,stamp,length);
            }
            require(f->width==int(width)&&f->height==int(height)&&!f->decode_error_flags&&
                    !(f->flags&AV_FRAME_FLAG_CORRUPT));
            PictureStats picture;
            Buffer buf(width*height*(profile&&!toneMap?6:3)/2);buf.Length(buf.Capacity());
            if(profile) {
                if(f->format==AV_PIX_FMT_D3D11) {
                    f=hardware.download(f);
                    ++picture.decodedOnDevice;
                    // A driver may decode the image but drop dynamic metadata.
                    // Retry software once before giving up the enhancement.
                    require(plz_metadata(f)!=nullptr);
                }
                require(f->format==AV_PIX_FMT_YUV420P10LE);
                PQTransform color;
                AVFrame *e=plz_layers_take(&layers,f);
                int mode=color.read(f)?plz_frame_tables(f,e,profile,tables.get()):0;
                auto out=buf.data();
                bool written=false;
                if(gpu&&mode)try{
                    gpu->write(f,mode==1?e:nullptr,tables.get(),color,out);
                    written=true;++picture.onGpu;
                }catch(...){gpu.reset();}
                if(!written && mode && !plz_map_picture(f,mode==1?e:nullptr,tables.get()))mode=0;
                av_frame_free(&e);
                require(mode||profile!=5);
                if(!written)color.write(f,out,mode!=0,toneMap);
                if(mode==1)++picture.enhanced;
                if(mode==2)++picture.mapped;
                require(profile!=7||layers.enabled||mode==2);
            } else if(toneMap) {
                if(f->format==AV_PIX_FMT_D3D11) {
                    f=hardware.download(f);
                    ++picture.decodedOnDevice;
                }
                require(f->format==AV_PIX_FMT_YUV420P10LE);
                bool written=false;
                if(gpu)try {
                    gpu->write(f,nullptr,nullptr,PQTransform{},buf.data());
                    written=true;++picture.onGpu;
                } catch(...) {gpu.reset();}
                if(!written)PQTransform{}.write(f,buf.data(),false,true);
            } else if(f->format==AV_PIX_FMT_D3D11) {
                Hardware::copyNV12(hardware.download(f,true),buf.data());
                ++picture.decodedOnDevice;
            } else {
                require(f->format==AV_PIX_FMT_YUV420P);
                for(unsigned i=0;i<height;i++)memcpy(buf.data()+width*i,f->data[0]+i*ptrdiff_t(f->linesize[0]),width);
                auto uv=buf.data()+width*height;
                for(unsigned i=0;i<height/2;i++)for(unsigned x=0;x<width/2;x++) {
                    *uv++=f->data[1][i*ptrdiff_t(f->linesize[1])+x];
                    *uv++=f->data[2][i*ptrdiff_t(f->linesize[2])+x];
                }
            }
            const bool interpolate=motion&&motionBudget.allow();
            auto frame=sample(buf,stamp,interpolate?period/2:period);
            int64_t dt=stamp-previousStamp;
            const bool attempted=interpolate&&previous&&dt>=300000&&dt<=520000&&previousStamp>=target;
            if(attempted) {
                Buffer middle(buf.Length());middle.Length(middle.Capacity());
                auto first=previous.data(),second=buf.data();
                size_t uv=size_t(width)*height;
                int accepted=motionWorkers
                    ? motionWorkers->compose(first,first+uv,second,second+uv,middle.data(),width,height)
                    : plz_midpoint(first,second,middle.data(),width,height,0);
                if(accepted) {
                    pending=frame;
                    frame=sample(middle,previousStamp+dt/2,dt/2);
                    ++picture.generated;
                }
            }
            if(interpolate){previous=buf;previousStamp=stamp;}
            else previous=nullptr;
            auto elapsed=std::chrono::duration_cast<TimeSpan>(std::chrono::steady_clock::now()-start).count();
            // Resume strictly after the delivered sample, which can be a
            // midpoint with its source frame still pending. A nominal period
            // would skip that picture or duplicate it on VFR material.
            videoEnd=std::min(duration,frame.Timestamp().count()+1);
            if(elapsed>period)++picture.missed;
            picture.maximumUs=unsigned(std::min<int64_t>(elapsed/10,UINT32_MAX));
            if(motion)motionBudget.note(attempted,elapsed>period,unsigned(10000000/period));
            late=elapsed>period?late+1:0;
            require(late<4);
            pictures.publish(picture);
            return frame;
        }
        return nullptr;
    }
    static fire_and_forget pull(std::shared_ptr<Decoder> d,MediaStreamSource source,
                               MediaStreamSourceSampleRequest request) {
        auto defer=request.GetDeferral();
        try {
            co_await resume_background();
            bool sound=bool(request.StreamDescriptor().try_as<AudioStreamDescriptor>());
            MediaStreamSample packet{nullptr};
            {std::lock_guard lock(d->guard);packet=d->next(sound);}
            request.Sample(packet);
        } catch (...) {
            try {if(!d->input.stopped)source.NotifyError(MediaStreamSourceErrorStatus::Other);}catch(...){}
        }
        try{defer.Complete();}catch(...){}
    }
    static fire_and_forget changeAudio(std::shared_ptr<Decoder> d,MediaStreamSource source,
                                         MediaStreamSourceSwitchStreamsRequest request) {
        auto defer=request.GetDeferral();
        try {
            auto selected=request.NewStreamDescriptor();
            co_await resume_background();
            std::lock_guard lock(d->guard);
            if(!d->input.stopped&&selected)d->selectAudio(selected);
        }catch(...) {
            try{if(!d->input.stopped)source.NotifyError(MediaStreamSourceErrorStatus::Other);}catch(...){}
        }
        try{defer.Complete();}catch(...){}
    }
    static fire_and_forget move(std::shared_ptr<Decoder> d,MediaStreamSource source,
                               MediaStreamSourceStartingRequest request) {
        auto defer=request.GetDeferral();
        try {
            auto at=request.StartPosition().Value();
            co_await resume_background();
            {std::lock_guard lock(d->guard);d->seek(at.count());}
            request.SetActualStartPosition(at);
        }catch(...) {
            try{if(!d->input.stopped)source.NotifyError(MediaStreamSourceErrorStatus::Other);}catch(...){}
        }
        try{defer.Complete();}catch(...){}
    }
    static MediaSource create(std::shared_ptr<Decoder> const& d) {
        bool pq=d->profile&&!d->toneMap;
        auto props=VideoEncodingProperties::CreateUncompressed(pq?L"P010":L"NV12",d->width,d->height);
        auto fps=d->fmt->streams[d->video.stream]->avg_frame_rate;
        if(fps.num<=0||fps.den<=0)fps=av_guess_frame_rate(d->fmt,d->fmt->streams[d->video.stream],nullptr);
        props.FrameRate().Numerator(fps.num*(d->motion?2u:1u));props.FrameRate().Denominator(fps.den);
        auto attrs=props.Properties();
        attrs.Insert(MF_MT_VIDEO_NOMINAL_RANGE,box_value(uint32_t(MFNominalRange_16_235)));
        attrs.Insert(MF_MT_VIDEO_PRIMARIES,box_value(uint32_t(pq?MFVideoPrimaries_BT2020:MFVideoPrimaries_BT709)));
        attrs.Insert(MF_MT_TRANSFER_FUNCTION,box_value(uint32_t(pq?MFVideoTransFunc_2084:MFVideoTransFunc_709)));
        attrs.Insert(MF_MT_YUV_MATRIX,box_value(uint32_t(pq?MFVideoTransferMatrix_BT2020_10:MFVideoTransferMatrix_BT709)));
        VideoStreamDescriptor v(props);
        MediaStreamSource m=d->choices.empty()?MediaStreamSource(v):MediaStreamSource(v,d->choices.front().descriptor);
        for(size_t i=1;i<d->choices.size();i++)m.AddStreamDescriptor(d->choices[i].descriptor);
        if(d->choices.size()>1)m.SwitchStreamsRequested([d](auto const& s,auto const& e){changeAudio(d,s,e.Request());});
        m.Duration(TimeSpan{d->duration});m.CanSeek(true);m.BufferTime(std::chrono::milliseconds(150));
        m.Starting([d](auto const& s,auto const& e){if(e.Request().StartPosition())move(d,s,e.Request());});
        m.SampleRequested([d](auto const& s,auto const& e){pull(d,s,e.Request());});
        m.Closed([d](auto const&,auto const&){d->input.stopped=true;});
        auto source=MediaSource::CreateFromMediaStreamSource(m);
        for(auto const& caption:d->captions)source.ExternalTimedMetadataTracks().Append(caption.track);
        return source;
    }
};
}
