// SPDX-License-Identifier: GPL-3.0-or-later
// Controller routes for the Jellyfin and Emby LiveTv APIs. A screen remembers
// the server and profile, never the token. Recheck both before every operation.
    struct TvAccount {
        string id,base,user;
        string name()const{return id=="emby"?"Emby":"Jellyfin";}
        bool read(string& auth) {
            char addr[512]={},field[1536]={},uid[80]={};
            if(!pleazyng_media_server(id=="emby",addr,sizeof addr,field,sizeof field,uid,sizeof uid) ||
               origin(addr).empty() || !*field || safeId(uid).empty() ||
               (!base.empty() && (base!=addr || user!=uid)))return false;
            base=addr;user=uid;auth=field;return true;
        }
    };
    enum class TvList {Channels,Favorites,Now,Guide,Sports,Recordings,Timers,Series,Entertainment};
    static string tvId(cJSON* obj,const char* key="Id"){
        string id=safeId(str(obj,key));
        return id.size()<=120?id:"";
    }
    static string tvDate(cJSON* obj){
        auto time=str(obj,"StartDate");
        if(time.size()<16 || time[10]!='T')return time;
        return time.substr(0,10)+"  "+time.substr(11,5)+(time.back()=='Z'?" UTC":"");
    }
    LiveRecording recorder;
    bool recordingWasActive=false,recordingWasWaiting=false;
    unsigned recordingDelay=0;
    void recordAddress(string url,unsigned minutes){
        string host;
        if(!privateOrigin(url,host)||host.compare(0,8,"https://")||url.size()<=host.size()||
           url[host.size()]!='/'){
            page.hint="Enter a direct HTTPS MPEG-TS stream or HLS media playlist.";return;
        }
        char mapped[2048]{},key[129]{},ca[8193]{};
        if(privateGateway().route(url.c_str(),mapped,sizeof mapped,key,sizeof key,ca,sizeof ca)!=0){
            page.hint="Use the media server DVR for a paired private connection.";return;
        }
        string root=downloadsRoot();
        mkdir(root.c_str(),0700);
        struct stat st{};
        if(lstat(root.c_str(),&st)||!S_ISDIR(st.st_mode)){page.hint="Downloads unavailable.";return;}
        auto dest=root+"/Live-"+std::to_string(std::time(nullptr))+".ts";
        if(!recorder.begin(host.substr(8),url.substr(host.size()),dest,minutes*60,recordingDelay*60)){
            page.hint="Check the stream address and active recording.";return;
        }
        recordingDelay=0;
        recordingMenu(false);
    }
    void recordingMenu(bool remember=true){
        recordingWasActive=recorder.active();
        recordingWasWaiting=recorder.waiting();
        show("Record a live stream",recorder.status(),remember);
        page.recordingPage=true;
        if(recordingWasWaiting){
            add("Cancel scheduled recording","Cancel this local timer","",[this]{
                recorder.finish(true);recordingMenu(false);
            });
        }else if(recordingWasActive){
            add("Stop and save","Keep complete transport packets in Downloads","",[this]{recorder.finish(false);});
            add("Discard recording","Delete the unfinished recording","",[this]{
                confirmed("Discard recording","Delete the current recording?",[this]{
                    recorder.finish(true);recordingMenu(false);
                });
            });
        }else{
            add("Start recording",recordingDelay?"In "+std::to_string(recordingDelay)+" minutes":"Immediately",
                "Change",[this]{
                    prompt("Start in minutes (0–1440, 0 for now)",[this](string value){
                        if(!plz_delay_minutes(value.c_str(),&recordingDelay)){
                            page.hint="Enter a whole number from 0 to 1440.";return;
                        }
                        recordingMenu(false);
                    });
                });
            for(unsigned minutes:{15u,30u,60u,120u,240u}){
                add("Record "+std::to_string(minutes)+" minutes","HTTPS MPEG-TS or HLS, up to 4095 MiB","",[this,minutes]{
                    Action request=[this,minutes]{
                        prompt("HTTPS .ts or .m3u8 media playlist",[this,minutes](string url){
                            recordAddress(std::move(url),minutes);
                        },true);
                    };
                    if(parentalEnabled)parentalRequest(request);else request();
                });
            }
        }
        add("Open Downloads","Recordings are available to users of this console","",[this]{
            folder(downloadsRoot(),false,true);
        });
    }
    // Let the server order the full lineup before slicing into channel and
    // guide pages. A per-page sort would repeat or omit channels at a boundary.
    int tvChannelOrder=0;
    string tvChannelSort()const{
        if(!tvChannelOrder)return {};
        return string("&SortBy=SortName&SortOrder=")+(tvChannelOrder==1?"Ascending":"Descending");
    }
    void liveSettings(){
        show("Live TV and DVR","Manage your channels and sources");
        add("Sources","","",[this]{liveSources();});
        add("Channels","","",[this]{
            show("Channels","Choose a source to tune in, manage locks or record a program");
            for(string id:{"jellyfin","emby"}){
                TvAccount account{id,{},{}};
                string auth;
                if(account.read(auth))add(account.name(),"","",[this,account]{tvList(account,TvList::Channels,"Channels");});
            }
            add("IPTV","Open playlists and guide","",[this]{openSource("iptv");});
            add("Xtream","Open live channels","",[this]{openSource("xtream");});
            add("Sources","Connect another source","",[this]{liveSources();});
        });
        add("Channel order","","",[this]{
            show("Channel order","Order Jellyfin and Emby channels, favorites and guide pages");
            static const char* labels[]={"Server order","Name A to Z","Name Z to A"};
            for(int i=0;i<3;++i)add(labels[i],"",tvChannelOrder==i?"Selected":"",[this,i]{
                int old=tvChannelOrder;tvChannelOrder=i;
                if(!save()){tvChannelOrder=old;page.hint="Could not save channel order.";return;}
                back();
            });
            page.pos=tvChannelOrder;
        });
    }
    void liveSources(){
        show("Live TV","Choose a source to browse channels and schedules",true,Route::LiveSources);
        add("IPTV","M3U playlists and XMLTV guide","",[this]{openSource("iptv");});
        add("Xtream","Live channels, guide and video on demand","",[this]{openSource("xtream");});
        add("Record a live stream","Save a direct HTTPS stream in Downloads",recorder.waiting()?"Scheduled":recorder.active()?"Recording":"Local",[this]{
            recordingMenu();
        });
        for(string id:{"jellyfin","emby"}){
            TvAccount a{id,{},{}};
            string auth;
            if(a.read(auth))add(a.name(),"Live guide, recordings and scheduled shows","DVR",[this,a]{tvMenu(a);});
            else add(a.name(),"Connect an HTTPS media server to open the guide","",[this,id]{
                auto *p=evo_provider_find(id.c_str());
                if(p && p->id && p->id==id && p->is_configured)chooseConnector(p);
                else connectors();
            });
        }
    }
    void tvMenu(TvAccount a,bool remember=true){
        show(a.name()+" Live TV","Guide and recordings on your media server",remember);
        auto route=[this,a](string name,string description,TvList kind){
            add(name,description,"",[this,a,name,kind]{tvList(a,kind,name);});
        };
        route("On now","Shows currently airing",TvList::Now);
        route("Channels","Tune in, check the schedule or add a pane",TvList::Channels);
        route("Favorite channels","Favorites from your server",TvList::Favorites);
        add("Program guide","Browse the schedule by time and channel","",[this,a]{openGuide(a,guideNow(),0,false,true);});
        route("Program list","Current and upcoming programs",TvList::Guide);
        route("Sports","Current and upcoming events",TvList::Sports);
        route("Recordings","Play recorded shows",TvList::Recordings);
        route("Scheduled recordings","Manage individual recordings",TvList::Timers);
        route("Series recordings","Manage repeating recordings",TvList::Series);
    }
