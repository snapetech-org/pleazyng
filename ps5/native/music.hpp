// SPDX-License-Identifier: GPL-3.0-or-later
// Hub members. Only local audio files and server-bound item references
// survive a restart. Playback always goes through the normal player.
    struct Song {string ref,title,scope;};
    struct Music {
        vector<Song> queue,history;
        std::map<string,vector<Song>> lists;
        size_t index=0;
        string expected;
        bool bound=false,repeat=false,loaded=false,exhausted=false;
        HomeClock::time_point deadline;
    } music;
    static bool isSong(const TitlePtr& item){
        return item && !item->folder && !item->live &&
            ((item->provider=="plex" && item->id.rfind("track:@",0)==0 && !plexScope(item->id).empty()) ||
             ((item->provider=="jellyfin" || item->provider=="emby") && item->id.rfind("a:",0)==0 &&
              !safeId(item->id.substr(2)).empty()));
    }
    static bool musicPath(const string& path,bool exists){
        if(path.empty() || path.size()>=sizeof(recent_files[0].path) || !audible(extension(path)) ||
           path.find_first_of("?#\\\r\n")!=string::npos || path.find("://")!=string::npos)return false;
        string data=evo_data_dir();
        if(data.empty())return false;
        if(data.back()!='/')data+='/';
        size_t pos=0;
        for(string root:{data+"Music/",data+"Audiobooks/",data+"Downloads/",string("/mnt/usb0/"),
                         string("/mnt/usb1/"),string("/mnt/usb2/"),string("/mnt/usb3/")})
            if(path.rfind(root,0)==0){pos=root.size();break;}
        if(!pos)return false;
        for(;;){
            auto slash=path.find('/',pos);
            auto component=path.substr(pos,slash-pos);
            if(component.empty() || component.front()=='.')return false;
            if(exists){
                struct stat st{};
                if(lstat(path.substr(0,slash).c_str(),&st) ||
                   (slash==string::npos?!S_ISREG(st.st_mode):!S_ISDIR(st.st_mode)))return false;
            }
            if(slash==string::npos)return true;
            pos=slash+1;
        }
    }
    static bool safeSong(const Song& song){
        if(!Party::validText(song.title,256) || song.title.find("://")!=string::npos)return false;
        if(song.scope.empty())return musicPath(song.ref,false);
        string provider,id;
        if(song.scope.size()!=64 || song.scope.find_first_not_of("0123456789abcdef")!=string::npos ||
           !splitSource(song.ref,provider,id))return false;
        if(provider=="plex")return id.rfind("track:@",0)==0 && !plexScope(id).empty();
        return (provider=="jellyfin" || provider=="emby") && id.rfind("a:",0)==0 && !safeId(id.substr(2)).empty();
    }
    string songIdentity(const string& ref){
        string provider,id;
        if(!splitSource(ref,provider,id))return {};
        return ruleIdentity({provider,provider=="plex"?"plz:resume:srv:"+plexScope(id):"v:resume",{},{}});
    }
    static bool listName(const string& name){
        return Party::validText(name,64) && name.find("://")==string::npos;
    }
    void loadMusic(){
        if(music.loaded)return;
        music.loaded=true;
        auto raw=readSmall(evo_data_path("pleazyng-music.json"),4u<<20);
        if(raw.empty())return;
        Json j(cJSON_Parse(raw.c_str()),cJSON_Delete);
        auto read=[](cJSON *a,vector<Song>& out,size_t limit){
            if(!cJSON_IsArray(a))return;
            for(auto p=a->child;p && out.size()<limit;p=p->next){
                Song s{str(p,"ref"),str(p,"title"),str(p,"scope")};
                if(safeSong(s))out.push_back(s);
            }
        };
        read(prop(j.get(),"queue"),music.queue,1500);
        read(prop(j.get(),"history"),music.history,100);
        music.repeat=cJSON_IsTrue(prop(j.get(),"repeat"));
        auto i=Party::number(j.get(),"index",1500);
        if(i>=0 && size_t(i)<music.queue.size())music.index=size_t(i);
        auto lists=prop(j.get(),"playlists");
        if(cJSON_IsArray(lists))for(auto a=lists->child;a && music.lists.size()<64;a=a->next){
            auto name=str(a,"name");if(!listName(name) || music.lists.count(name))continue;
            read(prop(a,"tracks"),music.lists[name],1500);
        }
    }
    void saveMusic(){
        Json j(cJSON_CreateObject(),cJSON_Delete);
        auto write=[](const vector<Song>& songs){
            auto list=cJSON_CreateArray();
            for(auto &song:songs){
                if(!safeSong(song))continue;
                auto o=cJSON_CreateObject();
                cJSON_AddStringToObject(o,"ref",song.ref.c_str());cJSON_AddStringToObject(o,"title",song.title.c_str());
                if(!song.scope.empty())cJSON_AddStringToObject(o,"scope",song.scope.c_str());
                cJSON_AddItemToArray(list,o);
            }
            return list;
        };
        cJSON_AddItemToObject(j.get(),"queue",write(music.queue));cJSON_AddItemToObject(j.get(),"history",write(music.history));
        cJSON_AddItemToObject(j.get(),"repeat",cJSON_CreateBool(music.repeat));cJSON_AddNumberToObject(j.get(),"index",music.index);
        auto lists=cJSON_CreateArray();cJSON_AddItemToObject(j.get(),"playlists",lists);
        for(auto &pair:music.lists){
            auto o=cJSON_CreateObject();cJSON_AddStringToObject(o,"name",pair.first.c_str());
            cJSON_AddItemToObject(o,"tracks",write(pair.second));cJSON_AddItemToArray(lists,o);
        }
        string raw=asJson(j.get()),file=evo_data_path("pleazyng-music.json"),tmp=file+".tmp";
        if(raw.empty() || raw.size()>(4u<<20)){page.hint="Music library exceeds save capacity.";return;}
        auto f=std::fopen(tmp.c_str(),"wb");
        bool ok=f && std::fwrite(raw.data(),1,raw.size(),f)==raw.size();
        if(f && std::fclose(f))ok=false;
        if(!ok || std::rename(tmp.c_str(),file.c_str())){
            std::remove(tmp.c_str());page.hint="Music changes are available for this session only.";
        }
    }
    void detachQueue(){music.expected.clear();music.bound=false;}
    bool startSong(size_t index){
        if(index>=music.queue.size())return false;
        const auto &s=music.queue[index];
        bool server=!s.scope.empty();
        if(!safeSong(s) || !(server?songIdentity(s.ref)==s.scope:musicPath(s.ref,true))){
            page.hint="Reconnect this library or drive to play "+s.title;return false;
        }
        bool started=server?ProviderHostScreen::launchRecent(s.ref.c_str(),s.title.c_str(),0):
            Application::getInstance().startPlaybackAsync(s.ref.c_str(),0,s.title.c_str());
        if(!started){page.hint="Could not start this track.";return false;}
        music.index=index;music.expected=s.ref;music.bound=false;music.exhausted=false;
        music.deadline=HomeClock::now()+std::chrono::seconds(45);
        saveMusic();return true;
    }
    template<class Player> void musicTick(Player *player,bool opening){
        if(music.expected.empty() || opening)return;
        bool same=false;
        if(player && player->isActive() && !player->isLiveSource()){
            auto &src=player->getSource();
            same=src.provider.empty()?player->getCurrentFilePath()==music.expected:
                ("evo://"+src.provider+"/"+src.item_id)==music.expected;
        }
        if(!same){
            if(music.bound || HomeClock::now()>music.deadline)detachQueue();
            return;
        }
        if(music.bound || music.index>=music.queue.size())return;
        music.bound=true;
        auto &recent=music.history;
        recent.erase(std::remove_if(recent.begin(),recent.end(),[this](const Song& s){
            return s.ref==music.expected;
        }),recent.end());
        recent.insert(recent.begin(),music.queue[music.index]);
        if(recent.size()>100)recent.pop_back();
        saveMusic();
    }
    // Called by the player only once buffered audio has finished. A managed
    // queue owns the end of the file, including the final track.
    bool musicFinished(){
        if(music.expected.empty())return false;
        if(!music.bound || music.exhausted)return true;
        size_t next=music.index+1;
        if(next==music.queue.size() && music.repeat)next=0;
        // playback_finished stays true at EOF. Do not keep opening a
        // disconnected drive or an expired server account every tick.
        if(next<music.queue.size() && !startSong(next))music.exhausted=true;
        return true;
    }
    void enqueue(vector<Song> songs,bool next){
        if(songs.empty() || songs.size()+music.queue.size()>1500){page.hint="A queue holds up to 1500 tracks.";return;}
        auto at=next && !music.queue.empty()?music.queue.begin()+music.index+1:music.queue.end();
        music.queue.insert(at,songs.begin(),songs.end());music.exhausted=false;
        page.hint="Added "+std::to_string(songs.size())+" to the queue";saveMusic();
    }
    void playSongs(vector<Song> tracks,size_t first,bool shuffle){
        if(first>=tracks.size())return;
        if(shuffle){
            std::mt19937 rng(unsigned(HomeClock::now().time_since_epoch().count()));
            std::shuffle(tracks.begin(),tracks.end(),rng);first=0;
        }
        auto old=std::move(music.queue);music.queue=std::move(tracks);
        if(!startSong(first))music.queue=std::move(old);
    }
    void newPlaylist(vector<Song> tracks){
        if(music.lists.size()>=64){page.hint="Remove a playlist first.";return;}
        prompt("New playlist name",[this,tracks=std::move(tracks)](string name){
            if(!listName(name) || music.lists.count(name)){page.hint="Use a unique name of up to 64 characters.";return;}
            music.lists.emplace(name,tracks);page.hint="Saved "+name;saveMusic();
        });
    }
    void saveTrack(Song track){
        show("Add to playlist",track.title);
        add("New playlist","Start with this track","",[this,track]{newPlaylist({track});});
        for(auto &[name,list]:music.lists)add(name,std::to_string(list.size())+" tracks","",[this,track,key=name]{
            auto &list=music.lists.at(key);
            if(list.size()>=1500){page.hint="This playlist is full.";return;}
            list.push_back(track);back();page.hint="Added to "+key;saveMusic();
        });
    }
    void songActions(const Song& song){
        if(!safeSong(song)){page.hint="Reconnect this music server over HTTPS.";return;}
        add("Play next","Insert after the current track","",[this,song]{enqueue({song},true);});
        add("Add to queue","Append to the current queue","",[this,song]{enqueue({song},false);});
        add("Add to playlist","Save a reference on this console","",[this,song]{saveTrack(song);});
    }
    void musicActions(const TitlePtr& item){
        if(!isSong(item))return;
        loadMusic();auto ref=pickRef(item);
        songActions({ref,item->title,songIdentity(ref)});
    }
    void groupActions(std::shared_ptr<vector<Song>> songs){
        if(songs->empty())return;
        add("Play all",std::to_string(songs->size())+" tracks in this view","",[this,songs]{playSongs(*songs,0,false);});
        add("Shuffle","Play this view in random order","",[this,songs]{playSongs(*songs,0,true);});
        add("Queue all","Append these tracks","",[this,songs]{enqueue(*songs,false);});
        add("Save as playlist","Keep this order","",[this,songs]{newPlaylist(*songs);});
    }
    void browseSongs(const vector<Row>& rows){
        auto songs=std::make_shared<vector<Song>>();
        std::map<string,string> scopes;
        for(auto &r:rows)if(isSong(r.item)){
            auto &item=*r.item;
            auto key=item.provider=="plex"?"plex:"+plexScope(item.id):item.provider;
            auto ref=pickRef(r.item);
            if(!scopes.count(key))scopes[key]=songIdentity(ref);
            Song track{ref,item.title,scopes[key]};
            if(safeSong(track))songs->push_back(track);
        }
        if(songs->empty())return;
        loadMusic();groupActions(songs);
    }
    void trackList(string key,bool remember=true){
        auto &tracks=key.empty()?music.queue:music.lists.at(key);
        show(key.empty()?"Play queue":key,"Choose a track to play, move or remove it.",remember);
        if(!tracks.empty()){
            add(key.empty()?"Play current":"Play all",tracks[key.empty()?music.index:0].title,"",[this,key]{
                if(key.empty())startSong(music.index);
                else playSongs(music.lists.at(key),0,false);
            });
            add("Shuffle","Play in random order","",[this,key]{playSongs(key.empty()?music.queue:music.lists.at(key),0,true);});
        }
        if(key.empty()){
            add("Repeat queue","Restart when the last track ends",music.repeat?"On":"Off",[this]{
                music.repeat=!music.repeat;saveMusic();trackList("",false);
            });
            if(!tracks.empty()){
                add("Save as playlist","Save the current queue","",[this]{newPlaylist(music.queue);});
                add("Clear queue","Stop automatic advance","",[this]{
                    detachQueue();music.queue.clear();music.index=0;saveMusic();trackList("",false);
                });
            }
        }else{
            add("Queue all","Add this playlist to the end","",[this,key]{enqueue(music.lists.at(key),false);});
            add("Delete playlist","Keep all media files","",[this,key]{
                confirmed("Delete playlist","Remove "+key+" from this console?",[this,key]{
                    music.lists.erase(key);back();playlists(false);saveMusic();
                });
            });
        }
        for(size_t i=0;i<tracks.size();i++){
            auto &s=tracks[i];
            add(s.title,std::to_string(i+1),key.empty() && i==music.index?"Current":"",[this,i,key]{
                auto &tracks=key.empty()?music.queue:music.lists.at(key);
                if(i>=tracks.size())return;
                show(tracks[i].title,key.empty()?"Queue":"Playlist");
                add("Play from here","Continue in order","",[this,key,i]{
                    if(key.empty())startSong(i);else playSongs(music.lists.at(key),i,false);
                });
                for(int delta:{-1,1,0}){
                    if((delta<0 && !i) || (delta>0 && i+1>=tracks.size()))continue;
                    add(!delta?"Remove":delta<0?"Move up":"Move down","Keep the original file","",[this,key,i,delta]{
                        auto &list=key.empty()?music.queue:music.lists.at(key);
                        size_t dest=size_t(int(i)+delta);
                        if(i>=list.size() || dest>=list.size())return;
                        if(delta)std::swap(list[i],list[dest]);else list.erase(list.begin()+i);
                        if(key.empty()){
                            if(delta && music.index==dest)music.index=i;
                            else if(delta && music.index==i)music.index=dest;
                            else if(!delta && i==music.index){detachQueue();music.index=std::min(i,list.empty()?size_t(0):list.size()-1);}
                            else if(!delta && i<music.index)--music.index;
                        }
                        back();int pos=page.pos;trackList(key,false);page.pos=std::min(int(page.rows.size())-1,pos+delta);saveMusic();
                    });
                }
                songActions(tracks[i]);
            });
        }
    }
    void playlists(bool remember=true){
        show("Playlists","Save a queue, a folder or individual tracks.",remember);
        for(auto &list:music.lists)add(list.first,std::to_string(list.second.size())+" tracks","",[this,key=list.first]{trackList(key);});
        add("Play queue","Save or play the current queue","",[this]{trackList("");});
    }
    void musicHome(){
        loadMusic();shelf("Music",true);
        add("Play queue",music.queue.empty()?"Start with a track or album":music.queue[music.index].title,
            std::to_string(music.queue.size()),[this]{trackList("");});
        add("Playlists","Saved on this console","",[this]{playlists();});
        add("Listening history","Tracks played from the queue","",[this]{
            show("Listening history","Choose a track to play or save it.");
            for(auto &s:music.history)add(s.title,s.scope.empty()?"Local":"Server","",[this,s]{
                show(s.title,"Listening history");
                add("Play","Start this track","",[this,s]{playSongs({s},0,false);});songActions(s);
            });
            if(!music.history.empty())add("Clear history","Forget these tracks","",[this]{music.history.clear();saveMusic();back();});
        });
        if(dashboard)for(auto &c:dashboard->libraries)
            if(c.row.detail=="Music" || c.key.find("/lib:music:")!=string::npos)add(c.row.label,c.row.badge,"Server",c.row.choose);
        add("Browse servers","Open a music library or album","",[this]{explore();});
        add("Search","Find artists, albums or tracks","",[this]{search();});
    }
