// SPDX-License-Identifier: GPL-3.0-or-later
// A single full-size poster is retained while the next one loads. Late
// requests can update only the original Home feed and its current selection.
    bool allowAmbient()const{
        return visible && page.homeFeed && dashboard && appearance.display.saver &&
            !busy && !overlay && !reading && !parentalEnabled && !needsCatalogPin() &&
            !mosaic.active && !game.live() && !evo_keyboard_is_open() && !music.bound;
    }
    bool wakeAmbient(){
        if(!dashboard || !page.homeFeed)return false;
        auto& d=*dashboard;
        bool dismiss=bool(d.view.saver);
        d.lastInput=HomeClock::now();
        if(d.ambient.active){d.ambient={};d.view.saver.reset();}
        return dismiss;
    }
    static bool ambientSource(const string& key){
        return libraryKey(key) && (key.rfind("evo://plex/",0)==0 ||
            key.find("/lib:tvshows:")!=string::npos || key.find("/lib:movies:")!=string::npos);
    }
    void ambientCatalog(const HomeQuery& q,const evo_provider_item_t* items,int count){
        if(!allowAmbient() || !dashboard->ambient.active || dashboard->ambient.library!=q.display ||
           !appearance.display.selected(q.display))return;
        auto& a=dashboard->ambient;
        // Keep the cooldown on empty responses, including libraries with no art.
        for(int i=0;items && i<count && i<24;i++){
            const auto& item=items[i];
            if(!*item.backdrop_url && !*item.art_url)continue;
            a.images.emplace_back(*item.backdrop_url?item.backdrop_url:item.art_url,q.provider=="plex");
        }
        if(!a.images.empty())a.next=HomeClock::now();
    }
    void ambientTick(HomeClock::time_point now){
        auto& d=*dashboard;
        auto& a=d.ambient;
        if(!allowAmbient() || now<d.lastInput+std::chrono::minutes(appearance.display.delay)){
            if(a.active){a={};d.view.saver.reset();}
            return;
        }
        if(now<a.next || *pendingPosters>=2)return;
        a.active=true;
        if(a.loading){
            if(!a.loading->pixels.empty()){
                d.view.saver=std::move(a.loading);a.next=now+std::chrono::seconds(15);return;
            }
            if(*pendingPosters)return;
            a.loading.reset();
        }
        if(!a.images.empty()){
            auto entry=std::move(a.images.front());a.images.pop_front();
            a.loading=std::make_shared<plztv::Poster>();a.loading->requested=true;
            if(!artwork(entry.first,a.loading,pendingPosters,entry.second))a.loading.reset();
            a.next=now+std::chrono::milliseconds(250);return;
        }
        if(!d.todo.empty() || d.pending)return;
        for(size_t i=0;i<d.libraries.size();++i){
            const auto& key=d.libraries[a.index++%d.libraries.size()].key;
            if(!ambientSource(key) || hiddenLibraries.count(key))continue;
            auto digest=serviceScope(key);
            if(!appearance.display.selected(digest))continue;
            auto split=key.find('/',6);
            auto provider=key.substr(6,split-6),library=key.substr(split+1);
            a.library=digest;
            d.todo.push_back({provider,digest,"plzview:recent::"+library,"ambient"});
            a.next=now+std::chrono::seconds(30);return;
        }
        // The feed can still contain usable art when a library is offline.
        if(appearance.display.libraries.empty() && hiddenLibraries.empty()){
            for(auto& group:d.bands)for(auto& card:group.second.cards){
                if(a.images.size()>=24)break;
                if(card.row.item && !card.row.item->art.empty())
                    a.images.emplace_back(card.row.item->art,card.key.rfind("evo://plex/",0)==0);
            }
        }
        a.next=now+std::chrono::seconds(a.images.empty()?30:1);
    }