#include "live_guide.hpp"
    void tvRequest(TvAccount a,const char* method,string path,string body,Result done){
        string auth;
        if(!a.read(auth)){page.hint="The TV account changed. Reopen Live TV.";return;}
        request(method,a.base+"/LiveTv/"+path,body,auth,std::move(done),true,4u<<20,"Accept: application/json");
    }
    struct DvrPlan {
        TvAccount provider;
        string title,when,original,editId;
        bool series=false;
        std::map<string,int> changes;
    };
    using PlanPtr=std::shared_ptr<DvrPlan>;
    void tvList(TvAccount a,TvList kind,string label,string channel="",int offset=0,bool remember=true){
        const bool channels=kind==TvList::Channels || kind==TvList::Favorites;
        const bool timers=kind==TvList::Timers || kind==TvList::Series;
        const bool recorded=kind==TvList::Recordings;
        string path=channels?"Channels":recorded?"Recordings":kind==TvList::Timers?"Timers":
                    kind==TvList::Series?"SeriesTimers":"Programs";
        if(!timers){
            path+="?UserId="+a.user+"&StartIndex="+std::to_string(offset)+"&Limit=50";
            if(channels)path+="&AddCurrentProgram=true"+tvChannelSort();
            if(kind==TvList::Favorites)path+="&IsFavorite=true";
            if(!channels && !recorded){
                path+=kind==TvList::Now?"&IsAiring=true":"&HasAired=false";
                if(kind==TvList::Sports)path+="&IsSports=true";
                if(kind==TvList::Entertainment)path+="&IsSports=false&IsNews=false";
                if(!channel.empty())path+="&ChannelIds="+channel;
                path+="&SortBy=StartDate&SortOrder=Ascending";
            }
        }
        tvRequest(a,"GET",path,"",[=](const string& body){
            Json root(cJSON_ParseWithLength(body.data(),body.size()),cJSON_Delete);
            auto *items=prop(root.get(),"Items");
            if(!cJSON_IsArray(items)){page.hint="No TV listing returned. Check the server tuner and permissions.";return;}
            int count=cJSON_GetArraySize(items);
            auto *total=prop(root.get(),"TotalRecordCount");
            if((!count || (timers && offset>=count)) && offset){tvList(a,kind,label,channel,0,remember);return;}
            show(label,a.name()+"  /  "+(count?"Select a title":"No listings"),remember);
            if(offset)add("Previous page","","",[=]{tvList(a,kind,label,channel,std::max(0,offset-50),false);});
            // Timer endpoints return the entire schedule. Page those locally.
            int n=0;
            for(auto *row=items->child;row;row=row->next){
                if(timers && n++<offset)continue;
                if(timers && n>offset+50)break;
                auto id=tvId(row),name=str(row,"Name");
                if(id.empty() || name.empty())continue;
                auto when=tvDate(row);
                if(timers){
                    bool series=kind==TvList::Series;
                    string raw=series?asJson(row):string{};
                    add(name,when+"  "+str(row,"ChannelName"),str(row,"Status"),[=]{
                        tvCancel(a,id,name,series);
                        if(series)add("Edit series","Change the timing and recording rules","",[this,a,id,name,when,raw]{
                            auto plan=std::make_shared<DvrPlan>();plan->provider=a;plan->series=true;
                            plan->original=raw;plan->editId=id;plan->title=name;plan->when=when;
                            back();dvrReview(plan,true);
                        });
                    },{},nullptr,"Timer");
                }else if(recorded){
                    auto t=std::make_shared<TitleItem>();
                    t->provider=a.id;t->name=a.name();t->id="i:"+id;t->title=name;
                    t->video=true;t->rating=str(row,"OfficialRating");
                    t->facts=when;t->summary=str(row,"Overview");
                    auto *ticks=prop(prop(row,"UserData"),"PlaybackPositionTicks");
                    auto *length=prop(row,"RunTimeTicks");
                    if(cJSON_IsNumber(ticks))
                        t->resume=pleazyng::resumeTicks(ticks->valuedouble,
                            cJSON_IsNumber(length)?length->valuedouble:0)/10000000;
                    add(name,when,str(row,"EpisodeTitle"),[this,t]{titleScreen(t);},"",t,"Recording");
                }else{
                    string ch=channels?id:tvId(row,"ChannelId");
                    auto *program=channels?prop(row,"CurrentProgram"):row;
                    if(ch.empty())continue;
                    string station=channels?name:str(row,"ChannelName");
                    string number=channels?str(row,"Number"):"";
                    string detail=channels?str(program,"Name"):when+"  "+station;
                    string heading=channels && !number.empty()?number+"  "+name:name;
                    auto pid=tvId(program),title=str(program,"Name"),info=str(program,"Overview");
                    auto rating=str(program,"OfficialRating");
                    auto timer=tvId(program,"TimerId"),series=tvId(program,"SeriesTimerId");
                    bool repeat=cJSON_IsTrue(prop(program,"IsSeries")) || !tvId(program,"SeriesId").empty();
                    auto now=std::time(nullptr),start=std::time_t(guideTime(str(program,"StartDate"))),end=std::time_t(guideTime(str(program,"EndDate")));
                    bool airing=channels || ((start<0 || start<=now) && (end<0 || end>now));
                    add(heading,detail,!timer.empty()?"Scheduled":str(program,"EpisodeTitle"),[=]{
                        tvProgram(a,ch,station,title,pid,timer,series,info,rating,repeat,airing);
                    });
                }
            }
            if(offset<=1000000 && (timers?count>offset+50:count>0 &&
                (cJSON_IsNumber(total)?total->valueint>offset+count:count==50)))
                add("Next page","","",[=]{tvList(a,kind,label,channel,offset+(timers?50:count),false);});
            add("Refresh","Reload from "+a.name(),"",[=]{tvList(a,kind,label,channel,offset,false);});
        });
    }
    void tvProgram(TvAccount a,string ch,string station,string title,string pid,string timer,string series,
                   string info,string rating,bool repeat,bool airing=true,bool tune=false){
        auto t=std::make_shared<TitleItem>();
        t->provider=a.id;t->name=a.name();t->id="tv:"+ch;t->live=true;
        t->video=true;t->rating=std::move(rating);
        t->title=station.empty()?title:station;
        string ref=pickRef(t);
        auto watch=[this,ref,t]{
            parentalAuthorize(true,t->rating,[this,ref,t]{
                if(!ProviderHostScreen::launchRecent(ref.c_str(),t->title.c_str(),0))
                    page.hint="Could not tune this channel";
            },ref);
        };
        if(tune && airing){watch();return;}
        show(title.empty()?t->title:title,t->title+"  /  "+a.name());
        if(airing)add("Watch channel","Tune in live",parentalChannelLocked(ref)?"Locked":"",watch);
        const bool locked=parentalChannelLocked(ref);
        const string lockAction=locked?"Unlock channel":"Lock channel";
        add(lockAction,locked?"Remove this channel lock":"Require a PIN before tuning this channel",
            locked?"Locked":"",[this,ref,locked,lockAction]{
                if(parentalPinHash.empty()){
                    parentalSettings();
                    page.hint="Enable parental controls and create a PIN before locking a channel.";
                    return;
                }
                parentalRequirePin([this,ref,locked,lockAction]{
                    if(!parentalSetChannelLock(ref,!locked))return;
                    parentalLockNow();
                    for(auto& row:page.rows)if(row.label==lockAction){
                        row.label=locked?"Lock channel":"Unlock channel";
                        row.badge=locked?"":"Locked";
                        break;
                    }
                    page.hint=locked?"Channel unlocked.":"Channel locked.";
                });
            });
        if(airing)add("Add to Multiview",t->title,parentalChannelLocked(ref)?"Locked":"",[this,ref,t]{
            parentalAuthorize(true,t->rating,[this,ref,t]{
                if(pin(ref,t->title,t))paneMenu();
                else page.hint="Already selected or all four panes are in use.";
            },ref);
        });
        add("Channel schedule",t->title,"",[=]{tvList(a,TvList::Guide,t->title,ch);});
        if(!timer.empty())add("Cancel recording",title,"",[=]{tvCancel(a,timer,title,false);});
        else if(!pid.empty())add("Record program",title,"",[=]{tvRecord(a,ch,pid,title,false);});
        if(!series.empty())add("Cancel series",title,"",[=]{tvCancel(a,series,title,true);});
        else if(repeat && !pid.empty())add("Record series",title,"",[=]{tvRecord(a,ch,pid,title,true);});
        if(!info.empty())add("Synopsis",info,"",[this,title,info]{
            show(title,"Program information");
            for(auto &line:lines(info,false,86))add(line,"","",[]{});
        });
    }
    void tvChanged(TvAccount a,string message){
        // Discard stale actions so Back cannot repeat a submitted timer.
        while(!history.empty() && history.back().route!=Route::LiveSources)history.pop_back();
        tvMenu(a,false);page.hint=message;
    }
    void tvCancel(TvAccount a,string id,string title,bool series){
        string action=series?"Cancel series":"Cancel recording";
        confirmed(action,action+" on "+a.name()+" for "+title+"?",[=]{
            tvRequest(a,"DELETE",string(series?"SeriesTimers/":"Timers/")+id,"",[=](const string&){
                tvChanged(a,series?"Series cancelled":"Recording cancelled");
            });
        });
    }
    void tvRecord(TvAccount a,string channel,string pid,string title,bool series){
        tvRequest(a,"GET","Timers/Defaults?ProgramId="+pid,"",[=](const string& body){
            Json plan(cJSON_ParseWithLength(body.data(),body.size()),cJSON_Delete);
            auto *o=plan.get();
            if(!cJSON_IsObject(o) || tvId(o,"ProgramId")!=pid || tvId(o,"ChannelId")!=channel ||
               str(o,"StartDate").empty() || str(o,"EndDate").empty()){
                page.hint="The server could not match this program. Refresh the guide.";return;
            }
            auto planData=std::make_shared<DvrPlan>();
            planData->provider=a;planData->series=series;
            planData->title=title;planData->when=tvDate(o);planData->original=body;
            dvrReview(planData,true);
        });
    }

    static bool dvrFlag(const string& field){
        return field=="RecordNewOnly" || field=="RecordAnyChannel" ||
               field=="RecordAnyTime" || field=="SkipEpisodesInLibrary";
    }
    static string dvrBody(const DvrPlan& plan){
        if(plan.changes.empty())return plan.original;
        Json obj(cJSON_ParseWithLength(plan.original.data(),plan.original.size()),cJSON_Delete);
        if(!cJSON_IsObject(obj.get()))return {};
        for(auto& kv:plan.changes){
            bool flag=dvrFlag(kv.first);
            auto* value=prop(obj.get(),kv.first.c_str());
            if(value && !cJSON_IsNull(value) && !(flag?cJSON_IsBool(value):cJSON_IsNumber(value)))return {};
            if(!value){
                value=flag?cJSON_CreateBool(kv.second):cJSON_CreateNumber(kv.second);
                if(!value)return {};
                cJSON_AddItemToObject(obj.get(),kv.first.c_str(),value);
            }
            value->type=flag?(kv.second?cJSON_True:cJSON_False):cJSON_Number;
            value->valuedouble=value->valueint=kv.second;
        }
        return asJson(obj.get());
    }
    void dvrReview(PlanPtr plan,bool remember,int cursor=0){
        auto a=plan->provider;
        string info=plan->title+"   "+plan->when+"   "+a.name();
        const bool edit=!plan->editId.empty();
        show(edit?"Edit series":plan->series?"Record series":"Record program",info,remember);
        add("Cancel","Discard changes","",[this]{back();});
        add("Confirm",info,plan->changes.empty()?"Server defaults":"Custom",[this,plan,a,edit]{
            auto body=dvrBody(*plan);
            if(body.empty()){page.hint="Could not apply recording options. Reopen the program.";return;}
            string path=plan->series?"SeriesTimers":"Timers";
            if(edit)path+="/"+plan->editId;
            back();
            tvRequest(a,"POST",path,body,[this,a,plan,edit](const string&){
                tvChanged(a,edit?"Series updated":plan->series?"Series scheduled":"Recording scheduled");
            });
        });
        Json obj(cJSON_ParseWithLength(plan->original.data(),plan->original.size()),cJSON_Delete);
        auto setting=[&](string key,string label){
            auto it=plan->changes.find(key);
            auto* field=prop(obj.get(),key.c_str());
            bool flag=dvrFlag(key);
            const bool keep=key=="KeepUpTo";
            bool known=it!=plan->changes.end() || (flag?cJSON_IsBool(field):cJSON_IsNumber(field));
            int value=it!=plan->changes.end()?it->second:field?field->valueint:0;
            string hint=flag?(value?"On":"Off"):keep?(value?std::to_string(value):"All"):std::to_string(value)+" s";
            add(label,flag?"Choose whether this rule applies":keep?"Maximum episodes to keep":"Padding in seconds",
                known?hint:"Server default",[this,plan,key,label,flag,keep]{
                int focus=page.pos;
                show(label,"Choose a value or keep the server setting.");
                auto commit=[this,plan,key,focus](int n){
                    if(n<0)plan->changes.erase(key);else plan->changes[key]=n;
                    back();dvrReview(plan,false,focus);
                };
                add("Server default","Keep the original value","",[commit]{commit(-1);});
                if(flag){
                    add("On","","",[commit]{commit(1);});
                    add("Off","","",[commit]{commit(0);});
                }else{
                    vector<int> options=keep?vector<int>{0,1,3,5,10,20,50}:vector<int>{0,30,60,120,180,300,600,900,1800,3600};
                    for(int n:options)add(keep?(n?std::to_string(n):"All"):std::to_string(n)+" s","","",[commit,n]{commit(n);});
                }
            });
        };
        setting("PrePaddingSeconds","Start early");setting("PostPaddingSeconds","End late");
        if(plan->series){
            setting("RecordNewOnly","New episodes only");setting("RecordAnyChannel","Any channel");
            setting("RecordAnyTime","Any time");setting("SkipEpisodesInLibrary","Skip episodes in library");
            setting("KeepUpTo","Keep episodes");
        }
        page.pos=std::clamp(cursor,0,int(page.rows.size())-1);
    }
