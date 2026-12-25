// SPDX-License-Identifier: GPL-3.0-or-later
// Native TV Find Your Next, backed by the same live catalog as Home.
// Only media identifiers and display names enter the decision history.
    struct Decision {string ref,title,action;};
    struct Suggestion {
        string ref,title,reason,category,source,cover;
        TitlePtr media;
        bool started=false,finished=false;
    };
    vector<Decision> decisions;
    vector<Suggestion> localChoices,choices;
    vector<string> skips;
    string family="Anything",familiar="Any",deckKey;
    int deckPos=0;
    size_t deckCount=0;
    bool deckDirty=true;
    bool inDeck()const{return page.details && page.details->discovery;}
    static bool managedFolder(const string& folder){
        return folder=="Books" || folder=="Comics" || folder=="Magazines" ||
               folder=="Music" || folder=="Audiobooks" || folder=="Downloads";
    }
    static string localPickPath(const string& id){
        if(id.rfind("local:",0)!=0 || id.size()>384 || id.find_first_of("\r\n\\?#")!=string::npos)return {};
        string relative=id.substr(6);
        auto slash=relative.find('/');
        if(slash==string::npos || !managedFolder(relative.substr(0,slash)) ||
           slash+1>=relative.size() || relative[slash+1]=='.' || relative.find('/',slash+1)!=string::npos)return {};
        if(!audible(extension(relative)) && !readable(extension(relative)) &&
           !(relative.substr(0,slash)=="Downloads" && videoFile(extension(relative))))return {};
        string root=evo_data_dir();
        if(root.empty())return {};
        return root+(root.back()=='/'?"":"/")+relative;
    }
    static bool seriesPick(const string& key){
        string provider,id;
        if(!splitSource(key,provider,id))return false;
        if(provider=="plex" && id.rfind("show:",0)==0)return restorable("evo://plex/video:"+id.substr(5));
        return (provider=="jellyfin" || provider=="emby") && id.rfind("ser:",0)==0 &&
               restorable("evo://"+provider+"/i:"+id.substr(4));
    }
    void localOpen(const string& ref,const string& title){
        auto path=localPickPath(ref);
        struct stat st{};
        if(path.empty() || lstat(path.c_str(),&st) || !S_ISREG(st.st_mode)){
            page.hint="This file is no longer available.";return;
        }
        if(audible(extension(path)) || videoFile(extension(path)))play(path,title);
        else readBook(path,title);
    }
    void collectLocal(){
        localChoices.clear();
        string base=evo_data_dir();
        if(base.empty())return;
        if(base.back()!='/')base+='/';
        for(string shelf:{"Books","Music","Comics","Audiobooks","Magazines","Downloads"}){
            auto path=base+shelf;
            struct stat st{};
            if(lstat(path.c_str(),&st) || !S_ISDIR(st.st_mode))continue;
            auto *dir=opendir(path.c_str());
            if(!dir)continue;
            size_t start=localChoices.size();
            while(auto *entry=readdir(dir)){
                string title=entry->d_name,ref="local:"+shelf+"/"+title;
                if(!validPick(ref,title))continue;
                string file=localPickPath(ref);
                if(lstat(file.c_str(),&st) || !S_ISREG(st.st_mode))continue;
                bool audio=audible(extension(title));
                bool video=videoFile(extension(title));
                bool started=(audio || video)?recent_lookup(file.c_str())>0:positions.count(file)>0;
                localChoices.push_back({ref,title,started?"Continue where you left off":"In your "+shelf,
                    audio?"Listen":video?"Watch":"Read",shelf,{},nullptr,started,false});
                if(localChoices.size()-start>=256)break;
            }
            closedir(dir);
        }
        std::sort(localChoices.begin(),localChoices.end(),[](auto &a,auto &b){return natural(a.title,b.title);});
    }
    void writeDecisions(cJSON *state){
        cJSON_AddStringToObject(state,"discoveryFamily",family.c_str());
        cJSON_AddStringToObject(state,"discoveryFamiliarity",familiar.c_str());
        auto *list=cJSON_CreateArray();cJSON_AddItemToObject(state,"discoveryHistory",list);
        for(auto &d:decisions){
            auto *row=cJSON_CreateObject();cJSON_AddItemToArray(list,row);
            cJSON_AddStringToObject(row,"ref",d.ref.c_str());
            cJSON_AddStringToObject(row,"title",d.title.c_str());
            cJSON_AddStringToObject(row,"action",d.action.c_str());
        }
    }
    void readDecisions(cJSON *state){
        string f=str(state,"discoveryFamily"),k=str(state,"discoveryFamiliarity");
        if(f=="Watch" || f=="Listen" || f=="Read")family=f;
        if(k=="New to me" || k=="In progress" || k=="Revisit")familiar=k;
        auto *list=prop(state,"discoveryHistory");
        if(!cJSON_IsArray(list))return;
        std::set<string> seen;
        for(auto *row=list->child;row && decisions.size()<256;row=row->next){
            string ref=str(row,"ref"),title=str(row,"title"),action=str(row,"action");
            if((action=="Skipped" || action=="Hidden" || action=="Saved") &&
               validPick(ref,title) && seen.insert(ref).second)decisions.push_back({ref,title,action});
        }
    }
    void forgetDecision(const string& ref){
        decisions.erase(std::remove_if(decisions.begin(),decisions.end(),[&](auto& x){return x.ref==ref;}),decisions.end());
        skips.erase(std::remove(skips.begin(),skips.end(),ref),skips.end());
        deckDirty=true;
    }
    void deckDecision(const string& action){
        if(choices.empty())return;
        auto c=choices[deckPos];
        if(action=="Saved" && !setPick(c.ref,c.title,true))return;
        forgetDecision(c.ref);
        if(action=="Skipped")skips.push_back(c.ref);
        decisions.insert(decisions.begin(),{c.ref,c.title,action});
        if(decisions.size()>256)decisions.pop_back();
        page.pos=0;save();updateDeck();
    }
    void deckHistory(bool remember=true){
        show("Pick history","Choose a decision to put the title back into rotation.",remember);
        for(auto d:decisions)add(d.title,d.action,d.action=="Saved"?"Remove from picks":"Restore",[this,d]{
            forgetDecision(d.ref);
            if(d.action=="Saved")setPick(d.ref,d.title,false);
            save();deckHistory(false);
        });
        if(decisions.empty())add("Back","No decisions yet","",[this]{back();});
    }
    void tuneDeck(bool remember=true){
        show("Tune suggestions","Filter your connected and offline libraries.",remember);
        for(string group:{"Anything","Watch","Listen","Read"})
            add(group,"Type",group==family?"Selected":"",[this,group]{
                family=group;deckDirty=true;save();int pos=page.pos;tuneDeck(false);page.pos=pos;
            });
        for(string status:{"Any","New to me","In progress","Revisit"})
            add(status,"Familiarity",status==familiar?"Selected":"",[this,status]{
                familiar=status;deckDirty=true;save();int pos=page.pos;tuneDeck(false);page.pos=pos;
            });
        add("Reset filters","All media and progress states","",[this]{family="Anything";familiar="Any";deckDirty=true;save();back();});
        add("Show skipped titles again","Keep hidden titles and saved picks","",[this]{
            decisions.erase(std::remove_if(decisions.begin(),decisions.end(),[](auto& x){return x.action=="Skipped";}),decisions.end());
            skips.clear();deckDirty=true;save();back();
        });
    }
    void rebuildDeck(){
        auto &d=*dashboard;
        std::set<string> seen;
        for(auto &x:decisions)if(x.action!="Saved")seen.insert(x.ref);
        for(auto &x:picks)seen.insert(x.ref);
        vector<vector<Suggestion>> groups;
        auto include=[&](Suggestion c){
            if((family!="Anything" && c.category!=family) ||
               (familiar=="New to me" && (c.started || c.finished)) ||
               (familiar=="In progress" && !c.started) ||
               (familiar=="Revisit" && !c.finished) ||
               !seen.insert(c.ref).second)return;
            groups.back().push_back(std::move(c));
        };
        for(string id:{"nextup","resume","latest","favorites"}){
            auto &band=d.bands[id];groups.emplace_back();
            for(auto &c:band.cards){
                auto t=c.row.item;
                if(!t || !validPick(c.key,c.row.label))continue;
                include({c.key,t->title,band.name,t->id.find("a:")==0?"Listen":"Watch",t->name,
                         c.row.cover,t,t->resume>0,t->played});
            }
        }
        for(string type:{"Read","Listen","Watch"}){
            groups.emplace_back();
            for(auto &c:localChoices)if(c.category==type)include(c);
        }
        // Interleave the shelves, preserving each server's own ranking.
        choices.clear();
        for(size_t n=0;;n++){
            size_t prior=choices.size();
            for(auto &group:groups)if(n<group.size())choices.push_back(std::move(group[n]));
            if(choices.size()==prior)break;
        }
        auto i=std::find_if(choices.begin(),choices.end(),[&](auto &c){return c.ref==deckKey;});
        if(i!=choices.end())deckPos=int(i-choices.begin());
        else deckPos=std::clamp(deckPos,0,std::max(0,int(choices.size())-1));
        deckCount=d.seen.size();deckDirty=false;
    }
    void updateDeck(){
        if(!inDeck() || !dashboard || reading || game.live() || mosaic.active || busy)return;
        if(!overlay && !evo_keyboard_is_open())pumpHome();
        if(deckDirty || deckCount!=dashboard->seen.size())rebuildDeck();
        const bool empty=choices.empty();
        string next=empty?"":choices[deckPos].ref;
        if(deckKey!=next || page.rows.empty()){
            deckKey=next;page.rows.clear();page.pos=0;
            page.details=std::make_shared<plztv::Details>();
            auto &v=*page.details;v.discovery=true;
            if(!empty){
                auto &c=choices[deckPos];
                v.title=c.title;v.reason=c.reason;
                v.facts=c.category+"   ·   "+c.source;
                if(auto t=c.media){
                    if(!t->facts.empty())v.facts+="   ·   "+t->facts;
                    v.summary=lines(t->summary,false,66);
                    if(!c.cover.empty() && c.cover!=t->art)v.poster=std::make_shared<plztv::Poster>();
                    if(t->duration>0 && t->resume>0)v.progress=std::min(1.f,float(t->resume)/t->duration);
                }
                add("Open","Details and playback","",[this]{
                    auto c=choices[deckPos];
                    if(c.media)titleScreen(c.media);else localOpen(c.ref,c.title);
                });
                add("Save for later","Add to Saved picks","",[this]{deckDecision("Saved");});
                add("Show me another","Skip this suggestion","",[this]{deckDecision("Skipped");});
                add("Don't suggest","Hide until restored from history","",[this]{deckDecision("Hidden");});
            }
            add("Saved picks","Review your shortlist","",[this]{savedPicks();});
            add("History","Restore a skipped or hidden pick","",[this]{deckHistory();});
            add("Tune","Filter suggestions","",[this]{tuneDeck();});
            add("Browse","Choose a server or search","",[this]{findSources();});
        }
        auto &v=*page.details;
        v.undo=!skips.empty();v.total=int(choices.size());v.index=deckPos;
        bool pending=dashboard->pending || !dashboard->todo.empty();
        if(empty){
            v.title=pending?"Finding suggestions…":"No matching picks";
            v.reason=dashboard->errors?"Check your server connections or adjust filters.":"Change filters, restore picks or add a library.";
            v.facts=family+"   ·   "+familiar;return;
        }
        auto &c=choices[deckPos];
        if(!c.media || overlay || *pendingPosters>=2)return;
        bool plex=c.media->provider=="plex";
        if(!v.requested){
            v.requested=true;
            if(artwork(c.media->art,page.details,pendingPosters,plex))return;
        }
        if(v.poster && !v.poster->requested){
            v.poster->requested=true;artwork(c.cover,v.poster,pendingPosters,plex);
        }
    }
    bool deckInput(uint32_t keys){
        using namespace PadButtons;
        if(!inDeck() || reading || game.live() || mosaic.active || busy)return false;
        if((keys&Circle) && !skips.empty()){
            deckKey=skips.back();forgetDecision(deckKey);save();
            page.rows.clear();updateDeck();return true;
        }
        if(keys&Options){tuneDeck();return true;}
        if(keys&Triangle){deckHistory();return true;}
        if(!choices.empty() && (keys&(Left|Right|L1|R1))){
            int step=keys&(L1|R1)?5:1;
            deckPos=std::clamp(deckPos+(keys&(Left|L1)?-step:step),0,int(choices.size())-1);
            updateDeck();return true;
        }
        if((keys&L3) && !choices.empty()){
            auto c=choices[deckPos];
            if(c.media && !c.media->folder && pin(c.ref,c.title,c.media))paneMenu();
            else page.hint="Select an available stream with room in Multiview.";
            return true;
        }
        return false;
    }
    void findNext(){
        show("Find your next","Discover media from your libraries");
        if(!dashboard)beginFeed();
        deckKey.clear();skips.clear();deckPos=0;deckDirty=true;
        collectLocal();page.details=std::make_shared<plztv::Details>();page.details->discovery=true;
        updateDeck();
    }
