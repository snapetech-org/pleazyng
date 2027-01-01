// SPDX-License-Identifier: GPL-3.0-or-later
// Included in Hub. Resolve only profile-owned media items. Both metadata
// and byte ranges use the existing private HTTPS transport without redirects.
    struct CastSource {
        string path,auth,mime;
        int64_t bytes=0;
        string source{},scope{};
    };
    // A title never enters the audio queue or the music history. Keep the
    // exact profile, server and parental decision attached to the choice.
    struct CastItem : Song {
        TitlePtr video;
        string subtitles;
        bool transfer=false,force=false,noHistory=false;
        unsigned gate=0;
        CastItem()=default;
        CastItem(const Song& song):Song(song){}
    };
    struct CastOutput {
        CastItem song;
        string session,source,expectedCert,savedRef;
        bool savedPause=false,startPaused=false;
        size_t savedIndex=0;
        double savedAt=0;
        uint16_t port=8009;
        HomeClock::time_point nextSave{},retrySave{};
        bool reported=false,lastPaused=false,adaptive=false,textOn=false;
        HomeClock::time_point nextReport{};
        vector<Song> queue;
        size_t index=0;
        unsigned serial=0;
        bool one=false,repeat=false,move=false,resolving=false;
        int state=-1;
        double position=0;
        string profile,name;
    } outputMusic;
    CastSender sender;
    std::shared_ptr<CastSource> castLookup;
    static string castMime(string type,bool video=false){
        type=privateLower(type);
        if(video){
            if(type=="mp4" || type=="m4v")return "video/mp4";
            if(type=="webm")return "video/webm";
            return {};
        }
        if(type=="mp3" || type=="mpeg")return "audio/mpeg";
        if(type=="m4a" || type=="mp4" || type=="alac")return "audio/mp4";
        if(type=="flac")return "audio/flac";
        if(type=="aac")return "audio/aac";
        if(type=="wav")return "audio/wav";
        if(type=="ogg" || type=="opus" || type=="oga")return "audio/ogg";
        if(type=="webm")return "audio/webm";
        return {};
    }
    static CastSource castFile(const string& provider,const string& id,const string& base,
                               const string& auth,const string& data,bool video=false){
        auto root=CompanionProtocol::parse(data);
        auto object=root.get();
        if(!object)return {};
        if(provider=="subsonic"){
            if(video)return {};
            auto song=prop(prop(object,"subsonic-response"),"song");
            if(str(song,"id")!=id || cJSON_IsTrue(prop(song,"isVideo")))return {};
            return {base,{},castMime(str(song,"suffix")),Party::number(song,"size",1LL<<40)};
        }
        if(provider=="plex"){
            auto items=prop(prop(object,"MediaContainer"),"Metadata");
            if(!cJSON_IsArray(items) || cJSON_GetArraySize(items)!=1)return {};
            auto song=items->child,media=prop(song,"Media");
            auto type=str(song,"type");
            if((video?(type!="movie" && type!="episode" && type!="clip"):type!="track") ||
               str(song,"ratingKey")!=id || !cJSON_IsArray(media))return {};
            for(auto m=media->child;m;m=m->next){
                auto parts=prop(m,"Part");
                if(!cJSON_IsArray(parts) || cJSON_GetArraySize(parts)!=1)continue;
                auto part=parts->child;
                auto key=str(part,"key"),mime=castMime(str(part,"container"),video);
                if(mime.empty())mime=castMime(str(m,"container"),video);
                if(mime.empty() || key.rfind("/library/parts/",0)!=0 || key.find("..")!=string::npos ||
                   key.find_first_not_of("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ/_.-")!=string::npos)continue;
                return {base+key,auth,mime,Party::number(part,"size",1LL<<40)};
            }
            return {};
        }
        if((provider!="jellyfin" && provider!="emby") || str(object,"Id")!=id ||
           safeId(id).empty() || cJSON_IsTrue(prop(object,"IsFolder")) || str(object,"PlayAccess")=="None")return {};
        auto type=str(object,"Type");
        if(video?(type!="Movie" && type!="Episode" && type!="Video"):type!="Audio")return {};
        auto sources=prop(object,"MediaSources");
        if(cJSON_IsArray(sources))for(auto s=sources->child;s;s=s->next){
            auto source=safeId(str(s,"Id")),mime=castMime(str(s,"Container"),video);
            auto size=Party::number(s,"Size",1LL<<40);
            if(source.empty() || mime.empty() || size<=0 || cJSON_IsFalse(prop(s,"SupportsDirectStream")))continue;
            return {base+(video?"/Videos/":"/Audio/")+id+"/stream?Static=true&MediaSourceId="+source,auth,mime,size,source};
        }
        return {};
    }
    static bool castFetch(const string& url,const string& credential,const string& range,CastRelay::Reply done,
                          const string& body={}){
        if(origin(url).empty() || url.size()>=EVO_NET_MAX_URL || credential.find_first_of("\r\n")!=string::npos)return false;
        const char* headers[4]={"X-Pleazyng-Private: 1"};
        int n=1;
        if(!credential.empty())headers[n++]=credential.c_str();
        if(!range.empty())headers[n++]=range.c_str();
        else headers[n++]="Accept: application/json";
        if(!body.empty())headers[n++]="Content-Type: application/x-www-form-urlencoded";
        struct Task {CastRelay::Reply done;bool range;};
        auto task=std::make_unique<Task>(Task{std::move(done),!range.empty()});
        if(evo_net_request_async(body.empty()?"GET":"POST",url.c_str(),body.empty()?nullptr:body.c_str(),headers,n,
            [](int ok,int code,const char *bytes,size_t size,void *context){
                std::unique_ptr<Task> r(static_cast<Task*>(context));
                bool good=ok && bytes && size>0 && size<=(r->range?512u<<10:4u<<20) && code==(r->range?206:200);
                r->done(good?string(bytes,size):string{});
            },task.get()))return false;
        task.release();return true;
    }
    static bool castVideoId(const TitlePtr& t){
        return t && !t->folder && !t->live && canDownload(*t) &&
            (t->provider=="plex" ? t->id.rfind("video:@",0)==0 && !plexScope(t->id).empty() :
             t->id.rfind("i:",0)==0);
    }
    bool castPlayable(const CastItem& song){
        if(!song.video)return safeSong(song);
        const auto& t=song.video;
        return castVideoId(t) && song.gate==parentalGeneration &&
            song.ref=="evo://"+t->provider+"/"+t->id && song.title==t->title &&
            Party::validText(song.title,256) && song.title.find("://")==string::npos;
    }
    bool castAuthorized(const CastItem& song){
        return !song.scope.empty() && castPlayable(song) && songIdentity(song.ref)==song.scope &&
               profileStore.activeId()==outputMusic.profile && !needsCatalogPin() && !party.bound && group.id.empty();
    }
    // Keep a separate receiver playhead. A successful live move adopts the
    // local session, including metadata and pending requests, exactly once.
    void castTracking(bool stop,bool finished,HomeClock::time_point now){
        auto& song=outputMusic.song;
        auto& t=song.video;
        if(!t || song.noHistory || !castAuthorized(song)){
            reportingCast.reset();return;
        }
        if(stop){
            if(reportingCast && finished && reportingCast->item==t->id && reportingCast->provider==t->provider)
                reportingCast->progress=10000;
            closeReport(reportingCast);return;
        }
        if(sender.phase!=CastSender::Playing || (song.transfer && videoMove.step!=VideoMove::Remote))return;
        if(song.transfer && !reportingCast && reportingVideo && reportingVideo->provider==t->provider &&
           reportingVideo->item==t->id && reportingVideo->profile==profileStore.activeId())
            reportingCast=std::move(reportingVideo);
        sampleReport(reportingCast,t->provider,t->id,sender.position,t->duration,sender.paused,now);
    }
    // Cast and local playback can overlap. Never change the provider player's
    // chosen source, paused flag or session while reporting the remote video.
    void castProgress(bool stop=false,bool finished=false){
        auto& o=outputMusic;
        auto& t=o.song.video;
        auto now=HomeClock::now();
        if(reportingCast || (t && reportsEnabled()))castTracking(stop,finished,now);
        if(!t || o.song.noHistory || (stop && !o.reported) || !castAuthorized(o.song))return;
        if(!stop && o.reported && now<o.nextReport && o.lastPaused==sender.paused)return;
        if(!stop)o.position=sender.position;
        if(!std::isfinite(o.position) || o.position<0 || o.position>86400)return;
        if(t->duration>0 && t->duration<=86400){
            if(finished)o.position=double(t->duration);
            if(o.position>t->duration+1)return;
        }
        bool plex=t->provider=="plex";
        string base,auth,user,path,body;
        if(!albumAuth(plex?"plex:"+plexScope(t->id):t->provider,base,auth,user) ||
           base.find_first_of("?#")!=string::npos)return;
        if(base.back()=='/')base.pop_back();
        auto key=t->id.substr(t->id.rfind(':')+1);
        auto ms=int64_t(o.position*1000);
        if(plex){
            path=base+"/:/timeline?ratingKey="+key+"&key=/library/metadata/"+key+
                 "&state="+(stop?"stopped":sender.paused?"paused":"playing")+"&time="+std::to_string(ms);
            if(t->duration>0 && t->duration<=86400)path+="&duration="+std::to_string(1000*t->duration);
        }else{
            if(o.session.empty() || safeId(o.source).empty())return;
            path=base+"/Sessions/Playing"+(stop?"/Stopped":o.reported?"/Progress":"");
            body=R"({"ItemId":")"+key+R"(","MediaSourceId":")"+o.source+R"(","PlaySessionId":")"+o.session+
                 R"(","PlayMethod":")"+(o.adaptive?"Transcode":"DirectPlay")+R"(","CanSeek":true,"IsPaused":)"+(sender.paused?"true":"false")+
                 R"(,"PositionTicks":)"+std::to_string(ms*10000)+"}";
        }
        const char* headers[]={"X-Pleazyng-Private: 1",auth.c_str(),"Content-Type: application/json"};
        o.nextReport=now+std::chrono::seconds(10);
        if(path.size()<EVO_NET_MAX_URL && !evo_net_request_async(plex?"GET":"POST",path.c_str(),
            plex?nullptr:body.c_str(),headers,plex?2:3,[](int,int,const char*,size_t,void*){},nullptr)){
            o.reported=!stop;o.lastPaused=sender.paused;
        }
    }
    void castEnd(bool failed=false){
        castProgress(true,sender.phase==CastSender::Finished);
        castLookup.reset();sender.clear();outputMusic={};
        if(failed)sender.phase=CastSender::Failed;
    }
