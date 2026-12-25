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
    enum class TvList {Channels,Favorites,Now,Guide,Sports,Recordings,Timers,Series};
    static string tvId(cJSON* obj,const char* key="Id"){
        string id=safeId(str(obj,key));
        return id.size()<=120?id:"";
    }
    static string tvDate(cJSON* obj){
        auto time=str(obj,"StartDate");
        if(time.size()<16 || time[10]!='T')return time;
        return time.substr(0,10)+"  "+time.substr(11,5)+(time.back()=='Z'?" UTC":"");
    }
    void liveSources(){
        show("Live TV","Choose a source to browse channels and schedules");
        add("IPTV","M3U playlists and XMLTV guide","",[this]{openSource("iptv");});
        add("Xtream","Live channels, guide and video on demand","",[this]{openSource("xtream");});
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
        route("Program guide","Current and upcoming programs",TvList::Guide);
        route("Sports","Current and upcoming events",TvList::Sports);
        route("Recordings","Play recorded shows",TvList::Recordings);
        route("Scheduled recordings","Manage individual recordings",TvList::Timers);
        route("Series recordings","Manage repeating recordings",TvList::Series);
    }
    void tvRequest(TvAccount a,const char* method,string path,string body,Result done){
        string auth;
        if(!a.read(auth)){page.hint="The TV account changed. Reopen Live TV.";return;}
        request(method,a.base+"/LiveTv/"+path,body,auth,std::move(done),true,4u<<20,"Accept: application/json");
    }
    void tvList(TvAccount a,TvList kind,string label,string channel="",int offset=0,bool remember=true){
        const bool channels=kind==TvList::Channels || kind==TvList::Favorites;
        const bool timers=kind==TvList::Timers || kind==TvList::Series;
        const bool recorded=kind==TvList::Recordings;
        string path=channels?"Channels":recorded?"Recordings":kind==TvList::Timers?"Timers":
                    kind==TvList::Series?"SeriesTimers":"Programs";
        if(!timers){
            path+="?UserId="+a.user+"&StartIndex="+std::to_string(offset)+"&Limit=50";
            if(channels)path+="&AddCurrentProgram=true";
            if(kind==TvList::Favorites)path+="&IsFavorite=true";
            if(!channels && !recorded){
                path+=kind==TvList::Now?"&IsAiring=true":"&HasAired=false";
                if(kind==TvList::Sports)path+="&IsSports=true";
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
                    add(name,when+"  "+str(row,"ChannelName"),str(row,"Status"),[=]{
                        tvCancel(a,id,name,series);
                    });
                }else if(recorded){
                    auto t=std::make_shared<TitleItem>();
                    t->provider=a.id;t->name=a.name();t->id="i:"+id;t->title=name;
                    t->facts=when;t->summary=str(row,"Overview");
                    auto *ticks=prop(prop(row,"UserData"),"PlaybackPositionTicks");
                    if(cJSON_IsNumber(ticks) && ticks->valuedouble>0 && ticks->valuedouble<1e15)
                        t->resume=int64_t(ticks->valuedouble/1e7);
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
                    auto timer=tvId(program,"TimerId"),series=tvId(program,"SeriesTimerId");
                    bool repeat=cJSON_IsTrue(prop(program,"IsSeries")) || !tvId(program,"SeriesId").empty();
                    add(heading,detail,!timer.empty()?"Scheduled":str(program,"EpisodeTitle"),[=]{
                        tvProgram(a,ch,station,title,pid,timer,series,info,repeat);
                    });
                }
            }
            if(offset<=1000000 && (timers?count>offset+50:count>0 &&
                (cJSON_IsNumber(total)?total->valueint>offset+count:count==50)))
                add("Next page","","",[=]{tvList(a,kind,label,channel,offset+(timers?50:count),false);});
            add("Refresh","Reload from "+a.name(),"",[=]{tvList(a,kind,label,channel,offset,false);});
        });
    }
    void tvProgram(TvAccount a,string ch,string station,string title,string pid,string timer,string series,string info,bool repeat){
        auto t=std::make_shared<TitleItem>();
        t->provider=a.id;t->name=a.name();t->id="tv:"+ch;t->live=true;
        t->title=station.empty()?title:station;
        string ref=pickRef(t);
        show(title.empty()?t->title:title,t->title+"  /  "+a.name());
        add("Watch channel","Tune in live","",[this,ref,t]{
            if(!ProviderHostScreen::launchRecent(ref.c_str(),t->title.c_str(),0))page.hint="Could not tune this channel";
        });
        add("Add to Multiview",t->title,"",[this,ref,t]{
            if(pin(ref,t->title,t))paneMenu();else page.hint="Already selected or all four panes are in use.";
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
        while(!history.empty() && history.back().title!="Live TV")history.pop_back();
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
            string warning=title+"  /  "+tvDate(o)+"  /  "+a.name()+" DVR defaults";
            // Post the server's timer, including timezone, padding and series rules.
            confirmed(series?"Record series":"Record program",warning,[=]{
                tvRequest(a,"POST",series?"SeriesTimers":"Timers",body,[=](const string&){
                    tvChanged(a,series?"Series scheduled":"Recording scheduled");
                });
            });
        });
    }
