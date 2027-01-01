// SPDX-License-Identifier: GPL-3.0-or-later
// Included in Hub. Provider callbacks run on the UI thread. Cancel the
// provider request before the screen can be reused or placed in history.
    struct Pairing {
        const evo_provider_t *provider=nullptr;
        string code,notice;
        bool waiting=false,newCode=false;
        std::shared_ptr<const plztv::LinkView::Qr> qr;
        using Clock=std::chrono::steady_clock;
        Clock::time_point next{},expires{},timeout{};
    } pairing;
    static std::shared_ptr<const plztv::LinkView::Qr> plexQr(const string& code){
        const string client=pleazyng_plex_pin_client();
        if(client.empty() || code.size()!=4)return {};
        string url="https://app.plex.tv/auth#?clientID="+encode(client)+"&code="+encode(code)+
                   "&context%5Bdevice%5D%5Bproduct%5D=Pleazyng";
        return loginQr(url,10);
    }
    static std::shared_ptr<const plztv::LinkView::Qr> loginQr(const string& url,int maxVersion=25){
        uint8_t temp[qrcodegen_BUFFER_LEN_FOR_VERSION(25)],bits[qrcodegen_BUFFER_LEN_FOR_VERSION(25)];
        if(!qrcodegen_encodeText(url.c_str(),temp,bits,qrcodegen_Ecc_LOW,
                                 qrcodegen_VERSION_MIN,maxVersion,qrcodegen_Mask_AUTO,false))return {};
        auto qr=std::make_shared<plztv::LinkView::Qr>();
        qr->size=qrcodegen_getSize(bits);
        for(int y=0;y<qr->size;y++)for(int x=0;x<qr->size;){
            if(!qrcodegen_getModule(bits,x,y)){++x;continue;}
            int first=x++;
            while(x<qr->size && qrcodegen_getModule(bits,x,y))++x;
            qr->runs.push_back({first,y,x-first});
        }
        return qr;
    }
    bool linkView(plztv::LinkView& v)const{
        v={};
        auto *p=pairing.provider;
        if(visible && page.destination && !page.rows.empty() && !overlay && !reading && !mosaic.active){
            v.external=true;v.service=page.title;v.qr=page.destination;
            v.instructions=page.hint;v.code=page.rows.front().detail;return true;
        }
        if(visible && page.plexServers && !overlay && !reading && !mosaic.active){
            v.selecting=true;v.finding=busy;v.selected=page.pos;
            std::time_t now=std::time(nullptr);std::tm local{};
            if(appearance.clock && localtime_r(&now,&local))v.clock=plztv::formatClock(local,appearance.clockFormat);
            if(!busy){
                v.notice=page.hint;
                for(auto& row:page.rows)v.servers.push_back({row.label,row.detail,row.kind=="Action"});
            }
            return true;
        }
        if(visible && shelfPair.active() && shelfPair.screen==generation){
            v.service=shelfName(shelfPair.kind);v.qr=shelfPair.qr;v.code=shelfPair.display;
            v.instructions=page.hint;
            v.seconds=std::max(0,int(std::chrono::ceil<std::chrono::seconds>(shelfPair.expires-HomeClock::now()).count()));
            return true;
        }
        if(busy || !visible)return false;
        if(companionShowing()){
            v.companion=true;v.code=companionCode;v.service="Companion remote";
            v.instructions="Choose Pleazyng PS5 on your device or connect to "+companion.address();
            v.notice="Enter this code only on devices you trust. Press Circle to hide it.";
            return true;
        }
        v.mode=page.plexLink;
        if(v.mode==plztv::LinkView::Mode::Active && (!p || !sensitive))return false;
        v.plex=!p || string(p->id)=="plex";
        v.quick=p && string(p->id)=="jellyfin";
        if(v.plex || v.quick){
            std::time_t now=std::time(nullptr);
            std::tm local{};
            if(appearance.clock && localtime_r(&now,&local))v.clock=plztv::formatClock(local,appearance.clockFormat);
            if(!p){
                v.notice=page.hint;v.newCode=page.pos==0;v.address=page.pos==1 && page.rows.size()==3;
                if(page.plexRetry!=Pairing::Clock::time_point{})
                    v.seconds=std::max(0,int(std::chrono::ceil<std::chrono::seconds>(page.plexRetry-Pairing::Clock::now()).count()));
                return true;
            }
            v.newCode=pairing.newCode || (v.quick && !p->sign_in);
            if(v.quick && p->get_source){
                // Show the server authority alone. Do not render login
                // information, access tokens, query strings or path data.
                const char* source=p->get_source();
                string host=source?source:"";
                auto start=host.find("://");
                if(start!=string::npos)host.erase(0,start+3);
                host=host.substr(0,host.find_first_of("/?#"));
                if(host.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.:[]")==string::npos)
                    v.server=host;
            }
        }
        v.service=p->name;v.instructions=page.hint;v.code=pairing.code;
        v.password=p->sign_in!=nullptr;v.notice=pairing.notice;
        if(!v.code.empty()){
            auto left=pairing.expires-Pairing::Clock::now();
            v.seconds=int(std::chrono::ceil<std::chrono::seconds>(left).count());
            if(v.seconds<=0){
                v.code.clear();v.instructions="Code expired";v.notice="Press Triangle for a new code";
                v.mode=plztv::LinkView::Mode::Expired;v.newCode=true;
            }else v.qr=pairing.qr;
        }
        return true;
    }
    // The provider ABI has an opaque callback argument and can discard a
    // callback on cancel. Issue one non-reusable ticket per operation. Only
    // the UI thread issues, consumes or revokes these tickets.
    struct PairTicket { Hub* owner;unsigned epoch;string profile; };
    inline static std::map<uintptr_t,PairTicket> pendingPairs;
    inline static uintptr_t nextPair=0;
    uintptr_t pairTicket=0;
    void* registerPair(){
        pendingPairs.erase(pairTicket);
        do{pairTicket=++nextPair;}while(!pairTicket || pendingPairs.count(pairTicket));
        pendingPairs.emplace(pairTicket,PairTicket{this,generation,profileStore.activeId()});
        return reinterpret_cast<void*>(pairTicket);
    }
    static Hub* takePair(void* ptr){
        auto token=reinterpret_cast<uintptr_t>(ptr);
        auto it=pendingPairs.find(token);
        if(it==pendingPairs.end())return nullptr;
        auto record=std::move(it->second);pendingPairs.erase(it);
        auto* owner=record.owner;
        if(owner->pairTicket!=token)return nullptr;
        owner->pairTicket=0;
        if(!owner->visible || owner->generation!=record.epoch || owner->profileStore.activeId()!=record.profile)return nullptr;
        return owner;
    }
    void cancelPairing(){
        pendingPairs.erase(pairTicket);pairTicket=0;
        auto p=pairing.provider;
        pairing={};
        if(p && p->qc_cancel)p->qc_cancel();
    }
    void connectionDone(const evo_provider_t *p){
        cancelPairing();sensitive=false;busy=false;loading="Connecting";
        evo_provider_set_enabled(p->id,1);
        // Rebuild the shelves and drawer with the newly linked account.
        beginFeed();
        if(firstRun){firstRun=false;save();}
        if(p->list_catalog && (p->caps&EVO_PROVIDER_CAP_CATALOG)){
            // Drop the completed PIN form. Back returns to the screen that
            // initiated the connection instead of resuming a spent code.
            if(!history.empty()){page=std::move(history.back());history.pop_back();}
            else page=destinations;
            if(page.route==Route::Setup){
                history.clear();page=destinations;section=tabIndex("discover");openHome();
            }
            openConnectedCatalog(p);return;
        }
        connectors(false);
        page.hint=string(p->name)+" connected. Select it to browse.";
        for(size_t i=0;i<page.rows.size();++i)
            if(page.rows[i].label==p->name)page.pos=int(i);
    }
    void connectionError(const evo_provider_t* p,string message,bool expired=false){
        cancelPairing();sensitive=false;busy=false;loading="Connecting";
        show(string("Sign in to ")+p->name,message.empty()?"Could not sign in. Try again.":message,false);
        if(string(p->id)=="plex" && p->qc_start && !p->sign_in)
            page.plexLink=expired?plztv::LinkView::Mode::Expired:plztv::LinkView::Mode::Failed;
        if(p->qc_start)add("Request a new code","Try linking this console again","",[this,p]{startPairing(p,false);});
        // Never retry denials, TLS errors, invalid codes or rate limits.
        // Moving focus or leaving the failure screen also cancels the timer.
        if(page.plexLink==plztv::LinkView::Mode::Failed && (message.rfind("Cannot reach plex.tv.",0)==0 ||
           message.rfind("Cannot connect to plex.tv.",0)==0 || message.rfind("DNS could not find plex.tv.",0)==0))
            page.plexRetry=Pairing::Clock::now()+std::chrono::seconds(8);
        if(page.plexLink==plztv::LinkView::Mode::Failed)
            add("Add a server by address","Connect without a Plex account","",[this,p]{plexAddress(p,false);});
        if(p->sign_in)add("Use password","Enter your server credentials","",[this,p]{passwordLogin(p,false);});
        add("Back","Return to Connectors","",[this]{back();});
    }
    void passwordLogin(const evo_provider_t *p,bool remember=true){
        cancelPairing();sensitive=false;
        show(string("Sign in to ")+p->name,"Use your media server account",remember);
        add("Sign in","Enter username and password","",[this,p]{passwordLogin(p,false);});
        add("Passwordless user","Only for servers allowing an empty password","",[this,p]{
            prompt("Media server username",[this,p](string user){submitLogin(p,user,"");});
        });
        prompt("Media server username",[this,p](string user){
            prompt("Media server password",[this,p,user](string password){submitLogin(p,user,password);},true);
        });
    }
    void submitLogin(const evo_provider_t* p,const string& user,const string& password){
        if(user.size()>63 || user.find_first_of("\r\n")!=string::npos){page.hint="Invalid username";return;}
        busy=true;sensitive=true;loading="Signing in";
        pairing.provider=p;pairing.waiting=true;
        pairing.timeout=Pairing::Clock::now()+std::chrono::seconds(35);
        int rc=p->sign_in(user.c_str(),password.c_str(),[](int ok,const char* msg,void *ptr){
            auto* owner=takePair(ptr);if(!owner)return;
            auto& h=*owner;
            auto p=h.pairing.provider;
            if(!p)return;
            h.loading="Connecting";
            if(ok && p->is_signed_in && p->is_signed_in())h.connectionDone(p);
            else h.connectionError(p,msg?msg:"Sign-in failed");
        },registerPair());
        if(rc)connectionError(p,"Cannot start sign-in. Check the server address.");
    }
    void startPairing(const evo_provider_t *p,bool remember=true){
        cancelPairing();
        show(string("Sign in to ")+p->name,"Requesting a code…",remember);
        sensitive=true;
        pairing.provider=p;pairing.waiting=true;
        pairing.timeout=Pairing::Clock::now()+std::chrono::seconds(35);
        int rc=p->qc_start([](int ok,const char* code,void* ptr){
            auto* owner=takePair(ptr);if(!owner)return;
            auto& h=*owner;
            auto& state=h.pairing;
            auto p=state.provider;
            if(!p)return;
            string id=p->id;
            if(!ok || !code || !*code || (id=="plex" && std::strlen(code)!=4)){
                h.connectionError(p,!ok && code && *code?code:"Pairing unavailable. Check server settings.");
                return;
            }
            if(id=="jellyfin" && (std::strlen(code)>12 || std::strspn(code,"0123456789")!=std::strlen(code))){
                h.connectionError(p,"Quick Connect returned an invalid code.");return;
            }
            state.waiting=false;state.code=code;
            if(id=="plex")state.qr=plexQr(state.code);
            auto now=Pairing::Clock::now();
            state.next=now+std::chrono::seconds(3);
            int seconds=id=="plex"?pleazyng_plex_pin_seconds():id=="addons"?270:540;
            state.expires=now+std::chrono::seconds(std::max(1,seconds));
            h.page.hint=id=="plex"?"On your phone or computer, enter these four characters at plex.tv/link":
                id=="addons"?"Enter this code at link.stremio.com":
                "Open Jellyfin on another device and go to Settings → Quick Connect.";
        },registerPair());
        if(rc)connectionError(p,"The network queue is unavailable. Try again.");
    }
    void pollPairing(){
        if(visible && !busy && page.plexRetry!=Pairing::Clock::time_point{} &&
           page.plexLink==plztv::LinkView::Mode::Failed && page.pos==0 && !page.rows.empty() &&
           Pairing::Clock::now()>=page.plexRetry){
            page.plexRetry={};
            auto retry=page.rows.front().choose;retry();return;
        }
        auto p=pairing.provider;
        if(!p)return;
        auto now=Pairing::Clock::now();
        if(!pairing.code.empty() && now>=pairing.expires){
            connectionError(p,"This code has expired.",true);return;
        }
        if(pairing.waiting){
            if(now>=pairing.timeout)connectionError(p,"The server took too long to respond.");
            return;
        }
        if(now<pairing.next)return;
        pairing.waiting=true;
        pairing.timeout=now+std::chrono::seconds(35);
        int rc=p->qc_poll([](int status,const char* message,void *ptr){
            auto* owner=takePair(ptr);if(!owner)return;
            auto& h=*owner;
            auto p=h.pairing.provider;
            if(!p)return;
            if(status==0){
                h.pairing.waiting=false;
                // Keep the service URL and code visible during a transient failure.
                h.pairing.notice=message && *message?message:"Waiting for approval";
                h.pairing.next=Pairing::Clock::now()+std::chrono::seconds(
                    message && std::strstr(message,"busy")?15:3);
                return;
            }
            if(status>0 && p->is_signed_in && p->is_signed_in())h.connectionDone(p);
            else h.connectionError(p,message?message:"Pairing failed.");
        },registerPair());
        if(rc)connectionError(p,"Cannot check approval. Request a new code.");
    }
    void openConnectedCatalog(const evo_provider_t* p){
        string id=p->id;
        if((id=="plex" || id=="jellyfin" || id=="emby") && p->list_catalog &&
           (p->caps&EVO_PROVIDER_CAP_CATALOG)){
            singleCatalog(p->name?p->name:id,id,"","",0,{},id=="plex");
        }else openSource(p->id);
    }
    void verifyPlexAddress(const evo_provider_t* p,string base,string key){
        if(!plz_pms_address(base.c_str()) || !plz_pms_secret(key.c_str())){
            page.hint="Check your server address and token.";return;
        }
        const auto profile=profileStore.activeId();
        string auth=key.empty()?"":"X-Plex-Token: "+key;
        // Confirm both the stable media identity and permission to list
        // libraries before writing the profile. Back invalidates both calls.
        fetch(base+"/?format=json","",auth,[this,p,base,key,auth,profile](const string& data){
            if(profileStore.activeId()!=profile)return;
            Json root(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
            auto id=safeId(str(prop(root.get(),"MediaContainer"),"machineIdentifier"));
            if(id.empty() || id.size()>120){page.hint="This address did not identify a Plex Media Server.";return;}
            fetch(base+"/library/sections?format=json","",auth,[this,p,base,key,id,profile](const string& data){
                if(profileStore.activeId()!=profile)return;
                Json root(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
                auto container=prop(root.get(),"MediaContainer");
                if(!cJSON_IsArray(prop(container,"Directory")) &&
                   !(cJSON_IsNumber(prop(container,"size")) && prop(container,"size")->valuedouble==0)){
                    page.hint="Could not read libraries. Check server access.";return;
                }
                if(pleazyng_plex_save_address(base.c_str(),id.c_str(),key.c_str())){
                    page.hint="Could not save this server. Check the active Plex connection.";return;
                }
                connectionDone(p);
            },true,4u<<20,"Accept: application/json");
        },true,1u<<20,"Accept: application/json");
    }
    void plexAddress(const evo_provider_t* p,bool remember=true){
        show("Plex server by address","Connect directly to Plex Media Server over HTTPS",remember);
        add("Server address","Enter the HTTPS address and port","",[this,p]{
            prompt("Plex server HTTPS address",[this,p](string base){
                if(!base.empty() && base.back()=='/')base.pop_back();
                if(!plz_pms_address(base.c_str())){page.hint="Enter an HTTPS hostname and optional port.";return;}
                show("Plex server by address",base,false);
                add("Connect without a token","For a server that allows this device","",[this,p,base]{
                    verifyPlexAddress(p,base,"");
                });
                add("Enter access token","Use a token for this server only","",[this,p,base]{
                    prompt("Plex server access token",[this,p,base](string key){
                        if(!key.empty())verifyPlexAddress(p,base,key);
                    },true);
                });
                add("Change address",base,"",[this,p]{plexAddress(p,false);});
            });
        });
    }
    void chooseConnector(const evo_provider_t *p){
        string id=p->id;
        if(p->is_signed_in && p->is_signed_in()){openConnectedCatalog(p);return;}
        if((id=="emby" || id=="jellyfin") && !p->is_configured()){
            prompt("Server address including any base path",[this,p](string address){
                if(address.find_first_of("\r\n?#@")!=string::npos || !p->set_source || p->set_source(address.c_str())!=0){
                    page.hint="Invalid address. Enter the server and port.";return;
                }
                chooseConnector(p);
            });
        }else if(p->qc_start && p->qc_poll && p->qc_cancel)startPairing(p);
        else if(p->sign_in && p->qc_cancel)passwordLogin(p);
        else openSource(p->id);
    }
    struct SourceProbe { Hub* owner; unsigned version; string id,name; };
    void sourceProbeResult(string id,string name,bool okay,int count){
        busy=false;loading="Connecting";
        show("Connection test",name+(okay?" responded":" did not respond"),false);
        add(name,okay?"The first catalog page returned "+std::to_string(std::max(0,count))+" entries.":
            "The source could not load a catalog page. Check its address, sign-in and secure connection.",
            okay?"Available":"Unavailable",[]{});
        auto retry=[this,id]{
            if(auto* p=evo_provider_find(id.c_str()))testSourceConnection(p);
        };
        add("Try again","Repeat the read-only catalog check","",retry);
        add("Back","Return to configured sources","",[this]{back();});
    }
    void testSourceConnection(const evo_provider_t* p){
        if(!p || !p->id || !p->name || !p->list_catalog){
            page.hint="This source does not support a catalog check.";return;
        }
        if(p->is_configured && !p->is_configured()){
            page.hint="Configure this source before testing it.";return;
        }
        if(p->needs_sign_in && p->needs_sign_in()){
            chooseConnector(p);return;
        }
        const string id=p->id,name=p->name;
        show("Testing connection","Loading the first catalog page from "+name,
             page.title!="Connection test");
        add(name,"Sending a read-only request","Testing",[]{});
        busy=true;
        auto* probe=new SourceProbe{this,generation,id,name};
        const int rc=p->list_catalog("",0,[](int okay,const evo_provider_item_t*,int count,int,void* arg){
            std::unique_ptr<SourceProbe> request(static_cast<SourceProbe*>(arg));
            auto& h=*request->owner;
            if(!h.visible || h.generation!=request->version)return;
            h.sourceProbeResult(request->id,request->name,okay!=0,count);
        },probe);
        if(rc<0){
            delete probe;
            sourceProbeResult(id,name,false,0);
        }
    }
    void sourceConnections(){
        show("Test source connections","Choose a configured catalog source for a read-only check");
        int available=0;
        for(int i=0;i<evo_provider_count();i++){
            const auto* p=evo_provider_at(i);
            if(!p || !p->id || !p->name || !p->is_configured || !p->is_configured() ||
               !(p->caps&EVO_PROVIDER_CAP_CATALOG) || !p->list_catalog)continue;
            ++available;
            const string id=p->id,name=p->name;
            if(p->needs_sign_in && p->needs_sign_in())
                add(name,"Sign in before checking the catalog","Sign in",[this,p]{chooseConnector(p);});
            else
                add(name,"Read the first catalog page without changing server data","Test",
                    [this,p]{testSourceConnection(p);});
        }
        if(!available)add("No configured catalog sources","Connect or configure a media source first","",[]{});
        add("Back","Return to Connectors","",[this]{back();});
    }
    void connectors(bool remember=true){
        show("Connectors","Choose a service to connect or browse",remember);
        for(string id:{"plex","jellyfin","emby","addons","nuvio","iptv","xtream"}){
            auto p=evo_provider_find(id.c_str());
            if(!p || !p->id || id!=p->id || !p->name || !p->is_configured)continue;
            bool linked=p->is_signed_in && p->is_signed_in();
            string description=id=="plex"?"Get a four-character code for plex.tv/link":
                id=="addons"?"Link Stremio at link.stremio.com":
                id=="jellyfin"?"Quick Connect or password":id=="emby"?"Sign in with your server account":
                id=="xtream"?"Xtream Codes server and account":id=="iptv"?"M3U playlist URL or USB file":"Configure Nuvio or add a manifest";
            add(p->name,linked?"Open your library":description,linked?"Connected":"",[this,p]{chooseConnector(p);});
            if(id=="plex" && !linked)add("Plex server by address","For a server you reach without a Plex account","",
                [this,p]{plexAddress(p);});
        }
        add("Test configured sources","Check a source with a read-only catalog request","",[this]{sourceConnections();});
        add("Manage sources","Edit addresses, discover LAN servers, add manifests or sign out","",[this]{openSource("");});
        add("Remote libraries","Jellyfin, Komga, BookOrbit, OPDS and Audiobookshelf","",[this]{remote();});
        add("Seerr","Connect your request server","",[this]{seerr();});
        add("Games","Sunshine and Steam Remote Play","",[this]{streaming();});
        add("Pleazyng account","Sign in and check lifetime access","",[this]{account();});
    }
