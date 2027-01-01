// SPDX-License-Identifier: GPL-3.0-or-later
// Included in Hub. Keep the link beside each file so a queue worker never
// rewrites the foreground player's pending positions. No URLs or credentials.
    double playbackBookmark(const string& key,double value){
        if(key.empty())return -3;
        string name="pleazyng-mark-"+profileStore.activeId()+"-"+keyFor(key)+".json";
        string path=evo_data_path(name.c_str()),bytes;
        if(value==-2){
            if(!readSettingsBackupFile(path,bytes,128))return -1;
            Json mark(cJSON_Parse(bytes.c_str()),cJSON_Delete);
            auto p=prop(mark.get(),"seconds");
            return cJSON_IsNumber(p) && p->valuedouble>=0 && p->valuedouble<=31536000?p->valuedouble:-1;
        }
        if(value==-1)return !unlink(path.c_str()) || errno==ENOENT?-1:-3;
        if(!(value>=0 && value<=31536000))return -3;
        Json mark(cJSON_CreateObject(),cJSON_Delete);
        cJSON_AddNumberToObject(mark.get(),"seconds",value);
        return writeSettingsBackupFile(path,asJson(mark.get()),128)?value:-3;
    }
    string downloadOwner;
    string downloadsFolder()const{
        auto id=downloadOwner.empty()?profileStore.activeId():downloadOwner;
        return id=="default"?"Downloads":"Downloads-"+id;
    }
    string downloadsRoot()const{return evo_data_path(downloadsFolder().c_str());}
    bool visibleDownload(const string& path)const{
        if(path.find("Downloads")==string::npos)return true;
        string root=evo_data_path("Downloads");
        if(path.rfind(root+"/",0) && path.rfind(root+"-",0))return true;
        return path.rfind(downloadsRoot()+"/",0)==0;
    }
    struct OfflineCopy{
        string path,provider,id,identity;
        size_t size=0;
        long long position=0,duration=0;
        bool pending=false;
        long long baseline=-1;
        bool basePlayed=false;
    };
    static string offlineSidecar(const string& path){
        auto split=path.rfind('/')+1;
        return path.substr(0,split)+".progress-"+keyFor(path.substr(split))+".json";
    }
    static bool offlineId(const string& provider,const string& id){
        if(id.size()>255)return false;
        if(provider=="plex")return (id.rfind("video:@",0)==0 || id.rfind("track:@",0)==0) && !plexScope(id).empty();
        return (provider=="jellyfin" || provider=="emby") && (id.rfind("i:",0)==0 || id.rfind("a:",0)==0) && !safeId(id.substr(2)).empty();
    }
    string offlineIdentity(const string& provider,const string& id)const{
        if(!offlineId(provider,id))return {};
        return ruleIdentity({provider,provider=="plex"?"plz:resume:srv:"+plexScope(id):"v:resume",{},{}});
    }
    bool offlineFile(const string& path,struct stat& st)const{
        string prefix=downloadsRoot()+"/";
        if(path.rfind(prefix,0)!=0 || path.size()<=prefix.size() || path[prefix.size()]=='.' ||
           path.find('/',prefix.size())!=string::npos)return false;
        return !lstat(path.c_str(),&st) && S_ISREG(st.st_mode) && st.st_size>0;
    }
    bool storeOffline(const OfflineCopy& c)const{
        struct stat st{};
        if(!offlineFile(c.path,st) || c.size!=size_t(st.st_size) || !offlineId(c.provider,c.id) || c.identity.size()!=64)return false;
        Json root(cJSON_CreateObject(),cJSON_Delete);
        cJSON_AddStringToObject(root.get(),"file",c.path.substr(c.path.rfind('/')+1).c_str());
        cJSON_AddStringToObject(root.get(),"provider",c.provider.c_str());
        cJSON_AddStringToObject(root.get(),"item",c.id.c_str());
        cJSON_AddStringToObject(root.get(),"owner",c.identity.c_str());
        cJSON_AddNumberToObject(root.get(),"size",c.size);
        cJSON_AddNumberToObject(root.get(),"positionMs",c.position);
        cJSON_AddNumberToObject(root.get(),"durationMs",c.duration);
        if(c.baseline>=0){
            cJSON_AddNumberToObject(root.get(),"serverMs",c.baseline);
            cJSON_AddItemToObject(root.get(),"serverPlayed",cJSON_CreateBool(c.basePlayed));
        }
        cJSON_AddItemToObject(root.get(),"pending",cJSON_CreateBool(c.pending));
        return writeSettingsBackupFile(offlineSidecar(c.path),asJson(root.get()));
    }
    OfflineCopy loadOffline(const string& path)const{
        struct stat st{};string data;
        if(!offlineFile(path,st) || !readSettingsBackupFile(offlineSidecar(path),data))return {};
        Json j(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
        auto *o=j.get();
        auto *size=prop(o,"size"),*pos=prop(o,"positionMs"),*dur=prop(o,"durationMs");
        if(str(o,"file")!=path.substr(path.rfind('/')+1) || !cJSON_IsNumber(size) ||
           size->valuedouble!=st.st_size || !cJSON_IsNumber(pos) || !cJSON_IsNumber(dur) ||
           !(pos->valuedouble>=0 && pos->valuedouble<=dur->valuedouble && dur->valuedouble<=31536000000.))return {};
        OfflineCopy c{path,str(o,"provider"),str(o,"item"),str(o,"owner"),size_t(st.st_size)};
        if(!offlineId(c.provider,c.id) || c.identity.size()!=64 || c.identity.find_first_not_of("0123456789abcdef")!=string::npos)return {};
        c.position=static_cast<long long>(pos->valuedouble);c.duration=static_cast<long long>(dur->valuedouble);
        auto *base=prop(o,"serverMs"),*played=prop(o,"serverPlayed");
        if(cJSON_IsNumber(base) && base->valuedouble>=0 && base->valuedouble<=31536000000. && cJSON_IsBool(played)){
            c.baseline=static_cast<long long>(base->valuedouble);
            c.basePlayed=cJSON_IsTrue(played);
        }
        c.pending=cJSON_IsTrue(prop(o,"pending")) && c.duration>0;
        return c;
    }
    struct OfflinePlayback{
        string playing;
        OfflineCopy copy;
        long long written=0;
    } offline;
    void flushOffline(){
        auto &c=offline.copy;
        if(c.path.empty() || !c.duration || c.position==offline.written)return;
        c.pending=true;
        if(storeOffline(c))offline.written=c.position;
        else page.hint="Could not save offline progress. Check available space.";
    }
    template<class Player> void offlineTick(Player *player,bool starting){
        string path;
        if(!starting && player && player->isActive() && player->getSource().provider.empty())
            path=player->getCurrentFilePath();
        if(path!=offline.playing){
            flushOffline();offline={};offline.playing=path;
            if(path.empty())return;
            offline.copy=loadOffline(path);offline.written=offline.copy.position;
        }
        auto &c=offline.copy;
        if(c.path.empty())return;
        double pos=player->getPositionSeconds(),duration=player->getDurationSeconds();
        if(!(duration>0 && duration<=31536000 && pos>0 && pos<=duration+1))return;
        c.duration=static_cast<long long>(duration*1000);
        c.position=std::min(c.duration,static_cast<long long>(pos*1000));
        if(std::abs(c.position-offline.written)>=15000)flushOffline();
    }
    bool sameOffline(const OfflineCopy& c)const{
        auto now=loadOffline(c.path);
        return !(offline.copy.path==c.path && offline.copy.position!=c.position) &&
            now.pending && now.baseline==c.baseline && now.basePlayed==c.basePlayed && now.identity==c.identity && now.id==c.id && now.provider==c.provider &&
            now.size==c.size && now.position==c.position && now.duration==c.duration;
    }
    // Only a known matching snapshot allows an unattended write. Re-read
    // after a conflict decision as a second device may still be playing.
    static bool remoteProgress(cJSON *root,bool plex,const string& key,long long& ms,bool& played){
        auto *node=root;
        if(plex){
            auto *items=prop(prop(root,"MediaContainer"),"Metadata");
            if(!cJSON_IsArray(items) || cJSON_GetArraySize(items)!=1)return false;
            node=items->child;
            if(str(node,"ratingKey")!=key)return false;
        }else{
            if(str(root,"Id")!=key)return false;
            node=prop(root,"UserData");
        }
        auto *position=prop(node,plex?"viewOffset":"PlaybackPositionTicks");
        auto *views=prop(node,plex?"viewCount":"Played");
        if(!plex && (!cJSON_IsNumber(position) || !cJSON_IsBool(views)))return false;
        if(plex && ((position && !cJSON_IsNumber(position)) ||
                    (views && (!cJSON_IsNumber(views) || !(views->valuedouble>=0)))))return false;
        double v=position?position->valuedouble/(plex?1.:10000.):0;
        if(!(v>=0 && v<=31536000000.))return false;
        ms=static_cast<long long>(v);
        played=plex?views && views->valuedouble>0:cJSON_IsTrue(views);
        return true;
    }
    static bool offlineLengthMatches(cJSON *root,bool plex,long long localMs){
        auto *items=plex?prop(prop(root,"MediaContainer"),"Metadata"):nullptr;
        auto *length=prop(plex?cJSON_GetArrayItem(items,0):root,plex?"duration":"RunTimeTicks");
        if(!length || cJSON_IsNull(length))return true;
        return cJSON_IsNumber(length) && length->valuedouble>=0 &&
            pleazyng::compatibleResumeLength(localMs,length->valuedouble/(plex?1.:10000.));
    }
    struct SyncBatch {vector<OfflineCopy> items;size_t index=0,skipped=0;};
    using SyncPtr=std::shared_ptr<SyncBatch>;
    void nextOffline(SyncPtr batch,bool skip=false){
        if(skip)++batch->skipped;
        if(batch->index==batch->items.size()){
            offlineMenu(false);
            page.hint="Synced "+std::to_string(batch->index-batch->skipped)+" of "+
                std::to_string(batch->index)+" updates";
            if(batch->skipped)page.hint+=". Skipped updates remain pending.";
            return;
        }
        auto item=batch->items[batch->index++];
        sendOffline(item,-1,false,false,batch);
    }
    void batchOptions(SyncPtr batch){
        add("Skip for now","Keep this update pending and continue","",[this,batch]{
            back();nextOffline(batch,true);
        });
        add("Stop sync","Keep the remaining updates for later","",[this]{
            back();offlineMenu(false);
        });
    }
    void offlineFailure(const OfflineCopy& c,SyncPtr batch,string reason){
        if(!batch){page.hint=reason;return;}
        show("Playback sync paused",reason);
        if(sameOffline(c)){
            add("Retry",c.path.substr(c.path.rfind('/')+1),c.provider,[this,c,batch]{
                // A failed send can still have reached the server. Always
                // fetch its current progress before deciding to write again.
                back();sendOffline(c,-1,false,false,batch);
            });
        }
        batchOptions(batch);
    }
    void finishOffline(const OfflineCopy& c,bool sent,SyncPtr batch=nullptr,long long accepted=-1,bool played=false){
        if(!sameOffline(c) || ((sent || accepted>=0) && offlineIdentity(c.provider,c.id)!=c.identity)){
            offlineFailure(c,batch,"Progress or account changed. Refresh to review the latest position.");return;
        }
        auto next=c;next.pending=false;
        if(sent || accepted>=0){
            next.baseline=accepted>=0?accepted:c.position;
            next.basePlayed=played;
            if(accepted>=0)next.position=accepted;
        }
        if(!storeOffline(next)){offlineFailure(c,batch,"Could not update the saved progress.");return;}
        if(offline.copy.path==c.path){
            offline.copy=next;offline.written=next.position;
        }
        if(batch){nextOffline(batch);return;}
        offlineMenu(false);
        page.hint=sent?"Playback sent to "+c.provider:
            accepted>=0?"Using server progress":"Kept local playback only";
    }
    void syncConflict(OfflineCopy c,long long remote,bool played,SyncPtr batch){
        auto describe=[](long long ms,bool seen){
            return (seen?string("Watched · "):string{})+playbackClock(ms/1000);
        };
        show("Review playback",c.path.substr(c.path.rfind('/')+1));
        add("Keep server position",describe(remote,played),c.provider,[this,c,remote,played,batch]{
            back();sendOffline(c,remote,played,true,batch);
        });
        add("Use PS5 position",describe(c.position,false),"Replace server progress",[this,c,remote,played,batch]{
            back();sendOffline(c,remote,played,false,batch);
        });
        if(batch)batchOptions(batch);
        else add("Decide later","Leave this update pending","",[this]{back();});
    }
    void sendOffline(OfflineCopy c,long long reviewed=-1,bool wasPlayed=false,bool accept=false,SyncPtr batch=nullptr){
        string host,auth,user;
        bool plex=c.provider=="plex";
        if(!sameOffline(c) || c.identity!=offlineIdentity(c.provider,c.id) ||
           !albumAuth(plex?"plex:"+plexScope(c.id):c.provider,host,auth,user)){
            offlineFailure(c,batch,"Reconnect the original account and refresh before syncing.");return;
        }
        string key=plex?c.id.substr(c.id.rfind(':')+1):c.id.substr(2);
        if(plex && !decimalId(key)){offlineFailure(c,batch,"Invalid library item");return;}
        string path=plex?"/library/metadata/"+key:"/Users/"+encode(user)+"/Items/"+key;
        auto failed=[this,c,batch](int code){
            offlineFailure(c,batch,code>0?"Sync failed (HTTP "+std::to_string(code)+"). Update still pending.":
                "Could not verify sync. Update still pending.");
        };
        if(batch)loading="Syncing "+std::to_string(batch->index)+" of "+std::to_string(batch->items.size());
        request("GET",host+path,"",auth,[this,c,host,auth,key,plex,reviewed,wasPlayed,accept,batch,failed](const string& data){
            if(!sameOffline(c) || c.identity!=offlineIdentity(c.provider,c.id)){
                offlineFailure(c,batch,"Progress or account changed. Refresh before syncing.");return;
            }
            Json j(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
            long long remote=0;bool played=false;
            if(!remoteProgress(j.get(),plex,key,remote,played) || remote>c.duration){
                offlineFailure(c,batch,"Cannot verify the server position. Update still pending.");return;
            }
            if(!offlineLengthMatches(j.get(),plex,c.duration)){
                offlineFailure(c,batch,"The server runtime differs from the download. Update still pending.");return;
            }
            if(reviewed>=0){
                if(remote!=reviewed || played!=wasPlayed){syncConflict(c,remote,played,batch);return;}
                if(accept){finishOffline(c,false,batch,remote,played);return;}
            }else{
                if(remote==c.position){finishOffline(c,false,batch,remote,played);return;}
                if(c.baseline<0 || remote!=c.baseline || played!=c.basePlayed){
                    syncConflict(c,remote,played,batch);return;
                }
            }
            auto done=[this,c,batch,played](const string&){finishOffline(c,true,batch,-1,played);};
            if(plex){
                request("GET",host+"/:/timeline?ratingKey="+key+"&key=/library/metadata/"+key+
                    "&state=stopped&time="+std::to_string(c.position)+"&duration="+std::to_string(c.duration),"",auth,done,true,1u<<20,"",false,{},failed);
            }else{
                string body="{\"ItemId\":\""+key+"\",\"PositionTicks\":"+std::to_string(c.position*10000)+"}";
                request("POST",host+"/Sessions/Playing/Stopped",body,auth,done,true,1u<<20,"Content-Type: application/json",false,{},failed);
            }
            if(!busy && batch)offlineFailure(c,batch,page.hint);
        },true,2u<<20,"Accept: application/json",false,{},failed);
        if(!busy && batch)offlineFailure(c,batch,page.hint);
    }
    void offlineMenu(bool remember=true){
        flushOffline();
        show("Sync playback","Check the server before sending. Review conflicting positions.",remember);
        add("Refresh","Check for unsent positions","",[this]{offlineMenu(false);});
        auto dir=opendir(downloadsRoot().c_str());
        if(!dir)return;
        vector<OfflineCopy> items;
        while(auto *entry=readdir(dir)){
            string name=entry->d_name;
            if(name.empty() || name.front()=='.' || (!audible(extension(name)) && !videoFile(extension(name))))continue;
            auto c=loadOffline(downloadsRoot()+"/"+name);
            if(c.pending)items.push_back(c);
        }
        closedir(dir);
        std::sort(items.begin(),items.end(),[](auto& a,auto& b){return a.path<b.path;});
        if(items.size()>1)add("Sync all","Pause for review if a server position has changed","",[this,items]{
            auto batch=std::make_shared<SyncBatch>();batch->items=items;nextOffline(batch);
        });
        for(auto& c:items){
            string name=c.path.substr(c.path.rfind('/')+1);
            string detail=c.provider+" · "+std::to_string(c.position/1000)+" of "+std::to_string(c.duration/1000)+" seconds";
            add(name,detail,"Pending",[this,c,name,detail]{
                show(name,detail);
                add("Send playback","Check for changes on the server first",c.provider,[this,c]{back();sendOffline(c);});
                add("Keep local only","Dismiss this update without changing your server","",[this,c]{back();finishOffline(c,false);});
            });
        }
        if(items.empty())page.hint="No pending playback updates";
    }
