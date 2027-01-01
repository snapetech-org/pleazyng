// SPDX-License-Identifier: GPL-3.0-or-later
// Compare library snapshots, then verify candidate shows in season and episode
// order. A failed page discards just that scan, leaving its last baseline intact.
    bool episodeAlerts=false;
    unsigned alertGeneration=0;
    string alertSession;
    HomeClock::time_point alertDue{};
    void loadAlerts(){
        ++alertGeneration;
        char bytes[65]{};
        episodeAlerts=vaultReady() && pleazyng_profile_credentials_read("alerts",nullptr,nullptr,bytes,sizeof bytes)==1 &&
            std::strlen(bytes)==64;
        alertSession=episodeAlerts?bytes:"";
        alertDue={};
    }
    bool enableAlerts(bool enabled){
        if(!vaultReady())return false;
        string marker;
        if(enabled){
            unsigned char bytes[16]{};
            if(RAND_bytes(bytes,sizeof bytes)!=1)return false;
            marker=serviceScope(string(reinterpret_cast<const char*>(bytes),sizeof bytes));
            if(marker.empty() || pleazyng_profile_credentials_write("alerts",marker.data(),marker.size()))return false;
        }else if(pleazyng_profile_credentials_remove("alerts"))return false;
        alertSession=marker;
        episodeAlerts=enabled;alertDue={};++alertGeneration;
        if(dashboard)dashboard->episodeNotices.clear();
        return true;
    }
    void notificationSettings(bool remember=true){
        show("Notifications","Alerts while Home is open",remember);
        add("New episodes of shows I follow","",episodeAlerts?"On":"Off",[this]{
            if(!vaultReady()){page.hint="Choose a profile to change episode alerts.";return;}
            if(!enableAlerts(!episodeAlerts)){page.hint="Could not update episode alerts for this profile.";return;}
            notificationSettings(false);
        });
        if(episodeAlerts)add("Check now","Check recently added episodes when you return Home","",[this]{
            alertDue={};page.hint="Episode check scheduled.";
        });
    }
    static bool episodeLibrary(const string& provider,const evo_provider_item_t& item){
        string id=item.id;
        if(id.rfind("lib:",0)!=0 || !item.is_folder || !ruleFolder(provider,id))return false;
        if(provider=="plex"){
            string type=item.subtitle;
            return type!="Movies" && type!="Music" && type!="Photos";
        }
        auto kind=id.substr(4,id.find(':',4)-4);
        return kind=="tvshows" || kind=="folder" || kind=="mixed" || kind=="unknown" || kind=="boxsets";
    }
    string alertScope(const string& provider,const string& library)const{
        string principal=ruleIdentity({provider,library,{},{}});
        return principal.empty()?"":serviceScope(principal+"\n"+provider+"\n"+library);
    }
    bool validAlert(const HomeQuery& q)const{
        return dashboard && episodeAlerts && alertGeneration==q.epoch && q.scan && vaultReady() &&
            !needsCatalogPin() && !q.display.empty() && q.display==alertScope(q.provider,q.scan->library);
    }
    void scheduleAlerts(HomeClock::time_point now){
        if(!episodeAlerts || !dashboard || !dashboard->todo.empty() || dashboard->pending ||
           now<alertDue || needsCatalogPin() || !vaultReady())return;
        alertDue=now+std::chrono::minutes(30);
        for(const auto& source:dashboard->alertSources){
            auto& provider=source.first;
            auto& library=source.second;
            auto scope=alertScope(provider,library);
            if(scope.empty())continue;
            auto scan=std::make_shared<EpisodeScan>();scan->library=library;
            dashboard->todo.push_back({provider,scope,"plzview:episodes::"+library,"episodes",alertGeneration,scan});
        }
    }
    static bool alertContains(const string& rows,const string& show,const string& episode={}){
        for(size_t i=64;i+64<=rows.size();i+=64)
            if(!rows.compare(i,32,show) && (episode.empty() || !rows.compare(i+32,32,episode)))return true;
        return false;
    }
    void alertResponse(const HomeQuery& q,const evo_provider_item_t* items,int count,bool more=false){
        if(!validAlert(q) || count<0 || (count && !items))return;
        auto& scan=*q.scan;
        const bool plex=q.provider=="plex";
        const string key="episodes-"+q.display.substr(0,40);
        auto member=[&](const evo_provider_item_t& item){
            return *item.plz_series_id && offlineId(q.provider,item.id) &&
                (plex ? plexScope(item.id)==plexScope(scan.library) && decimalId(item.plz_series_id)
                      : !safeId(item.plz_series_id).empty());
        };
        if(q.band=="episodes"){
            // One session key and at most 100 pairs of opaque series and episode
            // keys. IDs, titles, URLs and credentials stay out of the snapshot.
            char bytes[6465]{};
            int loaded=pleazyng_profile_credentials_read(key.c_str(),nullptr,nullptr,bytes,sizeof bytes);
            if(loaded<0)return;
            string previous=bytes;
            bool baseline=loaded==1 && previous.size()%64==0 && previous.compare(0,64,alertSession)==0;
            scan.snapshot=alertSession;
            for(int n=0;n<std::min(count,100);n++){
                const auto& item=items[n];
                if(!member(item))continue;
                auto show=serviceScope(item.plz_series_id).substr(0,32),episode=serviceScope(item.id).substr(0,32);
                if(show.size()!=32 || episode.size()!=32)return;
                scan.snapshot+=show+episode;
                if(baseline && alertContains(previous,show) && !alertContains(previous,show,episode))
                    scan.candidates[item.plz_series_id].insert(item.id);
            }
            if(scan.snapshot==previous || (count && scan.snapshot==alertSession))return;
        }else{
            if(q.band!="alert-history" || scan.candidates.empty() || (!count && more))return;
            const auto& series=*scan.candidates.begin();
            for(int i=0;i<count;++i){
                const auto& item=items[i];
                if(!member(item) || series.first!=item.plz_series_id)return;
                if(item.played)continue;
                const auto order=std::make_pair(item.plz_season1,item.plz_episode1);
                if(scan.episode.empty() || order<scan.earliest){
                    scan.earliest=order;scan.episode=item.id;scan.title=item.plz_series;scan.ambiguous=false;
                }else if(order==scan.earliest && scan.episode!=item.id){
                    scan.ambiguous=true;
                }
            }
            if(more){
                // Bound bad pagination without accepting a partial history.
                if(q.page>=255)return;
                HomeQuery next=q;++next.page;dashboard->todo.push_back(std::move(next));return;
            }
            if(!scan.ambiguous && series.second.count(scan.episode) && Party::validText(scan.title,120))
                scan.notices.push_back(i18n::text("New episode",appLanguage)+" · "+scan.title);
            scan.candidates.erase(scan.candidates.begin());
            scan.episode.clear();
        }
        if(!scan.candidates.empty()){
            auto parent="plzview:history:"+scan.candidates.begin()->first+":"+scan.library;
            dashboard->todo.push_back({q.provider,q.display,parent,"alert-history",q.epoch,q.scan});
            return;
        }
        if(pleazyng_profile_credentials_write(key.c_str(),scan.snapshot.data(),scan.snapshot.size()))return;
        for(auto& notice:scan.notices)
            if(dashboard->episodeNotices.size()<100)dashboard->episodeNotices.push_back(std::move(notice));
    }
