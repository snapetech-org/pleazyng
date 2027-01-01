// SPDX-License-Identifier: GPL-3.0-or-later
// Hub members. Only local audio files and server-bound item references
// survive a restart. Playback always goes through the normal player.
    struct Song {
        string ref,title,scope;
        string detail{};
        int seconds=0;
        int64_t playedAt=0,started=0,listened=0;
        string occurrence{};
        bool finished=false;
        string coverId{};
        void describe(const string& description,int64_t duration){
            if(Party::validText(description,256) && description.find("://")==string::npos)detail=description;
            if(duration>0 && duration<=86400)seconds=int(duration);
        }
    };
    struct Music {
        struct Scrobble {string owner,id;int64_t time=0;};
        vector<Song> queue,history;
        std::deque<Scrobble> scrobbles;
        std::map<string,vector<Song>> lists;
        size_t index=0;
        vector<size_t> original;
        bool one=false;
        string expected,moveRequested,occurrence,playlistTitle;
        size_t activeListen=0;
        plztv::PlaybackTools::TimedSleep sleep;
        unsigned serial=0;
        long long ticks=0;
        bool pauseOnAck=false;
        bool bound=false,repeat=false,loaded=false,exhausted=false;
        HomeClock::time_point deadline;
    } music;
#include "subsonic.hpp"
#include "speakers.hpp"
    static bool isSong(const TitlePtr& item){
        return item && !item->folder && !item->live &&
            ((item->provider=="plex" && item->id.rfind("track:@",0)==0 && !plexScope(item->id).empty()) ||
             ((item->provider=="jellyfin" || item->provider=="emby") && item->id.rfind("a:",0)==0 &&
              !safeId(item->id.substr(2)).empty()));
    }
    bool musicPath(const string& path,bool exists)const{
        if(path.empty() || path.size()>=sizeof(recent_files[0].path) || !audible(extension(path)) ||
           path.find_first_of("?#\\\r\n")!=string::npos || path.find("://")!=string::npos)return false;
        string data=evo_data_dir();
        if(data.empty())return false;
        if(data.back()!='/')data+='/';
        size_t pos=0;
        for(string root:{data+"Music/",data+"Audiobooks/",data+downloadsFolder()+"/",downloadsRoot()+"/",string("/mnt/usb0/"),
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
    bool safeSong(const Song& song)const{
        if(!Party::validText(song.title,256) || song.title.find("://")!=string::npos)return false;
        if(song.scope.empty())return musicPath(song.ref,false);
        string provider,id;
        if(song.scope.size()!=64 || song.scope.find_first_not_of("0123456789abcdef")!=string::npos ||
           !splitSource(song.ref,provider,id))return false;
        if(provider=="subsonic")return !safeId(id).empty();
        if(provider=="plex")return id.rfind("track:@",0)==0 && !plexScope(id).empty();
        return (provider=="jellyfin" || provider=="emby") && id.rfind("a:",0)==0 && !safeId(id.substr(2)).empty();
    }
    string songIdentity(const string& ref){
        string provider,id;
        if(!splitSource(ref,provider,id))return {};
        if(provider=="subsonic")return sonic.owner;
        return ruleIdentity({provider,provider=="plex"?"plz:resume:srv:"+plexScope(id):"v:resume",{},{}});
    }
    std::shared_ptr<int> pendingMusicArt=std::make_shared<int>(0);
    // Resolve locally against the current profile. A peer cannot supply
    // URLs, authentication headers or texture identifiers.
    bool musicArtRequest(const Song& song,int edge,string& url,string& auth){
        string provider,id,base,user;
        auth.clear();url.clear();
        if(song.scope.empty() || !safeSong(song) || songIdentity(song.ref)!=song.scope ||
           !splitSource(song.ref,provider,id))return false;
        auto size=std::to_string(edge);
        if(provider=="subsonic"){
            if(safeId(song.coverId).empty())return false;
            auto params=sonic.params();
            if(params.empty())return false;
            url=sonic.root+"/rest/getCoverArt.view?"+params+"&id="+encode(song.coverId)+"&size="+size;
        }else{
            bool plex=provider=="plex";
            auto key=id.substr(id.rfind(':')+1);
            if(safeId(key).empty() || (plex && !decimalId(key)) ||
               !albumAuth(plex?"plex:"+plexScope(id):provider,base,auth,user) ||
               base.find_first_of("?#")!=string::npos)return false;
            if(base.back()=='/')base.pop_back();
            url=base+(plex?"/photo/:/transcode?width="+size+"&height="+size+"&url="+
                encode("/library/metadata/"+key+"/thumb"):
                "/Items/"+key+"/Images/Primary?maxWidth="+size+"&maxHeight="+size);
        }
        return url.size()<EVO_NET_MAX_URL && url.rfind("https://",0)==0 && web(url);
    }
    void refreshMusicArt(plztv::MusicPanel& panel){
        if(!music.bound || music.index>=music.queue.size()){
            panel.primary.reset();panel.primaryKey.clear();return;
        }
        const auto& song=music.queue[music.index];
        auto key=song.scope+"|"+song.ref+"|"+song.coverId;
        if(song.scope.empty() || songIdentity(song.ref)!=song.scope){
            panel.primary.reset();panel.primaryKey.clear();return;
        }
        if(panel.primaryKey==key)return;
        panel.primary.reset();
        if(*pendingMusicArt>=2){panel.primaryKey.clear();return;}
        panel.primaryKey=key;
        string url,auth;
        if(!musicArtRequest(song,640,url,auth))return;
        panel.primary=std::make_shared<plztv::MusicPanel::Thumbnail>();
        panel.primary->generation=++artGeneration;
        artwork(url,panel.primary,pendingMusicArt,false,auth,12000000,640);
    }
    static bool listName(const string& name){
        return Party::validText(name,64) && name.find("://")==string::npos;
    }
    string musicFile()const{
        auto id=profileStore.activeId();
        const string name=id=="default"?"pleazyng-music.json":"pleazyng-music-"+id+".json";
        return evo_data_path(name.c_str());
    }
    void loadMusic(){
        if(music.loaded)return;
        music.loaded=true;
        auto raw=readSmall(musicFile(),8u<<20);
        if(raw.empty())return;
        Json j(cJSON_Parse(raw.c_str()),cJSON_Delete);
        auto read=[this](cJSON *a,vector<Song>& out,size_t limit){
            if(!cJSON_IsArray(a))return;
            for(auto p=a->child;p && out.size()<limit;p=p->next){
                Song s{str(p,"ref"),str(p,"title"),str(p,"scope")};
                s.describe(str(p,"detail"),Party::number(p,"seconds",86400));
                auto art=str(p,"coverId");
                if(art.size()<=128 && s.ref.rfind("evo://subsonic/",0)==0)s.coverId=safeId(art);
                if(&out==&music.history){
                    s.playedAt=std::max<int64_t>(0,Party::number(p,"playedAt",253402300799LL));
                    auto id=str(p,"occurrence");
                    auto started=Party::number(p,"started",253402300799999LL);
                    if(listenId(id) && started>0 && started/1000==s.playedAt){
                        s.started=started;s.occurrence=id;
                        s.listened=std::max<int64_t>(0,Party::number(p,"listened",2592000000LL));
                        s.finished=cJSON_IsTrue(prop(p,"finished"));
                    }
                }
                if(safeSong(s))out.push_back(s);
            }
        };
        read(prop(j.get(),"queue"),music.queue,4096);
        read(prop(j.get(),"history"),music.history,1500);
        music.repeat=cJSON_IsTrue(prop(j.get(),"repeat"));
        music.one=!music.repeat && cJSON_IsTrue(prop(j.get(),"repeatOne"));
        auto order=prop(j.get(),"original");
        if(cJSON_IsArray(order) && cJSON_GetArraySize(order)==int(music.queue.size())){
            std::set<int> seen;
            for(auto entry=order->child;entry;entry=entry->next){
                if(!cJSON_IsNumber(entry) || entry->valuedouble!=entry->valueint ||
                   size_t(entry->valueint)>=music.queue.size() || !seen.insert(entry->valueint).second){
                    music.original.clear();break;
                }
                music.original.push_back(size_t(entry->valueint));
            }
        }
        auto i=Party::number(j.get(),"index",4095);
        if(i>=0 && size_t(i)<music.queue.size())music.index=size_t(i);
        auto source=str(j.get(),"playlistTitle");
        if(!music.queue.empty() && listName(source))music.playlistTitle=source;
        auto lists=prop(j.get(),"playlists");
        if(cJSON_IsArray(lists))for(auto a=lists->child;a && music.lists.size()<64;a=a->next){
            auto name=str(a,"name");if(!listName(name) || music.lists.count(name))continue;
            read(prop(a,"tracks"),music.lists[name],1500);
        }
    }
    bool saveMusic(){
        Json j(cJSON_CreateObject(),cJSON_Delete);
        auto write=[this](const vector<Song>& songs){
            auto list=cJSON_CreateArray();
            for(auto &song:songs){
                if(!safeSong(song))continue;
                auto o=cJSON_CreateObject();
                cJSON_AddStringToObject(o,"ref",song.ref.c_str());cJSON_AddStringToObject(o,"title",song.title.c_str());
                if(!song.detail.empty())cJSON_AddStringToObject(o,"detail",song.detail.c_str());
                if(song.seconds>0)cJSON_AddNumberToObject(o,"seconds",song.seconds);
                if(!song.coverId.empty())cJSON_AddStringToObject(o,"coverId",song.coverId.c_str());
                if(&songs==&music.history && song.playedAt>0){
                    cJSON_AddNumberToObject(o,"playedAt",double(song.playedAt));
                    if(!song.occurrence.empty()){
                        cJSON_AddStringToObject(o,"occurrence",song.occurrence.c_str());
                        cJSON_AddNumberToObject(o,"started",double(song.started));
                        cJSON_AddNumberToObject(o,"listened",double(song.listened));
                        cJSON_AddItemToObject(o,"finished",cJSON_CreateBool(song.finished));
                    }
                }
                if(!song.scope.empty())cJSON_AddStringToObject(o,"scope",song.scope.c_str());
                cJSON_AddItemToArray(list,o);
            }
            return list;
        };
        cJSON_AddItemToObject(j.get(),"queue",write(music.queue));cJSON_AddItemToObject(j.get(),"history",write(music.history));
        if(!music.queue.empty() && !music.playlistTitle.empty())
            cJSON_AddStringToObject(j.get(),"playlistTitle",music.playlistTitle.c_str());
        cJSON_AddItemToObject(j.get(),"repeatOne",cJSON_CreateBool(music.one));
        if(!music.original.empty()){
            auto order=cJSON_CreateArray();
            for(auto i:music.original)cJSON_AddItemToArray(order,cJSON_CreateNumber(i));
            cJSON_AddItemToObject(j.get(),"original",order);
        }
        cJSON_AddItemToObject(j.get(),"repeat",cJSON_CreateBool(music.repeat));cJSON_AddNumberToObject(j.get(),"index",music.index);
        auto lists=cJSON_CreateArray();cJSON_AddItemToObject(j.get(),"playlists",lists);
        for(auto &pair:music.lists){
            auto o=cJSON_CreateObject();cJSON_AddStringToObject(o,"name",pair.first.c_str());
            cJSON_AddItemToObject(o,"tracks",write(pair.second));cJSON_AddItemToArray(lists,o);
        }
        string raw=asJson(j.get()),file=musicFile(),tmp=file+".tmp";
        if(raw.empty() || raw.size()>(8u<<20)){page.hint="Music library exceeds save capacity.";return false;}
        auto f=std::fopen(tmp.c_str(),"wb");
        bool ok=f && std::fwrite(raw.data(),1,raw.size(),f)==raw.size();
        if(f && std::fclose(f))ok=false;
        if(!ok || std::rename(tmp.c_str(),file.c_str())){
            std::remove(tmp.c_str());page.hint="Could not save the music library.";return false;
        }
        return true;
    }
    void detachQueue(){
        if(auto song=activeListen();song && song->listened && !song->finished)saveMusic();
        music.occurrence.clear();music.sleep={};
        ++music.serial;music.pauseOnAck=false;music.moveRequested.clear();music.ticks=0;
        music.expected.clear();music.bound=false;
    }
    plztv::PlaybackTools::TimedSleep queueSleep()const{
        if(!music.bound || party.bound)return {};
        return plztv::playbackTools.carrySleep(profileStore.activeId());
    }
    void restoreQueueSleep(){
        if(music.bound && !party.bound && music.sleep.until)
            plztv::playbackTools.restoreSleep(music.sleep,profileStore.activeId());
    }
    bool startSong(size_t index){
        if(index>=music.queue.size())return false;
        const auto &s=music.queue[index];
        bool server=!s.scope.empty();
        if(!safeSong(s) || !(server?songIdentity(s.ref)==s.scope:musicPath(s.ref,true))){
            page.hint="Reconnect this library or drive to play "+s.title;return false;
        }
        auto sleep=queueSleep();
        bool started;
        if(s.ref.rfind("evo://subsonic/",0)==0){
            auto id=s.ref.substr(s.ref.rfind('/')+1);
            auto url=sonic.stream(id);
            started=!url.empty() && Application::getInstance().startPlaybackAsync(url,0,s.title.c_str(),id);
        }else started=server?ProviderHostScreen::launchRecent(s.ref.c_str(),s.title.c_str(),0):
            Application::getInstance().startPlaybackAsync(s.ref.c_str(),0,s.title.c_str());
        if(!started){page.hint="Could not start this track.";return false;}
        detachQueue();music.sleep=sleep;music.index=index;music.expected=s.ref;music.bound=false;music.exhausted=false;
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
        if(castReturn){
            if(castReturn==music.serial && castPosition>0)player->seekTo(castPosition);
            castReturn=0;
        }
        auto previous=music.ticks;
        double seconds=player->getPositionSeconds();
        music.ticks=seconds>=0 && seconds<=31536000?static_cast<long long>(seconds*10000000.):0;
        if(auto song=activeListen()){
            // Position changes over two seconds are discontinuities such as
            // seeks. Do not count those intervals as time spent listening.
            auto delta=music.ticks-previous;
            if(delta>0 && delta<=20000000 && !song->finished)
                song->listened=std::min<int64_t>(2592000000LL,song->listened+music.ticks/10000-previous/10000);
        }
        if(music.pauseOnAck){
            music.pauseOnAck=false;music.moveRequested.clear();
            if(music.index<music.queue.size() && songIdentity(music.expected)==music.queue[music.index].scope)
                player->setPaused(true);
        }
        if(music.bound || music.index>=music.queue.size())return;
        music.bound=true;
        if(startingMusic.groupStart)return; // Only the group leader records a listen.
        auto &recent=music.history;
        // Keep occurrences for History and Most played, including repeat-one.
        recent.insert(recent.begin(),music.queue[music.index]);
        auto& entry=recent.front();
        entry.started=int64_t(musicNow());entry.playedAt=entry.started/1000;
        entry.listened=0;entry.finished=false;
        music.occurrence=entry.occurrence=newListenId();music.activeListen=0;
        if(recent.size()>1500)recent.pop_back();
        saveMusic();
    }
    // Called by the player only once buffered audio has finished. A managed
    // queue owns the end of the file, including the final track.
    void flushMusicScrobbles(){
        while(!music.scrobbles.empty() && music.scrobbles.front().owner!=sonic.owner)
            music.scrobbles.pop_front();
        if(busy || music.scrobbles.empty() || sonic.owner.empty() || sonic.params().empty())return;
        auto report=std::move(music.scrobbles.front());music.scrobbles.pop_front();
        sonicRequest("scrobble","&id="+encode(report.id)+"&time="+std::to_string(report.time)+"&submission=true",
            [](cJSON*){});
    }
    void queueMusicScrobble(const Song& song){
        string provider,id;
        if(!song.finished || song.started<=0 || song.scope.empty() || song.scope!=sonic.owner ||
           !splitSource(song.ref,provider,id) || provider!="subsonic" || safeId(id).empty() ||
           startingMusic.groupStart || (!group.id.empty() && !group.leader))return;
        if(music.scrobbles.size()>=1500)music.scrobbles.pop_front();
        music.scrobbles.push_back({song.scope,id,song.started});
        flushMusicScrobbles();
    }
    bool musicFinished(){
        if(music.expected.empty())return false;
        if(!music.bound || music.exhausted)return true;
        if(auto song=activeListen();song && !song->finished){
            song->finished=true;saveMusic();queueMusicScrobble(*song);
        }
        if(!group.id.empty() && !group.leader)return true;
        size_t next=music.index+(music.one?0:1);
        if(next==music.queue.size() && music.repeat)next=0;
        // playback_finished stays true at EOF. Do not keep opening a
        // disconnected drive or an expired server account every tick.
        if(next<music.queue.size() && !startSong(next))music.exhausted=true;
        return true;
    }
    void enqueue(vector<Song> songs,bool next){
        if(songs.empty() || songs.size()+music.queue.size()>4096){page.hint="A queue holds up to 4096 tracks.";return;}
        auto at=next && !music.queue.empty()?music.queue.begin()+music.index+1:music.queue.end();
        music.original.clear();music.queue.insert(at,songs.begin(),songs.end());music.exhausted=false;
        page.hint="Added "+std::to_string(songs.size())+" to the queue";saveMusic();
    }
    void playSongs(vector<Song> tracks,size_t first,bool shuffle,string playlist={}){
        if(first>=tracks.size())return;
        auto order=std::move(music.original);music.original.clear();
        if(shuffle){
            std::mt19937 rng(unsigned(HomeClock::now().time_since_epoch().count()));
            for(size_t i=0;i<tracks.size();++i)music.original.push_back(i);
            std::shuffle(music.original.begin(),music.original.end(),rng);first=0;
            auto copy=std::move(tracks);tracks.clear();
            for(auto i:music.original)tracks.push_back(std::move(copy[i]));
        }
        auto old=std::move(music.queue);music.queue=std::move(tracks);
        music.playlistTitle.swap(playlist);
        if(!startSong(first)){
            music.queue=std::move(old);music.original=std::move(order);music.playlistTitle.swap(playlist);
        }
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
        speakerLink(song);stationLink(song);
        if(song.ref.rfind("evo://subsonic/",0)==0)
            add("Add to server playlist","OpenSubsonic","",[this,song]{sonicPicker(song);});
    }
    void musicActions(const TitlePtr& item){
        if(!isSong(item))return;
        loadMusic();auto ref=pickRef(item);
        Song song{ref,item->title,songIdentity(ref)};
        song.describe(item->facts,item->duration);
        songActions(song);
    }
    // Retain one decoded cover for the visible collection. History pages hold
    // the source identity only, so Back does not accumulate album bitmaps.
    string collectionKey;
    uint64_t collectionVersion=0;
    std::shared_ptr<plztv::Poster> collectionImage;
    void collectionCover(const Song& song,plztv::Panel& out){
        if(song.scope.empty() || songIdentity(song.ref)!=song.scope)return;
        const string key=song.scope+"|"+song.ref+"|"+song.coverId;
        if(collectionKey!=key){
            collectionKey.clear();collectionImage.reset();
            if(*pendingMusicArt>=2)return;
            collectionKey=key;
            string url,auth;
            if(!musicArtRequest(song,384,url,auth))return;
            collectionVersion=++artGeneration;
            collectionImage=std::make_shared<plztv::Poster>();
            artwork(url,collectionImage,pendingMusicArt,false,auth,12000000,384);
        }
        out.albumArt[0]=collectionImage;
        out.coverVersion=collectionVersion;
    }
    static string trackTime(int seconds){
        if(seconds<=0)return {};
        return std::to_string(seconds/60)+":"+(seconds%60<10?"0":"")+std::to_string(seconds%60);
    }
    void collectionRows(const vector<Song>& tracks,string subtitle={}){
        page.listStart=int(page.rows.size());
        if(tracks.empty())return;
        int64_t seconds=0;
        for(const auto& track:tracks)seconds+=track.seconds;
        if(seconds>0 && std::all_of(tracks.begin(),tracks.end(),[](const auto& song){return song.seconds>0;}))
            page.listDuration=std::to_string(std::max<int64_t>(1,(seconds+30)/60))+" min";
        page.listSubtitle=std::move(subtitle);
        // The page can outlive the original queue or playlist. Keep its
        // visible ordering and compare the current account as well as ID.
        page.collectionIds=std::make_shared<vector<std::pair<string,string>>>();
        page.collectionIds->reserve(tracks.size());
        for(const auto& track:tracks)page.collectionIds->emplace_back(track.scope,track.ref);
        page.historyImages=[this,first=tracks.front()](plztv::Panel& out){collectionCover(first,out);};
    }
    bool musicDownloadItemCurrent(const TitleItem& item){
        if(item.entry.empty() || item.provider.empty() || item.id.empty())return false;
        if(item.provider=="subsonic")return item.entry==sonic.owner;
        return songIdentity("evo://"+item.provider+"/"+item.id)==item.entry;
    }
    void downloadMusicSelection(const vector<Song>& songs){
        if(musicDownloads.active || downloads.active){page.hint="Wait for the current Downloads queue to finish.";return;}
        if(!downloader)downloader=std::make_unique<Hub>();
        if(downloader->busy){page.hint="Wait for the current download request to finish.";return;}
        vector<TitlePtr> items;
        items.reserve(songs.size());
        for(const auto& song:songs){
            string provider,id;
            if(!safeSong(song) || songIdentity(song.ref)!=song.scope || !splitSource(song.ref,provider,id))continue;
            auto item=std::make_shared<TitleItem>();
            item->provider=std::move(provider);item->id=std::move(id);item->entry=song.scope;
            item->title=song.title;item->name=item->provider;item->duration=int64_t(song.seconds)*1000;
            item->resume=0;item->played=false;item->favorite=false;item->folder=false;item->live=false;
            if(canDownload(*item))items.push_back(std::move(item));
        }
        if(items.empty()){page.hint="This server does not expose original audio downloads.";return;}
        musicDownloads={};musicDownloads.items=std::move(items);musicDownloads.owner=profileStore.activeId();
        musicDownloads.active=true;++downloads.serial;
        show("Album download",std::to_string(musicDownloads.items.size())+" tracks queued");
        add("Cancel remaining downloads","Completed files stay on this console","",[this]{cancelMusicDownloads();});
        for(const auto& item:musicDownloads.items)add(item->title,"Queued for local storage","",[]{});
        page.hint="Saving tracks to Downloads";
    }
    void collectionMore(std::shared_ptr<vector<Song>> songs,bool station){
        show("More",station?"Station actions":"Album actions");
        add(station?"Add to queue":"Queue all","Append these tracks","",[this,songs]{enqueue(*songs,false);});
        add("Save as playlist","Keep this order","",[this,songs]{newPlaylist(*songs);});
    }
    void groupActions(std::shared_ptr<vector<Song>> songs,bool station=false){
        if(songs->empty())return;
        add("Play",std::to_string(songs->size())+" tracks in this view","",[this,songs]{playSongs(*songs,0,false);});
        add("Shuffle","Play this view in random order","",[this,songs]{playSongs(*songs,0,true);});
        add("Download","Save tracks on this console","",[this,songs]{downloadMusicSelection(*songs);});
        add("More","Queue, save and other actions","",[this,songs,station]{collectionMore(songs,station);});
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
            track.describe(item.facts,item.duration);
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
                else playSongs(music.lists.at(key),0,false,key);
            });
            add("Shuffle","Play in random order","",[this,key]{playSongs(key.empty()?music.queue:music.lists.at(key),0,true,key.empty()?music.playlistTitle:key);});
        }
        if(key.empty()){
            add("Repeat queue","Restart when the last track ends",music.repeat?"On":"Off",[this]{
                music.one=false;music.repeat=!music.repeat;saveMusic();trackList("",false);
            });
            if(!tracks.empty()){
                add("Save as playlist","Save the current queue","",[this]{newPlaylist(music.queue);});
                add("Clear queue","Stop automatic advance","",[this]{
                    detachQueue();music.original.clear();music.queue.clear();music.playlistTitle.clear();music.index=0;saveMusic();trackList("",false);
                });
            }
        }else{
            add("Queue all","Add this playlist to the end","",[this,key]{enqueue(music.lists.at(key),false);});
            add("Rename playlist","Change the name on this console","",[this,key]{playlistCopy(key,true);});
            add("Duplicate playlist","Keep both copies","",[this,key]{playlistCopy(key,false);});
            add("Delete playlist","Keep all media files","",[this,key]{
                confirmed("Delete playlist","Remove "+key+" from this console?",[this,key]{
                    music.lists.erase(key);back();playlists(false);saveMusic();
                });
            });
        }
        collectionRows(tracks);page.trackQueue=key.empty();
        for(size_t i=0;i<tracks.size();i++){
            auto &s=tracks[i];
            add(s.title,s.detail,key.empty() && i==music.index?"Current":trackTime(s.seconds),[this,i,key]{
                auto &tracks=key.empty()?music.queue:music.lists.at(key);
                if(i>=tracks.size())return;
                show(tracks[i].title,key.empty()?"Queue":"Playlist");
                add("Play from here","Continue in order","",[this,key,i]{
                    if(key.empty())startSong(i);else playSongs(music.lists.at(key),i,false,key);
                });
                speakerLink(tracks[i]);stationLink(tracks[i]);
                for(int delta:{-1,1,0}){
                    if((delta<0 && !i) || (delta>0 && i+1>=tracks.size()))continue;
                    add(!delta?"Remove":delta<0?"Move up":"Move down","Keep the original file","",[this,key,i,delta]{
                        auto &list=key.empty()?music.queue:music.lists.at(key);
                        size_t dest=size_t(int(i)+delta);
                        if(i>=list.size() || dest>=list.size())return;
                        if(delta)std::swap(list[i],list[dest]);else list.erase(list.begin()+i);
                        if(key.empty()){
                            music.original.clear();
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
    void musicLibrary(string name,string provider,string id){
        show(name,"Choose a music view.");
        auto section=[this,provider,id](string label,string op){
            add(label,"","",[this,provider,id,label,op]{
                singleCatalog(label,provider,"","plzview:"+op+"::"+id,0);
            });
        };
        section("Recently added","newmusic");
        section("Artists","artists");section("Albums","albums");section("Tracks","songs");
        section("Most played","popular");section("Random mix","mix");section("Server playlists","audiolists");
        if(provider=="plex" && !plexScope(id).empty())
            add("Stations","Music mixes from this server","Plex",[this,id]{libraryStations(id);});
        if(provider=="plex" && !plexScope(id).empty())
            add("Shared playlists","Received playlists, invitations and access","Plex",[this,id]{plexSharing(plexScope(id));});
        if(provider=="plex" && !plexScope(id).empty())
            add("Listening history","On this TV and on Plex","",[this,name,id]{listeningHistory(name,id);});
        add("Browse folders","Open the original library view","",[this,name,provider,id]{singleCatalog(name,provider,"",id,0);});
    }
    void playlistCopy(string key,bool rename){
        prompt(rename?"Rename playlist":"Copy playlist",[this,key,rename](string name){
            if(!listName(name) || !music.lists.count(key) || music.lists.count(name) || (!rename && music.lists.size()>=64)){
                page.hint="Choose an unused playlist name. Maximum 64 playlists.";return;
            }
            music.lists[name]=music.lists.at(key);
            if(rename)music.lists.erase(key);
            if(!saveMusic()){
                if(rename)music.lists[key]=std::move(music.lists[name]);
                music.lists.erase(name);return;
            }
            back();playlists(false);trackList(name);
        });
    }
    // The panel owns decoded images only while their rows are visible.
    // A late network reply holds a weak reference, so a scroll or profile
    // change cannot paint a previous account's cover into a recycled row.
    struct ArtSlot {
        string ref,scope;
        std::weak_ptr<plztv::MusicPanel::Thumbnail> target;
    };
    std::array<ArtSlot,4> queueArt{};
    uint64_t artGeneration=0;
    void musicThumbnails(plztv::MusicPanel& panel){
        std::array<ArtSlot,4> next{};
        decltype(panel.thumbnails) visible{};
        bool launch=!*pendingPosters && !panel.visualizer.visible && !plztv::playbackTools.lyrics;
        for(size_t i=0;i<next.size() && music.bound;i++){
            size_t index=size_t(panel.first)+i;
            if(index>=music.queue.size())break;
            auto& song=music.queue[index];
            if(song.scope.empty() || songIdentity(song.ref)!=song.scope)continue;
            auto lookup=[&](const auto& slots){
                for(auto& old:slots)if(old.ref==song.ref && old.scope==song.scope){
                    visible[i]=old.target.lock();
                    if(visible[i])break;
                }
            };
            lookup(queueArt);
            if(!visible[i])lookup(next);
            if(!visible[i] && launch){
                launch=false;
                auto image=visible[i]=std::make_shared<plztv::MusicPanel::Thumbnail>();
                image->generation=++artGeneration;
                string url,auth;
                if(musicArtRequest(song,96,url,auth))artwork(url,image,pendingPosters,false,auth,512u*512u);
            }
            if(visible[i])next[i]={song.ref,song.scope,visible[i]};
        }
        panel.thumbnails.swap(visible);queueArt.swap(next);
    }
#include "music_directory.hpp"
    void musicHome(){
        loadMusic();shelf("Music",true);castResumeAction();
        add("Play queue",music.queue.empty()?"Start with a track or album":music.queue[music.index].title,
            std::to_string(music.queue.size()),[this]{trackList("");});
        if(!outputMusic.profile.empty())add("Play on",outputMusic.name,"Cast",[this]{castMenu();});
        else if(music.index<music.queue.size())speakerLink(music.queue[music.index]);
        add("Playlists","Saved on this console","",[this]{playlists();});
        add("Listening history","Tracks played from the queue","",[this]{listeningHistory();});
        if(!music.history.empty())add("Mix from history","Shuffle recently played tracks","",[this]{
            vector<Song> mix;std::set<string> seen;
            for(auto& track:music.history)if(seen.insert(track.scope+"|"+track.ref).second)mix.push_back(track);
            playSongs(std::move(mix),0,true);
        });
        if(dashboard)for(auto &c:dashboard->libraries)
            if(c.row.detail=="Music" || c.key.find("/lib:music:")!=string::npos)add(c.row.label,c.row.badge,"Server",c.row.choose);
        add("Apple Music","Play on a paired iPhone","",[this]{appleMenu();});
        add("Spotify Connect","Control a Spotify Premium device","",[this]{spotifyHome();});
        add("Music services","Search a provider on your phone","QR",[this]{musicSites();});
        add("OpenSubsonic","Sign in with an API key or a username and password.","",[this]{
            if(sonic.owner.empty())sonicConnect();else sonicHome();
        });
        add("Browse servers","Open a music library or album","",[this]{explore();});
        add("Search","Find artists, albums or tracks","",[this]{search();});
    }
