// SPDX-License-Identifier: GPL-3.0-or-later
// Hub members. The relay cannot select a path, URL, server or local ID.
    Party party;
    Party::Relay privateRelay;
    string publicRegion="na";
    unsigned partyPage=0;
    void enterParty(string code){
        Party::Relay server=privateRelay;
        if(server.host.empty()){
            auto region=code.empty()?publicRegion:Party::region(code);
            if(region.empty()){page.hint="Unknown relay prefix. Check the code or select the private relay.";return;}
            server.host=region+".relay.openwatch.party";
        }
        prompt("Display name for this room",[this,code,server](string name){
            if(!Party::validText(name,32)){page.hint="Use a display name of up to 32 characters.";return;}
            party.begin(name,code,server);partyMenu(false);
        });
    }
    void roomCommand(const char *type,const string& peer=""){
        auto &r=party.room;
        if(party.state!=Party::Online || !r.host)return;
        auto m=Party::message(type);
        string command=type;
        if(command=="lock")cJSON_AddItemToObject(m.get(),"locked",cJSON_CreateBool(!r.locked));
        if(command=="setControl")cJSON_AddStringToObject(m.get(),"mode",r.control=="host"?"everyone":"host");
        if(!peer.empty()){
            if(!Party::identifier(peer) || peer==party.peer || std::none_of(r.peers.begin(),r.peers.end(),
                [&](auto &p){return p.id==peer;}))return;
            cJSON_AddStringToObject(m.get(),"peerId",peer.c_str());
        }
        party.send(m);
    }
    void partyMenu(bool remember=true){
        int pos=remember?0:page.pos;
        auto &r=party.room;
        string hint=party.notice;
        if(hint.empty())hint=party.state==Party::Off?"Share playback with other people using OpenWatchParty":
            r.media.empty()?"Choose a movie or episode from your library":r.media+"   ·   "+r.phase;
        show("Watch Together",hint,remember);
        page.partyMenu=true;party.dirty=false;
        if(party.state==Party::Off){
            add("Create room","Share the code with your guests","",[this]{enterParty("");});
            add("Join room","Enter a six-character room code","",[this]{
                prompt("Room code",[this](string value){
                    auto code=Party::code(value);
                    if(code.empty()){page.hint="Enter the six characters shown by the host.";return;}
                    enterParty(code);
                });
            });
            add("Relay",privateRelay.host.empty()?"Public relay for new rooms · "+publicRegion:privateRelay.host,"",[this]{
                show("Watch Together relay","The relay receives your display name, room controls and media title.");
                for(string region:{"na","eu","asia"})add(region=="na"?"North America":region=="eu"?"Europe":"Asia",
                    "Public OpenWatchParty relay","",[this,region]{
                        privateRelay={};publicRegion=region;back();partyMenu(false);
                    });
                add("Self-hosted relay","HTTPS base URL for this session","",[this]{
                    prompt("Relay URL, including https://",[this](string url){
                        if(!privateRelay.configure(url)){page.hint="Enter an HTTPS base URL without credentials or query.";return;}
                        back();partyMenu(false);
                    });
                });
            });
        }else if(party.state!=Party::Online){
            add("Cancel connection","Return to Watch Together","",[this]{party.leave();partyMenu(false);});
        }else{
            add("Room   "+r.code.substr(0,3)+"-"+r.code.substr(3),std::to_string(r.peers.size())+" participants   ·   "+
                std::to_string(std::max<int64_t>(0,party.latency))+" ms",r.host?"Host":"Guest",[this]{partyMenu(false);});
            if(!r.media.empty()){
                add("Find this title",party.description(),"",[this]{runSearch(party.room.series.empty()?party.room.media:party.room.series);});
                if(party.permitted())add(r.phase=="paused"?"Play room":"Pause room",r.phase,"",[this]{
                    party.control(party.room.phase=="paused"?"play":"pause");
                });
                add("Sync offset",std::to_string(party.offset)+" ms on this console","",[this]{
                    show("Sync offset","Positive values advance your copy relative to the room");
                    for(int delta:{-1000,-250,-50,0,50,250,1000})
                        add(delta?(delta>0?"+":"")+std::to_string(delta)+" ms":"Reset","","",[this,delta]{
                            party.offset=delta?std::clamp<int64_t>(party.offset+delta,-Party::maximum,Party::maximum):0;
                            back();partyMenu(false);
                        });
                });
            }
            add("Search libraries",r.host?"Choose a title to share":"Choose your copy of the title","",[this]{search();});
            if(r.host){
                add(r.locked?"Unlock room":"Lock room","Control who can join","",[this]{roomCommand("lock");});
                add(r.control=="host"?"Let everyone control playback":"Limit controls to host","Play, pause and seek","",[this]{roomCommand("setControl");});
                if(r.duration)add("Clear title","Remove the title from the room","",[this]{roomCommand("clearMedia");});
            }
            add("Leave room","Stop syncing this console","",[this]{party.leave();partyMenu(false);});
            if(r.host)add("End room","Disconnect everyone","",[this]{
                confirmed("End room","Close this Watch Together room for everyone?",[this]{roomCommand("end");});
            });
            for(auto &p:r.peers)add(p.name,p.state,p.host?"Host":p.id==party.peer?"You":"Guest",[this,p]{
                if(!party.room.host || party.peer==p.id){partyMenu(false);return;}
                show(p.name,p.state);
                add("Make host","Transfer room controls","",[this,p]{back();roomCommand("transferHost",p.id);});
                add("Remove participant","Disconnect from this room","",[this,p]{back();roomCommand("kick",p.id);});
            });
        }
        page.pos=std::clamp(pos,0,int(page.rows.size())-1);
    }
    void openPartyCopy(TitlePtr item){
        auto &s=party;
        if(s.state!=Party::Online || !s.room.duration || !item)return;
        s.selected=item;s.bound=false;s.startDeadline=Party::now()+45000;s.lastPosition=-1;s.lastSeek=0;
        if(!ProviderHostScreen::launchRecent(pickRef(item).c_str(),item->title.c_str(),s.target(Party::now())/1000.0)){
            s.selected.reset();page.hint="Could not open this copy. Check the media server.";
        }
    }
    void partyAction(TitlePtr item){
        if(party.state!=Party::Online || item->live || item->folder || item->duration<=0 ||
            item->duration>Party::maximum/1000 || item->id.rfind("track:",0)==0 || item->id.rfind("a:",0)==0 || !Party::validText(item->title,512) ||
            item->title.find("://")!=string::npos)return;
        auto epoch=party.room.epoch;
        auto code=party.room.code;
        if(party.room.duration){
            auto diff=item->duration*1000-party.room.duration;
            bool conflict=party.different(*item);
            add("Use this copy",party.description(),conflict?"Different title":std::abs(diff)>1500?"Different duration":"Matched",
                [this,item,epoch,code,diff,conflict]{
                auto open=[this,item,epoch,code]{
                    if(party.room.epoch==epoch && party.room.code==code)openPartyCopy(item);
                    else page.hint="The room changed. Choose a copy again.";
                };
                if(conflict || std::abs(diff)>1500){
                    string why=conflict?"The room selected "+party.description()+". ":"";
                    if(std::abs(diff)>1500)why+="Your copy differs by "+std::to_string(diff)+" ms. ";
                    confirmed(conflict?"Different title":"Different duration",why+"Play this copy anyway?",open);
                }
                else open();
            });
        }
        if(party.room.host)add("Share with room","Share title, catalog details and duration. Play your own copy.","",[this,item,code]{
            if(party.state!=Party::Online || !party.room.host || party.room.code!=code)return;
            auto m=Party::message("setMedia");
            cJSON_AddItemToObject(m.get(),"media",Party::descriptor(*item).release());cJSON_AddNumberToObject(m.get(),"positionMs",0);
            party.pending=item;partyPage=generation;party.send(m);page.hint="Waiting for the room to confirm…";
        });
    }
    template<class Player> bool chosenPlayer(Player *p)const{
        if(!party.selected || !p || !p->isActive() || p->isLiveSource())return false;
        auto &source=p->getSource();
        return source.provider==party.selected->provider && source.item_id==party.selected->id;
    }
    template<class Player> bool partyInput(Player *p,double seek){
        if(!party.bound || !chosenPlayer(p))return false;
        if(!party.permitted())return true;
        if(seek>=0)party.control("seek",int64_t(std::min(seek,604800.)*1000));
        else if(p->isPaused())party.control("play");
        else party.control("pause",int64_t(std::clamp(p->getPositionSeconds(),0.,604800.)*1000));
        return true;
    }
    template<class Player> void follow(Player *p,bool starting,int64_t t){
        auto &s=party;
        if(!s.selected){s.status("idle",0,t);return;}
        if(starting || !chosenPlayer(p)){
            if(!starting && (s.bound || t>=s.startDeadline)){
                s.selected.reset();s.bound=false;s.status("idle",0,t);return;
            }
            s.status("loading",0,t);return;
        }
        s.bound=true;
        if(p->isScrubbing())return;
        if(s.state!=Party::Online){if(!p->isPaused())p->setPaused(true);return;}
        auto length=p->getDurationSeconds(),position=p->getPositionSeconds();
        if(!(length>0 && length<=604800 && position>=0 && position<=604800)){s.status("loading",0,t);return;}
        int64_t duration=int64_t(length*1000),here=int64_t(position*1000);
        int64_t target=std::clamp<int64_t>(s.target(t),0,duration);
        bool running=s.room.phase=="playing" && t+s.shift>=s.room.at && target<duration;
        if(here!=s.lastPosition || !running){s.lastPosition=here;s.lastAdvance=t;}
        bool stalled=running && t-s.lastAdvance>1500;
        bool off=std::abs(here-target)>(running?750:200);
        if(off && t-s.lastSeek>1800){
            p->seekTo(target/1000.);s.lastSeek=t;
        }
        if(p->isPaused()==running)p->setPaused(!running);
        s.status(stalled?"buffering":off?"loading":"ready",duration,t);
    }
    template<class Player> void partyTick(Player *p,bool starting){
        if(party.state==Party::Off)return;
        auto t=Party::now();
        auto selection=party.pending;
        bool wasBound=party.bound && !starting && chosenPlayer(p);
        party.network(t);
        if(wasBound && !party.bound && !p->isPaused())p->setPaused(true);
        if(selection && party.selected==selection && !party.pending && !party.bound){
            if(visible && generation==partyPage && page.details)openPartyCopy(selection);
            else party.selected.reset();
        }
        follow(p,starting,t);
    }
