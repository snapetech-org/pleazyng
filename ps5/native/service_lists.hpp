// SPDX-License-Identifier: GPL-3.0-or-later
// The console list and each remote list are independent. A Discover ID
// identifies a cloud title, never a playable rating key on a user's server.
    string traktClient,traktAccess;
    bool traktReporting=false;
    void forgetTracking(){
        traktReporting=false;traktAccess.clear();traktClient.clear();traktPair={};traktScope.clear();
        traktExpiry=0;traktRefresh.clear();keepTrakt=traktDirty=false;
    }
    struct TrackingItem {
        string name,id,kind,overview,cover;
        int year=0;
        bool saved=false;
    };
    struct TrackingPage {
        bool trakt=false,more=false;
        string query,kind,filter,scope;
        int number=0,sort=0;
        vector<TrackingItem> items;
    };
    using Tracking=std::shared_ptr<TrackingPage>;
    static string serviceScope(const string& value){
        unsigned char digest[32];
        if(value.empty() || !SHA256(reinterpret_cast<const unsigned char*>(value.data()),value.size(),digest))return {};
        string hex;
        for(auto b:digest){hex+="0123456789abcdef"[b>>4];hex+="0123456789abcdef"[b&15];}
        return hex;
    }
    struct TraktPair {
        string code,display;
        unsigned screen=0;
        int interval=5;
        HomeClock::time_point next,expires;
    } traktPair;
    void traktTick(){
        if(traktPair.code.empty())return;
        if(!visible || generation!=traktPair.screen){traktPair={};return;}
        if(busy || overlay)return;
        auto now=HomeClock::now();
        if(now>=traktPair.expires){
            forgetTracking();back();page.hint="Code expired. Connect again.";return;
        }
        if(now<traktPair.next)return;
        traktPair.next=now+std::chrono::seconds(traktPair.interval);
        string body="{\"code\":\""+traktPair.code+"\",\"client_id\":\""+traktClient+"\"}";
        request("POST","https://api.trakt.tv/oauth/device/token",body,"",[this](const string& data){
            Json j(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
            if(HomeClock::now()>=traktPair.expires || !acceptTrakt(j.get(),false)){
                forgetTracking();back();page.hint="Sign-in expired or invalid. Connect again.";return;
            }
            traktPair={};back();watchSources(false);
        },true,65536,"trakt-api-key: "+traktClient,false,{"trakt-api-version: 2","Accept: application/json"},
        [this](int code){
            if(code==404 || code==410 || code==409 || code==418){
                forgetTracking();back();
                page.hint=code==404 || code==410?"Code expired. Connect again.":"Trakt sign-in declined.";
                return;
            }
            if(code==429)traktPair.interval=std::min(300,traktPair.interval+5);
            traktPair.next=HomeClock::now()+std::chrono::seconds(traktPair.interval);
            page.hint="Enter "+traktPair.display+" at trakt.tv/activate"+
                (code==400?"":"  ·  Waiting to retry");
        });
    }
    void traktConnect(){
        auto start=[this](string client){
            if(client.size()>128 || safeId(client).empty()){page.hint="Check the Trakt client ID.";return;}
            forgetTracking();traktClient=client;
            traktRequest("POST","/oauth/device/code","{\"client_id\":\""+client+"\"}",[this](const string& data){
                Json j(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
                string code=safeId(str(j.get(),"device_code")),display=safeId(str(j.get(),"user_code"));
                int ttl=intField(j.get(),"expires_in"),interval=intField(j.get(),"interval",5);
                if(code.empty() || code.size()>1024 || display.empty() || display.size()>32 ||
                   ttl<=0 || interval<1 || interval>300){page.hint="Could not start Trakt sign-in.";return;}
                show("Connect Trakt","Enter "+display+" at trakt.tv/activate");
                auto now=HomeClock::now();
                traktPair={code,display,generation,interval,now+std::chrono::seconds(interval),
                           now+std::chrono::seconds(std::min(ttl,3600))};
                add("Waiting for approval","Open trakt.tv/activate on your phone",display,[this]{traktTick();});
                add("Cancel","Return without connecting","",[this]{forgetTracking();back();});
            },true);
        };
        if(*plz_trakt_client)start(plz_trakt_client);
        else prompt("Trakt client ID",start);
    }
    void traktRequest(string method,string path,string body,Result done,bool pairingFlow=false,bool renewed=false){
        if(traktClient.empty() || (!pairingFlow && traktAccess.empty())){page.hint="Connect Trakt first";return;}
        if(traktDirty && !rememberService(true,true)){
            page.hint="Could not save renewed Trakt sign-in. Check storage or forget the saved sign-in.";return;
        }
        auto retry=[this,method,path,body,done]{traktRequest(method,path,body,done,false,true);};
        if(!pairingFlow && !renewed && traktExpiry && std::time(nullptr)+30>=traktExpiry){
            renewTrakt(retry);return;
        }
        auto failed=[this,retry,method,pairingFlow,renewed,scope=traktScope](int status){
            if(scope!=traktScope)return;
            if(!pairingFlow && status==401){
                if(renewed || traktRefresh.empty()){expiredTrakt();return;}
                if(method=="GET")renewTrakt(retry);
                else renewTrakt([this]{page.hint="Sign-in renewed. Check the list before retrying.";});
                return;
            }
            page.hint=status>0?"Trakt request failed (HTTP "+std::to_string(status)+")":"Could not connect to Trakt.";
        };
        request(method.c_str(),"https://api.trakt.tv"+path,body,pairingFlow?"":"Authorization: Bearer "+traktAccess,
            [this,scope=traktScope,done=std::move(done)](const string& bytes){
                if(scope==traktScope)done(bytes);
            },true,4u<<20,"trakt-api-key: "+traktClient,false,{"trakt-api-version: 2","Accept: application/json"},failed);
    }
    void watchSources(bool remember=true){
        show("Watchlist sources","Each service keeps its own saved titles.",remember);
        add("On this console","Return to the profile watchlist",std::to_string(watchlist.size()),[this]{back();});
        add("Plex Discover","Watchlist from the linked Plex account","",[this]{loadTracking(false,"",0,true);});
        if(traktAccess.empty())add("Connect Trakt",*plz_trakt_client?"Sign in on your phone. Choose whether to remember it.":"Device sign-in with a Trakt client ID.","",[this]{traktConnect();});
        else{
            add("Trakt","Movies and shows","",[this]{loadTracking(true,"",0,true);});
            add("Real-time scrobbling","Send play, pause and stop events to Trakt",traktReporting?"On":"Off",[this]{
                traktReporting=!traktReporting;
                if(keepTrakt && !rememberService(true,true)){
                    traktReporting=!traktReporting;page.hint="Could not save Trakt settings.";return;
                }
                watchSources(false);
            });
            add(keepTrakt?"Forget saved Trakt sign-in":"Remember Trakt",
                keepTrakt?"Keep the current session until you switch profiles or close the app":"Save this sign-in in the encrypted profile store","",[this]{
                if(!rememberService(true,!keepTrakt)){page.hint="Could not update the saved Trakt sign-in.";return;}
                watchSources(false);
            });
            add("Disconnect Trakt","Remove this profile's sign-in","",[this]{
                if(keepTrakt && !rememberService(true,false)){page.hint="Could not clear the saved Trakt sign-in.";return;}
                forgetTracking();watchSources(false);
            });
        }
        shelfRows();
        for(auto* src:connected(false)){
            string id=src->id;
            if(id=="jellyfin" || id=="emby"){
                string name=string(src->name)+" favorites";
                add(name,"Server favorites","",[this,name,id]{singleCatalog(name,id,"","v:favs",0);});
            }
        }
    }
    bool trackingAuth(bool trakt,string& scope,string& auth,string& device){
        if(trakt){
            if(traktAccess.empty())return false;
            scope=traktScope;
        }else{
            char header[1200]{},client[128]{};
            if(!pleazyng_plex_discover_auth(header,sizeof header,client,sizeof client))return false;
            scope=serviceScope(header);auth=header;device=client;
        }
        return !scope.empty();
    }
    bool trackingCurrent(const Tracking& feed){
        string scope,auth,device;
        if(trackingAuth(feed->trakt,scope,auth,device) && scope==feed->scope)return true;
        page.hint="Account changed. Reopen the service watchlist.";
        return false;
    }
    void traktMembership(Tracking feed,bool remember){
        // Search results do not carry membership. Request the compact, mixed
        // list without pagination or extended metadata, matching by type and
        // Trakt ID, never by a translated title or release year.
        traktRequest("GET","/sync/watchlist","",[this,feed,remember](const string& data){
            if(!trackingCurrent(feed))return;
            Json root(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
            if(!cJSON_IsArray(root.get())){page.hint="Could not verify the Trakt watchlist.";return;}
            std::set<std::pair<string,string>> saved;
            for(auto item=root->child;item;item=item->next){
                auto type=str(item,"type");
                if(type!="movie" && type!="show")continue;
                int id=intField(prop(prop(item,type.c_str()),"ids"),"trakt");
                if(id>0)saved.emplace(type,std::to_string(id));
            }
            for(auto &result:feed->items)result.saved=saved.count({result.kind,result.id})!=0;
            trackingGrid(feed,remember);
        });
    }
    void loadTracking(bool trakt,string query,int number,bool remember,Tracking prior=nullptr){
        if(number<0 || number>=1000 || query.size()>200){page.hint="Use a shorter search.";return;}
        auto feed=std::make_shared<TrackingPage>();
        feed->trakt=trakt;feed->number=number;feed->query=query;
        string auth,device;
        if(!trackingAuth(trakt,feed->scope,auth,device)){page.hint=trakt?"Reconnect Trakt.":"Sign in to Plex in Connectors.";return;}
        if(prior){
            if(feed->scope!=prior->scope){page.hint="Account changed. Reopen the list.";return;}
            feed->sort=prior->sort;feed->filter=prior->filter;feed->kind=prior->kind;
        }
        auto loaded=[this,feed,remember](const string& raw){
            if(!trackingCurrent(feed))return;
            Json j(cJSON_ParseWithLength(raw.data(),raw.size()),cJSON_Delete);
            auto container=prop(j.get(),"MediaContainer");
            auto take=[feed](cJSON* v){
                if(!v || feed->items.size()>=100)return;
                TrackingItem t;
                t.kind=str(v,"type");t.saved=feed->query.empty();
                if(t.kind!="movie" && t.kind!="show")return;
                if(feed->trakt){
                    v=prop(v,t.kind.c_str());
                    int id=intField(prop(v,"ids"),"trakt");
                    if(id>0)t.id=std::to_string(id);
                }else t.id=safeId(str(v,"ratingKey"));
                if(!feed->trakt && intField(v,"watchlistedAt",0)>0)t.saved=true;
                t.name=str(v,"title");t.year=intField(v,"year",0);
                t.overview=str(v,feed->trakt?"overview":"summary");
                if(!feed->trakt){
                    auto thumb=str(v,"thumb");
                    if(thumb.rfind("https://image.tmdb.org/",0)==0 || thumb.rfind("https://metadata-static.plex.tv/",0)==0)
                        t.cover=thumb;
                }
                if(!t.name.empty() && !t.id.empty() && t.id.size()<100)feed->items.push_back(std::move(t));
            };
            if(!feed->trakt && !feed->query.empty()){
                if(!container){page.hint="Plex returned an invalid search response.";return;}
                auto groups=prop(container,"SearchResults");
                for(auto g=groups?groups->child:nullptr;g;g=g->next){
                    auto results=prop(g,"SearchResult");
                    for(auto r=results?results->child:nullptr;r;r=r->next){
                        auto m=prop(r,"Metadata");take(cJSON_IsArray(m)?m->child:m);
                    }
                }
            }else{
                auto rows=feed->trakt?j.get():prop(container,"Metadata");
                if(!cJSON_IsArray(rows) && !(container && intField(container,"size")==0)){
                    page.hint="Could not read the service list.";return;
                }
                for(auto r=rows?rows->child:nullptr;r;r=r->next)take(r);
                int count=cJSON_GetArraySize(rows),total=intField(container,"totalSize");
                feed->more=count>0 && (total>=0?feed->number*25+count<total:count==25);
            }
            if(feed->trakt && !feed->query.empty() && !feed->items.empty())traktMembership(feed,remember);
            else trackingGrid(feed,remember);
        };
        if(trakt){
            string path=query.empty()?"/sync/watchlist?extended=full":"/search/movie,show?query="+encode(query)+"&extended=full";
            traktRequest("GET",path+"&page="+std::to_string(number+1)+"&limit=25","",loaded);
        }else{
            string path=query.empty()?"sections/watchlist/all?X-Plex-Container-Size=25&X-Plex-Container-Start="+std::to_string(number*25):
                "search?query="+encode(query)+"&limit=40&searchTypes=movies,tv&searchProviders=discover&includeMetadata=1&filterPeople=1";
            request("GET","https://discover.provider.plex.tv/library/"+path+"&includeGuids=1","",auth,loaded,true,4u<<20,
                device,false,{"Accept: application/json","X-Plex-Product: Pleazyng","X-Plex-Version: 2"});
        }
    }
    void trackingChange(Tracking feed,TrackingItem item){
        bool addItem=!item.saved;
        string action=addItem?"Add to watchlist":"Remove from watchlist";
        confirmed(action,item.name+"   ·   "+(feed->trakt?"Trakt":"Plex Discover"),[this,feed,item,addItem]{
            string scope,auth,device;
            if(!trackingAuth(feed->trakt,scope,auth,device) || scope!=feed->scope){page.hint="Account changed. Reopen the list.";return;}
            auto done=[this,feed,item,addItem](const string& data){
                if(!trackingCurrent(feed))return;
                if(feed->trakt){
                    Json j(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
                    auto key=item.kind+"s";
                    if(intField(prop(j.get(),addItem?"added":"deleted"),key.c_str())!=1 &&
                       (!addItem || intField(prop(j.get(),"existing"),key.c_str())!=1)){
                        page.hint="Trakt did not confirm the change. Refresh the list.";return;
                    }
                }
                back();
                auto matches=[&item](const auto& v){return v.id==item.id && v.kind==item.kind;};
                auto &rows=feed->items;
                if(feed->query.empty())rows.erase(std::remove_if(rows.begin(),rows.end(),matches),rows.end());
                else for(auto& v:rows)if(matches(v))v.saved=addItem;
                int focus=page.pos;
                trackingGrid(feed,false);
                page.pos=std::clamp(focus,0,std::max(0,int(page.rows.size())-1));
                page.hint=addItem?"Added to the service watchlist":"Removed from the service watchlist";
            };
            if(feed->trakt)traktRequest("POST",addItem?"/sync/watchlist":"/sync/watchlist/remove",
                "{\""+item.kind+"s\":[{\"ids\":{\"trakt\":"+item.id+"}}]}",done);
            else request("PUT",string("https://discover.provider.plex.tv/actions/")+
                (addItem?"addToWatchlist":"removeFromWatchlist")+"?ratingKey="+encode(item.id),"",auth,done,
                true,4u<<20,device,false,{"Accept: application/json","X-Plex-Product: Pleazyng","X-Plex-Version: 2"});
        });
    }
    void trackingGrid(Tracking feed,bool remember){
        string service=feed->trakt?"Trakt":"Plex Discover";
        show(service+(feed->query.empty()?"   ·   Watchlist":"   ·   "+feed->query),"Options for filters and pages",remember);
        page.galleryHelp="Cross  Details     Options  Filter, sort & refresh     Touchpad  Find titles to add     Triangle  List";
        page.find=[this,feed]{prompt("Find movies and shows",[this,feed](string q){
            if(!q.empty())loadTracking(feed->trakt,q,0,false);
        });};
        page.options=[this,feed]{
            show("Watchlist options","Filters and order apply to this page.");
            auto move=[this,feed](int n){back();loadTracking(feed->trakt,feed->query,n,false,feed);};
            if(!feed->query.empty())add("My watchlist","Return to saved titles","",[this,feed]{back();loadTracking(feed->trakt,"",0,false);});
            if(feed->more)add("Next page","","",[feed,move]{move(feed->number+1);});
            if(feed->number)add("Previous page","","",[feed,move]{move(feed->number-1);});
            add("Refresh","Get current membership","",[feed,move]{move(feed->number);});
            add("Find titles to add","Search the service","",[this]{back();auto find=page.find;find();});
            auto refresh=[this,feed]{back();trackingGrid(feed,false);};
            for(string kind:{"","movie","show"})add(kind.empty()?"All titles":kind=="movie"?"Movies":"TV shows","",kind==feed->kind?"Selected":"",
                [feed,refresh,kind]{feed->kind=kind;refresh();});
            for(int i=0;i<3;++i)add(i==0?"Service order":i==1?"Title A–Z":"Newest release","",i==feed->sort?"Selected":"",
                [feed,refresh,i]{feed->sort=i;refresh();});
            add("Filter by title","Search this page",feed->filter,[this,feed,refresh]{
                prompt("Filter by title",[feed,refresh](string q){feed->filter=q;refresh();});
            });
        };
        auto rows=feed->items;
        if(feed->sort)std::stable_sort(rows.begin(),rows.end(),[feed](auto& x,auto& y){
            return feed->sort==1?natural(x.name,y.name):x.year>y.year;
        });
        for(auto& item:rows){
            if(!feed->kind.empty() && feed->kind!=item.kind)continue;
            if(!feed->filter.empty() && matchAt(item.name,feed->filter)==string::npos)continue;
            string context=item.kind=="movie"?"Movie":"TV show";
            if(item.year>0)context+="   ·   "+std::to_string(item.year);
            if(item.saved && !feed->query.empty())context+="   ·   Saved";
            add(item.name,context,service,[this,feed,item,context]{
                show(item.name,context+(item.overview.empty()?"":"   ·   "+item.overview));
                add("Find in libraries","Check connected servers","",[this,item]{submitSearch(item.name,true);});
                add(item.saved?"Remove from watchlist":"Add to watchlist",feed->trakt?"Trakt":"Plex Discover","",
                    [this,feed,item]{trackingChange(feed,item);});
            },item.cover,nullptr,"Service",item.year);
        }
        page.gallery=!page.rows.empty();
        if(!page.gallery)add("Watchlist options","No matches. Refresh or find titles to add.","",page.options);
    }
