// SPDX-License-Identifier: GPL-3.0-or-later
// Hub members. The foreground and the serial download queue each own their
// request generation. A late fetch cannot write into a cancelled transfer.
    struct Rule {
        string provider,id,title,identity;
        int count=3;
        bool enabled=true,unwatched=true;
        string key()const{return provider+"/"+id;}
    };
    struct AutoQueue {
        vector<Rule> rules;
        struct Target {string id;int page=0;TitlePtr item;Episode episode;};
        std::deque<Target> pending;
        std::set<string> visited;
        size_t next=0;
        int remaining=0,saved=0,existing=0,errors=0,pages=0;
        bool active=false,waiting=false;
        HomeClock::time_point due{};
        string note;
    } downloads;
    std::unique_ptr<Hub> downloader;
    std::function<bool()> transferAllowed;
    enum class Delivery {Failed,Catalog,Saved,Present};
    Delivery delivered=Delivery::Failed;
    static string plexScope(const string& id){
        if(id.rfind("plz:resume:srv:",0)==0)return safeId(id.substr(15));
        auto p=id.find(":@");
        if(p==string::npos || (id.substr(0,p)!="show" && id.substr(0,p)!="season" &&
            id.substr(0,p)!="video" && id.substr(0,p)!="track" && id.substr(0,p)!="folder" && id.substr(0,p)!="lib"))return {};
        auto end=id.find(':',p+2);
        if(end==string::npos || !decimalId(id.substr(end+1)))return {};
        return safeId(id.substr(p+2,end-p-2));
    }
    static bool ruleFolder(const string& provider,const string& id){
        if(id.empty() || id.size()>255)return false;
        if(provider=="plex")return id.rfind("video:",0)!=0 && id.rfind("track:",0)!=0 && !plexScope(id).empty();
        if(provider!="jellyfin" && provider!="emby")return false;
        if(id=="v:resume")return true;
        if(id.rfind("ser:",0)==0 || id.rfind("fol:",0)==0)return !safeId(id.substr(4)).empty();
        auto sep=id.find(':',4);
        return (id.rfind("sea:",0)==0 || id.rfind("lib:",0)==0) && sep!=string::npos &&
            !safeId(id.substr(4,sep-4)).empty() && !safeId(id.substr(sep+1)).empty();
    }
    bool subscribed(const string& url)const{
        return std::find(feeds.begin(),feeds.end(),url)!=feeds.end();
    }
    string ruleIdentity(const Rule& r)const{
        if(r.provider=="rss")return subscribed(r.id)?"subscription":"";
        string base,auth,user;
        if(!ruleFolder(r.provider,r.id) || !albumAuth(r.provider=="plex"?"plex:"+plexScope(r.id):r.provider,base,auth,user))return {};
        // Bind to the selected server and account. Plex exposes only the
        // server credential. A replacement credential requires re-enabling.
        string principal=r.provider=="plex"?plexScope(r.id)+"\n"+auth:base+"\n"+user;
        unsigned char digest[32];
        if(!SHA256(reinterpret_cast<const unsigned char*>(principal.data()),principal.size(),digest))return {};
        string result;
        for(auto b:digest){result+="0123456789abcdef"[b>>4];result+="0123456789abcdef"[b&15];}
        return result;
    }
    void writeRules(cJSON *j){
        auto a=cJSON_CreateArray();
        cJSON_AddItemToObject(j,"automaticDownloads",a);
        for(auto &r:downloads.rules){
            auto o=cJSON_CreateObject();cJSON_AddItemToArray(a,o);
            cJSON_AddStringToObject(o,"provider",r.provider.c_str());
            cJSON_AddStringToObject(o,"folder",r.id.c_str());
            cJSON_AddStringToObject(o,"title",r.title.c_str());
            cJSON_AddStringToObject(o,"identity",r.identity.c_str());
            cJSON_AddNumberToObject(o,"count",r.count);
            cJSON_AddItemToObject(o,"enabled",cJSON_CreateBool(r.enabled));
            cJSON_AddItemToObject(o,"unwatched",cJSON_CreateBool(r.unwatched));
        }
    }
    void readRules(cJSON *j){
        auto a=prop(j,"automaticDownloads");
        if(!cJSON_IsArray(a))return;
        std::set<string> seen;
        for(auto o=a->child;o && downloads.rules.size()<32;o=o->next){
            Rule r{str(o,"provider"),str(o,"folder"),str(o,"title"),str(o,"identity")};
            auto n=prop(o,"count");
            if(!cJSON_IsNumber(n) || n->valueint<1 || n->valueint>100 || r.title.empty() ||
               r.title.size()>512 || r.identity.empty() || r.identity.size()>64 ||
               !(r.provider=="rss"?subscribed(r.id):ruleFolder(r.provider,r.id)) || !seen.insert(r.key()).second)continue;
            r.count=n->valueint;r.enabled=cJSON_IsTrue(prop(o,"enabled"));
            r.unwatched=!cJSON_IsFalse(prop(o,"unwatched"));
            downloads.rules.push_back(r);
        }
        downloads.due=HomeClock::now()+std::chrono::seconds(30);
    }
    void cancelDownloads(){
        if(downloader){++downloader->generation;downloader->busy=false;}
        auto &d=downloads;
        d.pending.clear();d.visited.clear();d.waiting=d.active=false;
        d.due=HomeClock::now()+std::chrono::hours(1);
        d.note="Stopped. Saved files are unchanged.";
    }
    void startDownloads(){
        if(downloads.active || downloads.rules.empty())return;
        if(!downloader)downloader=std::make_unique<Hub>();
        downloader->visible=true;
        downloader->transferAllowed=[this]{
            auto &d=downloads;
            return d.active && d.next && d.next<=d.rules.size() &&
                ruleIdentity(d.rules[d.next-1])==d.rules[d.next-1].identity;
        };
        auto &d=downloads;
        d.active=true;d.next=0;d.remaining=d.saved=d.existing=d.errors=0;
        d.note.clear();
    }
    void scanDirectory(const Rule& r,const AutoQueue::Target& t){
        auto &worker=*downloader;
        unsigned version=++worker.generation;
        if(r.provider=="rss"){
            worker.fetch(r.id,"","",[this](const string& xml){
                auto &d=downloads;downloader->delivered=Delivery::Catalog;
                for(auto &e:episodes(xml)){
                    if(canSaveEpisode(e) && d.visited.insert(e.url).second)d.pending.push_back({"",0,nullptr,e});
                    if(int(d.pending.size())>=d.remaining)break;
                }
                if(d.pending.empty())++d.errors;
            },false);
            return;
        }
        auto src=evo_provider_find(r.provider.c_str());
        if(!src || !src->list_catalog)return;
        struct Pending {Hub *owner;unsigned version;string folder;int page;};
        auto req=new Pending{this,version,t.id,t.page};
        worker.busy=true;
        auto done=[](int ok,const evo_provider_item_t *items,int count,int more,void *arg){
            std::unique_ptr<Pending> req(static_cast<Pending*>(arg));
            auto &h=*req->owner;auto &d=h.downloads;auto &worker=*h.downloader;
            if(worker.generation!=req->version)return;
            worker.busy=false;
            if(!ok || count<0 || (count && !items))return;
            worker.delivered=Delivery::Catalog;
            const auto &rule=d.rules[d.next-1];
            // Prepend in reverse so the next season cannot overtake a page
            // of episodes from the current season.
            if(more && count)d.pending.push_front({req->folder,req->page+1,{},{}});
            vector<AutoQueue::Target> batch;
            for(int i=0;i<count;++i){
                const auto &v=items[i];string id=v.id;
                if(id.empty() || !*v.title || v.is_live || d.visited.count(id))continue;
                if(rule.provider=="plex" && plexScope(id)!=plexScope(rule.id))continue;
                if(d.visited.size()>=16384){++d.errors;break;}
                TitlePtr title;
                if(v.is_folder){if(!ruleFolder(rule.provider,id))continue;}
                else{
                    if(rule.unwatched && v.played)continue;
                    title=toTitle(v,rule.provider,rule.provider);
                    if(!canDownload(*title))continue;
                }
                d.visited.insert(id);batch.push_back({id,0,title,{}});
            }
            for(auto it=batch.rbegin();it!=batch.rend();++it)d.pending.push_front(std::move(*it));
        };
        int previous=evo_provider_row_limit();evo_provider_set_row_limit(0);
        int rc=src->list_catalog(req->folder.c_str(),req->page,done,req);
        evo_provider_set_row_limit(previous);
        if(rc<0){delete req;worker.busy=false;}
    }
    void syncTick(){
        auto &d=downloads;
        if(!d.active){
            if(d.rules.empty() || HomeClock::now()<d.due)return;
            startDownloads();
        }
        auto &worker=*downloader;
        if(worker.busy)return;
        if(d.waiting){
            d.waiting=false;
            switch(worker.delivered){
                case Delivery::Failed:++d.errors;break;
                case Delivery::Saved:++d.saved;break;
                case Delivery::Present:++d.existing;break;
                case Delivery::Catalog:break;
            }
        }
        if(!d.remaining || d.pending.empty()){
            d.pending.clear();d.visited.clear();d.pages=0;
            while(d.next<d.rules.size() && !d.rules[d.next].enabled)++d.next;
            if(d.next==d.rules.size()){
                d.active=false;d.due=HomeClock::now()+std::chrono::hours(1);
                d.note=std::to_string(d.saved)+" saved, "+std::to_string(d.existing)+" already on disk, "+
                    std::to_string(d.errors)+" failed";
                if(d.errors)d.note+=". Check account, permissions and free space.";
                return;
            }
            auto &r=d.rules[d.next++];
            d.pending.push_back({r.id,0,{},{}});d.visited.insert(r.id);d.remaining=r.count;
        }
        const auto &r=d.rules[d.next-1];
        // Resolving a stable Plex folder also refreshes the resource list on
        // cold start. Validate the owner before any media transfer.
        bool cold=r.provider=="plex" && !d.pages && ruleIdentity(r).empty();
        if(!cold && r.identity!=ruleIdentity(r)){++d.errors;d.remaining=0;return;}
        auto task=std::move(d.pending.front());d.pending.pop_front();
        worker.delivered=Delivery::Failed;d.waiting=true;
        if(task.item){--d.remaining;worker.downloadTitle(task.item);}
        else if(!task.episode.url.empty()){--d.remaining;worker.saveEpisode(task.episode);}
        else if(++d.pages<=512)scanDirectory(r,task);
        else d.remaining=0;
    }
    void removeRule(const string& key){
        auto &rules=downloads.rules;
        auto it=std::find_if(rules.begin(),rules.end(),[&](auto &r){return r.key()==key;});
        if(it!=rules.end()){cancelDownloads();rules.erase(it);save();}
    }
    void saveRule(Rule r){
        auto &rules=downloads.rules;
        if(r.enabled){
            r.identity=ruleIdentity(r);
            if(r.identity.empty()){page.hint="Reconnect this server over HTTPS or subscribe to the feed first.";return;}
        }
        auto it=std::find_if(rules.begin(),rules.end(),[&](auto &v){return v.key()==r.key();});
        if(it==rules.end() && rules.size()>=32){page.hint="Remove a rule before adding another.";return;}
        cancelDownloads();
        if(it!=rules.end())*it=r;else rules.push_back(r);
        back();save();
        if(r.enabled)startDownloads();
        if(page.title=="Automatic downloads")downloadRules(false);
        else page.hint=r.enabled?"Rule saved. Progress is in Downloads.":"Rule paused";
    }
    void editRule(Rule r){
        auto &rules=downloads.rules;
        auto it=std::find_if(rules.begin(),rules.end(),[&](auto &v){return v.key()==r.key();});
        bool existing=it!=rules.end();
        if(existing)r=*it;
        show(r.title,"Original files. Checks hourly while Pleazyng runs. Saved copies stay until you remove them.");
        if(existing){
            add(r.enabled?"Pause rule":"Enable rule","Keep downloaded files","",[this,r]()mutable{r.enabled=!r.enabled;saveRule(r);});
            add("Remove rule","Keep downloaded files","",[this,r]{removeRule(r.key());back();if(page.title=="Automatic downloads")downloadRules(false);});
        }
        for(bool only:{true,false}){
            if(r.provider=="rss" && only)continue;
            for(int count:{1,3,5,10,25,50,100}){
                string label=(r.provider=="rss"?"Latest ":only?"Next ":"First ")+std::to_string(count)+(only?" unwatched":"");
                add(label,"Save in source order",existing && r.count==count && r.unwatched==only?"Current":"",
                    [this,r,count,only]()mutable{r.enabled=true;r.count=count;r.unwatched=only;saveRule(r);});
            }
        }
    }
    void autoAction(string provider,string id,string title){
        if(provider!="rss" && !ruleFolder(provider,id))return;
        add("Automatic downloads","Save original files from "+title,"",[this,provider,id,title]{editRule({provider,id,title,{}});});
    }
    void downloadRules(bool remember=true){
        auto &d=downloads;
        show("Automatic downloads",d.active?"Checking subscriptions and libraries":d.note.empty()?
            "Add a rule from a series, a podcast or a library’s Sort and filter menu.":d.note,remember);
        if(d.active)add("Cancel run","Stop this check. Rules remain enabled.","",[this]{cancelDownloads();downloadRules(false);});
        else if(!d.rules.empty())add("Run now","Check every enabled source","",[this]{startDownloads();downloadRules(false);});
        add("Refresh status",d.active && d.next?d.rules[d.next-1].title+"   "+downloader->loading:"Hourly while the app runs","",[this]{downloadRules(false);});
        for(auto &r:d.rules)add(r.title,r.provider+"   "+std::to_string(r.count)+(r.unwatched?" unwatched":" in source order"),
            r.enabled?"Enabled":"Paused",[this,r]{editRule(r);});
    }
