// SPDX-License-Identifier: GPL-3.0-or-later
// Provider-backed TV title pages shared by Search and Explore.
    struct TitleTask {Hub *owner;unsigned version;TitlePtr item;int row;bool watched;};
    template<typename Target>
    static bool artwork(const string& url,const std::shared_ptr<Target>& dest,std::shared_ptr<int> pending={},bool plex=false,const string& albumAuth={}){
        if(!web(url) || url.compare(0,8,"https://"))return false;
        struct Pending {
            std::weak_ptr<Target> target;
            std::shared_ptr<int> counter;
            ~Pending(){if(counter)--*counter;}
        };
        auto req=new Pending{dest,pending};
        if(pending)++*pending;
        char auth[1200]{};
        const char *headers[]={"X-Pleazyng-Private: 1",auth};
        bool send=plex && evo_plex_art_auth_header(url.c_str(),auth,sizeof auth) &&
                  !std::strpbrk(auth,"\r\n");
        if(!albumAuth.empty()){
            if(albumAuth.find_first_of("\r\n")!=string::npos){delete req;return false;}
            send=true;headers[1]=albumAuth.c_str();
        }
        int rc=evo_net_request_async_image("GET",url.c_str(),nullptr,headers,send?2:1,
            [](int ok,int status,const char* data,size_t size,void *arg){
                std::unique_ptr<Pending> request(static_cast<Pending*>(arg));
                auto d=request->target.lock();
                if(!d || !ok || status!=200 || !data || size>6u<<20)return;
                auto *bytes=reinterpret_cast<const stbi_uc*>(data);
                int width=0,height=0,channels;
                bool webp=WebPGetInfo(bytes,size,&width,&height);
                if(!webp && !stbi_info_from_memory(bytes,int(size),&width,&height,&channels))return;
                if(width<=0 || height<=0 || uint64_t(width)*height>12000000)return;
                if(webp){
                    d->pixels.resize(size_t(width)*height);
                    if(!WebPDecodeRGBAInto(bytes,size,reinterpret_cast<uint8_t*>(d->pixels.data()),
                                           d->pixels.size()*4,width*4)){d->pixels.clear();return;}
                }else{
                    auto *image=stbi_load_from_memory(bytes,int(size),&width,&height,&channels,4);
                    if(!image)return;
                    d->pixels.resize(size_t(width)*height);
                    std::memcpy(d->pixels.data(),image,d->pixels.size()*4);
                    stbi_image_free(image);
                }
                // Keep the provider's original poster. Only visible cards own
                // image data, and the renderer maps it directly onto the card.
                d->width=width;d->height=height;
                d->accent=plztv::accent(d->pixels.data(),d->width,d->height);
            },req);
        if(rc!=EVO_NET_ASYNC_OK){delete req;return false;}
        return true;
    }
    static string flagTitle(const TitleItem& item,bool watched){
        return watched?(item.played?"Mark unwatched":"Mark watched"):
                        (item.favorite?"Remove favorite":"Add favorite");
    }
    void toggleTitle(const TitlePtr& item,bool watched){
        auto *p=evo_provider_find(item->provider.c_str());
        if(!p || !p->item_action)return;
        auto *req=new TitleTask{this,generation,item,page.pos,watched};
        const char *action=watched?(item->played?"unplayed":"played"):(item->favorite?"unfav":"fav");
        busy=true;loading="Updating "+item->name;
        int rc=p->item_action(item->id.c_str(),action,[](int ok,const char*,void *arg){
            std::unique_ptr<TitleTask> t(static_cast<TitleTask*>(arg));
            auto &h=*t->owner;
            if(!h.visible || t->version!=h.generation)return;
            h.busy=false;h.loading="Connecting";
            if(!ok){h.page.hint="The server declined the change";return;}
            auto &value=t->watched?t->item->played:t->item->favorite;
            value=!value;
            h.page.rows[t->row].label=flagTitle(*t->item,t->watched);
            h.page.hint="Updated on "+t->item->name;
        },req);
        if(rc){delete req;busy=false;loading="Connecting";page.hint="Could not update the server";}
    }
    void titleInfo(const TitlePtr& item){
        auto *p=evo_provider_find(item->provider.c_str());
        if(!p || !p->panel)return;
        auto *req=new TitleTask{this,generation,item,0,false};
        busy=true;loading="Loading details";
        int rc=p->panel(item->id.c_str(),"details",[](int ok,const evo_provider_row_t* rows,int count,void *arg){
            std::unique_ptr<TitleTask> t(static_cast<TitleTask*>(arg));
            auto &h=*t->owner;
            if(!h.visible || h.generation!=t->version)return;
            h.busy=false;h.loading="Connecting";
            if(!ok || !rows || count<1){h.page.hint="No more information on this server";return;}
            h.show("Details and cast",t->item->title);
            for(int i=0;i<count && i<256;i++){
                const auto &r=rows[i];
                string who=r.title,detail=r.detail;
                if(who.empty())continue;
                auto *src=evo_provider_find(t->item->provider.c_str());
                bool actor=string(r.group)=="cast" && src && src->search;
                auto id=t->item->provider;
                h.add(who,detail,actor?"Search":"",[&h,actor,id,who,detail]{
                    if(actor)h.singleCatalog(who,id,who,"",0);
                    else h.page.hint=detail.empty()?who:detail;
                });
            }
        },req);
        if(rc){delete req;busy=false;loading="Connecting";page.hint="Could not load details";}
    }
    static string playbackClock(int64_t seconds){
        auto two=[](int64_t value){return (value<10?"0":"")+std::to_string(value);};
        auto minutes=seconds/60;
        return (minutes>=60?std::to_string(minutes/60)+":"+two(minutes%60):std::to_string(minutes))
            +":"+two(seconds%60);
    }
    void titleScreen(const TitlePtr& item){
        auto *src=evo_provider_find(item->provider.c_str());
        show(item->title,item->name);
        // Keep only the two nearest backdrops in a chain of related titles.
        int retained=0;
        for(auto it=history.rbegin();it!=history.rend();++it)if(it->details && ++retained>1){
            vector<uint32_t>().swap(it->details->pixels);
            it->details->width=it->details->height=0;
        }
        auto view=std::make_shared<plztv::Details>();
        page.details=view;
        view->title=item->title;view->facts=item->facts;
        view->summary=lines(item->summary,false,74);
        bool resumable=!item->folder && !item->live && item->resume>0 &&
                       (item->duration<=0 || item->resume<item->duration);
        if(resumable && item->duration>0)
            view->progress=std::min(1.f,float(item->resume)/item->duration);
        artwork(item->art,view,{},item->provider=="plex");
        if(item->folder){
            add("Browse episodes",item->name,"",[this,item]{singleCatalog(item->title,item->provider,"",item->id,0);});
            autoAction(item->provider,item->id,item->title);
        }else{
            string ref="evo://"+item->provider+"/"+item->id;
            auto launch=[this,ref,item](double start){
                if(!ProviderHostScreen::launchRecent(ref.c_str(),item->title.c_str(),start))
                    page.hint="Unable to play this item. Reconnect the source.";
            };
            if(resumable){
                string caption="Continue from "+playbackClock(item->resume);
                if(item->duration>0)caption+="  ·  "+playbackClock(item->duration-item->resume)+" remaining";
                add("Resume",caption,"",[launch,item]{launch(item->resume);});
            }
            add("Play",item->live?"Tune in live":"Start at the beginning","",[launch]{launch(0);});
            add("Add to Multiview","Watch alongside another source","",[this,ref,item]{
                if(pin(ref,item->title,item))paneMenu();
                else page.hint="Already selected or all four panes are in use.";
            });
        }
        if(!item->folder && !item->live && canDownload(*item))
            add("Download","Save the original file on this console","",[this,item]{downloadTitle(item);});
        musicActions(item);
        partyAction(item);
        pickAction(item);
        if(src && src->item_action && !item->live){
            for(bool watched:{false,true})if(watched || item->provider!="plex")
                add(flagTitle(*item,watched),"Update on "+item->name,"",[this,item,watched]{toggleTitle(item,watched);});
        }
        if(src && src->panel){
            add("Details and cast","Ratings, genres and credits","",[this,item]{titleInfo(item);});
            if(src->list_catalog && (item->id.find("i:")==0 || item->id.find("ser:")==0 || item->provider=="plex"))
                add("More like this","Browse related titles","",[this,item]{
                    singleCatalog("More like "+item->title,item->provider,"","sim:"+item->id,0);
                });
        }
        if(view->summary.size()>5)add("Full synopsis","Read the complete description","",[this,item]{
            show("Synopsis",item->title);
            for(auto &line:lines(item->summary,false,86))add(line,"","",[]{});
        });
    }
