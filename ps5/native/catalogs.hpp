// SPDX-License-Identifier: GPL-3.0-or-later
// Publication sources. Never retain a provider's authentication in a row.
    static size_t fileLength(cJSON *v){
        return cJSON_IsNumber(v) && v->valuedouble>0 && v->valuedouble<=8589934592.0?
            (size_t)v->valuedouble:0;
    }
    static string numericKey(cJSON *row,const char *field){
        auto v=prop(row,field);
        if(!v)return {};
        string id=cJSON_IsString(v)?str(row,field):asJson(v);
        return id.empty() || id.size()>18 || id[0]=='0' || id.find_first_not_of("0123456789")!=string::npos?"":id;
    }
    void orbitLogin(string base){
        prompt("BookOrbit username",[this,base](string name){
            prompt("BookOrbit password",[this,base,name](string pass){
                string body=object({{"username",name},{"password",pass},{"clientKind","native"},{"deviceLabel","Pleazyng PS5"}});
                fetch(base+"/api/v1/auth/login",body,"",[this,base](const string& data){
                    Json j(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
                    string token=str(j.get(),"accessToken");
                    if(token.empty() || token.find_first_of("\r\n")!=string::npos){
                        page.hint="BookOrbit sign-in failed";return;
                    }
                    remoteAuth="Authorization: Bearer "+token;remoteBase=base;orbitList(0,"");
                });
            },true);
        });
    }
    void orbitList(int number,string term){
        Json search(cJSON_CreateObject(),cJSON_Delete);
        cJSON_AddItemToObject(search.get(),"sort",cJSON_Parse("[{\"field\":\"title\",\"dir\":\"asc\"}]"));
        auto pg=cJSON_CreateObject();cJSON_AddItemToObject(search.get(),"pagination",pg);
        cJSON_AddNumberToObject(pg,"page",number);cJSON_AddNumberToObject(pg,"size",100);
        if(!term.empty())cJSON_AddStringToObject(search.get(),"q",term.c_str());
        fetch(remoteBase+"/api/v1/books/query",asJson(search.get()),remoteAuth,[this,number,term](const string& body){
            Json j(cJSON_ParseWithLength(body.data(),body.size()),cJSON_Delete);
            auto *items=prop(j.get(),"items"),*total=prop(j.get(),"total");
            if(!cJSON_IsArray(items)){page.hint="No BookOrbit catalog returned";return;}
            show("BookOrbit",term.empty()?"Select a publication or audiobook":term);
            add("Search","Search BookOrbit","",[this]{prompt("Title or author",[this](string q){orbitList(0,q);});});
            for(auto row=items->child;row;row=row->next){
                auto id=numericKey(row,"id"),name=str(row,"title");
                if(!id.empty())add(name,"Choose a file","",[this,name,id]{orbitFiles(id,name);});
            }
            if(total && (number+1)*100<total->valueint && number<10000)
                add("Next page","","",[this,number,term]{orbitList(number+1,term);});
        });
    }
    void orbitFiles(string id,string title){
        fetch(remoteBase+"/api/v1/books/"+id,"",remoteAuth,[this,id,title](const string& data){
            Json j(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
            auto files=prop(j.get(),"files");
            show(title,"Choose an available book or audio file");
            for(auto row=files?files->child:nullptr;row;row=row->next){
                auto key=numericKey(row,"id"),format=extension("."+str(row,"format")),role=str(row,"role");
                if(key.empty() || (role!="content" && role!="primary"))continue;
                if(format=="kepub")format="epub";
                if(!audible(format) && !readable(format))continue;
                size_t size=fileLength(prop(row,"sizeBytes"));
                auto file=str(row,"filename");
                add(file.empty()?title:file,title,format,[this,id,key,title,format,size]{
                    if(readable(format)){acquire(remoteBase+"/api/v1/books/files/"+key+"/serve",title,format,size);return;}
                    string url=remoteBase+"/api/v1/audiobooks/"+id;
                    fetch(url+"/manifest","",remoteAuth,[this,key,title,format,size,url](const string& body){
                        Json manifest(cJSON_ParseWithLength(body.data(),body.size()),cJSON_Delete);
                        auto assets=prop(manifest.get(),"assets");
                        for(auto a=assets?assets->child:nullptr;a;a=a->next){
                            string handle=safeId(str(a,"assetId"));
                            if(numericKey(a,"fileId")==key && handle.size()==40 && !handle.compare(0,4,"aud_") &&
                               handle.find_first_not_of("0123456789abcdefABCDEF-",4)==string::npos){
                                acquire(url+"/assets/"+handle+"/content",title,format,size);return;
                            }
                        }
                        page.hint="No matching audiobook asset";
                    });
                });
            }
        });
    }
    void jellyBooks(int start,string query){
        char base[512]={},auth[1536]={},user[80]={};
        if(!pleazyng_media_server(0,base,sizeof base,auth,sizeof auth,user,sizeof user) ||
           origin(base).empty() || safeId(user).empty()){
            page.hint="Sign in to Jellyfin over HTTPS in Media servers first";return;
        }
        remoteBase=base;remoteAuth=auth;
        string path=remoteBase+"/Items?UserId="+encode(user)+"&Recursive=true&IncludeItemTypes=Book,AudioBook"
            "&Fields=Path,MediaSources,Container&SortBy=SortName&SortOrder=Ascending&Limit=50&StartIndex="+
            std::to_string(start)+(query.empty()?"":"&SearchTerm="+encode(query));
        fetch(path,"",remoteAuth,[this,start,query](const string& body){
            Json j(cJSON_ParseWithLength(body.data(),body.size()),cJSON_Delete);
            auto *items=prop(j.get(),"Items"),*total=prop(j.get(),"TotalRecordCount");
            if(!cJSON_IsArray(items)){page.hint="Jellyfin returned no publication catalog";return;}
            show("Jellyfin books",query.empty()?"Books and audiobooks":query);
            add("Search","Search Jellyfin publications","",[this]{prompt("Title",[this](string q){jellyBooks(0,q);});});
            for(auto item=items->child;item;item=item->next){
                auto id=safeId(str(item,"Id")),title=str(item,"Name");auto sources=prop(item,"MediaSources");
                auto first=sources?sources->child:nullptr;
                auto ext=extension(str(item,"Path"));
                if(ext.empty())ext=extension("."+str(item,"Container"));
                if(ext.empty())ext=extension("."+str(first,"Container"));
                if(id.empty() || (!readable(ext) && !audible(ext)))continue;
                size_t size=fileLength(prop(first,"Size"));
                add(title,"Save in Downloads",ext,[this,title,ext,id,size]{
                    acquire(remoteBase+"/Items/"+id+"/Download",title,ext,size);
                });
            }
            if(total && start<1000000 && start+50<total->valueint)
                add("Next page","","",[this,start,query]{jellyBooks(start+50,query);});
        });
    }
    static bool relation(cJSON *link,const string& term){
        auto rel=prop(link,"rel");
        if(cJSON_IsString(rel))return str(link,"rel")==term;
        for(auto r=rel?rel->child:nullptr;r;r=r->next)
            if(cJSON_IsString(r) && r->valuestring && r->valuestring==term)return true;
        return false;
    }
    static string opdsTitle(cJSON *row){
        string title=str(row,"title");if(!title.empty())return title;
        auto translations=prop(row,"title");
        for(auto t=translations?translations->child:nullptr;t;t=t->next)
            if(cJSON_IsString(t) && t->valuestring)return t->valuestring;
        return {};
    }
    void opdsItems(const string& url,cJSON *feed){
        auto nav=prop(feed,"navigation");
        for(auto item=nav?nav->child:nullptr;item;item=item->next){
            string label=opdsTitle(item),link=relative(url,str(item,"href"));
            if(!link.empty() && !label.empty())add(label,"Open shelf","",[this,link]{opds(link);});
        }
        auto pubs=prop(feed,"publications");
        for(auto book=pubs?pubs->child:nullptr;book;book=book->next){
            string title=opdsTitle(prop(book,"metadata"));if(title.empty())continue;
            auto links=prop(book,"links");
            for(auto l=links?links->child:nullptr;l;l=l->next){
                string href=relative(url,str(l,"href"));
                if(href.empty() || !(relation(l,"http://opds-spec.org/acquisition") ||
                    relation(l,"http://opds-spec.org/acquisition/open-access")))continue;
                auto ext=opdsExt(href,str(l,"type"));
                if(!readable(ext) && !audible(ext))continue;
                auto n=fileLength(prop(l,"length"));
                add(title,"Save in Downloads",ext,[this,href,title,ext,n]{acquire(href,title,ext,n);});
            }
        }
    }
    void opdsJson(const string& url,const string& raw){
        Json doc(cJSON_ParseWithLength(raw.data(),raw.size()),cJSON_Delete);
        if(!cJSON_IsObject(doc.get())){page.hint="Invalid OPDS 2 feed";return;}
        show("OPDS",opdsTitle(prop(doc.get(),"metadata")));
        opdsItems(url,doc.get());
        auto groups=prop(doc.get(),"groups"),links=prop(doc.get(),"links");
        for(auto g=groups?groups->child:nullptr;g;g=g->next)opdsItems(url,g);
        for(auto l=links?links->child:nullptr;l;l=l->next)if(relation(l,"next")){
            auto next=relative(url,str(l,"href"));
            if(!next.empty())add("Next page","","",[this,next]{opds(next);});
            break;
        }
    }
