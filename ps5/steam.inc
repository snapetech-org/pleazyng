// SPDX-License-Identifier: GPL-3.0-or-later
// Included in PcStream::Session. A discovered PC is selected explicitly.
// Credentials and the ephemeral session never enter the navigation history.
    struct ClientIdentity {uint64_t id;uint8_t key[32];} identity{};
    std::mutex hostsGuard;
    std::vector<IHS_HostInfo> hosts;
    IHS_HostInfo host{};
    IHS_SessionInfo session{};
    uint8_t hostKey[32]{};
    bool attempted=false;
    char pin[5]{};
    std::atomic<bool> reply{false},authorized{false};
    std::string hostFile()const{return dir+"/steam-"+std::to_string(host.clientId);}
    void request(IHS_Client *client){
        IHS_StreamingRequest req{};
        req.streamingEnable.video=req.streamingEnable.audio=req.streamingEnable.input=true;
        req.maxResolution.x=width;req.maxResolution.y=height;
        req.audioChannelCount=2;req.streamingInterface=IHS_StreamInterfaceBigPicture;
        pc.publish(Waiting,"Requesting Steam Big Picture");
        if(!IHS_ClientStreamingRequest(client,&host,&req))reply=true;
    }
    void discovered(const IHS_HostInfo *source){
        if(!source || !source->clientId || !source->hostname[0])return;
        std::lock_guard<std::mutex> lock(hostsGuard);
        if(pc.selected>=0 || hosts.size()>=24)return;
        for(auto &entry:hosts)if(source->clientId==entry.clientId){entry=*source;return;}
        hosts.push_back(*source);
        std::vector<std::pair<int,std::string>> options;
        for(auto &entry:hosts){
            std::string title(entry.hostname,strnlen(entry.hostname,sizeof(entry.hostname)));
            auto *address=IHS_IPAddressToString(&entry.address.ip);
            if(address){title+="    "+std::string(address);std::free(address);}
            options.emplace_back(int(options.size()),title);
        }
        pc.publish(Choose,"Select the PC running Steam",std::move(options));
    }
    std::string steam(){
        auto file=dir+"/steam-device";
        if(!readPrivate(file,&identity,sizeof(identity)) || !identity.id){
            if(RAND_bytes(reinterpret_cast<unsigned char*>(&identity),sizeof(identity))!=1)return "Cannot initialize Steam pairing";
            identity.id|=1;
            if(!writePrivate(file,&identity,sizeof(identity)))return "Cannot save the Steam client identity";
        }
        static std::once_flag init;
        std::call_once(init,[]{IHS_Init();slp::hid::init();});
        IHS_ClientConfig cfg{identity.id,identity.key,"Pleazyng"};
        IHS_Client *client=IHS_ClientCreate(&cfg);
        if(!client)return "Steam client unavailable";
        IHS_ClientDiscoveryCallbacks discovery{};
        discovery.discovered=[](IHS_Client*,const IHS_HostInfo *info,void *ctx){static_cast<Session*>(ctx)->discovered(info);};
        IHS_ClientAuthorizationCallbacks auth{};
        auth.success=[](IHS_Client *c,const IHS_HostInfo *info,uint64_t,void *ctx){
            auto &s=*static_cast<Session*>(ctx);
            if(!info || info->clientId!=s.host.clientId || s.cancelled()){s.reply=true;return;}
            IHS_ClientGetSecretKey(c,s.hostKey);
            if(!writePrivate(s.hostFile(),s.hostKey,sizeof(s.hostKey))){s.result="Cannot save PC pairing";s.reply=true;return;}
            s.request(c);
        };
        auth.failed=[](IHS_Client*,const IHS_HostInfo*,IHS_AuthorizationResult,void *ctx){
            auto &s=*static_cast<Session*>(ctx);s.result="Steam pairing failed";s.reply=true;
        };
        IHS_ClientStreamingCallbacks stream{};
        stream.success=[](IHS_Client*,const IHS_HostInfo *info,const IHS_SocketAddress *addr,
                          const uint8_t *key,size_t size,void *ctx){
            auto &s=*static_cast<Session*>(ctx);
            if(info && info->clientId==s.host.clientId && addr && key && size && size<=sizeof(s.session.sessionKey)){
                s.session.address=*addr;s.session.sessionKeyLen=size;
                std::memcpy(s.session.sessionKey,key,size);s.authorized=true;
            }
            s.reply=true;
        };
        stream.failed=[](IHS_Client *c,const IHS_HostInfo *info,IHS_StreamingResult result,void *ctx){
            auto &s=*static_cast<Session*>(ctx);
            if(!s.attempted && !s.cancelled() && info && info->clientId==s.host.clientId &&
                (result==IHS_StreamingUnauthorized || result==IHS_StreamingPINRequired) && newPin(s.pin)){
                s.attempted=true;
                s.pc.publish(Waiting,"Enter "+std::string(s.pin)+" in Steam on the selected PC");
                if(IHS_ClientAuthorizationRequest(c,&s.host,s.pin))return;
            }
            s.result=result==IHS_StreamingScreenLocked?"Unlock the PC before connecting":
                     result==IHS_StreamingBusy?"Steam is busy":result==IHS_StreamingDisabled?
                     "Enable Remote Play in Steam":"Steam refused the stream";
            s.reply=true;
        };
        IHS_ClientSetDiscoveryCallbacks(client,&discovery,this);
        IHS_ClientSetAuthorizationCallbacks(client,&auth,this);
        IHS_ClientSetStreamingCallbacks(client,&stream,this);
        result="No Steam PCs found. Enable Remote Play and check the local network.";
        if(!cancelled() && IHS_ClientStartDiscovery(client,2000)){
            auto limit=Clock::now()+20s;
            while(!cancelled() && pc.selected<0){
                {std::lock_guard<std::mutex> lock(hostsGuard);if(hosts.empty() && Clock::now()>limit)break;}
                std::this_thread::sleep_for(30ms);
            }
            IHS_ClientStopDiscovery(client);
            {
                std::lock_guard<std::mutex> lock(hostsGuard);
                int i=pc.selected;
                if(i>=0 && size_t(i)<hosts.size())host=hosts[i];
            }
            if(!cancelled() && host.clientId){
                result="Steam did not respond";
                if(readPrivate(hostFile(),hostKey,sizeof(hostKey)))IHS_ClientSetSecretKey(client,hostKey);
                else std::memcpy(hostKey,identity.key,sizeof(hostKey));
                request(client);
                limit=Clock::now()+90s;
                while(!reply && !cancelled() && Clock::now()<limit)std::this_thread::sleep_for(20ms);
            }
        }
        IHS_ClientStop(client);IHS_ClientThreadedJoin(client);IHS_ClientDestroy(client);
        if(!authorized || cancelled())return result;
        cfg.secretKey=hostKey;
        return runSteam(cfg);
    }
    std::string runSteam(IHS_ClientConfig& cfg){
        pc.publish(Waiting,"Connecting to Steam Remote Play");
        auto *link=IHS_SessionCreate(&cfg,&session);
        if(!link)return "Cannot create Steam stream";
        IHS_StreamSessionCallbacks status{};
        status.configuring=[](IHS_Session*,IHS_SessionConfig *cfg,void *ctx){
            auto &s=*static_cast<Session*>(ctx);
            cfg->enableAudio=true;cfg->enableHevc=s.quality.hevc;
            cfg->maxBitrateKbps=s.quality.bitrate();
            cfg->maxResolutionX=cfg->displayWidth=s.width;
            cfg->maxResolutionY=cfg->displayHeight=s.height;
            cfg->refreshRateNum=s.quality.fps;cfg->refreshRateDen=1;
        };
        status.connected=[](IHS_Session *link,void*){IHS_SessionHIDNotifyDeviceChange(link);};
        status.disconnected=[](IHS_Session*,void *ctx){static_cast<Session*>(ctx)->ended=true;};
        IHS_StreamVideoCallbacks videoCallbacks{};
        videoCallbacks.start=[](IHS_Session*,const IHS_StreamVideoConfig *cfg,void* ctx){
            auto* s=static_cast<Session*>(ctx);
            if(!cfg || !s || cfg->width>4096 || cfg->height>2160)return -1;
            bool hevc=cfg->codec==IHS_StreamVideoCodecHEVC;
            if(hevc?!s->quality.hevc:cfg->codec!=IHS_StreamVideoCodecH264)return -1;
            return s->configureVideo(hevc,cfg->width,cfg->height,cfg->codecData,cfg->codecDataLen)?0:-1;
        };
        videoCallbacks.submit=[](IHS_Session *link,IHS_Buffer *b,IHS_StreamVideoFrameFlag,void *ctx){
            uint16_t id=IHS_SessionLastSubmittedVideoFrameId(link);
            IHS_SessionReportVideoFrameStage(link,id,IHS_VideoFrameStageDecodeBegin,0);
            bool ok=b && static_cast<Session*>(ctx)->decode(IHS_BufferPointer(b),b->size);
            IHS_SessionReportVideoFrameStage(link,id,IHS_VideoFrameStageDecodeEnd,0);
            IHS_SessionReportVideoFrameComplete(link,id,ok?IHS_VideoFrameResultDisplayed:IHS_VideoFrameResultDroppedDecodeCorrupt);
            return ok?IHS_StreamVideoSubmitOK:IHS_StreamVideoSubmitReportLost;
        };
        videoCallbacks.stop=[](IHS_Session*,void*){};
        IHS_StreamAudioCallbacks sound{};
        sound.start=[](IHS_Session*,const IHS_StreamAudioConfig *cfg,void *ctx){
            return cfg && cfg->codec==IHS_StreamAudioCodecOpus && cfg->channels==2 && static_cast<Session*>(ctx)->beginAudio()?0:-1;
        };
        sound.submit=[](IHS_Session*,IHS_Buffer *b,void *ctx){
            if(b && b->size<=65536)static_cast<Session*>(ctx)->audio(IHS_BufferPointer(b),int(b->size));
            return 0;
        };
        sound.stop=[](IHS_Session*,void*){};
        IHS_SessionSetSessionCallbacks(link,&status,this);
        IHS_SessionSetVideoCallbacks(link,&videoCallbacks,this);
        IHS_SessionSetAudioCallbacks(link,&sound,this);
        IHS_SessionHIDAddProvider(link,slp::hid::provider());
        if(IHS_SessionConnect(link)){
            auto deadline=Clock::now()+25s;
            while(!cancelled() && (showing || Clock::now()<deadline)){
                Pad data;
                {std::lock_guard<std::mutex> guard(pc.lock);data=pc.pad;}
                plzSteamInput(data);slp::hid::session_tick(link);
                std::this_thread::sleep_for(4ms);
            }
            plzSteamInput({});
            if(!ended || failures>90)IHS_SessionDisconnect(link);
            IHS_SessionThreadedJoin(link);
        }
        IHS_SessionDestroy(link);
        return showing?"Steam disconnected":"Steam did not send playable H.264 or HEVC video";
    }
