// SPDX-License-Identifier: GPL-3.0-or-later
// Native adapters for the catalog and acquisition endpoints used by the Dart
// sources. Base addresses, headers and live catalog links never enter history.
    string remoteBase,remoteAuth,remotePages;
    static string origin(const string& url){
        if(url.compare(0,8,"https://") || !web(url))return {};
        return url.substr(0,url.find_first_of("/?#",8));
    }
    static string relative(const string& base,const string& link){
        auto host=origin(base);
        if(host.empty() || link.empty() || link.find('#')!=string::npos || link.find("//")==0)return {};
        auto path=base.substr(0,base.find('?'));
        if(path==host)path+='/';
        string result=link;
        if(link.front()=='/')result=host+link;
        else if(link.front()=='?')result=path+link;
        else if(link.find(':')==string::npos)result=path.substr(0,path.rfind('/')+1)+link;
        return origin(result)==host?result:"";
    }
    static string safeId(const string& id){
        return id.empty() || id=="." || id==".." || id.find_first_not_of(
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-.")!=string::npos?"":id;
    }
    static string keyFor(const string& url){
        // Only a filename discriminator. No content or account permissions
        // depend on this value.
        uint64_t n=14695981039346656037ull;
        for(unsigned char c:url){n^=c;n*=1099511628211ull;}
        char buf[17];std::snprintf(buf,sizeof buf,"%016llx",(unsigned long long)n);return buf;
    }
    static string filename(string title,const string& url,string ext){
        string clean;
        for(unsigned char c:title){
            if(clean.size()>=72 && (c&192)!=128)break;
            if(c>=32 && c!=127 && c!='/' && c!='\\' && c!=':' && c!='?' && c!='#')clean+=char(c);
        }
        if(clean.empty() || clean[0]=='.')clean="Book";
        if(extension(clean)==ext)clean.erase(clean.rfind('.'));
        return clean+" - "+keyFor(url.substr(0,url.find('?')))+"."+ext;
    }
    struct Transfer {
        string path,temp,title,url,ext,auth;
        size_t size=0,pos=0;
        bool openAfter=true;
        FILE* fd=nullptr;
        ~Transfer(){if(fd)std::fclose(fd);if(!temp.empty())std::remove(temp.c_str());}
    };
    void receive(std::shared_ptr<Transfer> file){
        const size_t block=2u<<20;
        bool partial=file->size>block;
        size_t n=partial?std::min(block,file->size-file->pos):file->size;
        string range=partial?"Range: bytes="+std::to_string(file->pos)+"-"+std::to_string(file->pos+n-1):"";
        loading=partial?"Saving "+std::to_string(file->pos*100/file->size)+"%  /  Circle cancels":"Saving to Downloads";
        fetch(file->url,"",file->auth,[this,file,n](const string& data){
            if(data.empty() || (n && data.size()!=n) ||
               std::fwrite(data.data(),1,data.size(),file->fd)!=data.size()){
                page.hint="Download incomplete. Check free space and server range support.";return;
            }
            file->pos+=data.size();
            if(file->pos<file->size){receive(file);return;}
            bool closed=std::fclose(file->fd)==0;file->fd=nullptr;
            struct stat old{};
            if(!closed || (!file->openAfter && !lstat(file->path.c_str(),&old)) || std::rename(file->temp.c_str(),file->path.c_str())){
                page.hint="Unable to finish the download";return;
            }
            file->temp.clear();delivered=Delivery::Saved;page.hint="Saved in Downloads";
            if(!file->openAfter)return;
            if(readable(file->ext))readBook(file->path,file->title);
            else play(file->path,file->title);
        },true,partial?block:64u<<20,range);
    }
    static bool readable(const string& ext){return oneOf(ext,"|epub|cbz|cb7|cbr|txt|pdf|");}
    static bool audible(const string& ext){return oneOf(ext,"|m4b|m4a|mp3|flac|aac|opus|ogg|wav|mka|oga|");}
    void acquire(const string& url,const string& name,const string& ext,size_t size=0){
        if(origin(url).empty() || origin(url)!=origin(remoteBase) || (!audible(ext) && !readable(ext)) ||
           size>8ull*1024*1024*1024){page.hint="Unsupported file or address";return;}
        if(ext=="pdf" && size>PdfDocument::maxFile){page.hint="PDF exceeds 160 MiB";return;}
        startTransfer(url,name,ext,size,remoteAuth,true);
    }
    void startTransfer(const string& url,const string& name,const string& ext,size_t size,const string& auth,bool openAfter){
        if(busy || origin(url).empty() || (!readable(ext) && !audible(ext) && !videoFile(ext)) ||
           size>(1ull<<43)){page.hint="Unsupported download";return;}
        auto file=std::make_shared<Transfer>();
        file->url=url;file->title=name;file->ext=ext;file->auth=auth;file->size=size;
        file->openAfter=openAfter;
        string root=evo_data_path("Downloads");
        mkdir(root.c_str(),0700);
        struct stat st{};
        if(lstat(root.c_str(),&st) || !S_ISDIR(st.st_mode)){page.hint="Downloads unavailable";return;}
        file->path=root+"/"+filename(name,url,ext);
        if(!openAfter && !lstat(file->path.c_str(),&st)){
            if(S_ISREG(st.st_mode) && (!size || uint64_t(st.st_size)==size))delivered=Delivery::Present;
            page.hint="Already saved. Remove this copy in Downloads to download again.";return;
        }
        file->temp=file->path+(transferAllowed?".queue.":".manual.")+std::to_string(std::time(nullptr))+"."+std::to_string(++generation)+".part";
        file->fd=std::fopen(file->temp.c_str(),"wbx");
        if(!file->fd){file->temp.clear();page.hint="Cannot create download";return;}
        receive(file);
    }
    void remote(){
        remoteAuth.clear();remoteBase.clear();
        show("Remote libraries","HTTPS servers. Credentials stay in this session.");
        add("Jellyfin books","Use your signed-in Jellyfin server","",[this]{jellyBooks(0,"");});
        for(string kind:{"Komga","Komga with password","Audiobookshelf","BookOrbit","OPDS","OPDS with token","OPDS with password"}){
            add(kind,kind.find("Komga")==0?"Books, manga and comics":kind=="Audiobookshelf"?"Books, audio and podcast episodes":"Browse a book catalog","",[this,kind]{
                prompt("HTTPS server or catalog URL",[this,kind](string base){
                    if(origin(base).empty() || base.find_first_of("?#")!=string::npos){
                        page.hint="Enter a valid HTTPS address without query parameters";return;
                    }
                    if(kind.find("OPDS")!=0)while(base.back()=='/')base.pop_back();
                    remoteAuth.clear();remoteBase.clear();
                    if(kind=="BookOrbit"){orbitLogin(base);return;}
                    if(kind=="Komga with password" || kind=="OPDS with password"){
                        prompt("Username",[this,kind,base](string user){
                            if(user.find(':')!=string::npos){page.hint="Username cannot contain a colon";return;}
                            prompt("Password",[this,user,kind,base](string pass){
                                string credentials=user+":"+pass;
                                char encoded[1400];
                                if(!av_base64_encode(encoded,sizeof encoded,
                                    reinterpret_cast<const uint8_t*>(credentials.data()),int(credentials.size()))){
                                    page.hint="Login too long";return;
                                }
                                remoteBase=base;remoteAuth=string("Authorization: Basic ")+encoded;
                                if(kind=="Komga with password")komga(0,"");
                                else opds(base);
                            },true);
                        });
                        return;
                    }
                    auto start=[this,kind,base](string key){
                        if(key.find_first_of("\r\n")!=string::npos)return;
                        remoteBase=base;
                        remoteAuth=key.empty()?"":(kind=="Komga"?"X-API-Key: ":"Authorization: Bearer ")+key;
                        if(kind=="Komga")komga(0,"");
                        else if(kind=="Audiobookshelf")audioCatalog("",0);
                        else opds(base);
                    };
                    if(kind=="OPDS")start("");
                    else prompt("Server API key or access token",start,true);
                });
            });
        }
        add("Disconnect","Clear library address and key","",[this]{remoteBase.clear();remoteAuth.clear();back();});
    }
    static string opdsExt(const string& href,const string& mime){
        auto ext=extension(href.substr(0,href.find('?')));
        if(mime=="application/pdf")ext="pdf";
        if(mime=="application/epub+zip")ext="epub";
        if(mime=="application/vnd.comicbook+zip" || mime=="application/x-cbz")ext="cbz";
        if(mime=="application/vnd.comicbook-rar" || mime=="application/x-cbr")ext="cbr";
        if(mime=="application/x-cb7")ext="cb7";
        if(mime=="text/plain")ext="txt";
        return ext;
    }
    void opds(const string& url){
        if(origin(url).empty() || origin(url)!=origin(remoteBase))return;
        fetch(url,"",remoteAuth,[this,url](const string& raw){
            if(raw.find_first_not_of(" \t\r\n")==raw.find('{') && raw.find('{')!=string::npos){
                opdsJson(url,raw);return;
            }
            auto doc=xml(raw);
            auto root=doc?xmlDocGetRootElement(doc.get()):nullptr;
            if(!tag(root,"feed")){page.hint="This address did not return an OPDS Atom catalog";return;}
            show("OPDS","Choose a shelf or download a book");
            string next;
            for(auto entry=root->children; entry;entry=entry->next){
                if(tag(entry,"link") && attr(entry,"rel")=="next")next=relative(url,attr(entry,"href"));
                if(!tag(entry,"entry"))continue;
                string title,author;
                for(auto node=entry->children;node;node=node->next){
                    if(tag(node,"title"))title=takeXml(xmlNodeGetContent(node));
                    if(tag(node,"author"))author=takeXml(xmlNodeGetContent(node));
                }
                if(title.empty())continue;
                for(auto node=entry->children;node;node=node->next){
                    if(!tag(node,"link"))continue;
                    string href=relative(url,attr(node,"href")),mime=attr(node,"type"),rel=attr(node,"rel");
                    if(href.empty())continue;
                    if(mime.find("application/atom+xml")==0 && (rel.empty() || rel=="subsection" || rel=="alternate")){
                        add(title,author,"Shelf",[this,href]{opds(href);});continue;
                    }
                    if(rel.find("/acquisition")==string::npos || rel.find("/buy")!=string::npos || rel.find("/borrow")!=string::npos)continue;
                    auto ext=opdsExt(href,mime);
                    if(!readable(ext) && !audible(ext))continue;
                    auto size=std::strtoull(attr(node,"length").c_str(),nullptr,10);
                    add(title,author,ext,[this,href,title,ext,size]{acquire(href,title,ext,size);});
                }
            }
            if(!next.empty())add("Next page","","",[this,next]{opds(next);});
        });
    }
    // Match KomgaSourceAdapter, preserving the order of crossover read lists.
    void komga(int number,string term,string kind="books",string parent=""){
        bool series=kind=="library" || kind=="collection";
        bool folders=kind=="libraries" || kind=="collections" || kind=="readlists";
        string path=remoteBase+"/api/v1/",data;
        string params="?page="+std::to_string(number)+"&size=50";
        if(folders)path+=kind+(kind=="libraries"?"":params+(term.empty()?"":"&search="+encode(term)));
        else if(kind=="readlist")path+="readlists/"+parent+"/books"+params;
        else{
            path+=series?"series/list":"books/list";
            path+=params+(series?"&sort=metadata.titleSort,asc":"&sort=metadata.numberSort,asc");
            Json query(cJSON_CreateObject(),cJSON_Delete);
            if(!term.empty())cJSON_AddStringToObject(query.get(),"fullTextSearch",term.c_str());
            if(!parent.empty()){
                auto cond=cJSON_CreateObject(),clause=cJSON_CreateObject();
                cJSON_AddStringToObject(clause,"operator","is");
                cJSON_AddStringToObject(clause,"value",parent.c_str());
                cJSON_AddItemToObject(cond,(kind+"Id").c_str(),clause);
                cJSON_AddItemToObject(query.get(),"condition",cond);
            }
            data=asJson(query.get());
        }
        fetch(path,data,remoteAuth,[this,term,number,kind,parent,folders,series](const string& body){
            Json reply(cJSON_ParseWithLength(body.data(),body.size()),cJSON_Delete);
            auto rows=kind=="libraries"?reply.get():prop(reply.get(),"content");
            if(!cJSON_IsArray(rows)){page.hint="Komga did not return a list";return;}
            show("Komga",term.empty()?"Browse "+kind:term);
            if(kind!="readlist" && kind!="libraries"){
                add("Search","Search this section","",[this,kind,parent]{
                    prompt("Search Komga",[this,kind,parent](string query){komga(0,query,kind,parent);});
                });
            }
            if(kind=="books" && number==0 && term.empty()){
                add("Libraries","Browse series by library","",[this]{komga(0,"","libraries");});
                add("Collections","Series grouped by collection","",[this]{komga(0,"","collections");});
                add("Reading lists","Follow the server reading order","",[this]{komga(0,"","readlists");});
            }
            for(auto row=rows->child;row;row=row->next){
                auto id=safeId(str(row,"id")),title=str(prop(row,"metadata"),"title");
                if(title.empty())title=str(row,"name");
                if(id.empty() || title.empty())continue;
                if(folders || series){
                    string next=series?"series":kind=="libraries"?"library":kind=="collections"?"collection":"readlist";
                    add(title,series?"Series":"Open","",[this,id,next]{komga(0,"",next,id);});
                    continue;
                }
                auto count=prop(prop(row,"media"),"pagesCount");
                if(!cJSON_IsNumber(count) || count->valueint<=0 || count->valueint>10000)continue;
                int pages=count->valueint;
                auto progress=prop(row,"readProgress");
                auto pos=prop(progress,"page");
                int resume=cJSON_IsNumber(pos)?std::clamp(pos->valueint,1,pages):1;
                bool done=cJSON_IsTrue(prop(progress,"completed"));
                add(title,std::to_string(pages)+" pages",done?"Finished":resume>1?"Resume":"Read",[this,id,title,pages,resume]{
                    remotePages=remoteBase+"/api/v1/books/"+id+"/pages/";
                    book={};book.path="komga/"+keyFor(remotePages);bookName=title;
                    comic=reading=true;parts.assign(pages,"");auto it=positions.find(book.path);
                    chapter(it==positions.end()?resume-1:it->second.first);
                });
            }
            auto pages=prop(reply.get(),"totalPages");
            if((pages && number+1<pages->valueint) || cJSON_IsFalse(prop(reply.get(),"last")))
                add("Next page","","",[this,number,term,kind,parent]{komga(number+1,term,kind,parent);});
        });
    }
    void serverProgress(){
        if(remotePages.empty())return;
        auto base=remotePages.substr(0,remotePages.size()-7);
        add("Resume from Komga","Check the page saved on the server","",[this,base]{
            fetch(base,"",remoteAuth,[this](const string& data){
                Json state(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
                auto pos=prop(prop(state.get(),"readProgress"),"page");
                if(!cJSON_IsNumber(pos) || pos->valueint<1 || pos->valueint>(int)parts.size()){
                    page.hint="No saved page for this edition";return;
                }
                closeTools();chapter(pos->valueint-1);
            });
        });
        if(picture.empty())return;
        bool last=part+1==(int)parts.size();
        add("Save to Komga",last?"Mark this book finished":"Update your server position",positionName(part,0),[this,base,last]{
            string data="{\"page\":"+std::to_string(part+1)+",\"completed\":"+(last?"true":"false")+"}";
            fetch(base+"/read-progress",data,remoteAuth,[this](const string&){
                page.hint="Saved page "+std::to_string(part+1)+" to Komga";
            },true,1u<<20,"",true);
        });
    }
    void audioCatalog(const string& library,int number){
        string endpoint=remoteBase+"/api/libraries";
        if(!library.empty())endpoint+="/"+library+"/items?limit=50&expanded=1&page="+std::to_string(number);
        fetch(endpoint,"",remoteAuth,[this,library,number](const string& body){
            Json result(cJSON_ParseWithLength(body.data(),body.size()),cJSON_Delete);
            auto rows=prop(result.get(),library.empty()?"libraries":"results");
            if(!cJSON_IsArray(rows)){page.hint="No library list returned";return;}
            show("Audiobookshelf",library.empty()?"Choose a library":"Choose a title");
            for(auto row=rows->child;row;row=row->next){
                string id=safeId(str(row,"id"));
                if(id.empty())continue;
                if(library.empty())add(str(row,"name"),str(row,"mediaType"),"Browse",[this,id]{audioCatalog(id,0);});
                else{
                    auto meta=prop(prop(row,"media"),"metadata");
                    string name=str(meta,"title");
                    add(name,str(meta,"authorName"),"Open",[this,id,name]{audioFiles(id,name);});
                }
            }
            auto total=prop(result.get(),"total");
            if(!library.empty() && total && (number+1)*50<total->valueint)
                add("Next page","","",[this,library,number]{audioCatalog(library,number+1);});
        });
    }
    void audioFiles(string id,string name){
        auto base=remoteBase+"/api/items/"+id;
        fetch(base+"?expanded=1","",remoteAuth,[this,name,base](const string& data){
            Json result(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
            auto media=prop(result.get(),"media");
            show(name,"Select a file to save locally and open");
            auto record=[this,base](cJSON* file,string label){
                auto meta=prop(file,"metadata"),sz=prop(meta,"size"),ino=prop(file,"ino");
                if(!meta || !ino)return;
                auto key=safeId(cJSON_IsString(ino)?str(file,"ino"):asJson(ino));
                auto filename=str(meta,"filename"),ext=extension(filename);
                if(label.empty())label=filename;
                if(key.empty() || (!audible(ext) && !readable(ext)))return;
                auto size=sz && sz->valuedouble>0 && sz->valuedouble<=8589934592.0?size_t(sz->valuedouble):0;
                add(label,filename,ext,[this,base,key,label,ext,size]{acquire(base+"/file/"+key,label,ext,size);});
            };
            auto files=prop(media,"audioFiles"),episodes=prop(media,"episodes");
            for(auto f=files?files->child:nullptr;f;f=f->next)record(f,"");
            for(auto e=episodes?episodes->child:nullptr;e;e=e->next)record(prop(e,"audioFile"),str(e,"title"));
            record(prop(media,"ebookFile"),"");
        });
    }
