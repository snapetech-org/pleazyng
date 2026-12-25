// SPDX-License-Identifier: GPL-3.0-or-later
// Member functions of Hub. Album rows retain local paths or server-relative
// keys. Obtain credentials from the current connector for every request.
    bool photoActive=false,slideshow=false;
    int slideSeconds=5;
    std::chrono::steady_clock::time_point slideAt{};
    static bool photoFile(const string& name){
        return oneOf(extension(name),"|jpg|jpeg|png|bmp|webp|");
    }
    void photoSources(){
        show("Photos and home videos","Select an album. Options starts a slideshow.");
        string path=evo_data_path("Photos");
        mkdir(path.c_str(),0700);
        add("Console","Photos","",[this,path]{localAlbum(path,"Photos");});
        for(int i=0;i<4;++i){
            string usb="/mnt/usb"+std::to_string(i),name="USB "+std::to_string(i);
            add(name,"Browse folders","",[this,usb,name]{localAlbum(usb,name);});
        }
        for(auto *p:connected(false)){
            string id=p->id,name=p->name?p->name:id;
            if(id=="plex" || id=="jellyfin" || id=="emby")
                add(name,"Select a photo or home video library","",[this,id,name]{singleCatalog(name,id,"","",0);});
        }
    }
    void beginAlbum(const string& title,const string& source,const string& base){
        show(title,"Cross opens a photo or video. Options starts a slideshow.");
        page.gallery=true;page.albumSource=source;page.albumBase=base;
    }
    void photoRow(string title,string location){
        if(location.empty())return;
        add(title,"Photo","",[this]{openPhoto(page.pos,false);},std::move(location),nullptr,"Photos");
    }
    void localAlbum(string path,string title){
        struct stat st{};
        if(lstat(path.c_str(),&st) || !S_ISDIR(st.st_mode)){page.hint="Storage unavailable";return;}
        DIR *d=opendir(path.c_str());
        if(!d){page.hint="Cannot open this folder";return;}
        vector<string> dirs,files;
        while(auto *e=readdir(d)){
            string name=e->d_name,file=path+"/"+name;
            if(name.empty() || name[0]=='.' || file.size()>1023 || lstat(file.c_str(),&st))continue;
            if(S_ISDIR(st.st_mode))dirs.push_back(name);
            else if(S_ISREG(st.st_mode) && (photoFile(name) || videoFile(extension(name))))files.push_back(name);
            if(files.size()+dirs.size()>=1500)break;
        }
        closedir(d);
        beginAlbum(title,"local",path);
        std::sort(dirs.begin(),dirs.end(),natural);std::sort(files.begin(),files.end(),natural);
        for(auto &name:dirs)add(name,"Folder","",[this,path,name]{localAlbum(path+"/"+name,name);},{},nullptr,"Albums");
        for(auto &name:files){
            string file=path+"/"+name;
            if(photoFile(name))photoRow(name,file);
            else add(name,"Home video","",[this,file,name]{play(file,name);},{},nullptr,"Videos");
        }
    }
    void openLibrary(string title,string provider,string id,string detail){
        if(provider=="plex" && id.rfind("lib:@",0)==0 && detail=="Photos"){
            auto sep=id.find(':',5);
            if(sep!=string::npos){
                string host=safeId(id.substr(5,sep-5));
                if(!host.empty()){serverAlbum(title,"plex:"+host,id.substr(sep+1),true,0);return;}
            }
        }
        if((provider=="jellyfin" || provider=="emby") &&
           (id.rfind("lib:photos:",0)==0 || id.rfind("lib:homevideos:",0)==0)){
            serverAlbum(title,provider,id.substr(id.rfind(':')+1),true,0);return;
        }
        singleCatalog(title,provider,"",id,0);
    }
    static bool albumAuth(const string& source,string& base,string& credential,string& user){
        char url[512]={},auth[1536]={},uid[80]={};
        if(source.rfind("plex:",0)==0){
            if(!pleazyng_plex_album(source.c_str()+5,url,sizeof url,auth,sizeof auth))return false;
        }else if((source!="jellyfin" && source!="emby") ||
                 !pleazyng_media_server(source=="emby",url,sizeof url,auth,sizeof auth,uid,sizeof uid) ||
                 safeId(uid).empty())return false;
        base=url;credential=auth;user=uid;
        return !origin(base).empty() && !credential.empty() && credential.find_first_of("\r\n")==string::npos;
    }
    static bool decimalId(const string& id){
        return !id.empty() && id.size()<=20 && id.find_first_not_of("0123456789")==string::npos;
    }
    void albumVideo(string title,string provider,string id){
        auto item=std::make_shared<TitleItem>();
        item->title=title;item->provider=provider;item->name=provider;item->id=id;
        add(title,"Home video","",[this,item]{titleScreen(item);},{},item,"Videos");
    }
    void serverAlbum(string title,string source,string parent,bool root,int offset){
        string base,auth,user;
        bool plex=source.rfind("plex:",0)==0;
        if(safeId(parent).empty() || (plex && !decimalId(parent)) || !albumAuth(source,base,auth,user)){
            page.hint="Check the secure server connection and sign in again";return;
        }
        string path=plex?(root?"/library/sections/"+parent+"/all":"/library/metadata/"+parent+"/children")+
                "?X-Plex-Container-Size=100&X-Plex-Container-Start="+std::to_string(offset):
            "/Users/"+user+"/Items?ParentId="+parent+"&SortBy=SortName&Limit=100&StartIndex="+std::to_string(offset);
        fetch(base+path,"",auth,[this,source,parent,title,base,root,offset,plex](const string& data){
            int count=0,total=0;
            auto folder=[&](string name,string id){
                add(name,"Album","",[this,source,name,id]{serverAlbum(name,source,id,false,0);},{},nullptr,"Albums");
            };
            if(plex){
                auto doc=xml(data);
                auto *container=doc?xmlDocGetRootElement(doc.get()):nullptr;
                if(!tag(container,"MediaContainer")){page.hint="Cannot load this photo library";return;}
                beginAlbum(title,source,base);
                auto size=attr(container,"totalSize");
                if(decimalId(size) && size.size()<9)total=std::atoi(size.c_str());
                for(auto *n=container->children;n && count<500;n=n->next){
                    if(n->type!=XML_ELEMENT_NODE)continue;
                    ++count;
                    string id=attr(n,"ratingKey"),name=attr(n,"title");
                    if(!decimalId(id) || name.empty())continue;
                    if(tag(n,"Directory"))folder(name,id);
                    else if(tag(n,"Video"))albumVideo(name,"plex","video:@"+source.substr(5)+":"+id);
                    else if(tag(n,"Photo")){
                        string part;
                        for(auto m=n->children;m && part.empty();m=m->next)if(tag(m,"Media"))
                            for(auto p=m->children;p;p=p->next)if(tag(p,"Part")){
                                auto key=attr(p,"key");
                                if(key.rfind("/library/parts/",0)==0 && key.find("..")==string::npos &&
                                   key.find_first_of("%?#\\")==string::npos && web(base+key)){part=key;break;}
                            }
                        if(!part.empty())photoRow(name,part);
                    }
                }
            }else{
                Json j(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
                auto *rows=prop(j.get(),"Items"),*size=prop(j.get(),"TotalRecordCount");
                if(!cJSON_IsArray(rows)){page.hint="Cannot load this photo library";return;}
                beginAlbum(title,source,base);
                if(cJSON_IsNumber(size))total=size->valueint;
                for(auto *it=rows->child;it && count<500;it=it->next){
                    ++count;
                    string type=str(it,"Type"),name=str(it,"Name"),id=safeId(str(it,"Id"));
                    if(id.empty() || name.empty())continue;
                    if(type=="PhotoAlbum" || cJSON_IsTrue(prop(it,"IsFolder")))folder(name,id);
                    else if(type=="Photo")photoRow(name,"/Items/"+id+"/Images/Primary");
                    else if(type=="Video" || type=="Movie")albumVideo(name,source,"i:"+id);
                }
            }
            if(count && offset<1000000 && offset+count<total)
                add("Next page","More from "+title,"",[this,title,source,parent,root,offset,count]{
                    serverAlbum(title,source,parent,root,offset+count);
                },{},nullptr,"Next page");
        },true,8u<<20,plex?"Accept: application/xml":"Accept: application/json");
    }
    bool albumConnection(string& base,string& auth)const{
        string user;
        return albumAuth(page.albumSource,base,auth,user) && base==page.albumBase;
    }
    void albumPreview(const Row& row,const std::shared_ptr<plztv::Poster>& card){
        if(page.albumSource!="local"){
            string base,auth;
            if(albumConnection(base,auth))artwork(base+row.cover,card,pendingPosters,false,auth);
            return;
        }
        // Bound the gallery's memory independently of the original photo.
        // The viewer always decodes the original again on selection.
        picture.clear();drawPage(readSmall(row.cover,64u<<20));
        if(picture.empty())return;
        int step=std::max(1,(std::max(pw,ph)+511)/512);
        card->width=(pw+step-1)/step;card->height=(ph+step-1)/step;
        card->pixels.reserve(size_t(card->width)*card->height);
        for(int y=0;y<ph;y+=step)for(int x=0;x<pw;x+=step)card->pixels.push_back(picture[size_t(y)*pw+x]);
        card->accent=plztv::accent(card->pixels.data(),card->width,card->height);
        picture.clear();
    }
    void scheduleSlide(){slideAt=std::chrono::steady_clock::now()+std::chrono::seconds(slideSeconds);}
    void openPhoto(int index,bool run){
        if(busy || size_t(index)>=page.rows.size() || page.rows[index].kind!="Photos")return;
        string key=page.rows[index].cover;
        auto present=[this,index,run](const string& bytes){
            picture.clear();drawPage(bytes);
            if(picture.empty()){
                if(photoActive)back();
                page.hint="Cannot decode this photo";return;
            }
            page.pos=index;bookName=page.rows[index].label;
            photoActive=reading=comic=true;illustration=false;slideshow=run;
            zoom=0;panX=panY=.5f;scheduleSlide();
        };
        if(page.albumSource=="local"){present(readSmall(key,64u<<20));return;}
        string base,auth;
        if(!albumConnection(base,auth)){slideshow=false;page.hint="Reconnect to the original photo server";return;}
        slideshow=false;
        fetch(base+key,"",auth,present,true,64u<<20);
    }
    void advancePhoto(int direction,bool run){
        int n=int(page.rows.size());
        for(int i=1;i<=n;i++){
            int next=(page.pos+i*direction+n)%n;
            if(page.rows[next].kind=="Photos"){openPhoto(next,run);return;}
        }
        page.hint="Open an album containing photos first";
    }
    void startSlideshow(){
        if(!page.rows.empty() && page.rows[page.pos].kind=="Photos")openPhoto(page.pos,true);
        else advancePhoto(1,true);
    }
    void updateSlideshow(){
        if(photoActive && slideshow && visible && !busy && std::chrono::steady_clock::now()>=slideAt)
            advancePhoto(1,true);
    }
    void photoInput(uint32_t keys){
        using namespace PadButtons;
        if(keys&Cross){slideshow=!slideshow;zoom=0;scheduleSlide();return;}
        if(keys&Options){slideSeconds=slideSeconds==5?10:slideSeconds==10?15:5;scheduleSlide();return;}
        if(keys&Triangle){slideshow=false;readerInput(keys);return;}
        if(keys&(L1|R1)){advancePhoto(keys&L1?-1:1,slideshow);return;}
        if(zoom){readerInput(keys&(Left|Right|Up|Down));return;}
        if(keys&(Left|Right|Up|Down))advancePhoto(keys&(Left|Up)?-1:1,slideshow);
    }
