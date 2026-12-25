// SPDX-License-Identifier: GPL-3.0-or-later
// Included in Hub. A page owns its unfiltered rows, including the original
// actions and stable provider IDs. It never retains decoded gallery artwork.
    vector<string> recentQueries;
    static string resultType(const evo_provider_item_t& item){
        if(item.is_live)return "Live TV";
        if(item.kind==EVO_MEDIA_AUDIO)return "Audio";
        if(item.detail==2)return "TV shows";
        if(item.detail==1)return "Movies";
        return item.is_folder?"Folders":"Videos";
    }
    static size_t matchAt(const string& text,const string& query){
        auto same=[](unsigned char a,unsigned char b){return std::tolower(a)==std::tolower(b);};
        auto at=std::search(text.begin(),text.end(),query.begin(),query.end(),same);
        return at==text.end()?string::npos:size_t(at-text.begin());
    }
    static bool matches(const Row& r,const Browse& b){
        if(r.kind=="Next page")return b.source.empty() || r.badge==b.source;
        if(!b.kind.empty() && r.kind!=b.kind)return false;
        if(!b.source.empty() && r.badge!=b.source)return false;
        if(!b.term.empty() && matchAt(r.label,b.term)==string::npos &&
           matchAt(r.detail,b.term)==string::npos)return false;
        if(b.state.empty())return true;
        if(!r.item)return b.state=="In progress" && (r.detail=="Continue watching" || r.detail=="Continue");
        auto &v=*r.item;
        if(b.state=="Favorites")return v.favorite;
        if(b.state=="In progress")return v.resume>0;
        if(v.folder || v.live)return false;
        return b.state=="Watched"?v.played:!v.played;
    }
    void applyBrowse(){
        if(!page.browse)return;
        auto &b=*page.browse;
        const int wanted=size_t(page.pos)<page.rows.size()?page.rows[page.pos].index:-1;
        page.rows.clear();
        for(auto &row:b.original)if(matches(row,b))page.rows.push_back(row);
        auto priority=[&](const Row& row){
            if(row.kind=="Next page")return 5;
            if(b.sort || b.query.empty())return 0;
            auto at=matchAt(row.label,b.query);
            return at==string::npos?3:at?2:row.label.size()==b.query.size()?0:1;
        };
        std::stable_sort(page.rows.begin(),page.rows.end(),[&](const Row& a,const Row& c){
            int pa=priority(a),pc=priority(c);
            if(pa!=pc)return pa<pc;
            if(pa==5)return false;
            if(b.sort==1)return natural(a.label,c.label);
            if(b.sort==2)return natural(c.label,a.label);
            if(b.sort==3)return (a.item?a.item->duration:0)>(c.item?c.item->duration:0);
            if(b.sort==4)return (a.item?a.item->duration:0)<(c.item?c.item->duration:0);
            return false;
        });
        page.pos=0;
        for(size_t i=0;i<page.rows.size();++i)if(page.rows[i].index==wanted)page.pos=int(i);
        page.hint=b.notice;
        b.summary=b.query;
        for(auto &v:{b.kind,b.source,b.state,b.term,b.sort?sortNames[b.sort]:string{}})
            if(!v.empty())b.summary+=(b.summary.empty()?"":"  ·  ")+v;
        if(page.rows.empty() && !b.errors)page.hint="No matches. Options changes filters or starts a new search.";
        else if(!b.summary.empty() && !b.errors)page.hint=b.summary;
        gallery={};++generation;
    }
    inline static const string sortNames[]={"Original order","Title A–Z","Title Z–A","Longest first","Shortest first"};
    void finishBrowse(){
        auto b=page.browse;
        if(!b)return;
        b->original=std::move(page.rows);
        page.rows.clear();
        b->notice=page.hint;
        for(size_t i=0;i<b->original.size();++i)b->original[i].index=int(i);
        applyBrowse();
    }
    static vector<string> browseKinds(const Browse& b){
        vector<string> types={""};
        for(const auto &row:b.original)if(!row.kind.empty() && row.kind!="Next page" &&
            std::find(types.begin(),types.end(),row.kind)==types.end())types.push_back(row.kind);
        return types;
    }
    void cycleKind(int direction){
        auto &b=*page.browse;
        auto kinds=browseKinds(b);
        int i=int(std::find(kinds.begin(),kinds.end(),b.kind)-kinds.begin()),n=int(kinds.size());
        b.kind=kinds[(i+direction+n)%n];applyBrowse();
    }
    void historyMenu(bool remember=true){
        show("Recent searches","Cross searches again. Options removes the selected search. Cleared on exit.",remember);
        page.queryHistory=true;
        for(auto q:recentQueries)add(q,"Search again","",[this,q]{back();runSearch(q);});
        add("New search","Search libraries, local files and recent items","",[this]{back();search();});
        if(!recentQueries.empty())add("Clear recent searches","Remove all searches from this session","",[this]{
            recentQueries.clear();historyMenu(false);
        });
    }
    void browseMenu(){
        auto b=page.browse;
        if(!b || history.size()>=40)return;
        string folderTitle=page.title;
        show("Sort and filter","Applies to the loaded results. L2 and R2 switch media types.");
        browseSongs(history.back().rows);
        if(b->provider=="plex" && b->parent.rfind("srv:",0)==0)
            autoAction("plex","plz:resume:"+b->parent,"Continue watching on "+folderTitle);
        else autoAction(b->provider,b->parent,folderTitle);
        auto done=[this,b]{back();if(page.browse==b)applyBrowse();};
        add("New search","Search connected servers, local files and recent items","",[this]{back();search();});
        if(!recentQueries.empty())add("Recent searches","Repeat or remove a search","",[this]{back();historyMenu();});
        add("Find in results","Match a title or subtitle",b->term,[this,b,done]{
            prompt("Find in loaded results",[b,done](string term){b->term=term;done();});
        });
        add("Reset filters","All sources and media types in the original order","",[b,done]{
            b->sort=0;b->state.clear();b->source.clear();b->kind.clear();b->term.clear();done();
        });
        for(int i=0;i<5;i++)add(sortNames[i],"Sort results",b->sort==i?"Selected":"",[b,i,done]{b->sort=i;done();});
        auto choice=[this,b,done](string Browse::*field,const string& name,const string& category,const string& all){
            Browse check;check.*field=name;
            auto count=std::count_if(b->original.begin(),b->original.end(),[&](auto& row){
                return row.kind!="Next page" && matches(row,check);
            });
            if(!name.empty() && !count && (*b).*field!=name)return;
            add(name.empty()?all:name,category+"  ·  "+std::to_string(count),(*b).*field==name?"Selected":"",
                [b,field,name,done]{(*b).*field=name;done();});
        };
        for(auto &k:browseKinds(*b))choice(&Browse::kind,k,"Media type","All types");
        for(string state:{"","In progress","Unwatched","Watched","Favorites"})
            choice(&Browse::state,state,"Library status","Any status");
        std::set<string> sources;
        for(auto &r:b->original)if(!r.badge.empty())sources.insert(r.badge);
        if(sources.size()>1){
            choice(&Browse::source,"","Source","All sources");
            for(auto &id:sources)choice(&Browse::source,id,"Source","All sources");
        }
    }
    void runSearch(string q){
        auto at=q.find_first_not_of(" \t\n\r");
        if(at==string::npos)return;
        q=q.substr(at,q.find_last_not_of(" \t\n\r")-at+1);
        // Queries are session-only. Never write arbitrary keyboard input to disk.
        recentQueries.erase(std::remove_if(recentQueries.begin(),recentQueries.end(),[&](const string& v){
            return v.size()==q.size() && matchAt(v,q)==0;
        }),recentQueries.end());
        recentQueries.insert(recentQueries.begin(),q);
        if(recentQueries.size()>20)recentQueries.resize(20);
        show("Search","Results for "+q);page.gallery=true;page.browse=std::make_shared<Browse>();
        page.browse->query=q;
        for(int i=0;i<recent_file_count;i++){
            string title=recent_files[i].title,path=recent_files[i].path;
            double start=recent_files[i].last_pos;
            if(matchAt(title,q)==string::npos)continue;
            add(title,start>0?"Continue watching":"Recent",pleazyng::origin(path.c_str()),[this,title,path,start]{
                if(path.compare(0,6,"evo://"))play(path,title);
                else ProviderHostScreen::launchRecent(path.c_str(),title.c_str(),start);
            },{},nullptr,"Recent");
        }
        collectLocal();
        for(auto &entry:localChoices)if(matchAt(entry.title,q)!=string::npos){
            add(entry.title,entry.started?"Continue":entry.reason,entry.source,
                [this,ref=entry.ref,title=entry.title]{localOpen(ref,title);},{},nullptr,
                entry.category=="Listen"?"Audio":entry.category=="Watch"?"Videos":"Reading");
        }
        for(auto &pick:picks)if(matchAt(pick.title,q)!=string::npos && localPickPath(pick.ref).empty())
            add(pick.title,pickSource(pick),"Saved picks",[this,pick]{openPick(pick);},{},nullptr,"Saved picks");
        auto servers=connected(true);
        if(servers.empty()){
            page.hint="Local results only. Open Connectors to add a server.";finishBrowse();return;
        }
        loading="Searching connected servers";looking=int(servers.size());busy=true;errors=0;
        for(auto *p:servers)catalog(p,q,"",0);
    }
