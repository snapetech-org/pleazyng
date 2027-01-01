// SPDX-License-Identifier: GPL-3.0-or-later
// Hub members. Device pairing and music connections start in memory. Only
// the explicit Remember action writes to the profile's provider vault.
    bool keepTrakt=false,keepSonic=false,traktDirty=false;
    string traktRefresh,traktScope;
    long long traktExpiry=0;

    static bool validTraktKey(const string& value,size_t limit=1024){
        return value.size()<=limit && !safeId(value).empty();
    }
    static bool validSonic(const string& base,const string& key){
        return base.size()<=512 && !origin(base).empty() && base.find_first_of("?#")==string::npos &&
            base.find("/../")==string::npos && !key.empty() && key.size()<=256 &&
            key.find_first_of("\r\n")==string::npos;
    }
    bool vaultReady()const{
        return profileStoreReady && profileStore.active() &&
            pleazyng_profile_credentials_is_active(profileStore.activeId().c_str());
    }
    bool rememberService(bool trakt,bool enabled){
        if(!vaultReady())return false;
        const char* name=trakt?"trakt":"opensubsonic";
        if(enabled){
            string bytes;
            if(trakt){
                if(!validTraktKey(traktClient,128) || !validTraktKey(traktAccess) ||
                   (!traktRefresh.empty() && !validTraktKey(traktRefresh)))return false;
                bytes=object({{"client",traktClient},{"access",traktAccess},{"refresh",traktRefresh},
                              {"expiry",std::to_string(traktExpiry)},{"report",traktReporting?"1":"0"}});
            }else{
                if(sonic.user.empty()){
                    if(!validSonic(sonic.root,sonic.apiKey))return false;
                    bytes=object({{"server",sonic.root},{"key",sonic.apiKey}});
                }else{
                    if(!validSonic(sonic.root,sonic.password) || !Party::validText(sonic.user,128))return false;
                    bytes=object({{"server",sonic.root},{"user",sonic.user},{"password",sonic.password}});
                }
            }
            if(bytes.empty() || pleazyng_profile_credentials_write(name,bytes.data(),bytes.size()))return false;
        }else if(pleazyng_profile_credentials_remove(name))return false;
        if(trakt)traktDirty=false;
        (trakt?keepTrakt:keepSonic)=enabled;
        return true;
    }
    void restoreServices(){
        resetVideoTracking();forgetTracking();sonic={};keepSonic=false;restoreShelves();loadAlerts();
        if(!vaultReady())return;
        for(bool trakt:{true,false}){
            const char* name=trakt?"trakt":"opensubsonic";
            char bytes[8193]={};
            if(pleazyng_profile_credentials_read(name,nullptr,nullptr,bytes,sizeof bytes)!=1)continue;
            Json data(cJSON_Parse(bytes),cJSON_Delete);
            if(!cJSON_IsObject(data.get()))continue;
            if(trakt){
                string client=str(data.get(),"client"),access=str(data.get(),"access");
                string refresh=str(data.get(),"refresh"),expiry=str(data.get(),"expiry");
                if(!validTraktKey(client,128) || !validTraktKey(access) ||
                   (!refresh.empty() && !validTraktKey(refresh)) ||
                   expiry.size()>11 || !decimalId(expiry))continue;
                traktClient=client;traktAccess=access;traktRefresh=refresh;
                traktExpiry=std::strtoll(expiry.c_str(),nullptr,10);
                traktScope=serviceScope(client+"\n"+access);keepTrakt=true;
                traktReporting=str(data.get(),"report")=="1";
            }else{
                string base=str(data.get(),"server"),key=str(data.get(),"key");
                if(key.empty()){
                    auto user=str(data.get(),"user"),secret=str(data.get(),"password");
                    if(!Party::validText(user,128) || !validSonic(base,secret))continue;
                    sonic={base,"",serviceScope(base+"\nuser\n"+user),user,secret};
                }else{
                    if(!validSonic(base,key))continue;
                    sonic={base,key,serviceScope(base+"\n"+key)};
                }
                keepSonic=!sonic.owner.empty();
            }
        }
    }
    // Keep the account binding of an open list through token rotation.
    // A fresh device sign-in always gets a new binding.
    bool acceptTrakt(cJSON* data,bool renewed){
        auto access=str(data,"access_token"),refresh=str(data,"refresh_token");
        if(!validTraktKey(access) || (!refresh.empty() && !validTraktKey(refresh)))return false;
        int lifetime=intField(data,"expires_in",0);
        if(lifetime<0)return false;
        long long now=std::time(nullptr);
        long long issued=intField(data,"created_at",0);
        if(issued<=0 || issued>now)issued=now;
        if(lifetime && issued+lifetime<=now)return false;
        if(!renewed){traktScope=serviceScope(traktClient+"\n"+access);traktReporting=false;}
        if(!renewed || !refresh.empty())traktRefresh=refresh;
        traktAccess=access;traktExpiry=lifetime?issued+lifetime:0;
        return true;
    }
    void expiredTrakt(){
        if(keepTrakt && !rememberService(true,false)){
            page.hint="Expired sign-in could not be cleared. Try Disconnect Trakt.";return;
        }
        forgetTracking();watchSources(false);
        page.hint="Trakt sign-in expired. Connect again.";
    }
    void renewTrakt(Action resume){
        if(traktRefresh.empty()){expiredTrakt();return;}
        auto scope=traktScope;
        auto apply=[this,scope,owner=profileStore.activeId(),before=traktAccess](const string& bytes){
            if(scope!=traktScope || scope.empty() || before!=traktAccess || profileStore.activeId()!=owner)return false;
            Json result(cJSON_ParseWithLength(bytes.data(),bytes.size()),cJSON_Delete);
            if(!acceptTrakt(result.get(),true))return false;
            if(keepTrakt && !rememberService(true,true))traktDirty=true;
            return true;
        };
        auto body=object({{"refresh_token",traktRefresh},{"client_id",traktClient},{"grant_type","refresh_token"}});
        request("POST","https://api.trakt.tv/oauth/token",body,"",
            [this,apply,resume=std::move(resume)](const string& data){
                if(!apply(data)){page.hint="Invalid Trakt renewal response. Reconnect Trakt.";return;}
                if(traktDirty){
                    page.hint="Trakt renewed, but could not update saved sign-in. Retry before leaving.";return;
                }
                resume();
            },true,65536,"trakt-api-key: "+traktClient,false,{"trakt-api-version: 2","Accept: application/json"},
            [this,scope](int code){
                if(scope!=traktScope)return;
                if(code==400 || code==401)expiredTrakt();
                else page.hint="Trakt renewal unavailable. Try again.";
            },apply);
    }
