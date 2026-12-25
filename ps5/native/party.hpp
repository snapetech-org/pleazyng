// SPDX-License-Identifier: GPL-3.0-or-later
// OpenWatchParty wire protocol as used by packages/openwatchparty. All
// membership and sync state lives on the main thread and dies with the app.
struct Party {
    using Millis=int64_t;
    static constexpr Millis maximum=604800000;
    struct Peer {string id,name,state;bool host=false;};
    struct Room {
        string code,phase,control,media,series,kind;
        int year=-1,season=-1,episode=-1;
        Millis rev=0,epoch=-1,position=0,at=0,duration=0;
        double rate=1;
        vector<Peer> peers;
        bool host=false,locked=false;
    } room;
    struct Relay {
        string host,port="443",path;
        bool configure(string url){
            if(url.rfind("https://",0)!=0 || url.size()>384)return false;
            while(url.back()=='/')url.pop_back();
            if(url.size()<=8)return false;
            auto slash=url.find('/',8);
            auto server=url.substr(8,slash-8);
            auto colon=server.find(':');
            string name=server.substr(0,colon),number=colon==string::npos?"443":server.substr(colon+1);
            string prefix=slash==string::npos?"":url.substr(slash);
            if(name.empty() || name.size()>253 || number.empty() || number.size()>5 ||
               name.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-")!=string::npos ||
               number.find_first_not_of("0123456789")!=string::npos || !std::atoi(number.c_str()) ||
               std::atoi(number.c_str())>65535 || prefix.find("..")!=string::npos ||
               prefix.find_first_not_of("/abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-.~")!=string::npos)return false;
            host=name;port=number;path=prefix;return true;
        }
    } relay;
    PartySocket socket;
    enum State {Off,Connecting,Online,Retry} state=Off;
    string requested,name,peer,token,notice,previousStatus;
    TitlePtr selected,pending;
    bool dirty=false,bound=false,announced=false;
    Millis offset=0,startDeadline=0,lastSeek=0,lastPosition=-1,lastAdvance=0,nextPing=0,lastReport=0,
        latency=-1,shift=0,deadline=0,retryAt=0,retryEnd=0,pingId=0,opening=0,lastPong=0;
    std::map<Millis,Millis> sent;
    std::deque<std::pair<Millis,Millis>> samples;
    static Millis now(){
        return std::chrono::duration_cast<std::chrono::milliseconds>(
            std::chrono::steady_clock::now().time_since_epoch()).count();
    }
    static bool validText(const string& s,int cap){
        if(s.empty())return false;
        for(size_t i=0;i<s.size();){
            unsigned c=(unsigned char)s[i++];
            int extra=c<128?0:c>=194 && c<=223?1:c>=224 && c<=239?2:c>=240 && c<=244?3:-1;
            if(extra<0 || i+extra>s.size() || --cap<0)return false;
            if(extra)c&=(1u<<(6-extra))-1;
            for(int n=0;n<extra;++n){
                unsigned b=(unsigned char)s[i++];
                if((b&192)!=128)return false;
                c=(c<<6)|(b&63);
            }
            if((extra==2 && c<2048) || (extra==3 && c<65536) || (c>=0xd800 && c<=0xdfff) || c>0x10ffff ||
                c<32 || (c>=127 && c<=159) || c==0x61c || c==0x200e || c==0x200f ||
                (c>=0x202a && c<=0x202e) || (c>=0x2066 && c<=0x2069))return false;
        }
        return true;
    }
    static string code(string value){
        for(string sep:{"–","—","‐","‑","‒","−"," "," "," "}){
            size_t i;
            while((i=value.find(sep))!=string::npos)value.erase(i,sep.size());
        }
        string out;
        for(unsigned char c:value){
            if(c && std::strchr(" -\t\r\n",c))continue;
            if(c>='a' && c<='z')c-=32;
            if(!c || !std::strchr("23456789ABCDEFGHJKMNPQRSTUVWXYZ",c))return {};
            out+=char(c);
        }
        return out.size()==6?out:"";
    }
    static string region(const string& normalized){
        if(normalized.size()!=6)return {};
        char c=normalized.front();
        if(std::strchr("2345678",c))return "na";
        if(std::strchr("9ABCDEF",c))return "eu";
        if(std::strchr("GHJKMNP",c))return "asia";
        return {};
    }
    static Millis number(cJSON *o,const char *key,Millis upper=9007199254740991LL){
        auto v=prop(o,key);
        if(!cJSON_IsNumber(v) || !(v->valuedouble>=0 && v->valuedouble<=double(upper)))return -1;
        auto n=Millis(v->valuedouble);
        return double(n)==v->valuedouble?n:-1;
    }
    static bool canShareSeries(const TitleItem& item){
        return !item.movie && validText(item.series,512) && item.series.find("://")==string::npos;
    }
    static string roomTitle(const TitleItem& item){
        if(item.provider=="plex" && item.episode>=0 && canShareSeries(item)){
            string prefix=string("(E")+(item.episode<10?"0":"")+std::to_string(item.episode)+") ";
            if(item.title.size()>prefix.size() && item.title.rfind(prefix,0)==0)
                return item.title.substr(prefix.size());
        }
        return item.title;
    }
    // Share only descriptive catalogue information. Never send private
    // server, library, item or file identifiers to a relay.
    static Json descriptor(const TitleItem& item){
        Json media(cJSON_CreateObject(),cJSON_Delete);
        bool episode=canShareSeries(item);
        cJSON_AddStringToObject(media.get(),"kind",item.movie?"movie":episode?"episode":"video");
        cJSON_AddStringToObject(media.get(),"title",roomTitle(item).c_str());
        if(item.movie && item.year>0)cJSON_AddNumberToObject(media.get(),"year",item.year);
        if(episode){
            auto series=cJSON_CreateObject();
            cJSON_AddStringToObject(series,"title",item.series.c_str());
            cJSON_AddItemToObject(media.get(),"series",series);
            if(item.season>=0)cJSON_AddNumberToObject(media.get(),"season",item.season);
            if(item.episode>=0)cJSON_AddNumberToObject(media.get(),"episode",item.episode);
        }
        cJSON_AddNumberToObject(media.get(),"durationMs",item.duration*1000);
        return media;
    }
    string description()const{
        string text=room.series;
        if(room.season>=0)text+=" S"+std::to_string(room.season);
        if(room.episode>=0)text+=" E"+std::to_string(room.episode);
        if(!text.empty())text+=" · ";
        return text+room.media+(room.year>0?" ("+std::to_string(room.year)+")":"");
    }
    bool different(const TitleItem& item)const{
        auto same=[](const string& a,const string& b){
            return a.size()==b.size() && std::equal(a.begin(),a.end(),b.begin(),
                [](unsigned char x,unsigned char y){return std::tolower(x)==std::tolower(y);});
        };
        if(!same(roomTitle(item),room.media))return true;
        if(item.movie && room.kind=="episode")return true;
        if(canShareSeries(item) && room.kind=="movie")return true;
        return (item.year>0 && room.year>0 && item.year!=room.year) ||
            (item.season>=0 && room.season>=0 && item.season!=room.season) ||
            (item.episode>=0 && room.episode>=0 && item.episode!=room.episode) ||
            (canShareSeries(item) && !room.series.empty() && !same(item.series,room.series));
    }
    static bool identifier(const string& s,size_t max=16){
        return s.size() && s.size()<=max &&
            s.find_first_not_of("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")==string::npos;
    }
    static Json message(const char *type){
        Json j(cJSON_CreateObject(),cJSON_Delete);cJSON_AddStringToObject(j.get(),"type",type);return j;
    }
    void send(const Json& j){
        auto data=asJson(j.get());
        if(data.empty() || !socket.send(data))socket.closeSoon();
    }
    void leave(string reason=""){
        if(state==Online)send(message("leave"));
        socket.closeSoon();state=Off;dirty=true;room={};token.clear();peer.clear();requested.clear();
        selected.reset();pending.reset();bound=false;notice=reason;offset=0;previousStatus.clear();
    }
    void openRelay(Millis t){
        state=Connecting;deadline=t+15000;announced=false;latency=-1;shift=0;opening=0;nextPing=0;
        pingId=0;sent.clear();samples.clear();lastPong=t;dirty=true;
        if(!socket.open(relay.host,relay.port,relay.path))leave("Wait for the previous connection to close.");
    }
    void begin(const string& display,const string& join,const Relay& server){
        if(state!=Off || !validText(display,32) || server.host.empty() || (!join.empty() && code(join)!=join))return;
        name=display;requested=join;relay=server;retryEnd=0;notice="Connecting…";openRelay(now());
    }
    void handshake(){
        auto m=message(!token.empty()?"resume":requested.empty()?"create":"join");
        if(!token.empty()){
            cJSON_AddStringToObject(m.get(),"code",room.code.c_str());
            cJSON_AddStringToObject(m.get(),"peerId",peer.c_str());
            cJSON_AddStringToObject(m.get(),"token",token.c_str());
        }else{
            if(!requested.empty())cJSON_AddStringToObject(m.get(),"code",requested.c_str());
            cJSON_AddStringToObject(m.get(),"name",name.c_str());
#ifdef EVO_PLAYER_VERSION
            cJSON_AddStringToObject(m.get(),"client","Pleazyng-PS5/" EVO_PLAYER_VERSION);
#else
            cJSON_AddStringToObject(m.get(),"client","Pleazyng-PS5/1");
#endif
        }
        send(m);announced=true;
    }
    bool snapshot(cJSON *j,bool joining,Millis t){
        auto r=joining?prop(j,"room"):j;
        Room next;
        next.rev=number(r,"rev");next.epoch=number(r,"epoch");next.code=str(r,"code");
        if(next.rev<1 || next.epoch<0 || next.code.empty() || code(next.code)!=next.code ||
           (!room.code.empty() && room.code!=next.code) || (!requested.empty() && requested!=next.code))return false;
        if(!joining && (next.rev<=room.rev || next.epoch<room.epoch))return true;
        auto you=prop(j,"you");
        string me=joining?str(you,"peerId"):peer,credential=joining?str(you,"token"):token;
        if(joining && (str(j,"code")!=next.code || !identifier(me) || (!peer.empty() && me!=peer) ||
           !identifier(credential,43) || credential.size()!=43 || number(j,"serverTime")<0))return false;
        next.at=number(r,"atMs");next.position=number(r,"positionMs",maximum);
        next.control=str(r,"control");next.phase=str(r,"phase");
        auto rate=prop(r,"rate"),people=prop(r,"participants"),waiting=prop(r,"waitingOn");
        if(!cJSON_IsArray(people) || !cJSON_IsArray(waiting) || next.at<0 || next.position<0 ||
           (next.control!="host" && next.control!="everyone") || !cJSON_IsBool(prop(r,"locked")) ||
           (next.phase!="idle" && next.phase!="paused" && next.phase!="playing" && next.phase!="waiting") ||
           (next.phase=="idle" && next.position) || (next.phase!="waiting" && waiting->child) ||
           !cJSON_IsNumber(rate) || !(rate->valuedouble>=0.5 && rate->valuedouble<=2))return false;
        next.rate=rate->valuedouble;next.locked=cJSON_IsTrue(prop(r,"locked"));
        int hosts=0;
        std::set<string> ids;
        for(auto p=people->child;p;p=p->next){
            Peer person{str(p,"peerId"),str(p,"name"),str(p,"player"),bool(cJSON_IsTrue(prop(p,"host")))};
            if(!validText(person.name,32) || !identifier(person.id) || !ids.insert(person.id).second ||
                !cJSON_IsBool(prop(p,"connected")) || !cJSON_IsBool(prop(p,"host")) ||
                (person.state!="idle" && person.state!="loading" && person.state!="ready" && person.state!="buffering"))return false;
            if(!cJSON_IsTrue(prop(p,"connected")))person.state="disconnected";
            if(person.host)++hosts;
            if(person.id==me)next.host=person.host;
            next.peers.push_back(person);
        }
        if(hosts!=1 || !ids.count(me))return false;
        bool changed=room.epoch!=next.epoch;
        if(joining || changed){
            auto media=prop(j,"media");
            if(cJSON_IsObject(media)){
                next.duration=number(media,"durationMs",maximum);next.media=str(media,"title");
                next.series=str(prop(media,"series"),"title");next.kind=str(media,"kind");
                if(next.kind!="movie" && next.kind!="episode" && next.kind!="video")return false;
                if(next.kind=="episode" && next.series.empty())return false;
                next.year=int(number(media,"year",9999));
                next.season=int(number(media,"season",99999));next.episode=int(number(media,"episode",99999));
                if(next.duration<1 || !validText(next.media,512) || (!next.series.empty() && !validText(next.series,512)))return false;
            }else if(!cJSON_IsNull(media))return false;
        }else{
            next.media=room.media;next.series=room.series;next.duration=room.duration;next.kind=room.kind;
            next.year=room.year;next.season=room.season;next.episode=room.episode;
        }
        if((next.phase=="idle")!=next.media.empty())return false;
        if(changed){
            offset=0;bound=false;selected.reset();lastSeek=0;lastPosition=-1;
            if(pending && roomTitle(*pending)==next.media && pending->duration*1000==next.duration &&
                (!canShareSeries(*pending) || (pending->series==next.series &&
                    pending->season==next.season && pending->episode==next.episode)) &&
                (!pending->movie || (next.kind=="movie" && (pending->year<=0 || pending->year==next.year))))
                selected=pending;
            pending.reset();
        }
        if(!next.host)pending.reset();
        if(joining){
            peer=me;token=credential;state=Online;retryEnd=0;previousStatus.clear();lastReport=0;
            if(latency<0)shift=number(j,"serverTime")-t;
        }
        room=std::move(next);notice.clear();dirty=true;return true;
    }
    // Bound nesting before entering the recursive JSON parser in the player.
    static bool envelope(const string& s){
        if(s.empty() || s.size()>65536 || s.find('\0')!=string::npos || s.find("\\u0000")!=string::npos)return false;
        bool quoted=false,escaped=false,ended=false;
        int depth=0;
        for(char c:s){
            if(escaped){escaped=false;continue;}
            if(quoted && c=='\\'){escaped=true;continue;}
            if(c==' ' || c=='\r' || c=='\n' || c=='\t')continue;
            if(ended || (!depth && c!='{'))return false;
            if(c=='"')quoted=!quoted;
            if(quoted)continue;
            if((c=='{' || c=='[') && ++depth>24)return false;
            if(c=='}' || c==']'){if(--depth<0)return false;ended=depth==0;}
        }
        return ended && !quoted;
    }
    void receive(const string& payload,Millis t){
        if(!envelope(payload)){leave("Invalid relay message");return;}
        Json j(cJSON_ParseWithLength(payload.c_str(),payload.size()),cJSON_Delete);
        auto o=j.get();auto type=str(o,"type");
        if(type=="pong"){
            auto it=sent.find(number(o,"id"));
            auto server=number(o,"serverTime");
            if(it==sent.end() || server<0)return;
            Millis dt=t-it->second;
            sent.erase(it);
            if(dt<0 || dt>1000)return;
            lastPong=t;
            auto estimate=server-(t-dt+dt/2);
            if(latency>=0 && std::abs(estimate-shift)>(dt+latency)/2+100)samples.clear();
            samples.emplace_back(dt,estimate);
            if(samples.size()>8)samples.pop_front();
            auto best=std::min_element(samples.begin(),samples.end());
            latency=best->first;shift=best->second;return;
        }
        if(type=="closed"){leave("Room closed");return;}
        if(type=="error"){
            auto error=str(o,"code");
            notice=identifier(error,48)?error:"Relay refused the request";
            if(state==Connecting)leave(notice);
            if(str(o,"re")=="setMedia")pending.reset();
            dirty=true;return;
        }
        if((type=="joined" && state==Connecting) || (type=="room" && state==Online)){
            if(!snapshot(o,type=="joined",t))leave("Invalid room information");
        }
    }
    bool network(Millis t){
        if(state==Off)return false;
        if(state==Retry){
            if(t>retryEnd)leave("The room could not be reached.");
            else if(t>=retryAt && socket.finished())openRelay(t);
            return false;
        }
        if(socket.ready() && t>=nextPing){
            if(!opening)opening=t;
            auto m=message("ping");cJSON_AddNumberToObject(m.get(),"id",++pingId);
            sent[pingId]=t;if(sent.size()>8)sent.erase(sent.begin());
            send(m);nextPing=pingId<3?t+500:pingId==3?opening+5000:t+5000;
        }
        for(auto &data:socket.drain()){
            receive(data,t);
            if(state==Off)return false;
        }
        if(state==Connecting && !announced && latency>=0)handshake();
        if(socket.finished() || t-lastPong>15000 || (state==Connecting && t>deadline)){
            socket.closeSoon();
            if(token.empty())leave("Could not reach the relay. Check the network, certificates and system clock.");
            else{
                if(!retryEnd)retryEnd=t+300000;
                state=Retry;retryAt=t+2500;notice="Reconnecting…";dirty=true;
            }
        }
        return state==Online;
    }
    bool permitted()const{return state==Online && (room.host || room.control=="everyone");}
    Millis target(Millis t)const{
        Millis elapsed=room.phase=="playing"?std::max<Millis>(0,t+shift-room.at):0;
        return std::clamp<Millis>(room.position+Millis(elapsed*room.rate)+offset,0,room.duration);
    }
    void control(const char *type,Millis at=-1){
        if(!permitted() || !room.duration)return;
        auto m=message(type);
        if(at>=0)cJSON_AddNumberToObject(m.get(),"positionMs",std::clamp<Millis>(at-offset,0,room.duration));
        send(m);
    }
    void status(const char *player,Millis duration,Millis t){
        if(state!=Online)return;
        auto m=message("status");
        cJSON_AddNumberToObject(m.get(),"epoch",room.epoch);
        cJSON_AddStringToObject(m.get(),"player",player);
        cJSON_AddNumberToObject(m.get(),"offsetMs",offset);
        if(!room.duration)cJSON_AddItemToObject(m.get(),"match",cJSON_CreateNull());
        else{
            auto match=cJSON_CreateObject();
            Millis delta=duration-room.duration;
            cJSON_AddStringToObject(match,"state",duration?(std::abs(delta)<=1500 && selected && !different(*selected)?"matched":"mismatched"):
                selected?"searching":"unavailable");
            if(duration)cJSON_AddNumberToObject(match,"deltaMs",delta);
            cJSON_AddItemToObject(m.get(),"match",match);
        }
        auto key=asJson(m.get());
        if(!previousStatus.empty() && t-lastReport<(previousStatus==key?15000:250))return;
        if(latency>=0)cJSON_AddNumberToObject(m.get(),"rttMs",latency);
        previousStatus=key;lastReport=t;send(m);
    }
};
