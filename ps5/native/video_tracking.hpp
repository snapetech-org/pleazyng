// SPDX-License-Identifier: GPL-3.0-or-later
// Included in Hub. Progress belongs to a single player session. The network
// callback only settles its own request and never retains a Hub or a token.
    enum class Reporter {Trakt,Simkl,Mdb,AniList,Mal,Count};
    struct VideoReport {
        struct Reply {
            bool pending=false,ok=false;
            string body;
        };
        struct Event {Reporter target;string action;int progress;};
        struct Ids {
            string imdb;
            int tmdb=0,tvdb=0,ani=0,mal=0;
            static int number(const string& value){
                if(value.empty() || value.size()>10 || value.find_first_not_of("0123456789")!=string::npos)return 0;
                auto n=std::strtoll(value.c_str(),nullptr,10);
                return n<=INT_MAX?int(n):0;
            }
            bool put(string kind,const string& id){
                if(kind=="imdb"){
                    if(id.size()<3 || id.size()>16 || id.find("tt") || id.find_first_not_of("0123456789",2)!=string::npos)return true;
                    if(!imdb.empty() && imdb!=id)return false;
                    imdb=id;return true;
                }
                int* slot=kind=="tmdb"?&tmdb:kind=="tvdb"?&tvdb:kind=="anilist"?&ani:
                    kind=="mal" || kind=="myanimelist"?&mal:nullptr;
                if(!slot)return true;
                int value=number(id);
                if(value && *slot && value!=*slot)return false;
                if(value)*slot=value;
                return true;
            }
            bool read(cJSON* item,bool plex){
                if(plex){
                    auto ids=prop(item,"Guid");
                    if(!cJSON_IsArray(ids))return false;
                    for(auto it=ids->child;it;it=it->next){
                        auto guid=str(it,"id");auto sep=guid.find("://");
                        if(sep!=string::npos && !put(guid.substr(0,sep),guid.substr(sep+3)))return false;
                    }
                }else{
                    auto ids=prop(item,"ProviderIds");
                    if(!cJSON_IsObject(ids))return false;
                    for(auto it=ids->child;it;it=it->next){
                        if(!it->string || !cJSON_IsString(it) || !it->valuestring)continue;
                        string key=it->string;
                        for(auto& ch:key)if(ch>='A' && ch<='Z')ch+='a'-'A';
                        if(!put(key,it->valuestring))return false;
                    }
                }
                return !imdb.empty() || tmdb || tvdb || ani || mal;
            }
            string payload(Reporter to)const{
                string fields;
                if(!imdb.empty())fields="\"imdb\":\""+imdb+"\"";
                auto add=[&](const string& name,int n){
                    if(!n)return;
                    if(!fields.empty())fields+=",";
                    fields+="\""+name+"\":"+std::to_string(n);
                };
                add("tmdb",tmdb);
                if(to!=Reporter::Mdb)add("tvdb",tvdb);
                return fields.empty()?"":"{"+fields+"}";
            }
        } ids;
        string provider,item,account,profile,series;
        int season=-1,episode=0,progress=0;
        bool paused=false,ended=false,finished=false,played=false;
        double lastPosition=0;
        HomeClock::time_point sample{},seek{},resend{};
        std::array<string,size_t(Reporter::Count)> bindings{};
        std::shared_ptr<Reply> reply=std::make_shared<Reply>();
        std::deque<Event> events;
        enum Stage {Open,Item,Series,Ready,Writing,CheckList} stage=Open;
        string scrobble(const Event& e)const{
            auto keys=ids.payload(e.target);if(keys.empty())return {};
            string fields;
            if(!episode)fields="\"movie\":{\"ids\":"+keys+"}";
            else{
                auto s=std::to_string(season),n=std::to_string(episode);
                fields="\"show\":{\"ids\":"+keys;
                if(e.target==Reporter::Mdb)fields+=",\"season\":{\"number\":"+s+",\"episode\":{\"number\":"+n+"}}}";
                else fields+="},\"episode\":{\"season\":"+s+",\"number\":"+n+"}";
            }
            return "{"+fields+",\"progress\":"+std::to_string(e.progress/100)+"."+
                std::to_string(e.progress/10%10)+std::to_string(e.progress%10)+"}";
        }
        void push(const string& action,bool checkpoint=false){
            for(auto to:{Reporter::Trakt,Reporter::Simkl,Reporter::Mdb}){
                if(bindings[size_t(to)].empty() || (checkpoint && to==Reporter::Simkl))continue;
                // Keep space for final reports during a slow metadata request.
                if(events.size()<18 || action=="stop")events.push_back({to,action,progress});
            }
        }
        void close(){
            ended=true;
            if(!played)return;
            push("stop");
            if(progress>=9000)for(auto to:{Reporter::AniList,Reporter::Mal})
                if(!bindings[size_t(to)].empty())events.push_back({to,"complete",progress});
        }
        bool metadata(){
            Json root(cJSON_ParseWithLength(reply->body.data(),reply->body.size()),cJSON_Delete);
            auto entry=root.get();
            const bool plex=provider=="plex";
            if(plex){
                auto rows=prop(prop(entry,"MediaContainer"),"Metadata");
                if(!cJSON_IsArray(rows) || cJSON_GetArraySize(rows)!=1)return false;
                entry=rows->child;
            }
            bool show=stage==Series;
            string expected=show?series:item.substr(item.rfind(':')+1);
            if(str(entry,plex?"ratingKey":"Id")!=expected)return false;
            auto kind=str(entry,plex?"type":"Type");
            if(!show && kind==(plex?"episode":"Episode")){
                series=str(entry,plex?"grandparentRatingKey":"SeriesId");
                season=intField(entry,plex?"parentIndex":"ParentIndexNumber");
                episode=intField(entry,plex?"index":"IndexNumber");
                if(season<0 || season>99999 || episode<=0 || episode>99999 || series.size()>95 ||
                   (plex?!decimalId(series):safeId(series).empty()))return false;
                stage=Series;return true;
            }
            if(kind!=(show?(plex?"show":"Series"):(plex?"movie":"Movie")))return false;
            stage=Ready;return ids.read(entry,plex);
        }
        bool submit(const string& method,const string& url,const string& body,const vector<string>& headers){
            if(url.size()>=EVO_NET_MAX_URL || url.rfind("https://",0)!=0)return false;
            vector<const char*> raw{"X-Pleazyng-Private: 1"};
            for(const auto& line:headers){
                if(line.find_first_of("\r\n")!=string::npos)return false;
                raw.push_back(line.c_str());
            }
            using Weak=std::weak_ptr<Reply>;
            auto ctx=new Weak(reply);
            reply->pending=true;reply->body.clear();reply->ok=false;
            int rc=evo_net_request_async(method.c_str(),url.c_str(),body.empty()?nullptr:body.c_str(),raw.data(),int(raw.size()),
                [](int ok,int status,const char* bytes,size_t size,void* arg){
                    std::unique_ptr<Weak> context(static_cast<Weak*>(arg));
                    auto out=context->lock();if(!out)return;
                    out->pending=false;
                    out->ok=ok && status>=200 && status<300 && size<=(4u<<20);
                    if(out->ok && bytes && size)out->body.assign(bytes,size);
                },ctx);
            if(rc){delete ctx;reply->pending=false;return false;}
            return true;
        }
    };
    using ReportSession=std::shared_ptr<VideoReport>;
    ReportSession reportingVideo,reportingCast;
    std::deque<ReportSession> closingReports;
    void resetVideoTracking(){reportingVideo.reset();reportingCast.reset();closingReports.clear();}
    static Shelf reportShelf(Reporter to){
        return to==Reporter::Simkl?Shelf::Simkl:to==Reporter::Mdb?Shelf::Mdb:
               to==Reporter::AniList?Shelf::AniList:Shelf::Mal;
    }
    string reportBinding(Reporter to)const{
        auto now=std::time(nullptr);
        if(to==Reporter::Trakt){
            if(!traktReporting || !validTraktKey(traktAccess) || !validTraktKey(traktClient,128) ||
               (traktExpiry && traktExpiry<=now))return {};
            return serviceScope(traktClient+"\n"+traktAccess);
        }
        const auto& a=shelves[size_t(reportShelf(to))];
        if(!a.reporting || !validShelfAccess(reportShelf(to),a.token,a.client) || (a.expiry && a.expiry<=now))return {};
        return serviceScope(a.client+"\n"+a.token);
    }
    bool reportMetadata(VideoReport& r){
        bool plex=r.provider=="plex";
        string base,auth,user;
        if(!albumAuth(plex?"plex:"+plexScope(r.item):r.provider,base,auth,user) ||
           base.find_first_of("?#")!=string::npos)return false;
        if(base.back()=='/')base.pop_back();
        auto id=r.stage==VideoReport::Series?r.series:r.item.substr(r.item.rfind(':')+1);
        auto url=base+(plex?"/library/metadata/"+id+"?includeGuids=1":
            "/Users/"+user+"/Items/"+id+"?Fields=ProviderIds");
        if(r.stage==VideoReport::Open)r.stage=VideoReport::Item;
        return r.submit("GET",url,"",{auth,"Accept: application/json"});
    }
    bool reportAnime(VideoReport& r,Reporter to){
        // Provider series IDs alone do not identify a later cour or special.
        // Never infer an offset from the title or overwrite rewatch progress.
        if(r.episode && r.season!=1)return false;
        bool ani=to==Reporter::AniList;
        int id=ani?r.ids.ani:r.ids.mal,number=r.episode?r.episode:1;
        if(!id)return false;
        auto key=std::to_string(id);
        auto url=ani?string(aniGraph):"https://api.myanimelist.net/v2/anime/"+key;
        vector<string> headers={"Authorization: Bearer "+shelves[size_t(reportShelf(to))].token};
        if(ani)headers.emplace_back("Content-Type: application/json");
        if(r.stage!=VideoReport::CheckList){
            r.stage=VideoReport::CheckList;
            if(ani)return r.submit("POST",url,object({{"query","query {Media(id:"+key+",type:ANIME){id episodes mediaListEntry{status progress}}}"}}),headers);
            return r.submit("GET",url+"?fields=num_episodes,my_list_status","",headers);
        }
        if(!r.reply->ok)return false;
        Json root(cJSON_ParseWithLength(r.reply->body.data(),r.reply->body.size()),cJSON_Delete);
        auto media=ani?prop(prop(root.get(),"data"),"Media"):root.get();
        if(!media || prop(root.get(),"errors") || shelfId(media,"id")!=id)return false;
        auto list=prop(media,ani?"mediaListEntry":"my_list_status");
        if(ani && !list)return false;
        if(list && !cJSON_IsNull(list)){
            auto status=str(list,"status");
            if((ani?status!="PLANNING" && status!="CURRENT":status!="plan_to_watch" && status!="watching") ||
               cJSON_IsTrue(prop(list,"is_rewatching")))return false;
            auto field=ani?"progress":"num_watched_episodes";
            if(!ani && !prop(list,field))field="num_episodes_watched";
            if(!prop(list,field) && (status=="watching" || status=="CURRENT"))return false;
            auto seen=prop(list,field)?intField(list,field):0;
            if(seen<0 || seen>=number)return false;
        }
        auto total=intField(media,ani?"episodes":"num_episodes",0);
        if(total<0 || (total && total<number) || (!r.episode && total>1))return false;
        bool done=total==number || !r.episode;
        r.stage=VideoReport::Writing;
        if(ani)return r.submit("POST",url,object({{"query","mutation {SaveMediaListEntry(mediaId:"+key+
            ",progress:"+std::to_string(number)+",status:"+(done?"COMPLETED":"CURRENT")+"){id mediaId progress}}"}}),headers);
        headers.emplace_back(shelfForm);
        return r.submit("PUT",url+"/my_list_status","status="+string(done?"completed":"watching")+
            "&num_watched_episodes="+std::to_string(number),headers);
    }
    void pumpVideoReport(VideoReport& r){
        if(r.finished || r.reply->pending)return;
        if(r.stage==VideoReport::Ready && r.events.empty()){r.finished=r.ended;return;}
        if(r.profile!=profileStore.activeId() || r.account!=offlineIdentity(r.provider,r.item)){
            r.finished=true;return;
        }
        if(r.stage==VideoReport::Open){r.finished=!reportMetadata(r);return;}
        if(r.stage==VideoReport::Item || r.stage==VideoReport::Series){
            if(!r.reply->ok || !r.metadata()){r.finished=true;return;}
            if(r.stage==VideoReport::Series){r.finished=!reportMetadata(r);return;}
        }
        if(r.stage==VideoReport::Writing){
            // No replay on errors. A transport failure can follow a committed write.
            r.events.pop_front();r.stage=VideoReport::Ready;
        }
        while(!r.events.empty()){
            auto& e=r.events.front();
            auto to=e.target;
            if(!r.bindings[size_t(to)].empty() && reportBinding(to)==r.bindings[size_t(to)]){
                if(to==Reporter::AniList || to==Reporter::Mal){
                    if(reportAnime(r,to))return;
                }else{
                    auto body=r.scrobble(e);
                    bool trakt=to==Reporter::Trakt;
                    auto path="/scrobble/"+e.action;
                    const auto client=to==Reporter::Simkl?shelves[size_t(Shelf::Simkl)].client:"";
                    auto url=trakt?"https://api.trakt.tv"+path:to==Reporter::Simkl?
                        simklPath(path,client):"https://api.mdblist.com"+path;
                    vector<string> headers={"Authorization: Bearer "+(trakt?traktAccess:shelves[size_t(reportShelf(to))].token),"Content-Type: application/json"};
                    if(trakt){headers.push_back("trakt-api-key: "+traktClient);headers.push_back("trakt-api-version: 2");}
                    if(to==Reporter::Simkl)headers.push_back("simkl-api-key: "+client);
                    if(!body.empty() && r.submit("POST",url,body,headers)){r.stage=VideoReport::Writing;return;}
                }
            }
            r.events.pop_front();r.stage=VideoReport::Ready;
        }
        r.reply->body.clear();r.finished=r.ended;
    }
    bool reportsEnabled()const{
        return traktReporting || std::any_of(shelves.begin(),shelves.end(),[](const auto& a){return a.reporting;});
    }
    void closeReport(ReportSession& run){
        if(!run)return;
        run->close();
        if(run->played && !run->finished && closingReports.size()<8)closingReports.push_back(run);
        run.reset();
    }
    void sampleReport(ReportSession& run,const string& provider,const string& item,double pos,double len,
                      bool paused,HomeClock::time_point now){
        using namespace std::chrono;
        if(!(pos>=0 && len>0 && len<=31536000 && pos<=len+1))return;
        if(run && (run->provider!=provider || run->item!=item))closeReport(run);
        if(!run){
            // An idle, paused source left behind by a Cast move is not a new play.
            if(paused || !reportsEnabled() ||
               !(provider=="plex"?item.rfind("video:@",0)==0:item.rfind("i:",0)==0) ||
               !offlineId(provider,item))return;
            run=std::make_shared<VideoReport>();
            run->provider=provider;run->item=item;run->profile=profileStore.activeId();
            run->account=offlineIdentity(provider,item);
            for(size_t i=0;i<run->bindings.size();++i)run->bindings[i]=reportBinding(Reporter(i));
            run->finished=run->account.empty() || std::all_of(run->bindings.begin(),run->bindings.end(),
                [](const string& key){return key.empty();});
        }
        if(run->finished)return;
        auto& r=*run;
        r.progress=int(std::min(10000.,pos/len*10000.+0.5));
        if(!r.played && !paused && pos>0){
            r.played=true;r.push("start");r.resend=now;
        }else if(r.played && paused!=r.paused){
            r.push(paused?"pause":"start");r.resend=now;
        }else if(r.played && !paused){
            double elapsed=std::chrono::duration<double>(now-r.sample).count();
            if(std::abs(pos-r.lastPosition-elapsed)>5 && now>=r.seek+seconds(5)){
                r.push("start",true);r.seek=r.resend=now;
            }else if(now>=r.resend+seconds(30)){
                r.push("start");r.resend=now;
            }
        }
        r.paused=paused;r.lastPosition=pos;r.sample=now;
    }
    template<class Player> void videoTrackingTick(Player* player,bool starting,HomeClock::time_point now=HomeClock::now()){
        if(!reportingVideo && !reportingCast && closingReports.empty() && !reportsEnabled())return;
        if(!starting){
            bool active=player && player->isActive() && !player->isLiveSource() &&
                        !player->isMusicMode() && !player->getSource().no_history;
            if(reportingVideo && (!active || reportingVideo->provider!=player->getSource().provider ||
               reportingVideo->item!=player->getSource().item_id))closeReport(reportingVideo);
            if(active && !player->isScrubbing()){
                const auto& src=player->getSource();
                sampleReport(reportingVideo,src.provider,src.item_id,player->getPositionSeconds(),
                             player->getDurationSeconds(),player->isPaused(),now);
            }
        }
        if(!closingReports.empty()){
            pumpVideoReport(*closingReports.front());
            if(closingReports.front()->finished)closingReports.pop_front();
        }else{
            if(reportingVideo)pumpVideoReport(*reportingVideo);
            if(reportingCast)pumpVideoReport(*reportingCast);
        }
    }
