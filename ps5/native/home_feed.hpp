// SPDX-License-Identifier: GPL-3.0-or-later
// Included inside Hub. A catalog request belongs to one feed instance.
// Navigating to a detail page retains the feed but releases its full-size art.
    struct HomeCard {
        string key;
        Row row;
        float progress=-1;
        std::shared_ptr<plztv::Poster> image;
    };
    struct HomeBand {
        string name;
        vector<HomeCard> cards;
        int cursor=0;
        bool landscape=false;
    };
    struct EpisodeScan {
        string library,snapshot;
        std::map<string,std::set<string>> candidates;
        vector<string> notices;
        std::pair<int,int> earliest{};
        string episode,title;
        bool ambiguous=false;
    };
    struct HomeQuery {
        string provider,display,parent,band;
        unsigned epoch=0;
        std::shared_ptr<EpisodeScan> scan{};
        int page=0;
    };
    using HomeClock=std::chrono::steady_clock;
    struct HomeState {
        std::map<string,HomeBand> bands;
        std::deque<HomeQuery> todo;
        std::set<string> seen;
        vector<string> visible;
        vector<HomeCard> libraries;
        plztv::HomeView view;
        int selected=0,pending=0,errors=0,cycles=0,spot=0;
        bool dirty=true,touched=false,onHero=false;
        string lastHero,message;
        std::deque<string> episodeNotices;
        struct Ambient {
            bool active=false;
            size_t index=0;
            string library;
            HomeClock::time_point next{};
            std::deque<std::pair<string,bool>> images;
            std::shared_ptr<plztv::Poster> loading;
        } ambient;
        std::set<std::pair<string,string>> alertSources;
        HomeClock::time_point lastInput=HomeClock::now(),rotated=lastInput,transition=lastInput;
    };
    std::shared_ptr<HomeState> dashboard;
