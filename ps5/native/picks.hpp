// SPDX-License-Identifier: GPL-3.0-or-later
// Local, explicit picks are independent of server favorites. Never store
// playback locations or authenticated image URLs in the console library.
    struct Pick {string ref,title;};
    vector<Pick> picks;
    static string pickRef(const TitlePtr& t){return "evo://"+t->provider+"/"+t->id;}
    bool picked(const string& ref)const{
        return std::any_of(picks.begin(),picks.end(),[&](const Pick& p){return p.ref==ref;});
    }
    void writePicks(cJSON *state){
        auto *list=cJSON_CreateArray();
        cJSON_AddItemToObject(state,"picks",list);
        for(auto &p:picks){
            auto *row=cJSON_CreateObject();
            cJSON_AddStringToObject(row,"ref",p.ref.c_str());
            cJSON_AddStringToObject(row,"title",p.title.c_str());
            cJSON_AddItemToArray(list,row);
        }
    }
    static bool validPick(const string& ref,const string& title){
        return (restorable(ref) || seriesPick(ref) || !localPickPath(ref).empty()) && !title.empty() && title.size()<=384 &&
               title.find("://")==string::npos && title.find_first_of("\r\n")==string::npos;
    }
    void readPicks(cJSON *state){
        auto *list=prop(state,"picks");
        if(!cJSON_IsArray(list))return;
        for(auto *r=list->child;r && picks.size()<128;r=r->next){
            auto ref=str(r,"ref"),title=str(r,"title");
            if(validPick(ref,title) && !picked(ref))picks.push_back({ref,title});
        }
    }
    bool setPick(const string& ref,const string& title,bool keep){
        if(!validPick(ref,title))return false;
        if(keep && !picked(ref)){
            if(picks.size()>=128){page.hint="Remove a saved pick to make room.";return false;}
            picks.insert(picks.begin(),{ref,title});
        }else if(!keep){
            picks.erase(std::remove_if(picks.begin(),picks.end(),[&](const Pick& p){return p.ref==ref;}),picks.end());
        }
        deckDirty=true;
        if(!keep)forgetDecision(ref);
        if(dashboard)syncHomePicks();
        save();return true;
    }
    void pickAction(const TitlePtr& item){
        auto ref=pickRef(item);
        if(item->live || !validPick(ref,item->title))return;
        add(picked(ref)?"Remove from picks":"Save for later","Saved picks on this console","",[this,ref,item]{
            bool keep=!picked(ref);
            if(setPick(ref,item->title,keep))
                page.rows[page.pos].label=keep?"Remove from picks":"Save for later";
        });
    }
    string pickSource(const Pick& p)const{
        if(!localPickPath(p.ref).empty())return p.ref.substr(6,p.ref.find('/')-6);
        string provider,id;
        if(!splitSource(p.ref,provider,id))return {};
        auto *src=evo_provider_find(provider.c_str());
        return src && src->name?src->name:provider;
    }
    void openPick(Pick p){
        if(!localPickPath(p.ref).empty()){
            show(p.title,pickSource(p));
            add("Open","Continue from your saved position","",[this,p]{localOpen(p.ref,p.title);});
        }else{
            string provider,id;
            if(!splitSource(p.ref,provider,id))return;
            auto *src=evo_provider_find(provider.c_str());
            show(p.title,pickSource(p));
            if(src && src->is_configured && src->is_configured()){
                if(seriesPick(p.ref)){
                    add("Browse episodes",provider,"",[this,p,provider,id]{singleCatalog(p.title,provider,"",id,0);});
                }else{
                    double at=recent_lookup(p.ref.c_str());
                    if(at>0)add("Resume","Continue watching","",[this,p,at]{
                        if(!ProviderHostScreen::launchRecent(p.ref.c_str(),p.title.c_str(),at))page.hint="Reconnect the source.";
                    });
                    add("Play","From the beginning","",[this,p]{
                        if(!ProviderHostScreen::launchRecent(p.ref.c_str(),p.title.c_str(),0))page.hint="Reconnect the source.";
                    });
                    add("Add to Multiview","Keep this pick","",[this,p]{
                        if(pin(p.ref,p.title))paneMenu();else page.hint="Already selected or no room.";
                    });
                }
                if(src->list_catalog && (id.find("i:")==0 || seriesPick(p.ref) || provider=="plex"))
                    add("More like this","Related titles","",[this,provider,id,p]{
                        singleCatalog("More like "+p.title,provider,"","sim:"+id,0);
                    });
            }else add("Reconnect","Sign in to the original library","",[this,provider]{openSource(provider.c_str());});
        }
        add("Remove from picks","Keep the original in your library","",[this,p]{
            if(!setPick(p.ref,p.title,false))return;
            lastRemoval=p;back();
            while(!history.empty() && page.title!="Saved picks" && !page.homeFeed && !inDeck())back();
            if(page.title=="Saved picks")savedPicks(false);
        });
    }
    Pick lastRemoval;
    void savedPicks(bool remember=true,string filter={}){
        show("Saved picks",picks.empty()?"Choose Save for later on a library title.":
            filter.empty()?"Saved on this console":"Matching "+filter,remember);
        vector<Pick> matches;
        for(auto p:picks){
            auto same=[](unsigned char a,unsigned char b){return std::tolower(a)==std::tolower(b);};
            if(!filter.empty() && std::search(p.title.begin(),p.title.end(),filter.begin(),filter.end(),same)==p.title.end())continue;
            matches.push_back(p);
            add(p.title,pickSource(p),"",[this,p]{openPick(p);});
        }
        if(!lastRemoval.ref.empty() && !picked(lastRemoval.ref)){
            add("Undo removal",lastRemoval.title,"",[this]{
                if(setPick(lastRemoval.ref,lastRemoval.title,true)){lastRemoval={};savedPicks(false);}
            });
        }
        if(!filter.empty())add("Clear search","Return to all saved picks","",[this]{savedPicks(false);});
        if(matches.size()>=2){
            add("Compare picks","Select two or three titles","",[this,matches]{shortlist(matches,{},false);});
            add("Choose together","Private vote for two to twelve titles","",[this,matches]{shortlist(matches,{},true);});
        }
        if(picks.empty())add("Explore","Browse your libraries","",[this]{explore();});
        else add("Search picks","Find a saved title","",[this]{prompt("Search saved picks",[this](string q){savedPicks(false,q);});});
    }

    struct Ballot {
        vector<Pick> list;
        int people=0,guest=0,index=0;
        std::array<int,12> totals{},minimum{};
        explicit Ballot(vector<Pick> items,int guests):list(std::move(items)),people(guests){minimum.fill(2);}
        void cast(int value){
            if(guest>=people || value<0 || value>2 || list.empty() || list.size()>minimum.size())return;
            totals[index]+=value;minimum[index]=std::min(minimum[index],value);
            if(++index==int(list.size())){index=0;++guest;}
        }
        int winner()const{
            if(guest!=people || !people)return -1;
            int best=-1;
            for(int i=0;i<int(list.size());i++){
                if(!minimum[i])continue;
                if(best<0 || minimum[i]>minimum[best] ||
                   (minimum[i]==minimum[best] && totals[i]>totals[best]))best=i;
            }
            return best;
        }
    };
    // Replace the current page on each ballot. No ballot, rating or voter
    // identity is attached to the history stack, preferences or server.
    void nextVote(const std::shared_ptr<Ballot>& b,bool handoff){
        if(b->guest==b->people){
            sensitive=false;int i=b->winner();
            show("Choose together",i<0?"No title worked for everyone.":"Everyone agreed on this pick.",false);
            if(i>=0){
                Pick winner=b->list[i];
                add(winner.title,pickSource(winner),"Open",[this,winner]{openPick(winner);});
            }
            add("Back to shortlist","Choose other titles","",[this]{back();});
            return;
        }
        sensitive=true;
        string guest="Guest "+std::to_string(b->guest+1)+" of "+std::to_string(b->people);
        if(handoff){
            show("Pass the controller",guest,false);
            add("Ready","Previous votes stay private","",[this,b]{nextVote(b,false);});
            return;
        }
        show(b->list[b->index].title,guest+"   ·   Pick "+std::to_string(b->index+1)+" of "+std::to_string(b->list.size()),false);
        for(int value=2;value>=0;--value)add(value==2?"Yes":value?"Maybe":"Not tonight",
            pickSource(b->list[b->index]),"",[this,b,value]{b->cast(value);nextVote(b,b->index==0);});
    }
    void comparePicks(const vector<Pick>& items){
        show("Compare picks","Select a title to open it.");
        for(auto &p:items){
            string info=pickSource(p),status;
            if(dashboard)for(auto &entry:dashboard->bands){
                for(auto &card:entry.second.cards)if(card.key==p.ref && card.row.item){
                    auto t=card.row.item;
                    info=t->name+"    "+t->facts;
                    if(t->duration>0)info+="   ·   "+std::to_string(t->duration/60)+" min";
                    status=t->played?"Watched":t->resume>0?"In progress":"";
                }
            }
            string file=localPickPath(p.ref);
            if(!file.empty()){
                info+="    "+extension(file);
                if(positions.count(file) || recent_lookup(file.c_str())>0)status="In progress";
            }
            add(p.title,info,status,[this,p]{openPick(p);});
        }
        add("Choose together","Vote on these picks","",[this,items]{voteSetup(items);});
    }
    void voteSetup(const vector<Pick>& items){
        show("Choose together","How many people are voting? Votes stay on this screen.");
        for(int i=2;i<=8;i++)add(std::to_string(i)+" people","Pass the controller after each turn","",[this,items,i]{
            nextVote(std::make_shared<Ballot>(items,i),false);
        });
    }
    void shortlist(const vector<Pick>& available,vector<Pick> selected,bool vote,bool remember=true,int cursor=0){
        show(vote?"Choose together":"Compare picks",vote?"Select 2 to 12 titles":"Select 2 or 3 titles",remember);
        auto pool=std::make_shared<vector<Pick>>(available);
        add(vote?"Start voting":"Compare",std::to_string(selected.size())+" selected","",[this,selected,vote]{
            if(selected.size()<2){page.hint="Choose at least two titles.";return;}
            // The Flutter ballot uses the saved order for tied candidates,
            // independent of the order in which they were checked.
            vector<Pick> ordered;
            for(auto &p:picks)if(std::any_of(selected.begin(),selected.end(),[&](auto &v){return v.ref==p.ref;}))
                ordered.push_back(p);
            if(ordered.size()<2){page.hint="Choose at least two available titles.";return;}
            if(vote)voteSetup(ordered);else comparePicks(ordered);
        });
        for(auto &p:*pool){
            bool chosen=std::any_of(selected.begin(),selected.end(),[&](auto &v){return v.ref==p.ref;});
            add(p.title,pickSource(p),chosen?"Selected":"",[this,p,pool,selected,vote]()mutable{
                auto it=std::find_if(selected.begin(),selected.end(),[&](auto &v){return v.ref==p.ref;});
                if(it!=selected.end())selected.erase(it);
                else if(selected.size()<(vote?12u:3u))selected.push_back(p);
                else {page.hint=vote?"Choose up to twelve titles.":"Choose up to three titles.";return;}
                shortlist(*pool,std::move(selected),vote,false,page.pos);
            });
        }
        page.pos=std::clamp(cursor,0,int(page.rows.size())-1);
    }
    void findSources(){
        show("Find your next","Browse suggestions from your connected libraries");
        for(auto *p:connected(false)){
            string provider=p->id,name=p->name?p->name:p->id;
            if(provider=="emby" || provider=="jellyfin"){
                add("Next up",name,"",[this,provider]{singleCatalog("Next up",provider,"","v:nextup",0);});
                add("Recently added",name,"",[this,provider]{singleCatalog("Recently added",provider,"","v:latest",0);});
                int n=0;
                for(auto &pick:picks){
                    string key,id;
                    if(n>=6 || !splitSource(pick.ref,key,id) || provider!=key || id.find("i:")!=0)continue;
                    auto label="Because you saved "+pick.title;
                    add(label,name,"",[this,label,provider,id]{singleCatalog(label,provider,"","sim:"+id,0);});
                    ++n;
                }
            }else add(name,"Browse for a title","",[this,name,provider]{singleCatalog(name,provider,"","",0);});
        }
        add("Trending","Discover movies and shows on Seerr","",[this]{
            if(apiKey.empty())seerr();else discover("",1);
        });
        add("Saved picks","Return to your watchlist","",[this]{savedPicks();});
        add("Search","Find something across libraries","",[this]{search();});
    }
