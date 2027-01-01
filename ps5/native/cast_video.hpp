// SPDX-License-Identifier: GPL-3.0-or-later
// Included in Hub. HLS starts only after re-reading the selected video on
// the user's own server. Never follow a stream address from item metadata.
    static CastSource castStream(const string& provider,const string& id,const string& base,
                                 const string& auth,const string& data,const string& session,bool force,VideoPolicy policy={}){
        auto direct=castFile(provider,id,base,auth,data,true);
        const bool remote=!video::localEndpoint(base);
        const auto& limit=policy.limit(remote);
        if(!limit.kbps && !force && direct.bytes>0)return direct;
        auto fits=[&](int64_t bitrate,int width,int height){
            return !force && direct.bytes>0 && bitrate>0 && bitrate<=1000LL*limit.kbps &&
                   width>0 && width<=limit.width && height>0 && height<=limit.height;
        };
        if(session.empty() || safeId(session).empty() || safeId(id).empty())return {};
        auto json=CompanionProtocol::parse(data);auto obj=json.get();
        if(!obj)return {};
        CastSource out;
        out.auth=auth;out.mime="application/vnd.apple.mpegurl";out.bytes=1;
        if(provider=="plex"){
            auto list=prop(prop(obj,"MediaContainer"),"Metadata");
            if(!cJSON_IsArray(list) || cJSON_GetArraySize(list)!=1 || !decimalId(id))return {};
            auto t=list->child,media=prop(t,"Media");
            auto type=str(t,"type");
            if(str(t,"ratingKey")!=id || (type!="movie" && type!="episode" && type!="clip") ||
               !cJSON_IsArray(media) || !media->child)return {};
            auto source=media->child;
            if(fits(intField(source,"bitrate")*1000LL,intField(source,"width"),intField(source,"height")))return direct;
            auto parts=prop(media->child,"Part");
            if(!cJSON_IsArray(parts) || cJSON_GetArraySize(parts)!=1)return {};
            out.scope=base+"/video/:/transcode/universal/";
            out.path=out.scope+"start.m3u8?path="+encode("/library/metadata/"+id)+
                "&mediaIndex=0&partIndex=0&protocol=hls&fastSeek=1&directPlay=0&directStream=0&directStreamAudio=0"
                "&hasMDE=1&subtitles=none&location="+string(remote?"wan":"lan")+"&maxAudioChannels=2&session="+session+
                "&X-Plex-Client-Identifier="+session+"&X-Plex-Platform=Chrome&X-Plex-Product=Pleazyng&X-Plex-Client-Profile-Extra="+
                encode("add-transcode-target(type=videoProfile&context=streaming&protocol=hls&container=mpegts&videoCodec=h264&audioCodec=aac)");
            if(limit.kbps)out.path+="&maxVideoBitrate="+std::to_string(limit.kbps)+
                "&videoResolution="+std::to_string(limit.width)+"x"+std::to_string(limit.height)+
                "&videoQuality="+std::to_string(limit.quality);
        }else{
            if((provider!="jellyfin" && provider!="emby") || str(obj,"Id")!=id ||
               cJSON_IsTrue(prop(obj,"IsFolder")) || str(obj,"PlayAccess")=="None")return {};
            auto type=str(obj,"Type");
            if(type!="Movie" && type!="Episode" && type!="Video")return {};
            auto sources=prop(obj,"MediaSources");
            if(!cJSON_IsArray(sources))return {};
            for(auto s=sources->child;s;s=s->next){
                if(!direct.source.empty() && direct.source!=str(s,"Id"))continue;
                if(fits(intField(s,"Bitrate"),intField(s,"Width"),intField(s,"Height")))return direct;
                if(!plz_can_transcode(s))continue;
                out.source=safeId(str(s,"Id"));
                if(!out.source.empty())break;
            }
            if(out.source.empty())return !force?direct:CastSource{};
            out.scope=base+"/Videos/"+id+"/";
            out.path=out.scope+"master.m3u8?MediaSourceId="+out.source+"&PlaySessionId="+session+
                "&VideoCodec=h264&AudioCodec=aac&MaxAudioChannels=2&SegmentContainer=ts&SegmentLength=4"
                "&EnableAutoStreamCopy=false&AllowVideoStreamCopy=false&AllowAudioStreamCopy=false&SubtitleStreamIndex=-1";
            if(limit.kbps)out.path+="&MaxWidth="+std::to_string(limit.width)+"&MaxHeight="+std::to_string(limit.height)+
                "&VideoBitrate="+std::to_string(limit.kbps*1000);
        }
        return out;
    }
    static bool castSegment(const string& url,const string& auth,CastRelay::Reply done){
        if(url.size()>=EVO_NET_MAX_URL || origin(url).empty() || auth.empty() ||
           auth.find_first_of("\r\n")!=string::npos)return false;
        const char* headers[]={"X-Pleazyng-Private: 1",auth.c_str()};
        auto task=std::make_unique<CastRelay::Reply>(std::move(done));
        if(evo_net_request_async("GET",url.c_str(),nullptr,headers,2,
            [](int ok,int code,const char* data,size_t n,void *context){
                std::unique_ptr<CastRelay::Reply> send(static_cast<CastRelay::Reply*>(context));
                (*send)(ok && code==200 && data && n && n<=16u<<20?string(data,n):string{});
            },task.get()))return false;
        task.release();return true;
    }
    struct VideoMove {
        enum Step { None, Prepare, Seek, Play, Remote } step=None;
        string ref,profile;
        bool playing=false;
        double point=0;
        HomeClock::time_point deadline{};
    } videoMove;
    template<class Player> static string videoReference(Player* p){
        if(!p || !p->isActive() || p->isLiveSource() || p->isMusicMode())return {};
        auto& source=p->getSource();
        return "evo://"+source.provider+"/"+source.item_id;
    }
    template<class Player> void videoTransfer(Player* p){
        transferStep(p,[this](const string& type,double at){return sender.control(type,at);});
    }
    template<class Player,class Control> void transferStep(Player* p,Control control){
        auto& m=videoMove;auto& o=outputMusic;
        if(m.step==VideoMove::None)return;
        bool same=m.profile==profileStore.activeId() && videoReference(p)==m.ref;
        bool active=sender.phase!=CastSender::Failed && sender.phase!=CastSender::Idle &&
                    sender.phase!=CastSender::Stopping && o.song.ref==m.ref && castAuthorized(o.song);
        if(m.step==VideoMove::Remote){
            if(!active)m={};
            else if(same && !p->isPaused())control("STOP",0);
            return;
        }
        auto now=HomeClock::now();
        if(!active || !same || now>=m.deadline || (m.step!=VideoMove::Prepare && !p->isPaused())){
            if(active)castEnd(true);
            if(same && m.step!=VideoMove::Prepare && m.playing && p->isPaused())p->setPaused(false);
            m={};return;
        }
        if(sender.phase!=CastSender::Playing || sender.awaiting)return;
        if(m.step==VideoMove::Prepare){
            if(!sender.paused){castEnd(true);m={};return;}
            if(p->isScrubbing())return;
            m.point=p->getPositionSeconds();m.playing=!p->isPaused();
            if(!std::isfinite(m.point) || m.point<0 || !control("SEEK",m.point)){
                castEnd(true);m={};return;
            }
            p->setPaused(true);m.step=VideoMove::Seek;m.deadline=now+std::chrono::seconds(12);return;
        }
        if(m.step==VideoMove::Seek){
            if(std::abs(sender.position-m.point)>1.5)return;
            if(m.playing && sender.paused){
                if(!control("PLAY",0)){castEnd(true);return;}
                m.step=VideoMove::Play;return;
            }
            if(!m.playing && !sender.paused){control("PAUSE",0);return;}
        }
        if(m.playing==sender.paused)return;
        m.step=VideoMove::Remote;
    }
    template<class Player> void castFromPlayer(Player* p,const plztv::MusicPanel& panel,const string& ip,
                                               const string& name,uint16_t port){
        auto ref=videoReference(p);
        auto title=std::make_shared<TitleItem>();
        if(ref!=panel.videoRef || !splitSource(ref,title->provider,title->id) || !castVideoId(title))return;
        title->title=panel.videoTitle;title->video=true;
        double duration=p->getDurationSeconds(),position=p->getPositionSeconds();
        if(!std::isfinite(position) || position<0 || position>86400)return;
        title->duration=duration>0 && duration<=86400?int64_t(duration):0;
        title->resume=int64_t(position);
        CastItem choice(Song{ref,title->title,songIdentity(ref)});
        choice.video=title;choice.gate=parentalGeneration;choice.transfer=true;
        choice.noHistory=p->getSource().no_history;
        choice.subtitles=panel.videoText;choice.force=panel.transcode;
        castStart(choice,ip,name,port,true);
        if(sender.phase!=CastSender::Failed){
            videoMove={VideoMove::Prepare,ref,profileStore.activeId(),false,0,HomeClock::now()+std::chrono::seconds(150)};
        }
    }
