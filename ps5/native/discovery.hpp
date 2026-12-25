// SPDX-License-Identifier: GPL-3.0-or-later
// Included in Hub. Keep provider IDs opaque until a user chooses playback.
    static TitlePtr toTitle(const evo_provider_item_t& item,const string& provider,const string& name){
        string title=item.title,id=item.id;
        string facts=*item.facts?item.facts:item.subtitle;
        if(*item.rating)facts+="    Rating "+string(item.rating);
        if(*item.cert)facts+="    "+string(item.cert);
        string summary=item.overview;
        if(*item.now_title)summary="Now   "+string(item.now_title)+"\nNext   "+string(item.next_title);
        return std::make_shared<TitleItem>(TitleItem{provider,name,id,title,facts,summary,
            *item.backdrop_url?item.backdrop_url:item.art_url,item.resume_pos_sec,item.duration_sec,
            !!item.played,!!item.favorite,!!item.is_folder,!!item.is_live,!!item.plz_movie,
            item.plz_series,item.plz_year,item.plz_season1-1,item.plz_episode1-1});
    }
    struct Catalog {
        Hub *owner;
        unsigned version;
        string provider,query,parent;
        int page;
    };
    int looking=0,errors=0;
    void catalogDone(bool ok){
        if(!ok)errors++;
        if(--looking==0){
            loading="Connecting";busy=false;
            page.hint=errors?"Some servers were unavailable. Check Media servers.":"Select a result to browse, play or add to Multiview.";
            if(page.browse){page.browse->errors=errors!=0;finishBrowse();}
        }
    }
    void catalog(const evo_provider_t *p,string query,string parent,int number){
        auto *request=new Catalog{this,generation,p->id,query,parent,number};
        auto cb=[](int ok,const evo_provider_item_t *items,int count,int more,void *arg){
            std::unique_ptr<Catalog> c(static_cast<Catalog*>(arg));
            auto &h=*c->owner;
            if(!h.visible || c->version!=h.generation)return;
            string provider=c->provider;
            const auto *src=evo_provider_find(provider.c_str());
            string name=src && src->name?src->name:provider;
            if(ok && items)for(int i=0;i<count && i<500;i++){
                auto &item=items[i];
                if(!*item.id || !*item.title)continue;
                string title=item.title,id=item.id,detail=item.subtitle;
                if(item.is_folder && item.detail!=2){
                    h.add(title,detail,name,[&h,title,provider,id,detail]{h.openLibrary(title,provider,id,detail);},item.art_url,nullptr,resultType(item),item.plz_year);
                    continue;
                }
                auto data=toTitle(item,provider,name);
                h.add(title,detail,name,[&h,data]{h.titleScreen(data);},*item.art_url?item.art_url:item.backdrop_url,data,resultType(item));
            }
            if(ok && more && c->page<1000){
                auto prev=*c;
                h.add("More from "+name,"Next page",name,[&h,prev,name]{
                    h.singleCatalog(name,prev.provider,prev.query,prev.parent,prev.page+1);
                },{},nullptr,"Next page");
            }
            h.catalogDone(ok);
        };
        int rc=-1;
        if(!query.empty() && p->search)rc=p->search(request->query.c_str(),number,cb,request);
        if(query.empty() && p->list_catalog)rc=p->list_catalog(request->parent.c_str(),number,cb,request);
        if(rc<0){delete request;catalogDone(false);}
    }
    void singleCatalog(const string& title,const string& id,string query,string parent,int number){
        auto *p=evo_provider_find(id.c_str());
        if(!p){page.hint="Server is unavailable";return;}
        show(title,"Browsing "+id);page.gallery=true;page.browse=std::make_shared<Browse>();page.browse->query=query;looking=1;errors=0;busy=true;
        if(query.empty()){page.browse->provider=id;page.browse->parent=parent;}
        catalog(p,query,parent,number);
    }
    vector<const evo_provider_t*> connected(bool search){
        vector<const evo_provider_t*> servers;
        for(int i=0;i<evo_provider_count();i++){
            auto *p=evo_provider_at(i);
            if(!p || !p->id || !p->is_configured || !p->is_configured() || (p->needs_sign_in && p->needs_sign_in()))continue;
            if(search?((p->caps&EVO_PROVIDER_CAP_SEARCH) && p->search):
                      ((p->caps&EVO_PROVIDER_CAP_CATALOG) && p->list_catalog))
                servers.push_back(p);
        }
        return servers;
    }
    void explore(){
        show("Explore","Browse connected catalogs or discover titles through Seerr");
        for(auto *p:connected(false)){
            string name=p->name?p->name:p->id,id=p->id;
            add(name,"Browse library","",[this,id,name]{singleCatalog(name,id,"","",0);});
        }
        add("Seerr","Discover, search and request media","",[this]{seerr();});
        add("Media servers","Add or reconnect a server","",[this]{connectors();});
    }
    void search(){
        prompt("Search servers, local libraries and recent items",[this](string q){runSearch(std::move(q));});
    }
    bool rail()const{
        return visible && !busy && !reading && !mosaic.active && history.empty() && page.title=="PLEAZYNG" && !page.rows.empty();
    }
