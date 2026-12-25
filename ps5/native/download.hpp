// SPDX-License-Identifier: GPL-3.0-or-later
// Member functions of Hub. Title pages retain the provider ID. Resolve fresh
// permissions, credentials and URLs only when a user chooses Download.
    static bool videoFile(const string& ext){
        return oneOf(ext,"|mkv|mp4|m4v|webm|mov|avi|mpg|mpeg|m2ts|ts|mts|wmv|ogv|");
    }
    static string episodeFormat(const Episode& e){
        string ext=extension(e.url.substr(0,e.url.find_first_of("?#")));
        if(videoFile(ext) || audible(ext))return ext;
        if(e.mime=="audio/mpeg")return "mp3";
        if(e.mime=="audio/mp4")return "m4a";
        if(e.mime=="audio/ogg")return "ogg";
        if(e.mime=="video/mp4")return "mp4";
        return {};
    }
    static bool canSaveEpisode(const Episode& e){
        return !origin(e.url).empty() && !episodeFormat(e).empty();
    }
    void saveEpisode(const Episode& e){
        // Never attach a library server's credentials to an RSS enclosure.
        startTransfer(e.url,e.title,episodeFormat(e),e.bytes,"",false);
    }
    static bool canDownload(const TitleItem& item){
        if(item.provider=="plex")return item.id.rfind("video:@",0)==0 || item.id.rfind("track:@",0)==0;
        return (item.provider=="jellyfin" || item.provider=="emby") &&
               (item.id.rfind("i:",0)==0 || item.id.rfind("a:",0)==0) &&
               !safeId(item.id.substr(2)).empty();
    }
    void downloadTitle(TitlePtr item){
        if(busy || !item || item->folder || item->live || !canDownload(*item))return;
        if(item->provider=="plex"){downloadPlex(item);return;}
        char base[512]={},auth[1536]={},user[80]={};
        if(!pleazyng_media_server(item->provider=="emby",base,sizeof base,auth,sizeof auth,user,sizeof user) ||
           origin(base).empty() || !*auth || safeId(user).empty()){
            page.hint="Sign in to this media server over HTTPS first";return;
        }
        string id=item->id.substr(2),host=base,credential=auth;
        string metadata=host+"/Users/"+user+"/Items/"+id+"?Fields=MediaSources,Path";
        fetch(metadata,"",credential,[this,id,host,credential,item](const string& data){
            Json j(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
            auto *obj=j.get();
            if(str(obj,"Id")!=id || cJSON_IsFalse(prop(obj,"CanDownload")) || cJSON_IsTrue(prop(obj,"IsFolder"))){
                page.hint="This item is unavailable for download";return;
            }
            auto *sources=prop(obj,"MediaSources");
            auto *first=cJSON_IsArray(sources)?cJSON_GetArrayItem(sources,0):nullptr;
            string ext=extension(str(obj,"Path"));
            if(ext.empty())ext=extension(str(first,"Path"));
            if(ext.empty())ext=extension("."+str(obj,"Container"));
            if(ext.empty())ext=extension("."+str(first,"Container"));
            auto *length=prop(first,"Size");
            if(!cJSON_IsNumber(length))length=prop(obj,"Size");
            if((!videoFile(ext) && !audible(ext)) || !cJSON_IsNumber(length) ||
               !(length->valuedouble>0 && length->valuedouble<=double(1ull<<43)) ||
               double(size_t(length->valuedouble))!=length->valuedouble){
                page.hint="No original media file with a known size";return;
            }
            // Only the server's own download endpoint determines access.
            // Never issue a request to a path or URL from the metadata.
            startTransfer(host+"/Items/"+id+"/Download",item->title,ext,size_t(length->valuedouble),credential,false);
        });
    }
    void downloadPlex(TitlePtr item){
        if(!pleazyng_plex_download(item->id.c_str(),nullptr)){
            page.hint="Check Plex download permission and the secure server connection";return;
        }
        struct Pending {Hub *hub;unsigned generation;TitlePtr item;};
        auto *req=new Pending{this,++generation,item};
        busy=true;loading="Finding the original file";
        if(evo_provider_resolve_chain("plex",item->id.c_str(),
            [](int ok,const evo_stream_choice_t *options,int count,void *user){
                std::unique_ptr<Pending> task(static_cast<Pending*>(user));
                auto &h=*task->hub;
                if(!h.visible || !h.busy || task->generation!=h.generation)return;
                h.busy=false;h.loading="Connecting";
                if(h.transferAllowed && !h.transferAllowed())return;
                const evo_stream_choice_t *best=nullptr;
                PartAccess key;
                if(ok && options)for(int i=0;i<count;i++){
                    auto &c=options[i];
                    auto ext=extension(string(".")+c.container);
                    bool audio=task->item->id.rfind("track:@",0)==0;
                    if(c.fallback || c.needs_resolver || !(audio?audible(ext):videoFile(ext)) || c.width<0 || c.height<0 ||
                       !pleazyng_plex_download(task->item->id.c_str(),c.url))continue;
                    PartAccess candidate;
                    if(!candidate.bind("plex",c.url,c.headers,c.size_bytes,evo_net_http_get_sync))continue;
                    int64_t pixels=int64_t(c.width)*c.height;
                    if(best && (pixels<int64_t(best->width)*best->height ||
                       (pixels==int64_t(best->width)*best->height && c.size_bytes<=best->size_bytes)))continue;
                    best=&c;key=std::move(candidate);
                }
                if(!best){h.page.hint="No downloadable Plex Direct Play file";return;}
                h.startTransfer(string(best->url)+"?download=1",task->item->title,
                    extension(string(".")+best->container),size_t(key.size),key.header,false);
            },req)!=0){
            delete req;busy=false;loading="Connecting";page.hint="Reconnect the Plex server and try again.";
        }
    }
    void removeDownload(string dir,string name){
        if(name.empty() || name[0]=='.' || name.find('/')!=string::npos)return;
        string path=dir+"/"+name;
        confirmed("Remove download","Delete only this console copy of "+name+"?",[this,path,dir,name]{
            struct stat st{};
            if(lstat(path.c_str(),&st) || !S_ISREG(st.st_mode) || std::remove(path.c_str())){
                page.hint="Could not remove this download";return;
            }
            positions.erase(path);recent_forget(path.c_str());
            bookmarks.erase(std::remove_if(bookmarks.begin(),bookmarks.end(),[&](auto &b){
                return b.key==keyFor(path);
            }),bookmarks.end());
            if(dir==evo_data_path("Downloads"))setPick("local:Downloads/"+name,name,false);
            else save();
            folder(dir,false,true,false);page.hint="Removed the saved copy";
        });
    }
