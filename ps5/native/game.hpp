// SPDX-License-Identifier: GPL-3.0-or-later
// In-player transport for Pleazyng's steam-player gateway. Its existing
// /roku media endpoints serve both Steam and Moonlight workers.
    ConsoleVideo gameDecoder;
    uint32_t gameVersion=0;
    struct Game {
        string base,key,lastInput;
        uint64_t frame=0,audio=0;
        bool avc=false,stereo=false,analog=false,videoPending=false,audioPending=false,padPending=false;
        bool alongside=false,large=true,direct=false;
        uint32_t lastButtons=0;
        vector<string> input;
        bool live()const{return direct || !key.empty();}
    } game;
    enum Channel { Video,Sound,Pad,End };
    struct Poll { Hub *hub; unsigned generation; Channel kind; };
    static bool gameKey(const string& key){
        return key.size()==64 && key.find_first_not_of("0123456789abcdefABCDEF")==string::npos;
    }
    void endGame(string message){
        if(!game.live())return;
        ++generation;
        if(game.direct)computer.stop();else poll(End,"end","{}");
        mosaic.close();previewAudio.select(-1);picture.clear();
        gameDecoder.close();game={};page.hint=message;
    }
    void poll(Channel kind,const char* op,const string& body){
        string auth="Authorization: Bearer "+game.key;
        const char *headers[]={"X-Pleazyng-Private: 1",auth.c_str(),
            kind==Sound?"X-Pleazyng-Sequence: audio":game.avc?"X-Pleazyng-Sequence: h264":"X-Pleazyng-Sequence: frame"};
        auto *req=new Poll{this,generation,kind};
        auto callback=[](int ok,int status,const char* data,size_t len,void* arg){
            std::unique_ptr<Poll> r(static_cast<Poll*>(arg));
            if(r->kind==End)return;
            Hub &h=*r->hub;
            if(r->generation!=h.generation || !h.game.live())return;
            if(!ok || (status!=204 && status!=200)){
                h.endGame("Game session ended. Check the gateway and paired host.");return;
            }
            if(r->kind==Pad){h.game.padPending=false;return;}
            bool sound=r->kind==Sound;
            (sound?h.game.audioPending:h.game.videoPending)=false;
            if(status==204)return;
            if(!data || len<=8 || len>8+(!sound && h.game.avc?(8u<<20)+4:(512u<<10))){
                h.endGame("Invalid media response");return;
            }
            uint64_t seq=0;std::memcpy(&seq,data,8);data+=8;len-=8;
            auto &after=sound?h.game.audio:h.game.frame;
            if(seq<=after){h.endGame("Invalid gateway sequence");return;}
            if(sound){
                if(len!=19244 || std::memcmp(data,"RIFF",4) || std::memcmp(data+8,"WAVEfmt ",8) ||
                   std::memcmp(data+20,"\x01\0\x02\0\x80\xbb\0\0",8) || data[34]!=16 ||
                   std::memcmp(data+36,"data",4)){h.endGame("Invalid game audio");return;}
                std::array<int16_t,9600> pcm;
                std::memcpy(pcm.data(),data+44,19200);
                previewAudio.put(previewAudio.token(h.game.alongside?int(h.panes.size()):0),pcm.data(),pcm.size());
            }else if(h.game.avc){
                if(!h.gameDecoder.receive(data,len,seq-after,h.picture,h.pw,h.ph)){
                    h.endGame("Game decode failed. Choose H.264 up to 4K on the host.");return;
                }
                if(h.mosaic.active)h.mosaic.gameFrame(h.picture.data(),h.pw,h.ph);
            }else{
                int w=0,height=0,c=0;
                auto bytes=reinterpret_cast<const stbi_uc*>(data);
                if(bytes[0]!=0xff || !stbi_info_from_memory(bytes,(int)len,&w,&height,&c) ||
                   w>4096 || height>2160 || w<1 || height<1){
                    h.endGame("Invalid game frame");return;
                }
                h.picture.clear();h.drawPage(string(data,len));
                if(h.picture.empty()){h.endGame("Game image decode failed");return;}
                if(h.mosaic.active)h.mosaic.gameFrame(h.picture.data(),w,height);
            }
            if(!sound)++h.gameVersion;
            after=seq;
        };
        int rc=evo_net_request_async("POST",(game.base+"/roku/"+op).c_str(),body.c_str(),headers,
            kind==Sound || kind==Video?3:2,callback,req);
        if(rc!=EVO_NET_ASYNC_OK){
            delete req;
            if(kind!=End)endGame("Game connection queue is full");
        }
    }
    void pumpGame(){
        if(!game.live() || game.direct || busy)return;
        if(game.alongside && !mosaic.active){endGame("Unable to open the other panes");return;}
        if(!game.videoPending){
            game.videoPending=true;poll(Video,"frame","{\"after\":"+std::to_string(game.frame)+"}");
        }
        if(game.stereo && game.frame && !game.audioPending){
            game.audioPending=true;poll(Sound,"audio","{\"after\":"+std::to_string(game.audio)+"}");
        }
        if(!game.padPending && !game.input.empty()){
            string state=std::move(game.input.front());game.input.erase(game.input.begin());
            game.padPending=true;poll(Pad,"input",state);
        }
    }
    bool gamePad(uint32_t keys,int lx,int ly,int rx,int ry,int lt,int rt,const PcStream::Pad* extra=nullptr){
        using namespace PadButtons;
        if(!visible || !game.live())return false;
        uint32_t pressed=keys & ~game.lastButtons;game.lastButtons=keys;
        if((keys&TouchPad) && (!game.direct || (keys&Options) || game.alongside)){
            if(keys&Options){endGame("Game closed");abandonResolution();return true;}
            if(mosaic.active){
                if(pressed&Triangle){
                    game.large=!game.large;
                    if(game.large)mosaic.move(int(panes.size())-mosaic.focus);
                }
                if(!game.large && !editStack(pressed)){
                    if(pressed&(L1|R1))mosaic.move(pressed&L1?-1:1);
                    if(pressed&Square)mosaic.cycle();
                    if(pressed&Up)mosaic.shift();
                    if(pressed&Left)mosaic.mix();
                    if(pressed&L2)mosaic.adjustGain(-10);
                    if(pressed&R2)mosaic.adjustGain(10);
                    if(pressed&Right)mosaic.lockAudio();
                    if(pressed&Down)mosaic.mute();
                }
            }
            keys=0;lx=ly=rx=ry=128;lt=rt=0;extra=nullptr;
        }
        if(game.direct){
            PcStream::Pad pad=extra?*extra:PcStream::Pad{};
            pad.keys=keys;pad.lx=lx;pad.ly=ly;pad.rx=rx;pad.ry=ry;pad.lt=lt;pad.rt=rt;
            computer.input(pad);return true;
        }
        static constexpr uint32_t mapping[]={Cross,Circle,Square,Triangle,0x1,0,Options,L3,R3,L1,R1,Up,Down,Left,Right};
        int mask=0;
        for(int i=0;i<15;i++)if(keys&mapping[i])mask|=1<<i;
        string body="{\"mask\":"+std::to_string(mask);
        if(game.analog){
            auto axis=[](int v){return std::abs(v-128)<10?0:std::clamp((v-128)*258,-32767,32767);};
            body+=",\"axes\":["+std::to_string(axis(lx))+","+std::to_string(axis(ly))+","+
                std::to_string(axis(rx))+","+std::to_string(axis(ry))+","+
                std::to_string(lt*32767/255)+","+std::to_string(rt*32767/255)+"]";
        }
        body+="}";
        if(body!=game.lastInput){
            // Coalesce analog changes but keep short button presses and releases.
            if(!game.input.empty() && game.lastInput.substr(0,game.lastInput.find(','))==body.substr(0,body.find(',')))
                game.input.back()=body;
            else if(game.input.size()<12)game.input.push_back(body);
            else{endGame("Controller connection stalled");return true;}
            game.lastInput=body;
        }
        return true;
    }
    void gateway(string mode,bool alongside){
        prompt("Pleazyng game gateway HTTPS origin",[this,mode,alongside](string base){
            if(!base.empty() && base.back()=='/')base.pop_back();
            if(base.empty() || origin(base)!=base){page.hint="Enter HTTPS scheme, hostname and optional port";return;}
            prompt("Gateway key (64 hexadecimal characters)",[this,mode,base,alongside](string key){
                if(!gameKey(key)){page.hint="Invalid gateway key";return;}
                loading="Connecting to "+mode;
                fetch(base+"/roku/start","{\"audio\":true,\"mode\":\""+mode+"\"}","Authorization: Bearer "+key,
                    [this,base,alongside](const string& body){
                        Json j(cJSON_ParseWithLength(body.data(),body.size()),cJSON_Delete);
                        string key=str(j.get(),"session");
                        if(!gameKey(key)){page.hint="Invalid game session";return;}
                        game={};game.base=base;game.key=key;game.alongside=alongside;game.large=!alongside;
                        game.avc=cJSON_IsTrue(prop(j.get(),"h264"));
                        if(!game.avc && !legacyGateway){
                            endGame("Gateway lacks source video. Update the gateway or enable legacy JPEG in Games.");
                            return;
                        }
                        game.stereo=cJSON_IsTrue(prop(j.get(),"audio"));
                        game.analog=cJSON_IsTrue(prop(j.get(),"gamepad"));
                        picture.clear();pw=ph=0;
                        page.hint="Touchpad + Options closes the game";
                        if(alongside){++generation;abandonResolution();busy=true;resolvePane(0);}
                        else previewAudio.select(0);
                    },true,4096,legacyGateway?"X-Pleazyng-Video: 720p":"X-Pleazyng-Video: source",false,true);
            },true);
        });
    }
    void gameChoices(){
        for(string mode:{"moonlight","steam"}){
            string name=mode=="moonlight"?"Moonlight":"Steam";
            add("Play "+name+" here","Paired Pleazyng gateway. Touchpad + Options to close.","In app",[this,mode]{gateway(mode,false);});
            if(!panes.empty() && panes.size()<4)add(name+" with Multiview",
                "Touchpad + Triangle for fullscreen. Touchpad + L1 or R1 switches audio.","In app",
                [this,mode]{gateway(mode,true);});
        }
    }
