// SPDX-License-Identifier: GPL-3.0-or-later
// Recreate the relay rather than persisting its address or media server secrets.
// The receiver certificate must match the one the viewer accepted.
    struct CastResume {
        CastItem item;
        string ip,name,certificate,profile;
        int port=0,index=0;
        double seconds=0;
        bool paused=false;
    };
    static constexpr const char* castRecord="cast-session";
    void forgetCast(){
        if(pleazyng_profile_credentials_is_active(profileStore.activeId().c_str()))
            pleazyng_profile_credentials_remove(castRecord);
    }
    void checkpointCast(){
        auto& o=outputMusic;
        if(sender.phase!=CastSender::Playing || o.resolving || o.song.noHistory || !castAuthorized(o.song) ||
           !pleazyng_profile_credentials_is_active(o.profile.c_str()) ||
           !std::isfinite(sender.position) || sender.position<0 || sender.position>86400 ||
           !CastRelay::lan(sender.device) || sender.fingerprint.size()!=64)return;
        auto now=HomeClock::now();
        if(now<o.retrySave)return;
        if(o.savedRef==o.song.ref && o.savedIndex==o.index && o.savedPause==sender.paused &&
           now<o.nextSave && std::abs(sender.position-o.savedAt)<32)return;
        if(o.savedRef==o.song.ref && o.savedIndex==o.index && o.savedPause==sender.paused &&
           o.savedAt==sender.position)return;
        Json json(cJSON_CreateObject(),cJSON_Delete);
        auto put=[&](const char* field,const string& value){cJSON_AddStringToObject(json.get(),field,value.c_str());};
        put("ip",sender.device);put("cert",sender.fingerprint);put("name",o.name);put("profile",o.profile);
        put("ref",o.song.ref);put("scope",o.song.scope);put("title",o.song.title);
        if(o.song.video){
            put("rating",o.song.video->rating);
            cJSON_AddNumberToObject(json.get(),"duration",double(o.song.video->duration));
            cJSON_AddItemToObject(json.get(),"video",cJSON_CreateBool(true));
            cJSON_AddItemToObject(json.get(),"force",cJSON_CreateBool(o.song.force));
        }
        cJSON_AddNumberToObject(json.get(),"port",o.port);
        cJSON_AddNumberToObject(json.get(),"index",double(o.index));
        cJSON_AddNumberToObject(json.get(),"ms",std::round(sender.position*1000));
        cJSON_AddItemToObject(json.get(),"paused",cJSON_CreateBool(sender.paused));
        auto raw=cJSON_PrintUnformatted(json.get());
        bool saved=raw && pleazyng_profile_credentials_write(castRecord,raw,std::strlen(raw))==0;
        std::free(raw);
        if(!saved){
            // A paused receiver may never change position again. Retry with
            // backoff and only mark the position durable after a successful write.
            o.retrySave=now+std::chrono::seconds(15);
            return;
        }
        o.savedRef=o.song.ref;o.savedPause=sender.paused;o.savedAt=sender.position;o.savedIndex=o.index;
        o.nextSave=now+std::chrono::seconds(15);
    }
    bool savedCast(CastResume& r){
        if(needsCatalogPin() || !pleazyng_profile_credentials_is_active(profileStore.activeId().c_str()))return false;
        char raw[8193]{};
        if(pleazyng_profile_credentials_read(castRecord,nullptr,nullptr,raw,sizeof raw)!=1)return false;
        auto json=CompanionProtocol::parse(raw);auto obj=json.get();
        if(!obj)return false;
        r={};r.profile=str(obj,"profile");r.name=str(obj,"name");r.ip=str(obj,"ip");r.certificate=str(obj,"cert");
        r.port=int(Party::number(obj,"port",65535));r.index=int(Party::number(obj,"index",4095));
        auto ms=Party::number(obj,"ms",86400000);
        if(profileStore.activeId()!=r.profile || !CastRelay::lan(r.ip) || r.port<1 || r.index<0 || ms<0 ||
           r.certificate.size()!=64 || r.certificate.find_first_not_of("0123456789abcdef")!=string::npos ||
           !Party::validText(r.name,96))return false;
        r.seconds=ms/1000.;r.paused=cJSON_IsTrue(prop(obj,"paused"));
        r.item=Song{str(obj,"ref"),str(obj,"title"),str(obj,"scope")};
        if(cJSON_IsTrue(prop(obj,"video"))){
            auto t=std::make_shared<TitleItem>();
            if(!splitSource(r.item.ref,t->provider,t->id))return false;
            t->rating=str(obj,"rating");t->title=r.item.title;t->video=true;
            t->duration=Party::number(obj,"duration",86400);t->resume=int64_t(r.seconds);
            r.item.video=t;r.item.gate=parentalGeneration;r.item.force=cJSON_IsTrue(prop(obj,"force"));
        }
        return castPlayable(r.item) && !r.item.scope.empty() && r.item.scope==songIdentity(r.item.ref);
    }
    void resumeCast(CastResume r){
        if(!outputMusic.profile.empty() || profileStore.activeId()!=r.profile || !castPlayable(r.item) ||
           songIdentity(r.item.ref)!=r.item.scope || needsCatalogPin())return;
        if(!r.item.video)loadMusic();
        castStart(r.item,r.ip,r.name,uint16_t(r.port));
        auto& o=outputMusic;
        if(sender.phase==CastSender::Failed)return;
        o.expectedCert=r.certificate;o.startPaused=r.paused;o.position=r.seconds;o.move=false;
        if(!r.item.video && size_t(r.index)<music.queue.size() &&
           music.queue[r.index].ref==r.item.ref && music.queue[r.index].scope==r.item.scope){
            o.queue=music.queue;o.index=size_t(r.index);o.one=music.one;o.repeat=music.repeat;
        }
    }
    void castResumeAction(const string& only={}){
        CastResume r;
        if(!outputMusic.profile.empty() || !savedCast(r) || (!only.empty() && only!=r.item.ref))return;
        add("Resume casting",r.name+"   ·   "+playbackClock(int64_t(r.seconds)),"Cast",[this,r]{
            show("Resume casting",r.name);
            add("Reconnect",r.paused?"Restore paused":"Continue playback","",[this,r]{
                if(r.item.video)parentalAuthorize(true,r.item.video->rating,[this,r]{resumeCast(r);},r.item.ref);
                else resumeCast(r);
            });
            add("Forget session","Remove the saved receiver and playhead","",[this]{forgetCast();back();});
        });
    }