#include "episode_alerts.hpp"
#include "ambient_art.hpp"
    vector<string> homeOrder{"resume","nextup","recent","latest","saved","favorites","libraries","browse"};
    std::set<string> hiddenBands,hiddenLibraries;
    vector<string> libraryOrder,editingLibraries;
    // Persist only the provider's opaque library identifier. Never persist
    // a folder URL, artwork address, title or bearer token in layout data.
    static bool libraryKey(const string& key){
        if(key.size()>192)return false;
        for(const string prefix:{"evo://plex/lib:@","evo://jellyfin/lib:","evo://emby/lib:"}){
            if(key.rfind(prefix,0)!=0)continue;
            auto i=key.find(':',prefix.size());
            if(i==string::npos || i==prefix.size() || i+1==key.size() || key.find(':',i+1)!=string::npos)return false;
            return key.find_first_not_of("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789:._-",prefix.size())==string::npos;
        }
        return false;
    }
    void sortLibraries(){
        if(!dashboard)return;
        auto &d=*dashboard;
        auto &band=d.bands["libraries"];
        string selected=band.cursor>=0 && band.cursor<int(band.cards.size())?band.cards[band.cursor].key:"";
        std::map<string,int> ranks;
        for(size_t i=0;i<libraryOrder.size();i++)ranks[libraryOrder[i]]=int(i);
        auto rank=[&](const string& key){auto it=ranks.find(key);return it==ranks.end()?int(ranks.size()):it->second;};
        std::stable_sort(d.libraries.begin(),d.libraries.end(),[&](const HomeCard& a,const HomeCard& b){
            return rank(a.key)<rank(b.key);
        });
        auto& cards=band.cards;
        std::map<string,std::shared_ptr<plztv::Poster>> posters;
        for(auto& c:cards)if(c.image)posters[c.key]=c.image;
        cards.erase(std::remove_if(cards.begin(),cards.end(),[](const HomeCard& c){
            return c.key.rfind("evo://",0)==0;
        }),cards.end());
        for(auto &card:d.libraries)if(!hiddenLibraries.count(card.key)){
            if(card.key==selected)band.cursor=int(cards.size());
            cards.push_back(card);cards.back().image=posters[card.key];
        }
        band.cursor=std::clamp(band.cursor,0,std::max(0,int(cards.size())-1));
        d.dirty=true;
    }
    void commitLibraryOrder(){
        // Retain preferences for libraries on temporarily offline servers.
        auto prior=libraryOrder;libraryOrder=editingLibraries;
        for(auto& id:prior)if(libraryOrder.size()<256 && std::find(libraryOrder.begin(),libraryOrder.end(),id)==libraryOrder.end())
            libraryOrder.push_back(id);
    }
    size_t layoutSourceCount=0;
    void libraryLayout(bool remember=true,int cursor=0){
        show("Library layout","Left or Right moves a library. Cross shows or hides it on Home and in the menu.",remember,Route::LibraryLayout);
        editingLibraries.clear();
        layoutSourceCount=dashboard?dashboard->libraries.size():0;
        if(dashboard)for(auto& c:dashboard->libraries){
            if(!libraryKey(c.key))continue;
            editingLibraries.push_back(c.key);
            add(c.row.label,c.row.badge,hiddenLibraries.count(c.key)?"Hidden":"Shown",[this,key=c.key]{
                commitLibraryOrder();
                if(!hiddenLibraries.erase(key))hiddenLibraries.insert(key);
                save();sortLibraries();libraryLayout(false,page.pos);
            });
        }
        add("Group by server","Collapse or expand each server in the navigation menu",groupByServer?"On":"Off",[this]{
            groupByServer=!groupByServer;save();libraryLayout(false,page.pos);
        });
        add("Reset library layout","Restore server order and show all libraries","",[this]{
            groupByServer=true;collapsedServers.clear();libraryOrder.clear();hiddenLibraries.clear();
            save();sortLibraries();libraryLayout(false);
        });
        page.pos=std::clamp(cursor,0,int(page.rows.size())-1);
    }
    bool rotateHome=true,refreshHome=false;
    void returnToHub(){
        if(!loaded)start();
        else if(page.homeFeed && visible)refreshHome=true;
    }
    static string bandName(const string& id){
        if(id=="resume")return "Continue Watching";
        if(id=="nextup")return "Next Up";
        if(id=="recent")return "Recently played";
        if(id=="latest")return "Recently Added";
        if(id=="saved")return "Saved picks";
        if(id=="favorites")return "Favorites";
        if(id=="libraries")return "Libraries";
        return "Browse";
    }
    void readHomePrefs(cJSON* root){
        libraryOrder.clear();hiddenLibraries.clear();
        groupByServer=!cJSON_IsFalse(prop(root,"groupByServer"));
        auto *prefs=prop(root,"libraryLayout");
        if(cJSON_IsArray(prefs))for(auto *r=prefs->child;r && libraryOrder.size()<256;r=r->next){
            auto key=str(r,"id");
            if(!libraryKey(key) || std::find(libraryOrder.begin(),libraryOrder.end(),key)!=libraryOrder.end())continue;
            libraryOrder.push_back(key);
            if(cJSON_IsTrue(prop(r,"hidden")))hiddenLibraries.insert(key);
        }
        hiddenBands.clear();rotateHome=!cJSON_IsFalse(prop(root,"rotateHome"));
        auto *list=prop(root,"homeRows");
        if(!cJSON_IsArray(list))return;
        vector<string> rows;
        for(auto *r=list->child;r;r=r->next){
            auto id=str(r,"id");
            if(std::find(homeOrder.begin(),homeOrder.end(),id)==homeOrder.end() ||
               std::find(rows.begin(),rows.end(),id)!=rows.end())continue;
            rows.push_back(id);
            if(id!="browse" && cJSON_IsTrue(prop(r,"hidden")))hiddenBands.insert(id);
        }
        for(auto& id:homeOrder)if(std::find(rows.begin(),rows.end(),id)==rows.end())rows.push_back(id);
        homeOrder=std::move(rows);
    }
    void writeHomePrefs(cJSON* root){
        cJSON_AddItemToObject(root,"groupByServer",cJSON_CreateBool(groupByServer));
        auto prefs=cJSON_CreateArray();cJSON_AddItemToObject(root,"libraryLayout",prefs);
        std::set<string> saved;
        auto write=[&](const string& key){
            if(saved.size()>=256 || !libraryKey(key) || !saved.insert(key).second)return;
            auto r=cJSON_CreateObject();cJSON_AddItemToArray(prefs,r);
            cJSON_AddStringToObject(r,"id",key.c_str());
            cJSON_AddItemToObject(r,"hidden",cJSON_CreateBool(hiddenLibraries.count(key)!=0));
        };
        for(auto& key:libraryOrder)write(key);
        for(auto& key:hiddenLibraries)write(key);
        cJSON_AddItemToObject(root,"rotateHome",cJSON_CreateBool(rotateHome));
        auto list=cJSON_CreateArray();cJSON_AddItemToObject(root,"homeRows",list);
        for(auto& id:homeOrder){
            auto row=cJSON_CreateObject();cJSON_AddItemToArray(list,row);
            cJSON_AddStringToObject(row,"id",id.c_str());
            cJSON_AddItemToObject(row,"hidden",cJSON_CreateBool(hiddenBands.count(id)!=0));
        }
    }
    void customizeHome(bool remember=true,int cursor=0){
        show("Home layout","Left or Right changes order. Cross shows or hides a row. Browse stays accessible.",remember,Route::HomeLayout);
        add("Rotate spotlight","Follow focus, then rotate while idle",rotateHome?"On":"Off",[this]{
            rotateHome=!rotateHome;save();customizeHome(false);
        });
        for(const auto& key:homeOrder)add(bandName(key),"Left / Right    Change order",
            hiddenBands.count(key)?"Hidden":"Shown",[this,key]{
                if(key=="browse"){page.hint="Browse keeps navigation available with no connected sources.";return;}
                if(!hiddenBands.erase(key))hiddenBands.insert(key);
                save();customizeHome(false,page.pos);
            });
        page.pos=std::clamp(cursor,0,int(homeOrder.size()));
        if(dashboard)dashboard->dirty=true;
    }
    void dropHomeArt(){
        auto &d=*dashboard;
        for(auto& band:d.bands)for(auto& c:band.second.cards)c.image.reset();
        d.view={};d.dirty=true;d.lastHero.clear();
    }
    void addHomeCard(const string& band,string key,Row row,float progress=-1){
        auto &d=*dashboard;
        auto &b=d.bands[band];
        if(key.empty() || row.label.empty() || b.cards.size()>=256 || !d.seen.insert(band+"|"+key).second)return;
        if(band=="libraries" && key.rfind("evo://",0)==0){
            if(d.libraries.size()<256)d.libraries.push_back({std::move(key),std::move(row),progress,{}});
            return;
        }
        b.cards.push_back({std::move(key),std::move(row),progress,{}});
        d.dirty=true;
    }
    void homeCatalog(const HomeQuery& q,const evo_provider_item_t* items,int count,bool more=false){
        auto& d=*dashboard;
        if(q.band=="ambient"){ambientCatalog(q,items,count);return;}
        if(q.epoch){alertResponse(q,items,count,more);return;}
        for(int i=0;items && i<count && i<128;i++){
            const auto& item=items[i];
            if(!*item.title || !*item.id)continue;
            string id=item.id,title=item.title;
            if(q.band=="servers"){
                if(id.rfind("srv:",0)!=0 || i>=32)continue;
                d.todo.push_back({q.provider,title,id,"libraries"});
                d.todo.push_back({q.provider,title,"plz:resume:"+id,"resume"});
                d.todo.push_back({q.provider,title,"plz:latest:"+id,"latest"});
                d.todo.push_back({q.provider,title,"plz:nextup:"+id,"nextup"});
                continue;
            }
            string provider=q.provider,ref="evo://"+provider+"/"+id;
            if(q.band=="libraries" && (id.rfind("lib:",0)!=0 || !item.is_folder))continue;
            if(q.band=="libraries" && d.alertSources.size()<256 && episodeLibrary(provider,item))
                d.alertSources.emplace(provider,id);
            if(q.band=="resume"){
                // Upgrade a local resume tile with the matching provider's artwork
                // and title actions without losing a more recent local position.
                auto &existing=d.bands[q.band].cards;
                for(auto &c:existing)if(c.key==ref && !c.row.item && !item.is_folder){
                    auto media=toTitle(item,provider,q.display);
                    if(c.progress>0 && media->duration>0)media->resume=c.progress*media->duration;
                    c.row={title,item.subtitle,q.display,[this,media]{titleScreen(media);},
                           *item.art_url?item.art_url:item.backdrop_url,media};
                    c.image.reset();d.lastHero.clear();d.dirty=true;
                    break;
                }
            }
            if(item.is_folder && item.detail!=2){
                Row folder{title,item.subtitle,q.display,[this,provider,title,id,detail=string(item.subtitle)]{
                    openLibrary(title,provider,id,detail);
                },item.art_url,nullptr,{},-1,0,item.played && !item.is_live};
                folder.remaining=item.plz_remaining;
                addHomeCard(q.band,ref,std::move(folder));
            }else{
                auto media=toTitle(item,provider,q.display);
                addHomeCard(q.band,ref,{title,item.subtitle,q.display,[this,media]{titleScreen(media);},
                    *item.art_url?item.art_url:item.backdrop_url,media});
            }
        }
        if(q.band=="libraries")sortLibraries();
    }
    void pumpHome(){
        auto d=dashboard;
        if(d->pending>=2 || d->todo.empty())return;
        auto q=std::move(d->todo.front());d->todo.pop_front();
        if((q.band!="libraries" && hiddenBands.count(q.band)) || (q.epoch && !validAlert(q)))return;
        if(q.band=="ambient" && (!allowAmbient() || !d->ambient.active || d->ambient.library!=q.display))return;
        auto *provider=evo_provider_find(q.provider.c_str());
        if(!provider || !provider->list_catalog || !provider->is_configured || !provider->is_configured()){
            if(q.band!="ambient")++d->errors;
            return;
        }
        struct Job { Hub* owner;std::weak_ptr<HomeState> state;HomeQuery query; };
        auto *request=new Job{this,d,std::move(q)};++d->pending;
        auto callback=[](int ok,const evo_provider_item_t* items,int count,int more,void* arg){
            std::unique_ptr<Job> task(static_cast<Job*>(arg));
            auto state=task->state.lock();
            if(!state || task->owner->dashboard!=state)return;
            --state->pending;
            if(ok)task->owner->homeCatalog(task->query,items,count,more);
            else if(task->query.band!="ambient")++state->errors;
        };
        const int previous=evo_provider_row_limit();
        const auto &category=request->query.band;
        evo_provider_set_row_limit(request->query.epoch?(category=="episodes"?100:0):category=="servers" || category=="libraries"?0:24);
        string parent=request->query.parent;
        int status=provider->list_catalog(parent.c_str(),request->query.page,callback,request);
        evo_provider_set_row_limit(previous);
        if(status!=0){if(category!="ambient")++d->errors;delete request;--d->pending;}
    }
    void openHome(bool remember=true){
        show("Home","Choose a title or open the navigation menu.",remember);
        page.homeFeed=true;
        beginFeed();updateHome();
    }
    void beginFeed(){
        dashboard=std::make_shared<HomeState>();
        auto &d=*dashboard;
        for(auto& id:homeOrder){
            auto &b=d.bands[id];b.name=bandName(id);
            b.landscape=id!="favorites" && id!="latest" && id!="saved";
        }
        for(int i=0;i<recent_file_count;i++){
            const auto &r=recent_files[i];
            string title=r.title,path=r.path;
            if(!visibleDownload(path))continue;
            if(path.empty())continue;
            if(title.empty() || title.find("://")!=string::npos)title=pleazyng::origin(path.c_str());
            const double position=r.last_pos;
            float progress=r.duration>0 && position>0?std::min(1.,position/r.duration):-1;
            bool resume=position>0 && progress<.98f;
            addHomeCard(resume?"resume":"recent",path,{title,resume?"Resume":"Play",pleazyng::origin(path.c_str()),
                [this,path,title,position]{
                    if(path.rfind("evo://",0)!=0)play(path,title);
                    else parentalAuthorize(true,"",[this,path,title,position]{
                        if(!ProviderHostScreen::launchRecent(path.c_str(),title.c_str(),position))
                            page.hint="Reconnect the library.";
                    },path);
                },{},nullptr,{},-1,0,r.duration>0 && position>=r.duration},progress);
        }
        for(auto *p:connected(false)){
            string id=p->id,name=p->name?p->name:p->id;
            if(id=="plex")d.todo.push_back({id,name,"","servers"});
            else if(id=="jellyfin" || id=="emby"){
                d.todo.push_back({id,name,"v:resume","resume"});
                d.todo.push_back({id,name,"v:nextup","nextup"});
                d.todo.push_back({id,name,"v:latest","latest"});
                d.todo.push_back({id,name,"v:favs","favorites"});
                d.todo.push_back({id,name,"","libraries"});
            }
            addHomeCard("libraries",id,{name,"Browse this server","Media server",[this,name,id]{
                singleCatalog(name,id,"","",0);
            }});
        }
        for(const string id:{"watchlist","libraries","find-next","saved-picks","search","explore","liveTv","music","games","multiview","requests","downloads","connectors","profile","settings"}){
            Row entry=destinations.rows[tabIndex(id)];
            entry.badge="Pleazyng";
            entry.choose=[this,id]{selectDestination(tabIndex(id),false);};
            addHomeCard("browse",id,std::move(entry));
        }
        addHomeCard("browse","sources",{"Files and sources","Browse files on the console and USB","Local media",[this]{
            shelf("Files",false,true);
        }});
        syncHomePicks();
    }
    // Saved lists persist only a provider reference and title. Reuse a known
    // provider row or exact local finish, never a title match or another user’s data.
    bool knownFinished(const string& ref)const{
        string provider,id;
        if(splitSource(ref,provider,id)){
            for(auto it=history.rbegin();it!=history.rend();++it)
                for(const auto& r:it->rows)
                    if(r.item && r.item->id==id && r.item->provider==provider)return r.watched();
        }
        if(dashboard)for(const auto& band:dashboard->bands)
            for(const auto& card:band.second.cards)
                if(card.key==ref && card.row.item)return card.row.watched();
        for(int i=0;i<recent_file_count;i++){
            const auto& r=recent_files[i];
            if(ref==r.path)return r.duration>0 && r.last_pos>=r.duration;
        }
        return false;
    }
    void syncHomePicks(){
        auto &d=*dashboard;
        auto &row=d.bands["saved"];
        row.cards.clear();
        for(auto& pick:picks){
            string key=pick.ref,provider,id;
            if(!localPickPath(key).empty())provider="On this console";
            else if(!splitSource(key,provider,id))continue;
            row.cards.push_back({key,{pick.title,"Saved for later",provider,[this,key]{
                auto it=std::find_if(picks.begin(),picks.end(),[&](auto &p){return p.ref==key;});
                if(it==picks.end())return;
                savedPicks();openPick(*it);
            }},-1,{}});
            row.cards.back().row.completed=knownFinished(key);
        }
        d.dirty=true;
    }
    void syncHomeRows(){
        auto& d=*dashboard;
        string key=d.visible.empty()?"":d.visible[d.selected];
        d.visible.clear();
        for(auto &id:homeOrder)
            if(!hiddenBands.count(id) && !d.bands[id].cards.empty())d.visible.push_back(id);
        auto prior=std::find(d.visible.begin(),d.visible.end(),key);
        d.selected=d.touched && prior!=d.visible.end()?int(prior-d.visible.begin()):0;
        page.rows.clear();
        for(auto& id:d.visible){
            auto &b=d.bands[id];b.cursor=std::clamp(b.cursor,0,int(b.cards.size())-1);
            for(auto& c:b.cards)page.rows.push_back(c.row);
        }
        if(!d.visible.empty() && key!=d.visible[d.selected]){
            d.spot=d.bands[d.visible[d.selected]].cursor;
            d.rotated=HomeClock::now();d.cycles=0;
        }
        d.dirty=false;
    }
    void updateHome(HomeClock::time_point now=HomeClock::now()){
        if(dashboard && page.saverLibraries && !busy && !overlay){
            pumpHome();
            if(dashboard->libraries.size()!=layoutSourceCount && dashboard->todo.empty() && !dashboard->pending)
                saverSources(false,page.pos);
        }
        if(dashboard && page.route==Route::LibraryLayout && !busy && !reading && !overlay){
            pumpHome();
            if(dashboard->libraries.size()!=layoutSourceCount && dashboard->todo.empty() && !dashboard->pending)
                libraryLayout(false,page.pos);
        }
        if(!page.homeFeed || !dashboard || reading || busy || game.live() || mosaic.active)return;
        auto &d=*dashboard;
        if(!overlay && !evo_keyboard_is_open()){scheduleAlerts(now);pumpHome();}
        ambientTick(now);
        if(d.view.saver)return;
        if(d.dirty)syncHomeRows();
        if(d.visible.empty())return;
        auto &band=d.bands[d.visible[d.selected]];
        int n=int(band.cards.size());
        auto &view=d.view;
        view.shortcuts=homeKeyLabel(0)+"   "+i18n::text("Search",appLanguage)+"       "+
            homeKeyLabel(1)+"   "+i18n::text("Home",appLanguage)+"       "+
            homeKeyLabel(3)+"   "+i18n::text("Watchlist",appLanguage);
        page.pos=band.cursor;
        for(int r=0;r<d.selected;r++)page.pos+=int(d.bands[d.visible[r]].cards.size());
        d.spot=std::clamp(d.spot,0,n-1);
        bool idle=rotateHome && !overlay && !d.onHero && !evo_keyboard_is_open() &&
                  d.visible[d.selected]!="browse" && n>1 && now-d.lastInput>=std::chrono::seconds(plztv::heroIdle);
        if(idle && now-d.rotated>=std::chrono::seconds(plztv::heroInterval) && d.cycles<plztv::heroCycles*n){
            d.spot=(d.spot+1)%n;d.rotated=now;++d.cycles;
        }
        auto &card=band.cards[d.spot];
        if(d.lastHero!=d.visible[d.selected]+"|"+card.key){
            view.previous=std::move(view.hero);view.hero={};
            d.transition=now;d.lastHero=d.visible[d.selected]+"|"+card.key;
            auto &hero=view.hero;
            hero.title=card.row.label;
            hero.subtitle=card.row.item?card.row.item->facts:card.row.detail;
            hero.source=card.row.badge;
            if(card.row.item)hero.summary=lines(card.row.item->summary,false,68);
            if(card.row.item && !card.row.item->art.empty() && card.row.item->art!=card.row.cover)
                hero.art=std::make_shared<plztv::Poster>();
        }
        if(!view.hero.art && card.image)view.hero.art=card.image;
        view.fade=appearance.still?1.f:std::clamp(std::chrono::duration<float>(now-d.transition).count()/plztv::heroCrossfade,0.f,1.f);
        if(view.fade>=1)view.previous={};
        view.onHero=d.onHero;view.hiddenFocus=overlay;
        view.notice=!d.message.empty()?d.message:!d.episodeNotices.empty() && !needsCatalogPin()?d.episodeNotices.front():d.pending || !d.todo.empty()?"Updating libraries":d.errors?"Some libraries are offline":"";
        std::time_t seconds=std::time(nullptr);std::tm local{};
        view.hero.watched=card.row.watched();
        view.clock.clear();
        if(appearance.clock && localtime_r(&seconds,&local))view.clock=plztv::formatClock(local,appearance.clockFormat);
        bool launched=overlay || *pendingPosters>=2;
        auto request=[&](const string& url,std::shared_ptr<plztv::Poster> &target,const HomeCard& src){
            if(launched || target->requested || url.empty())return;
            target->requested=true;
            launched=artwork(url,target,pendingPosters,src.key.rfind("evo://plex/",0)==0);
        };
        if(view.hero.art && card.row.item)request(card.row.item->art,view.hero.art,card);
        if(appearance.logos && card.row.item && !card.row.item->logo.empty()){
            if(!view.hero.logo)view.hero.logo=std::make_shared<plztv::Poster>();
            auto logo=view.hero.logo;
            if(!launched && !logo->requested){
                logo->requested=true;
                launched=artwork(card.row.item->logo,logo,pendingPosters,card.row.item->provider=="plex",{},4000000,768);
            }
        }else view.hero.logo.reset();
        view.rows.clear();
        for(int r=0;r<int(d.visible.size());r++){
            auto &b=d.bands[d.visible[r]];
            // The last card peeks in at the screen edge. Scroll it fully
            // into view before giving it focus.
            int limit=b.landscape?6:10;
            int first=std::max(0,std::min(b.cursor-1,int(b.cards.size())-limit+1));
            bool show=r>=d.selected && r<=d.selected+1;
            if(show)view.rows.push_back({b.name,first,b.cursor,int(b.cards.size()),b.landscape,{}});
            for(int i=0;i<int(b.cards.size());i++){
                auto &c=b.cards[i];
                if(!show || i<first || i>=first+limit){c.image.reset();continue;}
                if(!c.image){
                    c.image=std::make_shared<plztv::Poster>();
                    c.image->title=c.row.label;c.image->provider=c.row.badge;c.image->subtitle=c.row.detail;
                    c.image->progress=c.progress;
                    c.image->watched=c.row.watched();c.image->remaining=c.row.remaining;
                    if(d.visible[r]=="browse")
                        c.image->icon=c.key=="sources"?"icon_folder_tree":destinations.rows[tabIndex(c.key)].badge;
                    else if(d.visible[r]=="libraries")c.image->icon="icon_folder_tree";
                }
                if(auto item=c.row.item){
                    c.image->watched=c.row.watched();c.image->favorite=item->favorite;
                    c.image->remaining=item->remaining;c.image->videoHeight=item->videoHeight;
                    c.image->progress=item->duration>0 && item->resume>0?
                        std::min(1.f,float(item->resume)/item->duration):(item->played?-1.f:c.progress);
                }
                if(&card==&c && !view.hero.art)view.hero.art=c.image;
                view.rows.back().posters.push_back(c.image);
            }
            if(!show)continue;
            request(b.cards[b.cursor].row.cover,b.cards[b.cursor].image,b.cards[b.cursor]);
            for(int i=first;i<std::min(first+limit,int(b.cards.size()));i++)request(b.cards[i].row.cover,b.cards[i].image,b.cards[i]);
        }
        if(!view.hero.art && !card.row.cover.empty())view.hero.art=std::make_shared<plztv::Poster>();
        if(view.hero.art)request(card.row.item?card.row.item->art:card.row.cover,view.hero.art,card);
    }
    bool homeInput(uint32_t keys){
        using namespace PadButtons;
        if(page.route==Route::LibraryLayout && dashboard && page.pos<int(editingLibraries.size()) && (keys&(Left|Right))){
            int a=page.pos,b=std::clamp(a+((keys&Left)?-1:1),0,int(editingLibraries.size())-1);
            std::swap(editingLibraries[a],editingLibraries[b]);
            commitLibraryOrder();
            save();sortLibraries();libraryLayout(false,b);return true;
        }
        if(page.route==Route::HomeLayout && page.pos>0 && (keys&(Left|Right))){
            int a=page.pos-1,b=std::clamp(a+((keys&Left)?-1:1),0,int(homeOrder.size())-1);
            std::swap(homeOrder[a],homeOrder[b]);save();customizeHome(false,b+1);return true;
        }
        if(!page.homeFeed || !dashboard || reading || mosaic.active)return false;
        auto& d=*dashboard;
        if(!keys)return true;
        if(d.dirty)syncHomeRows();
        if(d.visible.empty())return false;
        auto& b=d.bands[d.visible[d.selected]];
        int n=int(b.cards.size());
        d.lastInput=d.rotated=HomeClock::now();d.cycles=0;d.touched=true;
        if(d.message.empty() && !d.episodeNotices.empty())d.episodeNotices.pop_front();
        d.message.clear();
        if(keys&Options){
            auto &selected=b.cards[d.onHero?std::clamp(d.spot,0,n-1):b.cursor];
            string ref=selected.key,label=selected.row.label;
            auto title=selected.row.item;
            auto open=selected.row.choose;
            show("Home options",label);
            add("Refresh","Reload all connected libraries","",[this]{back();openHome(false);});
            add("Home layout","Choose rows, order and spotlight rotation","",[this]{customizeHome();});
            if(!d.libraries.empty() || !libraryOrder.empty())
                add("Library layout","Show, hide or reorder individual libraries","",[this]{libraryLayout();});
            for(int i=0;i<recent_file_count;i++)if(ref==recent_files[i].path){
                add("Remove from recents",label,"This console",[this,ref]{
                    recent_forget(ref.c_str());back();openHome(false);
                });
                break;
            }
            add("Files and sources","Browse files on the console and USB","",[this]{
                shelf("Files",false,true);
            });
            if(title && open){
                add("Details",title->title,title->name,open);
                watchlistAction(title);pickAction(title);
                if(canDownload(*title))add("Download","Save on this console","",[this,title]{downloadTitle(title);});
            }
            return true;
        }
        if(keys&Triangle){search();return true;}
        if(keys&TouchPad){selectDestination(tabIndex("watchlist"),false);return true;}
        if(keys&Cross){
            auto fn=b.cards[d.onHero?std::clamp(d.spot,0,n-1):b.cursor].row.choose;
            if(fn)fn();
            return true;
        }
        if(keys&L3){
            auto &c=b.cards[d.onHero?std::clamp(d.spot,0,n-1):b.cursor];
            bool playable=c.row.item?!c.row.item->folder:
                d.visible[d.selected]=="resume" || d.visible[d.selected]=="recent" || d.visible[d.selected]=="saved";
            if(playable && c.key.compare(0,6,"evo://") && panes.size()<4){
                string path=c.key;
                if(web(path) || path.rfind("/mnt/",0)==0 || path.rfind("/data/",0)==0){
                    if(std::find(panes.begin(),panes.end(),path)==panes.end()){
                        panes.push_back(path);paneMenu();return true;
                    }
                }
            }
            if(!playable || !pin(c.key,c.row.label,c.row.item))d.view.notice=d.message="Select a playable title with room in Multiview.";
            else paneMenu();
            return true;
        }
        if(keys&Up){
            if(!d.selected)d.onHero=true;
            else --d.selected;
        }
        if(keys&Down){
            if(d.onHero){d.onHero=false;b.cursor=std::clamp(d.spot,0,n-1);}
            else d.selected=std::min(d.selected+1,int(d.visible.size())-1);
        }
        if(keys&(Left|Right|L1|R1)){
            int &i=d.onHero?d.spot:b.cursor;
            if((keys&Left) && !i){openDrawer();return true;}
            int step=(keys&(L1|R1))?(b.landscape?5:9):1;
            i=std::clamp(i+((keys&(Left|L1))?-step:step),0,n-1);
        }
        if(!d.onHero)d.spot=d.bands[d.visible[d.selected]].cursor;
        updateHome();return true;
    }
