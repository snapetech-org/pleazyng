// SPDX-License-Identifier: GPL-3.0-or-later
// Included in Hub. Provider callbacks run on the UI thread. Cancel the
// provider request before the screen can be reused or placed in history.
    struct Pairing {
        const evo_provider_t *provider=nullptr;
        string code,notice;
        bool waiting=false;
        using Clock=std::chrono::steady_clock;
        Clock::time_point next{},expires{},timeout{};
    } pairing;
    bool linkView(plztv::LinkView& v)const{
        auto *p=pairing.provider;
        if(!p || busy || !visible || !sensitive)return false;
        v.service=p->name;v.instructions=page.hint;v.code=pairing.code;
        v.password=p->sign_in!=nullptr;v.notice=pairing.notice;
        if(!v.code.empty()){
            auto left=pairing.expires-Pairing::Clock::now();
            v.seconds=int(std::chrono::ceil<std::chrono::seconds>(left).count());
            if(v.seconds<=0){v.code.clear();v.instructions="Code expired";v.notice="Press Triangle for a new code";}
        }
        return true;
    }
    void cancelPairing(){
        auto p=pairing.provider;
        pairing={};
        if(p && p->qc_cancel)p->qc_cancel();
    }
    void connectionDone(const evo_provider_t *p){
        cancelPairing();sensitive=false;busy=false;loading="Connecting";
        evo_provider_set_enabled(p->id,1);
        // Rebuild the shelves and drawer with the newly linked account.
        beginFeed();
        connectors(false);
        page.hint=string(p->name)+" connected. Select it to browse.";
        for(size_t i=0;i<page.rows.size();++i)
            if(page.rows[i].label==p->name)page.pos=int(i);
    }
    void connectionError(const evo_provider_t* p,string message){
        cancelPairing();sensitive=false;busy=false;loading="Connecting";
        show(string("Sign in to ")+p->name,message.empty()?"Could not sign in. Try again.":message,false);
        if(p->qc_start)add("Request a new code","Try linking this console again","",[this,p]{startPairing(p,false);});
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
            auto& h=*static_cast<Hub*>(ptr);
            auto p=h.pairing.provider;
            if(!p)return;
            h.loading="Connecting";
            if(ok && p->is_signed_in && p->is_signed_in())h.connectionDone(p);
            else h.connectionError(p,msg?msg:"Sign-in failed");
        },this);
        if(rc)connectionError(p,"Cannot start sign-in. Check the server address.");
    }
    void startPairing(const evo_provider_t *p,bool remember=true){
        cancelPairing();
        show(string("Sign in to ")+p->name,"Requesting a code…",remember);
        sensitive=true;
        pairing.provider=p;pairing.waiting=true;
        pairing.timeout=Pairing::Clock::now()+std::chrono::seconds(35);
        int rc=p->qc_start([](int ok,const char* code,void* ptr){
            auto& h=*static_cast<Hub*>(ptr);
            auto& state=h.pairing;
            auto p=state.provider;
            if(!p)return;
            string id=p->id;
            if(!ok || !code || !*code || (id=="plex" && std::strlen(code)!=4)){
                h.connectionError(p,!ok && code && *code?code:"Pairing unavailable. Check server settings.");
                return;
            }
            state.waiting=false;state.code=code;
            auto now=Pairing::Clock::now();
            state.next=now+std::chrono::seconds(3);
            int seconds=id=="plex"?pleazyng_plex_pin_seconds():id=="addons"?270:540;
            state.expires=now+std::chrono::seconds(std::max(1,seconds));
            h.page.hint=id=="plex"?"On your phone or computer, enter these four characters at plex.tv/link":
                id=="addons"?"Enter this code at link.stremio.com":
                "Open Jellyfin on another device and go to Settings → Quick Connect.";
        },this);
        if(rc)connectionError(p,"The network queue is unavailable. Try again.");
    }
    void pollPairing(){
        auto p=pairing.provider;
        if(!p)return;
        auto now=Pairing::Clock::now();
        if(!pairing.code.empty() && now>=pairing.expires){
            connectionError(p,"This code has expired.");return;
        }
        if(pairing.waiting){
            if(now>=pairing.timeout)connectionError(p,"The server took too long to respond.");
            return;
        }
        if(now<pairing.next)return;
        pairing.waiting=true;
        pairing.timeout=now+std::chrono::seconds(35);
        int rc=p->qc_poll([](int status,const char* message,void *ptr){
            auto &h=*static_cast<Hub*>(ptr);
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
        },this);
        if(rc)connectionError(p,"Cannot check approval. Request a new code.");
    }
    void chooseConnector(const evo_provider_t *p){
        string id=p->id;
        if(p->is_signed_in && p->is_signed_in()){openSource(p->id);return;}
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
        }
        add("Manage sources","Edit addresses, discover LAN servers, add manifests or sign out","",[this]{openSource("");});
        add("Remote libraries","Jellyfin, Komga, BookOrbit, OPDS and Audiobookshelf","",[this]{remote();});
        add("Seerr","Connect your request server","",[this]{seerr();});
        add("Games","Sunshine and Steam Remote Play","",[this]{streaming();});
        add("Pleazyng account","Sign in and check lifetime access","",[this]{account();});
    }