#include "cast_video.hpp"
#include "cast_session.hpp"
    bool castPrepare(const CastItem& song){
        string provider,id,base,auth,user,path,body;
        if(!castAuthorized(song) || !splitSource(song.ref,provider,id))return false;
        if(provider=="subsonic"){
            auto params=sonic.params();base=sonic.stream(id);
            if(params.empty() || base.empty())return false;
            body=params+"&f=json&id="+encode(id);
            path=sonic.root+"/rest/getSong.view";
        }else{
            bool plex=provider=="plex";
            if(!albumAuth(plex?"plex:"+plexScope(id):provider,base,auth,user) || base.find_first_of("?#")!=string::npos)return false;
            if(base.back()=='/')base.pop_back();
            id=id.substr(id.rfind(':')+1);
            if(safeId(id).empty() || (plex && !decimalId(id)))return false;
            path=base+(plex?"/library/metadata/"+id:"/Users/"+user+"/Items/"+id+"?Fields=MediaSources");
        }
        castLookup=std::make_shared<CastSource>();
        outputMusic.resolving=true;
        return castFetch(path,auth,{},[weak=std::weak_ptr<CastSource>(castLookup),provider,id,base,auth,video=bool(song.video),session=outputMusic.session,force=song.force,policy=videoPolicy](string data){
            if(auto result=weak.lock()){
                *result=video?castStream(provider,id,base,auth,data,session,force,policy):castFile(provider,id,base,auth,data);
                if(!result->bytes)result->bytes=-1;
            }
        },body);
    }
    void castSkip(int step,bool automatic=false){
        auto& o=outputMusic;
        if(o.resolving || (sender.phase!=CastSender::Playing && sender.phase!=CastSender::Finished))return;
        auto next=int(o.index)+(automatic && o.one?0:step);
        if(next<0 || next>=int(o.queue.size())){
            if(!o.repeat){if(automatic)castEnd();return;}
            next=next<0?int(o.queue.size())-1:0;
        }
        o.startPaused=false;o.index=size_t(next);o.song=o.queue[o.index];o.position=0;o.move=false;
        if(!castPrepare(o.song))castEnd(true);
    }
    void castStart(CastItem song,const string& ip,string name,uint16_t port=8009,bool player=false){
        castBrowser.close();
        castEnd();auto& o=outputMusic;
        o.port=port;o.song=song;o.profile=profileStore.activeId();o.name=std::move(name);o.serial=music.serial;
        if(song.video){
            o.session=CompanionProtocol::randomId();
            if(song.video->resume>0 && song.video->resume<=86400 &&
               (song.video->duration<=0 || song.video->resume<song.video->duration))o.position=song.video->resume;
        }else if(music.index<music.queue.size() && music.queue[music.index].ref==song.ref &&
           music.queue[music.index].scope==song.scope){
            o.queue=music.queue;o.index=music.index;o.one=music.one;o.repeat=music.repeat;
            o.move=music.bound && music.expected==song.ref;
        }else o.queue.push_back(song);
        if(!castAuthorized(song) || !sender.start(ip,port)){
            castEnd(true);
            if(!player)page.hint="Could not connect. Check the server, receiver and account.";
            return;
        }
        if(!player)castMenu(false);
    }
    void castTick(){
        if((sender.phase==CastSender::Idle || sender.phase==CastSender::Failed) && !page.castControls && outputMusic.profile.empty())return;
        auto& o=outputMusic;
        if(sender.phase!=CastSender::Failed && sender.phase!=CastSender::Idle){
            if(!castAuthorized(o.song) || ((sender.phase==CastSender::Confirm || sender.phase==CastSender::Connecting ||
                sender.phase==CastSender::Handshake) && !page.castControls && !plztv::musicPanel.outputs.visible)){
                castEnd(true);
            }else{
                if(sender.phase==CastSender::Stopping && !o.savedRef.empty()){forgetCast();o.savedRef.clear();}
                sender.pump();
            }
        }
        if(sender.phase==CastSender::Confirm && !o.expectedCert.empty()){
            if(!sender.approve(o.expectedCert)){castEnd(true);page.hint="Receiver identity changed. Select it again.";return;}
            o.expectedCert.clear();
        }
        if(sender.phase==CastSender::Ready && !o.resolving && !castPrepare(o.song))castEnd(true);
        if(sender.phase==CastSender::Finished && !o.resolving){
            if(o.song.video || (!o.repeat && !o.one && o.index+1>=o.queue.size()))forgetCast();
            if(o.song.video)castEnd();else castSkip(1,true);
        }
        if(castLookup && castLookup->bytes && sender.phase!=CastSender::Failed){
            auto src=std::move(castLookup);o.resolving=false;o.source=src->source;
            if(o.move){
                o.move=music.bound && music.serial==o.serial && music.expected==o.song.ref;
                if(o.move)o.position=music.ticks/10000000.;
            }
            CastSender::Adaptive adaptive{src->path,src->scope,[auth=src->auth](const string& url,CastRelay::Reply done){
                return castSegment(url,auth,std::move(done));
            }};
            o.adaptive=!src->scope.empty();o.textOn=!o.song.subtitles.empty();
            if(src->bytes<0 || src->mime.empty() || !castAuthorized(o.song) ||
               !sender.load(o.song.title,src->mime,src->bytes,o.position,
                  [src](int64_t first,int64_t last,CastRelay::Reply reply){
                      auto range="Range: bytes="+std::to_string(first)+"-"+std::to_string(last);
                      return castFetch(src->path,src->auth,range,std::move(reply));
                  },!o.song.transfer && !o.startPaused,o.song.subtitles,o.adaptive?&adaptive:nullptr))castEnd(true);
        }
        if(sender.phase==CastSender::Playing && (!o.song.transfer || videoMove.step==VideoMove::Remote))checkpointCast();
        if(sender.phase==CastSender::Playing && o.song.video && (!o.song.transfer || videoMove.step==VideoMove::Remote)){
            o.position=sender.position;
            castProgress();
        }
        if(sender.phase==CastSender::Playing && !sender.paused && !o.resolving && o.move){
            if(music.bound && o.serial==music.serial && music.expected==o.song.ref)music.pauseOnAck=true;
            o.move=false;
        }
        if(sender.phase==CastSender::Failed || sender.phase==CastSender::Idle){
            if(!o.profile.empty())castEnd(sender.phase==CastSender::Failed);
            if(page.castControls && !plztv::musicPanel.outputs.visible)castMenu(false);
            return;
        }
        int state=int(sender.phase)*4+int(sender.paused)+2*int(o.resolving);
        if(!plztv::musicPanel.outputs.visible && page.castControls && state!=o.state){o.state=state;castMenu(false);}
        if(!plztv::musicPanel.outputs.visible && page.castPicker && sender.phase==CastSender::Playing && !page.rows.empty() &&
           page.rows.front().kind!="speaker-current")castPicker(o.song,false);
    }
    CastDiscovery castBrowser;
    CastItem castChoice;
    void videoOutput(const TitlePtr& t){
        if(!castVideoId(t))return;
        auto ref="evo://"+t->provider+"/"+t->id;
        castResumeAction(ref);
        auto owner=songIdentity(ref);
        if(owner.empty())return;
        add("Play on",t->resume>0?"Resume on a Cast device":"Play on a Cast device","Cast",[this,t,ref,owner]{
            if(!outputMusic.profile.empty()){castMenu();return;}
            parentalAuthorize(true,t->rating,[this,t,ref,owner]{
                CastItem choice(Song{ref,t->title,owner});
                choice.video=t;choice.gate=parentalGeneration;
                if(owner!=songIdentity(ref) || !castPlayable(choice)){page.hint="Reopen this title to cast";return;}
                castPicker(choice);
            },ref);
        });
    }
    void castHere(const CastItem& item,double start,bool remote){
        auto video=item.video;
        if(!video || !castPlayable(item) || item.scope!=songIdentity(item.ref) || needsCatalogPin() ||
           (remote && (!castAuthorized(item) || outputMusic.song.ref!=item.ref)))return;
        auto ref=item.ref;
        if(!ProviderHostScreen::launchRecent(ref.c_str(),video->title.c_str(),start)){
            page.hint="Could not start playback on this TV";return;
        }
        if(remote){castProgress(true);sender.control("STOP");}
    }
    void castMenu(bool remember=true){
        int cursor=remember?0:page.pos;
        auto& o=outputMusic;
        show("Play on",o.name,remember);page.castControls=true;page.outputSheet=true;
        if(sender.phase==CastSender::Idle || sender.phase==CastSender::Failed){
            page.hint=sender.phase==CastSender::Failed?"Cast disconnected. Check the device and media format.":"Casting stopped";
            page.castControls=false;
            add("Back","Return to the previous screen","",[this]{back();});return;
        }
        if(sender.phase==CastSender::Confirm){
            page.hint="Confirm the receiver and its SHA-256 fingerprint";
            add(sender.device+"   ·   "+o.name,o.song.video?"Stream this video on your local network":"Stream this track and queue on your local network","Cast",
                [this,cert=sender.fingerprint]{if(!sender.approve(cert))castEnd(true);});
            for(int i=0;i<2;i++)add(sender.fingerprint.substr(i*32,32),"","",[this]{page.pos=0;});
            add("Cancel","Keep playing here","",[this]{castEnd();back();});
        }else if(sender.phase==CastSender::Playing && !o.resolving){
            page.hint=o.name+"   ·   "+o.song.title;
            auto command=[this](string label,string action,int delta=0){
                add(label,outputMusic.song.title,"",[this,action,delta]{
                    if(!sender.control(action,std::max(0.,sender.position+delta)))page.hint="Cast command unavailable";
                });
            };
            command(sender.paused?"Resume":"Pause",sender.paused?"PLAY":"PAUSE");
            command("Back 10 seconds","SEEK",-10);command("Forward 10 seconds","SEEK",10);
            if(o.index || o.repeat)add("Previous","Play the previous track","",[this]{castSkip(-1);});
            if(o.index+1<o.queue.size() || o.repeat)add("Next","Play the next track","",[this]{castSkip(1);});
            if(o.song.video)add("This TV","Resume this video on the console","",[this]{
                castHere(outputMusic.song,sender.position,true);
            });
            else add("This TV","Resume this song on the console","",[this]{
                auto& state=outputMusic;
                if(!castAuthorized(state.song) || state.index>=music.queue.size() ||
                   music.queue[state.index].ref!=state.song.ref || music.queue[state.index].scope!=state.song.scope){
                    page.hint="The play queue changed. Select the song again.";return;
                }
                auto position=sender.position;
                if(!startSong(state.index))return;
                castReturn=music.serial;castPosition=position;
                sender.control("STOP");
            });
            if(!sender.captions.url.empty())add(o.textOn?"Hide subtitles":"Show subtitles","","",[this]{
                if(sender.textTrack(!outputMusic.textOn))outputMusic.textOn=!outputMusic.textOn;
                castMenu(false);
            });
            command("Stop casting","STOP");
        }else add("Cancel","Connecting to "+o.name,"",[this]{castEnd();back();});
        page.pos=std::clamp(cursor,0,int(page.rows.size())-1);
    }
    unsigned castReturn=0;
    double castPosition=0;
    void castOptions(CastItem song){
        show("Advanced","Manual connection, allow playback on this device");
        page.outputSheet=true;
        if(song.video)add(song.force?"Use automatic quality":"Transcode on the server","H.264 and AAC over HLS","",[this,song]()mutable{
            song.force=!song.force;back();castChoice=song;castPicker(song,false);
        });
        add("Enter an address","Cast to a private IPv4 address","",[this,song]{
            prompt("Cast receiver IP address",[this,song](string ip){
                if(!CastRelay::lan(ip)){page.hint="Enter a private IPv4 address.";return;}
                castStart(song,ip,ip);
            });
        });
        page.rows.back().kind="cast";
        add("Companion remote","Pair a phone for music control and group playback","",[this]{companionSettings();});
        page.rows.back().kind="advanced";
    }
    void castPicker(CastItem song,bool remember=true){
        int cursor=remember?0:page.pos;
        if(remember){
            castChoice=song;
            if(sender.phase==CastSender::Failed)castEnd();
            if(sender.phase==CastSender::Idle)castBrowser.start();
        }
        auto opened=remember?HomeClock::now():page.sheetOpened;
        show("Play on",song.video?"Choose where the video plays":"Choose where the music plays",remember);
        page.outputSheet=true;page.castPicker=true;page.sheetOpened=opened;
        if(sender.phase!=CastSender::Idle && sender.phase!=CastSender::Failed){
            add(outputMusic.name,"Playing here","",[this]{castMenu();});
            page.rows.back().kind="speaker-current";
        }else{
            bool playing=music.bound && music.expected==song.ref;
            add("This TV",playing?"Playing here":"Play on this device","",[this,song]{
                if(song.video)castHere(song,std::max<int64_t>(0,song.video->resume),false);
                else if(music.bound && music.expected==song.ref)back();
                else if(song.scope==songIdentity(song.ref))playSongs({song},0,false);
            });
            page.rows.back().kind=playing?"tv-current":"tv";
            for(auto& d:castBrowser.devices)if(Party::validText(d.name,96)){
                add(d.name,d.ip,"",[this,song,d]{castStart(song,d.ip,d.name,d.port);});
                page.rows.back().kind="speaker";
            }
            if(song.ref.rfind("evo://jellyfin/a:",0)==0 || song.ref.rfind("evo://emby/a:",0)==0){
                add("Server devices","Control another signed-in player","",[this,song]{speakers(song);});
                page.rows.back().kind="speaker";
            }
            add("Cast to a device",castBrowser.fd>=0?"Searching for devices…":"","",[this,song]{
                castBrowser.start();castPicker(song,false);
                if(castBrowser.fd<0)page.hint="Discovery unavailable. Try Advanced.";
            });
            page.rows.back().kind="cast";
        }
        add("Advanced","Manual connection, allow playback on this device","",[this,song]{castOptions(song);});
        page.rows.back().kind="advanced";
        page.pos=std::clamp(cursor,0,int(page.rows.size())-1);
    }
    void outputTick(){
        if(castBrowser.fd>=0){
            if(plztv::musicPanel.outputs.visible)castBrowser.pump();
            else if(!page.castPicker || submit || !visible)castBrowser.close();
            else if(castBrowser.pump())castPicker(castChoice,false);
        }
        castTick();
    }
    HomeClock::time_point outputOpened{};
    string outputAddress,outputAction;
    template<class Player> void playerOutputs(plztv::MusicPanel& panel,plztv::MusicPanel::Command cmd,Player *p){
        using P=plztv::MusicPanel;
        auto& out=panel.outputs;
        if(cmd==P::CloseOutputs){
            out={};outputAddress.clear();castBrowser.close();outputAction.clear();return;
        }
        if(cmd==P::OpenOutputs){
            out={};out.visible=true;outputOpened=HomeClock::now();outputAction.clear();outputAddress.clear();
            if(sender.phase==CastSender::Failed)castEnd();
            if(sender.phase==CastSender::Idle)castBrowser.start();
        }
        if(!out.visible)return;
        out.textSize=appearance.textSize;out.strongFocus=appearance.strongFocus;
        out.sheetProgress=appearance.still?1.f:std::clamp(std::chrono::duration<float>(
            HomeClock::now()-outputOpened).count()*4,0.f,1.f);
        out.title=i18n::text("Play on",appLanguage);
        bool video=!panel.videoRef.empty();
        out.hint=i18n::text(video?"Choose where the video plays":"Choose where the music plays",appLanguage);
        vector<P::Outputs::Line> rows;
        vector<std::pair<string,Action>> choices;
        auto addRow=[&](string key,string title,string description,string icon,Action choose){
            choices.emplace_back(std::move(key),std::move(choose));
            rows.push_back({i18n::text(title,appLanguage),i18n::text(description,appLanguage),icon,false});
        };
        auto close=[&]{playerOutputs(panel,P::CloseOutputs,p);};
        auto& o=outputMusic;
        if(sender.phase==CastSender::Playing && !o.resolving && (!o.song.transfer || videoMove.step==VideoMove::Remote)){
            out.hint=o.name+"   ·   "+o.song.title;
            addRow("tv","This TV","Resume on the console","tv",[&]{
                if(!castAuthorized(o.song))return;
                if(o.song.video){
                    if(videoReference(p)==o.song.ref){
                        p->seekTo(sender.position);p->setPaused(sender.paused);sender.control("STOP");videoMove={};
                    }else castHere(o.song,sender.position,true);
                    close();return;
                }
                if(music.bound && music.expected==o.song.ref && p && p->isActive()){
                    p->seekTo(sender.position);p->setPaused(false);
                }else{
                    if(o.index>=music.queue.size() || music.queue[o.index].ref!=o.song.ref ||
                       music.queue[o.index].scope!=o.song.scope || !startSong(o.index))return;
                    castReturn=music.serial;castPosition=sender.position;
                }
                sender.control("STOP");close();
            });
            addRow(sender.paused?"resume":"pause",o.name,sender.paused?"Resume":"Pause","speaker-current",
                   [&]{sender.control(sender.paused?"PLAY":"PAUSE");});
            auto seek=[&](int delta){sender.control("SEEK",std::max(0.,sender.position+delta));};
            addRow("back","Back 10 seconds","","speaker",[&,seek]{seek(-10);});
            addRow("forward","Forward 10 seconds","","speaker",[&,seek]{seek(10);});
            if(o.index || o.repeat)addRow("previous","Previous","","speaker",[&]{castSkip(-1);});
            if(o.index+1<o.queue.size() || o.repeat)addRow("next","Next","","speaker",[&]{castSkip(1);});
            if(!sender.captions.url.empty())addRow("text",o.textOn?"Hide subtitles":"Show subtitles","","advanced",[&]{
                if(sender.textTrack(!o.textOn))o.textOn=!o.textOn;
            });
            addRow("stop","Stop casting","","cast",[&]{sender.control("STOP");close();});
        }else if(sender.phase==CastSender::Confirm){
            out.hint="Check the receiver and its SHA-256 fingerprint";
            addRow("approve:"+sender.fingerprint,sender.device+"   ·   "+o.name,
                   o.song.video?"Stream this video on your local network":"Stream this track and queue on your local network","cast",[&]{
                if(!sender.approve(sender.fingerprint))castEnd(true);
            });
            for(int i=0;i<2;i++)addRow("print",sender.fingerprint.substr(i*32,32),"","cast",[&]{out.cursor=0;});
            addRow("cancel","Cancel","Keep playing here","tv",[&]{castEnd();close();});
        }else if(sender.phase!=CastSender::Idle && sender.phase!=CastSender::Failed){
            addRow("cancel","Cancel","Connecting to "+o.name,"cast",[&]{castEnd();close();});
        }else{
            if(sender.phase==CastSender::Failed)out.hint="Could not cast. Check the receiver and stream format.";
            addRow("here","This TV","Playing here","tv-current",close);
            if((video || (music.bound && music.index<music.queue.size() && !music.queue[music.index].scope.empty())) &&
               group.id.empty()){
                auto start=[&](string ip,string name,uint16_t port){
                    if(video)castFromPlayer(p,panel,ip,name,port);
                    else castStart(music.queue[music.index],ip,name,port,true);
                    out.cursor=0;
                };
                if(!outputAddress.empty()){
                    string address=std::move(outputAddress);outputAddress.clear();
                    if(CastRelay::lan(address))start(address,address,8009);
                    else castEnd(true);
                    return;
                }
                for(auto& d:castBrowser.devices)if(Party::validText(d.name,96))
                    addRow("device:"+d.ip+":"+std::to_string(d.port),d.name,d.ip,"speaker",
                           [&,d,start]{start(d.ip,d.name,d.port);});
                addRow("scan","Cast to a device",castBrowser.fd>=0?"Searching for devices…":"","cast",[&]{
                    castBrowser.start();out.cursor=0;
                });
                if(video)addRow("quality","Video quality",panel.transcode?"Transcode on the server":"Automatic","advanced",
                    [&]{panel.transcode=!panel.transcode;});
                addRow("address","Advanced","Enter a Cast receiver IP address","advanced",[&]{
                    if(!evo_keyboard_is_open())evo_keyboard_open("Cast receiver IP address","",15,
                        [](const char *ip,void *ctx){
                            if(ip && plztv::musicPanel.outputs.visible)static_cast<Hub*>(ctx)->outputAddress=ip;
                        },this);
                });
            }else out.hint=group.id.empty()?"Choose a server track to cast":"Leave group playback before casting";
            if(!video && companion.groupReady())addRow("group",group.id.empty()?"Group playback":"Leave group",
                groupLabel(),"speaker",[&]{if(toggleGroup(p))close();});
        }
        out.total=int(rows.size());out.cursor=std::clamp(out.cursor,0,out.total-1);
        int count=out.textSize?9:12;
        out.first=std::clamp(out.cursor-count/2,0,std::max(0,out.total-count));
        rows[out.cursor].selected=true;
        out.rows.assign(rows.begin()+out.first,rows.begin()+std::min(out.first+count,out.total));
        auto& choice=choices[out.cursor];
        // Discovery and receiver status can change the list before Cross.
        // Invoke only the action whose identity was actually displayed.
        if(cmd==P::PickOutput && !outputAction.empty() && outputAction==choice.first){
            outputAction.clear();choice.second();
        }else outputAction=choice.first;
    }
