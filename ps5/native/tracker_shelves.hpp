// SPDX-License-Identifier: GPL-3.0-or-later
// Profile-scoped reading and viewing lists. Rows retain provider IDs and
// a fingerprint of the active session. HTTP credentials
// stay in the active Hub or in its explicitly enabled provider store.
    enum class Shelf { Simkl, AniList, Mal, Mdb, Hardcover, Count };
    struct ShelfAccount {
        string token,client;
        bool remember=false;
        int user=0;
        string refresh{};
        std::time_t expiry=0;
        bool reporting=false;
    };
    std::array<ShelfAccount,size_t(Shelf::Count)> shelves{};
    static const char* shelfName(Shelf k){
        static constexpr const char* names[]={"Simkl","AniList","MyAnimeList","MDBList","Hardcover"};
        return names[size_t(k)];
    }
    static const char* shelfKey(Shelf k){
        static constexpr const char* keys[]={"simkl","anilist","myanimelist","mdblist","hardcover"};
        return keys[size_t(k)];
    }
    static bool shelfSecret(const string& token){
        return !token.empty() && token.size()<=2048 && token.find_first_not_of(
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.~+/=")==string::npos;
    }
    static bool validShelfAccess(Shelf k,const string& token,const string& client){
        if(!shelfSecret(token))return false;
        if(client.empty())return k!=Shelf::Simkl;
        return (k==Shelf::Simkl || k==Shelf::Mdb || k==Shelf::Mal) && spotifyId(client);
    }
#include "shelf_auth.hpp"
    void restoreShelves(){
        shelfPair={};shelves={};
        if(!vaultReady())return;
        for(size_t i=0;i<shelves.size();++i){
            auto k=Shelf(i);
            char bytes[8193]{};
            if(pleazyng_profile_credentials_read(shelfKey(k),nullptr,nullptr,bytes,sizeof bytes)!=1)continue;
            Json saved(cJSON_Parse(bytes),cJSON_Delete);
            auto token=str(saved.get(),"token"),client=str(saved.get(),"client");
            auto refresh=str(saved.get(),"refresh"),until=str(saved.get(),"expiry");
            if(!validShelfAccess(k,token,client) || (!refresh.empty() && !shelfSecret(refresh)))continue;
            if(until.size()>11 || until.find_first_not_of("0123456789")!=string::npos)continue;
            shelves[i]={token,client,true,0,refresh,std::time_t(std::strtoll(until.c_str(),nullptr,10)),
                        k!=Shelf::Hardcover && str(saved.get(),"report")=="1"};
        }
    }
    bool rememberShelf(Shelf k,bool save){
        auto& a=shelves[size_t(k)];
        if(!vaultReady())return false;
        if(save){
            if(!validShelfAccess(k,a.token,a.client))return false;
            auto data=object({{"token",a.token},{"client",a.client},{"refresh",a.refresh},
                              {"expiry",std::to_string(a.expiry)},{"report",a.reporting?"1":"0"}});
            if(data.empty() || pleazyng_profile_credentials_write(shelfKey(k),data.data(),data.size()))return false;
        }else if(pleazyng_profile_credentials_remove(shelfKey(k)))return false;
        a.remember=save;return true;
    }
    void shelfRows(){
        for(size_t i=0;i<shelves.size();++i){
            auto k=Shelf(i);
            add(shelfName(k),"",shelves[i].token.empty()?"Not connected":"Connected",
                [this,k]{catalogAction([this,k]{shelfMenu(k);});});
        }
    }
    void shelfMenu(Shelf k,bool push=true){
        auto& a=shelves[size_t(k)];
        show(shelfName(k),a.token.empty()?(k==Shelf::Hardcover?"Use a service access token":"Sign in to browse your saved titles"):"Browse your saved titles",push);
        if(a.token.empty()){
            if(k!=Shelf::Hardcover)add("Sign in with a code",k==Shelf::AniList?"Use your own HTTPS relay":"Approve on your phone","",
                [this,k]{connectShelf(k);});
            add("Connect","Use an access token for this session","",[this,k]{
                auto promptToken=[this,k](string client){
                    if(k==Shelf::Simkl && !spotifyId(client)){page.hint="Check the Simkl client ID.";return;}
                    prompt("Service access token",[this,k,client](string token){
                        if(!validShelfAccess(k,token,client)){page.hint="Invalid access token";return;}
                        shelves[size_t(k)]={std::move(token),client};
                        shelfMenu(k,false);loadShelf(k);
                    },true,2048);
                };
                if(k==Shelf::Simkl)prompt("Simkl client ID",promptToken);
                else promptToken("");
            });
        }else{
            add(k==Shelf::Hardcover?"My books":"Watchlist","Search your libraries by title","",[this,k]{loadShelf(k);});
            if(k!=Shelf::Hardcover)add("Search "+string(shelfName(k)),"Find titles to add to your watchlist","",
                [this,k]{promptShelfSearch(k);});
            if(k!=Shelf::Hardcover){
                bool anime=k==Shelf::AniList || k==Shelf::Mal;
                add(anime?"Track progress automatically":"Real-time scrobbling",
                    anime?"Update matched anime after watching 90%":"Send play, pause and stop events to "+string(shelfName(k)),
                    a.reporting?"On":"Off",[this,k]{
                        auto& account=shelves[size_t(k)];account.reporting=!account.reporting;
                        if(account.remember && !rememberShelf(k,true)){
                            account.reporting=!account.reporting;page.hint="Could not save tracking settings.";return;
                        }
                        shelfMenu(k,false);
                    });
            }
            if(vaultReady())add(a.remember?"Forget saved sign-in":"Remember sign-in",
                a.remember?"Keep this session until you switch profiles":"Store in this profile on the console","",[this,k]{
                    if(!rememberShelf(k,!shelves[size_t(k)].remember)){page.hint="Could not update saved sign-in.";return;}
                    shelfMenu(k,false);
                });
        }
        if(!a.token.empty() || a.remember)add("Disconnect","Clear this sign-in","",[this,k]{
            auto& account=shelves[size_t(k)];
            if(account.remember && !rememberShelf(k,false)){page.hint="Could not remove saved sign-in.";return;}
            account={};shelfMenu(k,false);
        });
    }
    struct ShelfItem {
        string title,label;
        int id=0,record=0;
        string ids{}; // built only from validated external identifiers
        bool film=false;
        bool editable()const{return id>0 || !ids.empty();}
    };
    struct ShelfPage {
        vector<ShelfItem> items;
        bool more=false;
        void append(ShelfItem item){
            if(!Party::validText(item.title,512) || item.title.empty())return;
            if(!Party::validText(item.label,100))item.label.clear();
            items.push_back(std::move(item));
        }
    };
    static int shelfId(cJSON* root,const char* key){
        int value=intField(root,key);
        if(value>0)return value;
        auto text=str(root,key);
        if(text.empty() || text.size()>10 || text.find_first_not_of("0123456789")!=string::npos)return 0;
        long long id=std::strtoll(text.c_str(),nullptr,10);
        return id<=INT_MAX?int(id):0;
    }
    static ShelfItem shelfVideo(Shelf k,cJSON* entry,bool film,bool anime=false){
        auto ids=prop(entry,"ids");
        if(!ids)ids=entry;
        ShelfItem item{str(entry,"title"),film?"Movie":anime?"Anime":"Series"};
        item.film=film;
        if(k==Shelf::Simkl){
            if(item.title.empty())item.title=str(entry,"title_en");
            item.id=shelfId(ids,"simkl");
            if(!item.id)item.id=shelfId(ids,"simkl_id");
            if(item.id)item.ids="{\"simkl\":"+std::to_string(item.id)+"}";
        }else{
            string imdb=str(ids,"imdb");
            if(imdb.empty())imdb=str(ids,"imdbid");
            if(imdb.empty())imdb=str(entry,"imdb_id");
            if(imdb.size()>2 && imdb.size()<=16 && !imdb.find("tt") &&
               imdb.find_first_not_of("0123456789",2)==string::npos)item.ids=object({{"imdb",imdb}});
            for(auto type:{"tmdb","tvdb","trakt"}){
                if(!item.ids.empty())break;
                auto id=shelfId(ids,type);
                if(!id)id=shelfId(ids,(string(type)+"id").c_str());
                if(!id && string(type)=="tmdb")id=shelfId(entry,"id");
                if(!id && string(type)=="tvdb")id=shelfId(entry,"tvdb_id");
                if(id)item.ids="{\""+string(type)+"\":"+std::to_string(id)+"}";
            }
        }
        return item;
    }
    static ShelfItem shelfAnime(cJSON* media,int record=0){
        for(auto lang:{"english","romaji","native"}){
            string value=str(prop(media,"title"),lang);
            if(!value.empty())return {value,"Anime",shelfId(media,"id"),record};
        }
        return {};
    }
#include "shelf_edit.hpp"
    static bool decodeShelf(Shelf k,cJSON* root,int offset,ShelfPage& out){
        if(!cJSON_IsObject(root) || prop(root,"error") || cJSON_GetArraySize(prop(root,"errors")))return false;
        auto data=prop(root,"data");
        if(k==Shelf::Simkl || k==Shelf::Mdb){
            int count=0;
            bool found=false;
            for(auto field:{"movies","shows","anime"}){
                auto rows=prop(root,field);
                if(!cJSON_IsArray(rows))continue;
                found=true;
                const bool film=string(field)=="movies";
                for(auto r=rows->child;r;r=r->next){
                    if(k==Shelf::Simkl && count++<offset)continue;
                    if(k==Shelf::Simkl && count>offset+100){out.more=true;return true;}
                    auto entry=k==Shelf::Simkl?prop(r,film?"movie":"show"):r;
                    if(!entry)entry=prop(r,"anime");
                    out.append(shelfVideo(k,entry,film || str(r,"anime_type")=="movie",string(field)=="anime"));
                }
            }
            if(k==Shelf::Mdb){
                auto more=prop(prop(root,"pagination"),"has_more");
                out.more=cJSON_IsBool(more)?cJSON_IsTrue(more):out.items.size()>=100;
            }
            return found;
        }
        if(k==Shelf::AniList){
            auto list=prop(data,"MediaListCollection"),groups=prop(list,"lists");
            if(!cJSON_IsArray(groups))return false;
            for(auto group=groups->child;group;group=group->next){
                auto entries=prop(group,"entries");
                if(cJSON_IsTrue(prop(group,"isCustomList")) || !cJSON_IsArray(entries))continue;
                for(auto e=entries->child;e;e=e->next){
                    out.append(shelfAnime(prop(e,"media"),shelfId(e,"id")));
                }
            }
            out.more=cJSON_IsTrue(prop(list,"hasNextChunk"));return true;
        }
        auto rows=k==Shelf::Mal?data:prop(data,"user_books");
        if(!cJSON_IsArray(rows))return false;
        for(auto r=rows->child;r;r=r->next){
            if(k==Shelf::Mal)out.append({str(prop(r,"node"),"title"),"Anime",shelfId(prop(r,"node"),"id")});
            else out.append({str(prop(r,"book"),"title"),str(prop(r,"user_book_status"),"status"),shelfId(r,"id")});
        }
        out.more=k==Shelf::Mal?!str(prop(root,"paging"),"next").empty():cJSON_GetArraySize(rows)>=100;
        return true;
    }
    void loadShelf(Shelf k,int part=0,bool renewed=false,bool push=true){
        auto& a=shelves[size_t(k)];
        if(!validShelfAccess(k,a.token,a.client) || needsCatalogPin() || part<0 || part>9999){
            page.hint="Reconnect to the service.";return;
        }
        if(!renewed && a.expiry && a.expiry<=std::time(nullptr)+30){refreshShelf(k,part);return;}
        string url,query,extra;
        int offset=100*part;
        auto start=std::to_string(offset),user=std::to_string(a.user);
        if(k==Shelf::Mal){
            url="https://api.myanimelist.net/v2/users/@me/animelist?status=plan_to_watch&sort=list_updated_at&limit=100&offset="+start;
        }else if(k==Shelf::Mdb){
            url="https://api.mdblist.com/watchlist/items?limit=100&offset="+start;
        }else if(k==Shelf::Simkl){
            url="https://api.simkl.com/sync/all-items/all/plantowatch?client_id="+a.client+"&app-name=Pleazyng&app-version=1";
            extra="simkl-api-key: "+a.client;
        }else if(k==Shelf::AniList){
            url="https://graphql.anilist.co";
            query=!a.user?"query { Viewer { id } }":
                "query { MediaListCollection(userId:"+user+",type:ANIME,status:PLANNING,sort:[ADDED_TIME_DESC],chunk:"+
                std::to_string(part+1)+",perChunk:100){hasNextChunk lists{isCustomList entries{id media{id title{english romaji native}}}}} }";
        }else{
            url="https://api.hardcover.app/v1/graphql";
            query=!a.user?"query { me(limit:1){id} }":
                "query { user_books(where:{user_id:{_eq:"+user+"}},order_by:{id:desc},limit:100,offset:"+start+
                "){id book{title} user_book_status{status}} }";
        }
        bool identify=!query.empty() && !a.user;
        if(!query.empty())extra="Content-Type: application/json";
        auto profile=profileStore.activeId(),scope=serviceScope(a.token);
        auto current=[this,k,profile,scope]{return profile==profileStore.activeId() &&
            scope==serviceScope(shelves[size_t(k)].token) && !needsCatalogPin();};
        request(query.empty()?"GET":"POST",url,query.empty()?"":object({{"query",query}}),
            "Authorization: Bearer "+a.token,[this,k,identify,part,offset,current,renewed,push](const string& bytes){
                if(!current())return;
                Json doc(cJSON_ParseWithLength(bytes.data(),bytes.size()),cJSON_Delete);
                auto root=doc.get();
                if(identify){
                    auto data=prop(root,"data");
                    auto who=k==Shelf::AniList?prop(data,"Viewer"):cJSON_GetArrayItem(prop(data,"me"),0);
                    int id=intField(who,"id");
                    if(id<=0 || cJSON_GetArraySize(prop(root,"errors"))){page.hint="Could not identify this account.";return;}
                    shelves[size_t(k)].user=id;loadShelf(k,part,renewed,push);return;
                }
                ShelfPage list;
                if(!decodeShelf(k,root,offset,list)){page.hint="Could not read the service list.";return;}
                show(shelfName(k),list.items.empty()?"No saved titles":"Choose a title",push);
                for(auto& item:list.items){
                    add(item.title,item.label,"",[this,k,item,current,part]{
                        if(!current())return;
                        if(item.editable())shelfItemMenu(k,item,part,current,false);
                        else runSearch(item.title);
                    });
                }
                if(list.more && part<9999)add("Next page","","",[this,k,part,current]{if(current())loadShelf(k,part+1);});
                if(list.items.empty() && !list.more)add("Back","","",[this]{back();});
            },true,4u<<20,extra,false,{},[this,k,current,part,renewed](int status){
                if(!current())return;
                if(status==401){
                    if(!renewed)refreshShelf(k,part);
                    else expireShelf(k);
                }else page.hint=status==429?"Service busy. Try again later.":"Could not load the service list.";
            });
    }
