// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "library.hpp"
#include "playback_stats.h"
#include "dv_output.h"
#include "dv_hdmi.hpp"
#include "pdf.hpp"
#include "tabs.hpp"
#include "tv.hpp"
#include "multiview.hpp"
#include "console_video.hpp"
#include "direct.hpp"
#include <cerrno>
#include <chrono>
#include <ctime>
#include <set>
#include <deque>
#include <random>
#include <openssl/sha.h>
#include "party_socket.hpp"
#include "evo_data_path.h"
#include "evo_keyboard.h"
#include "evo_net.h"
#include "evo_provider.h"
#include "cJSON.h"
#include "private_gateway.hpp"
#include "qrcodegen.h"
extern "C" {
#include <libavutil/base64.h>
}
#include <dirent.h>
#include <sys/stat.h>
#include <cstdlib>
#include <functional>
#include <utility>
#include <limits>
#define STB_IMAGE_STATIC
#define STB_IMAGE_IMPLEMENTATION
#define STBI_ONLY_JPEG
#define STBI_ONLY_PNG
#define STBI_ONLY_BMP
#define STBI_MAX_DIMENSIONS 8192
#include "../../stb_image.h"

extern "C" int evo_plex_art_auth_header(const char*,char*,size_t);
extern "C" int pleazyng_media_server(int,char*,size_t,char*,size_t,char*,size_t);
extern "C" int pleazyng_plex_pin_seconds(void);
extern "C" int pleazyng_plex_album(const char*,char*,size_t,char*,size_t);
extern "C" int pleazyng_plex_download(const char*,const char*);
extern "C" void pleazyng_secret_input(const char*,evo_keyboard_cb,void*);
extern "C" int sceSystemServiceLoadExec(const char*, const char**);

extern "C" unsigned pleazyng_neural_count(void);
extern "C" unsigned pleazyng_anvil_count(void);
extern "C" int pleazyng_anvil_sample(plz_anvil_stats*);
extern "C" int pleazyng_last_display(int*,int*,int*);
extern "C" void pleazyng_fel_set(int);
extern "C" unsigned pleazyng_fel_count(int);

namespace plz {
using namespace evo;
using Action=std::function<void()>;
using Json=std::unique_ptr<cJSON, decltype(&cJSON_Delete)>;
inline PrivateGateway& privateGateway(){static PrivateGateway gateway;return gateway;}
inline cJSON* prop(cJSON* item,const char* name){
    return item ? cJSON_GetObjectItemCaseSensitive(item,name) : nullptr;
}
inline string str(cJSON* item,const char* name) {
    auto s=prop(item,name);return s && cJSON_IsString(s) && s->valuestring ? s->valuestring : "";
}
inline string asJson(cJSON* obj) {
    char* raw=cJSON_PrintUnformatted(obj);
    string result=raw ? raw : "";std::free(raw);return result;
}
inline string readSmall(const string& path,size_t max) {
    Archive::File file(std::fopen(path.c_str(),"rb"),std::fclose);
    if(!file || std::fseek(file.get(),0,SEEK_END))return {};
    long n=std::ftell(file.get());
    if(n<=0 || (size_t)n>max || std::fseek(file.get(),0,SEEK_SET))return {};
    string data((size_t)n,0);
    if(std::fread(data.data(),1,data.size(),file.get())!=data.size())return {};
    return data;
}
struct TitleItem {
    string provider,name,id,title,facts,summary,art;
    int64_t resume,duration;
    bool played,favorite,folder,live;
    bool movie=false;
    string series{};
    int year=0,season=-1,episode=-1;
};
using TitlePtr=std::shared_ptr<TitleItem>;
#include "party.hpp"
struct Row {
    string label,detail,badge;Action choose;
    string cover{};
    TitlePtr item=nullptr;
    string kind{};
    int index=-1,year=0;
};
struct Browse {
    vector<Row> original;
    string kind,source,state,term,query,notice,summary,provider,parent;
    int sort=0;
    bool errors=false;
};
struct Page {string title,hint;vector<Row> rows;int pos=0;std::shared_ptr<plztv::Details> details=nullptr;bool gallery=false,homeFeed=false;
    bool queryHistory=false,partyMenu=false;
    string downloadsDir{},albumSource{},albumBase{},audioDirectory{};
    std::shared_ptr<Browse> browse=nullptr;
};
struct Hub {
    // Network callbacks run on the main thread. A replaced screen owns none of
    // the previous screen's callbacks, including a late sign-in response.
    unsigned generation=0;
    bool visible=false, busy=false,loaded=false;
    string privatePairCode;
    vector<uint32_t> privateQr;
    int privateQrSize=0;
    Page page;
    vector<Page> history;
    std::function<void(string)> submit;
    string submitted;
    bool sensitive=false;
    string login,session,store="play",server,apiKey;
    vector<string> feeds,panes;
    Archive book;
    PdfReader pdf;
    vector<string> parts,text;
    int part=0,line=0;
    bool reading=false,large=false,comic=false;
    string bookName,loading="Connecting";
    vector<uint32_t> picture;
    int pw=0,ph=0;
    Mosaic mosaic;
    std::map<string,std::pair<int,int>> positions;

    bool autoFel=true;
#include "picks.hpp"
#include "tv_navigation.hpp"
#include "home_feed.hpp"
#include "find_next.hpp"
#include "connectors.hpp"
    void playbackDiagnostics(){
        show("Playback diagnostics","Last measurements on this console. Counts reset on app exit.");
        auto refresh=[this]{back();playbackDiagnostics();};
        int range=0,w=0,h=0;
        auto display=pleazyng_last_display(&range,&w,&h);
        string mode=display==1?"HDR10":display==2?"SDR  /  HDR10 unavailable":
                    display==3?"SDR  /  HDR output off":display==4?"SDR":"No video observed";
        add("Player output",mode,"Scanout",refresh);
        string screen=range==1?"SDR":range==2?"HDR":"Unknown";
        if(w>0 && h>0)screen+="  /  "+std::to_string(w)+" x "+std::to_string(h);
        add("Display status",screen,"VideoOut",refresh);
        add("Dolby Vision Profile 7",std::to_string(pleazyng_fel_count(1))+" reconstructed  /  "+
            std::to_string(pleazyng_fel_count(0))+" base layer.","FEL",refresh);
        auto dv=pleazyng_dv_status();
        string result="Use the next Profile 7 FEL frame. No pixels are saved.";
        if(dv.state==PLZ_DV_ARMED)result="Waiting for a matching Profile 7 frame and enhancement layer";
        if(dv.state==PLZ_DV_PROCESSING)result="Packing the current frame";
        if(dv.state==PLZ_DV_UNSUPPORTED_METADATA)result="Unsupported or incomplete display metadata";
        if(dv.state==PLZ_DV_INVALID_FRAME)result="Invalid picture or time stamp";
        if(dv.state==PLZ_DV_NO_MEMORY)result="Insufficient memory for a full-size carrier";
        if(dv.state==PLZ_DV_NO_PAIR)result="Could not reconstruct both layers";
        if(dv.state==PLZ_DV_PACKED)result=std::to_string(dv.width)+" x "+std::to_string(dv.height)+
            "  /  12-bit carrier  /  "+std::to_string(dv.packets)+" metadata packets";
        if(dv.probeVic)result+="  /  VIC "+std::to_string(dv.probeVic)+" queued in memory";
        if(dv.probeVic && pleazyng_dv_tiled())result+="  /  Tiled RGB verified";
        if(dv.probeVic && pleazyng_dv_observed())result+="  /  Compatibility flip confirmed";
        add("Test Dolby Vision carrier",result,dv.state==PLZ_DV_PACKED?"Packed":"Test",
            [refresh]{int read=0;plzdv::requestProbe(liveSink(read));refresh();});
        add("Dolby Vision HDMI","VideoOut has no Standard DV signalling control. Playback stays in "+mode,
            "Unavailable",refresh);
        plz_anvil_stats sample{};
        if(pleazyng_anvil_sample(&sample)){
            auto ms=[](int64_t us){return std::to_string(us/1000)+"."+std::to_string((us%1000)/100)+" ms";};
            string model=sample.quality==2 || sample.quality==4?"ANVIL-M":"ANVIL-S";
            if(sample.quality>=3)model+=" Fast";
            add(model+"  "+std::to_string(sample.width)+" x "+std::to_string(sample.height),
                ms(sample.latest)+" last attempt  /  "+ms(sample.interval)+" source interval",
                sample.latest>sample.interval?"Late":"In budget",refresh);
            if(sample.graph_width && sample.graph_height)
                add("Model input","Padded dimensions used for inference",
                    std::to_string(sample.graph_width)+" x "+std::to_string(sample.graph_height),refresh);
            add("ANVIL timing",ms(sample.total/sample.frames)+" average per attempt  /  "+ms(sample.maximum)+" slowest",
                std::to_string(sample.aborted)+" stopped  /  "+std::to_string(sample.late)+" late of "+std::to_string(sample.frames),refresh);
            add("ANVIL corrections",std::to_string(sample.frames-sample.aborted)+" applied",
                std::to_string(sample.skipped)+" skipped during recovery",refresh);
        }else add("ANVIL","No model attempts measured this session","",refresh);
        bool found=false;
        for(int i=0;i<4;i++){
            auto s=mosaic.stats(i);
            if(!s.decoded)continue;
            found=true;
            string decoder=s.recovered?"Reverted to FFmpeg":s.nativeFrames?"PS5 decoder":"FFmpeg";
            add("Multiview pane "+std::to_string(i+1),decoder+"  ·  "+std::to_string(s.submitted)+" submitted  /  "+
                std::to_string(s.decoded)+" decoded  /  "+std::to_string(s.direct)+" direct",
                std::to_string(s.width)+" x "+std::to_string(s.height),refresh);
            if(s.submitted>2 && s.span>0){
                auto tenths=(10000LL*(s.submitted-2)+s.span/2)/s.span;
                add("Pane "+std::to_string(i+1)+" timing",std::to_string(tenths/10)+"."+
                std::to_string(tenths%10)+" fps  /  "+std::to_string(s.span)+
                " ms from second to last picture",std::to_string(s.longestGap)+" ms max gap",refresh);
            }
        }
        if(!found)add("Multiview","No video panes measured this session","",refresh);
        int read=0;
        auto live=liveSink(read);
        auto liveModes=carrierModes(live,dv);
        add("Connected HDMI display",read==PLZ_EDID_UNAVAILABLE?"Live EDID query unavailable":
            read==PLZ_EDID_READ_FAILED?"VideoOut could not read the connected display":
            plzdv::sinkDescription(live.status),
            liveModes.empty()?"Diagnostic":("VIC"+liveModes),refresh);
        auto sink=capturedSink();
        if(sink.status!=plzdv::SinkStatus::Unknown){
            string modes=carrierModes(sink,dv);
            add("Saved HDMI display data",plzdv::sinkDescription(sink.status),
                modes.empty()?"Capture only":"VIC"+modes,refresh);
        }
        add("Save measurements","Write local playback counters without account details, URLs or titles","JSON",
            [this]{exportPlayback();});
    }
    static string carrierModes(const plzdv::Sink& sink,const plz_dv_report& dv){
        string modes;
        if(dv.state==PLZ_DV_PACKED)
            for(unsigned vic:{16,31,32,33,34,93,94,95,96,97})
                if(plzdv::signal(sink,vic,dv.width,dv.height))modes+=" "+std::to_string(vic);
        return modes;
    }
    static plzdv::Sink liveSink(int& read){
        std::array<uint8_t,PLZ_VIDEOOUT_EDID_BYTES> reply{};
        read=pleazyng_read_videoout_edid(reply.data());
        if(read!=PLZ_EDID_READ)return {};
        return plzdv::parseVideoOutEdid(reply.data(),reply.size());
    }
    // A saved EDID is for offline diagnosis only. Never use a capture as
    // authority to enable an output mode on a connected display.
    static plzdv::Sink capturedSink(){
        auto data=readSmall(evo_data_path("hdmi-edid.bin"),32768);
        return plzdv::parseEdid(reinterpret_cast<const uint8_t*>(data.data()),data.size());
    }
    void exportPlayback(){
        Json root(cJSON_CreateObject(),cJSON_Delete);
        auto* panes=cJSON_CreateArray();
        if(!root || !panes){cJSON_Delete(panes);page.hint="Unable to prepare measurements";return;}
        cJSON_AddItemToObject(root.get(),"panes",panes);
        auto number=[](cJSON *obj,const char *key,double value){cJSON_AddNumberToObject(obj,key,value);};
        int range=0,w=0,h=0;
        int display=pleazyng_last_display(&range,&w,&h);
        number(root.get(),"schema",1);
        auto dv=pleazyng_dv_status();
        number(root.get(),"dvCarrierState",dv.state);
        number(root.get(),"dvProbeVic",dv.probeVic);
        number(root.get(),"dvCompatibilityFlip",pleazyng_dv_observed());
        number(root.get(),"dvTiledVerified",pleazyng_dv_tiled());
        auto flips=pleazyng_flip_stats();
        number(root.get(),"videoOutSubmitted",flips.submitted);
        number(root.get(),"videoOutRetired",flips.retired);
        number(root.get(),"videoOutRejected",flips.rejected);
        number(root.get(),"videoOutTimeouts",flips.timeouts);
        number(root.get(),"videoOutLate",flips.late);
        number(root.get(),"videoOutFenceTimeouts",flips.fenceTimeouts);
        number(root.get(),"dvCarrierWidth",dv.width);number(root.get(),"dvCarrierHeight",dv.height);
        number(root.get(),"dvCarrierPackets",dv.packets);
        auto sink=capturedSink();
        number(root.get(),"dvEdidCapture",int(sink.status));
        int read=0;
        auto live=liveSink(read);
        number(root.get(),"dvEdidLiveRead",read);
        number(root.get(),"dvEdidLive",int(live.status));
        auto exportSignals=[&](const plzdv::Sink& target,const char *key){
            if(dv.state!=PLZ_DV_PACKED || target.status!=plzdv::SinkStatus::Standard)return;
            auto* packets=cJSON_CreateArray();
            if(packets)cJSON_AddItemToObject(root.get(),key,packets);
            if(packets)for(unsigned vic:{16,31,32,33,34,93,94,95,96,97}){
                auto bytes=plzdv::signal(target,vic,dv.width,dv.height);
                if(!bytes || !bytes->intact())continue;
                auto* entry=cJSON_CreateObject();
                if(!entry)break;
                cJSON_AddItemToArray(packets,entry);number(entry,"vic",vic);
                auto append=[&](const char* name,const auto& frame){
                    auto* out=cJSON_CreateArray();
                    if(out)cJSON_AddItemToObject(entry,name,out);
                    if(out)for(auto byte:frame)cJSON_AddItemToArray(out,cJSON_CreateNumber(byte));
                };
                append("vendor",bytes->vendor);append("avi",bytes->avi);
                append("vendorIsland",plzdv::encodeIsland(bytes->vendor));
                append("aviIsland",plzdv::encodeIsland(bytes->avi));
            }
        };
        exportSignals(sink,"dvInfoFrames");
        exportSignals(live,"dvLiveInfoFrames");
        number(root.get(),"playerMode",display);number(root.get(),"videoOutRange",range);
        number(root.get(),"displayWidth",w);number(root.get(),"displayHeight",h);
        number(root.get(),"felReconstructed",pleazyng_fel_count(1));number(root.get(),"felBase",pleazyng_fel_count(0));
        plz_anvil_stats a{};
        if(pleazyng_anvil_sample(&a)){
            auto *o=cJSON_CreateObject();
            if(!o){page.hint="Unable to prepare measurements";return;}
            cJSON_AddItemToObject(root.get(),"anvil",o);
            number(o,"quality",a.quality);number(o,"width",a.width);number(o,"height",a.height);
            number(o,"graphWidth",a.graph_width);number(o,"graphHeight",a.graph_height);
            number(o,"frames",a.frames);number(o,"aborted",a.aborted);number(o,"skipped",a.skipped);number(o,"late",a.late);number(o,"slowestUs",a.maximum);
            number(o,"totalUs",a.total);number(o,"budgetUs",a.budget);
        }
        for(int i=0;i<4;i++){
            auto s=mosaic.stats(i);
            if(!s.decoded)continue;
            auto *o=cJSON_CreateObject();
            if(!o){page.hint="Unable to prepare measurements";return;}
            cJSON_AddItemToArray(panes,o);
            number(o,"pane",i+1);number(o,"width",s.width);number(o,"height",s.height);
            number(o,"decoded",s.decoded);number(o,"submitted",s.submitted);number(o,"native",s.nativeFrames);
            number(o,"directTextures",s.direct);
            number(o,"recovered",s.recovered);number(o,"longestGapMs",s.longestGap);number(o,"spanMs",s.span);number(o,"sourceSpanMs",s.sourceSpan);
        }
        string path=evo_data_path("pleazyng-playback.json"),tmp=path+".tmp",data=asJson(root.get());
        auto *out=data.empty()?nullptr:std::fopen(tmp.c_str(),"wb");
        bool ok=out && std::fwrite(data.data(),1,data.size(),out)==data.size();
        if(out)ok=std::fclose(out)==0 && ok;
        if(!ok || std::rename(tmp.c_str(),path.c_str())){
            std::remove(tmp.c_str());page.hint="Could not write playback measurements";return;
        }
        page.hint="Saved "+path;
    }
    void playbackSettings(bool remember=true){
        show("Playback","Changes take effect when opening a video",remember);
        add("Playback diagnostics","Display mode, ANVIL timing and Multiview frame counts","",[this]{playbackDiagnostics();});
        add("Dolby Vision Profile 7","Use embedded FEL reconstruction when compatible",autoFel?"Auto":"Off",[this]{
            autoFel=!autoFel;pleazyng_fel_set(autoFel);save();playbackSettings(false);
        });
        add("Multiview recordings",mosaic.keepPictures?"Buffer under load to retain frames. Live streams follow broadcast time.":
            "Catch up to the playback clock by skipping late pictures.",mosaic.keepPictures?"Keep frames":"Catch up",[this]{
                mosaic.keepPictures=!mosaic.keepPictures;save();playbackSettings(false);
            });
        add("Profile 7 frames this session",std::to_string(pleazyng_fel_count(1))+" reconstructed  /  "+
            std::to_string(pleazyng_fel_count(0))+" base layer","Experimental",[]{
        });
        add("Motion smoothing","Neural and ANVIL in player settings   /   "+std::to_string(pleazyng_anvil_count())+" ANVIL frames",
            std::to_string(pleazyng_neural_count())+" generated",[]{
            if(auto sm=Application::getInstance().getScreenManager())sm->navigateTo(ScreenId::Settings);
        });
    }
    void save(){
        Json j(cJSON_CreateObject(),cJSON_Delete);
        cJSON_AddItemToObject(j.get(),"catalogList",cJSON_CreateBool(catalogList));
        cJSON_AddNumberToObject(j.get(),"libraryDensity",appearance.density);
        cJSON_AddItemToObject(j.get(),"reduceTransparency",cJSON_CreateBool(appearance.solid));
        cJSON_AddItemToObject(j.get(),"reduceMotion",cJSON_CreateBool(appearance.still));
        cJSON_AddItemToObject(j.get(),"homeClock",cJSON_CreateBool(appearance.clock));
        cJSON_AddItemToObject(j.get(),"posterBadges",cJSON_CreateBool(appearance.badges));
        cJSON_AddNumberToObject(j.get(),"directHeight",pcQuality.height);
        cJSON_AddNumberToObject(j.get(),"directFps",pcQuality.fps);
        cJSON_AddItemToObject(j.get(),"directHevc",cJSON_CreateBool(pcQuality.hevc));
        if(!sunshine.empty())cJSON_AddStringToObject(j.get(),"sunshine",sunshine.c_str());
        writeRules(j.get());writeHomePrefs(j.get());writeDecisions(j.get());gridWrite(j.get());writeMarks(j.get());writePicks(j.get());
        auto* urls=cJSON_CreateArray();auto* marks=cJSON_CreateArray();
        cJSON_AddItemToObject(j.get(),"subscriptions",urls);
        cJSON_AddItemToObject(j.get(),"progress",marks);
        cJSON_AddItemToObject(j.get(),"keepPictures",cJSON_CreateBool(mosaic.keepPictures));
        cJSON_AddItemToObject(j.get(),"autoFel",cJSON_CreateBool(autoFel));
        cJSON_AddStringToObject(j.get(),"server",server.c_str());
        cJSON_AddStringToObject(j.get(),"startup",startup.c_str());
        for(auto& url:feeds)cJSON_AddItemToArray(urls,cJSON_CreateString(url.c_str()));
        for(auto& v:positions){
            auto* mark=cJSON_CreateObject();
            cJSON_AddStringToObject(mark,"path",v.first.c_str());
            cJSON_AddNumberToObject(mark,"part",v.second.first);
            cJSON_AddNumberToObject(mark,"line",v.second.second);
            cJSON_AddItemToArray(marks,mark);
        }
        string path=evo_data_path("pleazyng-library.json"), tmp=path+".tmp", data=asJson(j.get());
        if(data.empty())return;
        auto* f=std::fopen(tmp.c_str(),"wb");
        if(!f){page.hint="Unable to save this library";return;}
        bool ok=std::fwrite(data.data(),1,data.size(),f)==data.size();
        ok=std::fclose(f)==0 && ok;
        if(!ok || std::rename(tmp.c_str(),path.c_str()))page.hint="Changes available for this session only";
    }
    void load() {
        if(loaded)return;
        loaded=true;
        auto data=readSmall(evo_data_path("pleazyng-library.json"),512*1024);
        if(data.empty())return;
        Json j(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
        mosaic.keepPictures=!cJSON_IsFalse(prop(j.get(),"keepPictures"));
        autoFel=!cJSON_IsFalse(prop(j.get(),"autoFel"));
        pleazyng_fel_set(autoFel);
        readHomePrefs(j.get());readDecisions(j.get());
        catalogList=cJSON_IsTrue(prop(j.get(),"catalogList"));
        auto* density=prop(j.get(),"libraryDensity");
        if(cJSON_IsNumber(density) && density->valueint>=1 && density->valueint<=5)
            appearance.density=density->valueint;
        appearance.solid=cJSON_IsTrue(prop(j.get(),"reduceTransparency"));
        appearance.still=cJSON_IsTrue(prop(j.get(),"reduceMotion"));
        appearance.clock=!cJSON_IsFalse(prop(j.get(),"homeClock"));
        appearance.badges=!cJSON_IsFalse(prop(j.get(),"posterBadges"));
        pcQuality={};
        auto* size=prop(j.get(),"directHeight");
        auto* rate=prop(j.get(),"directFps");
        if(cJSON_IsNumber(size))pcQuality.height=size->valueint;
        else if(auto* legacy=prop(j.get(),"directFullHd"))pcQuality.height=cJSON_IsTrue(legacy)?1080:720;
        if(cJSON_IsNumber(rate))pcQuality.fps=rate->valueint;
        pcQuality.hevc=!cJSON_IsFalse(prop(j.get(),"directHevc"));
        if(!pcQuality.valid())pcQuality={};
        string host,address=str(j.get(),"sunshine");int port=0;
        if(pcAddress(address,host,port))sunshine=address;
        gridRead(prop(j.get(),"multiview"));readMarks(j.get());readPicks(j.get());
        auto preferred=str(j.get(),"startup");
        for(string id:plztv::startup)if(preferred==id)startup=id;
        auto saved=str(j.get(),"server");
        if(web(saved) && saved.rfind("https://",0)==0 && saved.find_first_of("?#")==string::npos)server=saved;
        auto* urls=prop(j.get(),"subscriptions");auto* marks=prop(j.get(),"progress");
        for(auto* u=urls?urls->child:nullptr;u && feeds.size()<64;u=u->next)
            if(cJSON_IsString(u) && u->valuestring && web(u->valuestring) &&
               !std::strncmp(u->valuestring,"https://",8) && !std::strpbrk(u->valuestring,"?#"))feeds.emplace_back(u->valuestring);
        readRules(j.get());
        for(auto* m=marks?marks->child:nullptr;m && positions.size()<256;m=m->next){
            auto *p=prop(m,"part"),*l=prop(m,"line");string path=str(m,"path");
            if(p && l && !path.empty())positions[path]={std::clamp(p->valueint,0,9999),std::clamp(l->valueint,0,60000)};
        }
    }
    void show(string title,string hint,bool remember=true){
        if(page.homeFeed && dashboard)dropHomeArt();
        if(remember && (!page.rows.empty() || page.browse) && history.size()<40)history.push_back(std::move(page));
        page={title,hint,{},0};++generation;busy=false;
    }
    void add(string label,string detail,string badge,Action choose,string cover={},TitlePtr item=nullptr,string kind={},int year=0) {
        if(page.rows.size()<1520)page.rows.push_back({std::move(label),std::move(detail),std::move(badge),std::move(choose),std::move(cover),std::move(item),std::move(kind),-1,year});
    }
    void back(){
        cancelPairing();
        if(game.live()){endGame("Game closed");abandonResolution();return;}
        if(pcMenu){computer.stop();pcMenu=false;}
        if(page.title=="Remote libraries"){remoteAuth.clear();remoteBase.clear();}
        sensitive=false;abandonResolution();loading="Connecting";
        ++generation;busy=false;submit=nullptr;submitted.clear();
        if(toolsOpen){closeTools();return;}
        if(mosaic.active){mosaic.close();return;}
        if(reading){
            pdf.close();remotePages.clear();zoom=0;illustration=false;
            if(photoActive){
                photoActive=slideshow=false;comic=false;
            }else if(!parts.empty()){
                if(positions.size()>=256 && !positions.count(book.path))positions.erase(positions.begin());
                positions[book.path]={part,line};save();
            }
            reading=false;picture.clear();book={};parts.clear();text.clear();figures.clear();return;
        }
        if(history.empty()){dashboard.reset();visible=false;page={};return;}
        page=std::move(history.back());history.pop_back();
        if(page.browse && !page.browse->state.empty())applyBrowse();
        if(inDeck()){deckDirty=true;updateDeck();}
        if(page.homeFeed && dashboard){dashboard->dirty=true;section=tabIndex("discover");updateHome();}
    }
    void leave(){
        if(!privatePairCode.empty())cancelPrivatePairing();
        closeTools();
        if(mosaic.reading)mosaic.close();
        if(game.live() || mosaic.active || reading || sensitive || pcMenu)back();
        abandonResolution();
        ++generation;busy=false;submit=nullptr;submitted.clear();
    }
    void prompt(const char* title,std::function<void(string)> fn,bool secret=false){
        submit=std::move(fn);
        auto capture=[](const char* val,void* user){
            auto h=static_cast<Hub*>(user);
            if(h->visible && h->submit && val)h->submitted=val;
        };
        if(secret)pleazyng_secret_input(title,capture,this);
        else evo_keyboard_open(title,"",510,capture,this);
    }
    void update(){
        pollPairing();
        if(party.dirty && page.partyMenu && !submit && !evo_keyboard_is_open())partyMenu(false);
        pollPrivatePairing();
        if(refreshHome){
            refreshHome=false;
            if(page.homeFeed && visible)openHome(false);
        }
        if(startPending){
            startPending=false;activateTab(tabIndex(startup));return;
        }
        if(pdf.take()){
            busy=false;loading="Connecting";
            if(!pdf.success){back();page.hint="Cannot read this PDF page. Check file size or encryption.";return;}
            parts.resize(pdf.doc->pages);part=pdf.at;
            picture.swap(pdf.pixels);pdf.pixels.clear();pw=pdf.width;ph=pdf.height;
        }
        updateSlideshow();updatePc();pumpGame();searchPage();updateGallery();updateHome();updateDeck();
        if(evo_keyboard_is_open() || !submit)return;
        auto fn=std::move(submit);
        submit=nullptr;
        auto value=std::exchange(submitted,string{});
        if(!value.empty())fn(std::move(value));
    }
    void play(const string& url,const string& name,double start=-1){
        if(url.size()>=sizeof(recent_files[0].path)){page.hint="This playback address is too long";return;}
        Application::getInstance().startPlaybackAsync(url.c_str(),start>=0?start:recent_lookup(url.c_str()),name.c_str());
    }
    void openSource(const char* id) {
        if(auto sm=Application::getInstance().getScreenManager()){
            ProviderHostScreen::setPendingProvider(string("home:")+id);
            sm->navigateTo(ScreenId::EmbyBrowse);
        }
    }
    using Result=std::function<void(const string&)>;
    struct Request { Hub* owner; unsigned generation; Result done; bool account;size_t limit;bool ranged; };
    void fetch(string url,string body,string credential,Result done,bool privateCall=true,size_t limit=4u<<20,string extraHeader="",bool patch=false,bool video=false){
        request(patch?"PATCH":body.empty()?"GET":"POST",url,body,credential,std::move(done),privateCall,limit,extraHeader,video);
    }
    void request(const char* method,const string& url,const string& body,const string& credential,Result done,
                 bool privateCall=true,size_t limit=4u<<20,const string& extraHeader="",bool video=false){
        if(busy || !web(url) || (privateCall && url.compare(0,8,"https://")) ||
           credential.find_first_of("\r\n")!=string::npos){page.hint="Check the server address and credentials";return;}
        const char* headers[4]={"X-Pleazyng-Private: 1",credential.c_str(),extraHeader.c_str(),nullptr};
        int count=privateCall?(credential.empty()?1:2):0;
        if(!extraHeader.empty())headers[count++]=extraHeader.c_str();
        if(video)headers[count++]="X-Pleazyng-Codec: h264";
        auto req=new Request{this,generation,std::move(done),credential.find("Authorization: Bearer ")==0 && url.find("https://billing.pleazyng.app/account/v1/")==0,limit,extraHeader.rfind("Range: bytes=",0)==0};
        busy=true;
        int status=evo_net_request_async(method,url.c_str(),body.empty()?nullptr:body.c_str(),
            headers,count,
            [](int ok,int code,const char* bytes,size_t size,void* data){
                std::unique_ptr<Request> r(static_cast<Request*>(data));
                auto h=r->owner;
                if(!h->visible || r->generation!=h->generation)return;
                h->busy=false;h->loading="Connecting";
                if(h->transferAllowed && !h->transferAllowed())return;
                if(r->account && code==401){
                    h->session.clear();h->login.clear();h->account(false);
                    h->page.hint="Session expired. Please sign in again.";return;
                }
                if(r->ranged && code>=200 && code<300 && code!=206){
                    h->page.hint="The server ignored the requested byte range";return;
                }
                if(!ok || code<200 || code>=300 || size>r->limit || (!bytes && size)){
                    h->page.hint=code>0?"Request failed (HTTP "+std::to_string(code)+")":"Could not connect. Check the address and certificate.";
                    return;
                }
                r->done(string(bytes?bytes:"",size));
            },req);
        if(status!=EVO_NET_ASYNC_OK){delete req;busy=false;page.hint="Connection queue unavailable";}
    }
    string endpoint(const string& op)const{
        return "https://billing.pleazyng.app/account/v1/"+op+"?store="+store;
    }
#include "account.hpp"
#include "providers.hpp"
#include "catalogs.hpp"
#include "detail.hpp"
#include "discovery.hpp"
#include "browse.hpp"
#include "gallery.hpp"
#include "game.hpp"
#include "direct_menu.hpp"
#include "remote.hpp"
#include "download.hpp"
#include "auto_download.hpp"
#include "party_menu.hpp"
#include "music.hpp"
#include "live.hpp"
#include "photos.hpp"
#include "reader.hpp"
    void refresh(){
        fetch(endpoint("state"),"","Authorization: Bearer "+session,[this](const string& s){
            Json reply(cJSON_ParseWithLength(s.data(),s.size()),cJSON_Delete);
            auto flag=prop(reply.get(),"owned");
            page.hint=login+(cJSON_IsTrue(flag)?" / Lifetime access":cJSON_IsFalse(flag)?" / No lifetime purchase found":" / Status unavailable");
        });
    }
    void seerr(bool remember=true){
        show("Seerr",apiKey.empty()?"Connect over HTTPS. Your key stays in memory.":"Discover and request media",remember);
        if(apiKey.empty()){
            if(!server.empty())add("Connect",server,"",[this]{key();});
            add("Set server","HTTPS address including any base path","",[this]{
                prompt("Seerr HTTPS address",[this](string base){
                    while(!base.empty() && base.back()=='/')base.pop_back();
                    if(!web(base) || base.compare(0,8,"https://") || base.find_first_of("?#")!=string::npos){
                        page.hint="Enter an HTTPS address without a query";return;
                    }
                    server=base;save();seerr(false);key();
                });
            });
            return;
        }
        add("Trending","Movies and shows","",[this]{discover("",1);});
        add("Search","Find a title","",[this]{prompt("Search Seerr",[this](string term){discover(term,1);});});
        add("Requests","Recent request status","",[this]{
            api("request?take=50&sort=added","",[this](const string& s){
                Json reply(cJSON_ParseWithLength(s.data(),s.size()),cJSON_Delete);
                show("Requests","Select to look up the title");
                auto results=prop(reply.get(),"results");
                for(auto* row=results?results->child:nullptr;row;row=row->next){
                    auto media=prop(row,"media"),id=prop(media,"tmdbId"),status=prop(row,"status");
                    auto type=str(media,"mediaType");
                    if(!cJSON_IsNumber(id) || (type!="movie" && type!="tv"))continue;
                    auto path=type+"/"+std::to_string(id->valueint);
                    string state=!status?"Unknown":status->valueint==1?"Pending":status->valueint==2?"Approved":status->valueint==3?"Declined":"Other";
                    add(path,str(prop(row,"requestedBy"),"displayName"),state,[this,path]{
                        api(path,"",[this](const string& data){
                            Json obj(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
                            page.hint=str(obj.get(),"title")+str(obj.get(),"name");
                        });
                    });
                }
            });
        });
        add("Disconnect","Forget the API key","",[this]{apiKey.clear();seerr(false);});
    }
    void key(){
        prompt("Seerr API key",[this](string token){
            if(token.find_first_of("\r\n \t")!=string::npos){page.hint="Check your API key";return;}
            fetch(server+"/api/v1/auth/me","","X-Api-Key: "+token,[this,token](const string& s){
                Json reply(cJSON_ParseWithLength(s.data(),s.size()),cJSON_Delete);
                if(!cJSON_IsNumber(prop(reply.get(),"id"))){page.hint="Could not verify Seerr user";return;}
                apiKey=token;seerr(false);
            });
        },true);
    }
    void api(const string& path,string body,Result done){
        if(apiKey.empty()){page.hint="Connect to Seerr first";return;}
        fetch(server+"/api/v1/"+path,body,"X-Api-Key: "+apiKey,std::move(done));
    }
    void discover(string term,int number){
        string path=term.empty()?"discover/trending?":"search?query="+encode(term)+"&";
        api(path+"page="+std::to_string(number),"",[this,term,number](const string& s){
            Json reply(cJSON_ParseWithLength(s.data(),s.size()),cJSON_Delete);
            auto results=prop(reply.get(),"results"),pages=prop(reply.get(),"totalPages");
            if(!cJSON_IsArray(results)){page.hint="Unexpected Seerr response";return;}
            show(term.empty()?"Trending":term,"Page "+std::to_string(number),number==1);
            if(number>1)add("Previous page","","",[this,term,number]{discover(term,number-1);});
            for(auto row=results->child;row;row=row->next){
                auto id=prop(row,"id");string type=str(row,"mediaType");
                if(!cJSON_IsNumber(id)||id->valueint<1||(type!="movie"&&type!="tv"))continue;
                string title=str(row,type=="tv"?"name":"title"),key=std::to_string(id->valueint);
                auto info=prop(prop(row,"mediaInfo"),"status");
                bool known=info && info->valueint>=2;
                add(title,str(row,"overview"),known?"In Seerr":type=="tv"?"TV":"Film",[this,title,type,key,known]{
                    if(known){page.hint="Already requested or available";return;}
                    show(title,"Confirm your Seerr request");
                    add("Cancel","Go back without sending","",[this]{back();});
                    add(type=="tv"?"Request all seasons":"Request movie",title,"Send",[this,type,key]{
                        string body="{\"mediaType\":\""+type+"\",\"mediaId\":"+key+(type=="tv"?",\"seasons\":\"all\"}":"}");
                        api("request",body,[this](const string&){back();page.hint="Request sent to Seerr";});
                    });
                });
            }
            if(pages && pages->valueint>number)add("Next page","","",[this,term,number]{discover(term,number+1);});
        });
    }
    void podcasts(bool remember=true){
        show("Podcasts","Public RSS and Atom feeds",remember);
        add("Subscribe","Add a public HTTPS feed","",[this]{
            prompt("Public podcast feed URL",[this](string url){
                if(!web(url) || url.compare(0,8,"https://") || url.find_first_of("?#")!=string::npos || feeds.size()>=64){
                    page.hint="Use a public HTTPS feed without a query. Maximum 64 feeds.";return;
                }
                feed(url,true);
            });
        });
        for(auto url:feeds)add(url,"Open latest episodes","RSS",[this,url]{feed(url,false);});
        if(!feeds.empty())add("Manage feeds","Select a feed to unsubscribe","",[this]{
            show("Unsubscribe","Choose a subscription to remove");
            for(auto url:feeds)add(url,"Remove from library","",[this,url]{
                feeds.erase(std::remove(feeds.begin(),feeds.end(),url),feeds.end());removeRule("rss/"+url);save();back();podcasts(false);
            });
        });
    }
    void feed(string url,bool subscribe){
        fetch(url,"","",[this,url,subscribe](const string& data){
            auto items=episodes(data);
            if(items.empty()){page.hint="No playable episodes in this feed";return;}
            if(subscribe && std::find(feeds.begin(),feeds.end(),url)==feeds.end()){
                feeds.push_back(url);podcasts(false);save();
            }
            show("Episodes","Cross plays an episode. Choose Save episodes for offline playback.");
            if(std::any_of(items.begin(),items.end(),canSaveEpisode)){
                autoAction("rss",url,url);
                add("Save episodes","Choose an episode to save in Downloads","",[this,items]{
                    show("Save episodes","Choose an episode. Circle cancels an active download.");
                    for(auto &e:items)if(canSaveEpisode(e))
                        add(e.title,e.date,"Save",[this,e]{saveEpisode(e);});
                });
            }
            for(auto& e:items)add(e.title,e.date,"Play",[this,e]{play(e.url,e.title);});
        },false);
    }
    void shelf(string name,bool audio,bool allFiles=false){
        show(name,"Browse the console or a USB drive");
        string base=evo_data_dir();
        if(base.empty())return;
        if(base.back()!='/')base+='/';
        base+=name;
        mkdir(base.c_str(),0755);
        add("Console",base,"",[this,base,audio,allFiles]{folder(base,audio,false,true,allFiles);});
        for(int i=0;i<4;i++){
            string usb="/mnt/usb"+std::to_string(i);
            add("USB "+std::to_string(i),usb,"",[this,usb,audio,allFiles]{folder(usb,audio,false,true,allFiles);});
        }
    }
    void folder(string path,bool audio,bool downloads=false,bool remember=true,bool allFiles=false){
        const bool mixed=downloads || allFiles;
        DIR* dir=opendir(path.c_str());
        if(!dir){page.hint="Storage unavailable";return;}
        vector<string> folders,files;
        while(auto ent=readdir(dir)){
            string name=ent->d_name,full=path+"/"+name;
            if(name.empty() || name[0]=='.' || full.size()>1023)continue;
            struct stat st{};
            if(lstat(full.c_str(),&st))continue;
            if(S_ISDIR(st.st_mode))folders.push_back(name);
            auto ext=extension(name);
            if(S_ISREG(st.st_mode) && (((mixed || audio) && audible(ext)) ||
               ((mixed || !audio) && readable(ext)) || (mixed && videoFile(ext))))files.push_back(name);
            if(folders.size()+files.size()>=1500)break;
        }
        closedir(dir);
        std::sort(folders.begin(),folders.end(),natural);
        std::sort(files.begin(),files.end(),natural);
        show(path.substr(path.rfind('/')+1),downloads?"Cross opens a file. Options removes a saved copy.":allFiles?"Cross opens a video, audio file or publication.":audio?"Music, audiobooks and local episodes":"EPUB, PDF, comics and plain text",remember);
        if(downloads)page.downloadsDir=path;
        if(audio && !mixed && !files.empty()){
            loadMusic();page.audioDirectory=path;
            auto songs=std::make_shared<vector<Song>>();
            for(auto &name:files){
                Song song{path+"/"+name,name,{}};
                if(safeSong(song))songs->push_back(song);
            }
            groupActions(songs);
            if(!songs->empty())page.hint="Cross plays a track. Options opens queue and playlist actions.";
        }
        if(downloads && path==evo_data_path("Downloads"))
            add("Automatic downloads","Manage rules and check for new episodes","",[this]{downloadRules();});
        for(auto& name:folders)add(name,"Folder","",[this,path,name,audio,downloads,allFiles]{folder(path+"/"+name,audio,downloads,true,allFiles);});
        for(auto& name:files){
            string full=path+"/"+name;
            bool playable=audible(extension(name)) || videoFile(extension(name));
            bool resume=playable?recent_lookup(full.c_str())>0:positions.count(full)>0;
            add(name,resume?"Continue":"Open",extension(name),[this,full,name,playable]{
                if(playable)play(full,name);else readBook(full,name);
            },{},nullptr,downloads?"Download":audio?"Track":"");
        }
    }
    void readBook(const string& path,const string& title){
        book={};parts.clear();comic=oneOf(extension(path),"|cbz|cb7|cbr|");
        if(extension(path)=="pdf"){
            book.path=path;bookName=title;comic=reading=true;
            auto it=positions.find(path);
            chapter(it==positions.end()?0:it->second.first);return;
        }
        if(extension(path)=="txt"){book.path=path;parts={path};}
        else if(book.open(path))parts=comic?book.comic():book.spine();
        if(parts.empty()){book={};page.hint="No readable pages in this book";return;}
        bookName=title;reading=true;
        auto it=positions.find(path);
        chapter(it==positions.end()?0:it->second.first,it==positions.end()?0:it->second.second);
    }
    void drawPage(const string& raw){
            auto bytes=(const stbi_uc*)raw.data();int comp;
            if(raw.size()>=12 && !std::memcmp(bytes,"RIFF",4) && !std::memcmp(bytes+8,"WEBP",4)){
                int width=0,height=0;
                if(!WebPGetInfo(bytes,raw.size(),&width,&height) || width<=0 || height<=0 ||
                   width>8192 || height>8192 || uint64_t(width)*height>12000000)return;
                picture.resize(size_t(width)*height);
                if(!WebPDecodeRGBAInto(bytes,raw.size(),reinterpret_cast<uint8_t*>(picture.data()),
                                       picture.size()*4,width*4)){picture.clear();return;}
                pw=width;ph=height;return;
            }
            if(raw.empty() || !stbi_info_from_memory(bytes,(int)raw.size(),&pw,&ph,&comp) ||
               pw<=0 || ph<=0 || uint64_t(pw)*ph>12000000)return;
            auto image=stbi_load_from_memory(bytes,(int)raw.size(),&pw,&ph,&comp,4);
            if(!image)return;
            picture.resize(size_t(pw)*ph);
            std::memcpy(picture.data(),image,picture.size()*4);stbi_image_free(image);
    }
    void chapter(int index,int at=0){
        illustration=false;panX=.5f;panY=0;figures.clear();firstRow=pastRow=0;
        if(comic && remotePages.empty() && extension(book.path)=="pdf"){
            if(!pdf.start(book.path,index)){back();page.hint="Closing previous PDF. Try again shortly.";return;}
            busy=true;loading="Rendering PDF";line=0;text.clear();picture.clear();return;
        }
        part=std::clamp(index,0,(int)parts.size()-1);line=0;text.clear();picture.clear();
        if(comic){
            if(!remotePages.empty()){
                fetch(remotePages+std::to_string(part)+"?zero_based=true&convert=png","",remoteAuth,
                    [this](const string& data){drawPage(data);},true,16u<<20);
                return;
            }
            string raw=book.read(parts[part],16u<<20);
            drawPage(raw);
        }else{
            bool epub=extension(book.path)=="epub";
            if(epub && oneOf(extension(parts[part]),"|png|jpg|jpeg|bmp|webp|")){
                illustration=true;drawPage(book.read(parts[part],16u<<20));return;
            }
            auto raw=epub?book.read(parts[part]):readSmall(book.path,4u<<20);
            text=epub?book.chapterRows(parts[part],raw,large?72:95,figures):lines(raw,false,large?72:95);
            readRow(at);
        }
    }
    void paneMenu(bool remember=true){
        show("Multiview","2 to 4 sources. Triangle changes layout. Square pins audio. R3 mutes. Options saves and closes.",remember);
        if(panes.size()>=2)add("Start Multiview","Original streams up to 4K","Play",[this]{
            watch();
        });
        gridActions();
        add("Watch Together","Sync playback with a room","",[this]{partyMenu();});
        if(!panes.empty() && panes.size()<4)add("Game streaming","Play beside these videos","",[this]{streaming();});
        if(panes.size()<4){
            add("Add stream","Enter a direct video or live playlist address","",[this]{
                prompt("Video URL",[this](string s){addPane(s);});
            });
            add("Browse a provider","Press L3 on a video or channel to add it","",[this]{openSource("");});
            add("Pick from recent playback","Server titles, channels, URLs and local videos","",[this]{
                show("Recent videos","Choose a preview");
                for(int i=0;i<recent_file_count;++i){
                    string s=recent_files[i].path;
                    if(!s.compare(0,6,"evo://")){
                        string title=recent_files[i].title;
                        add(title.empty()?pleazyng::origin(s.c_str()):title,pleazyng::origin(s.c_str()),"Add",[this,s,title]{
                            back();if(pin(s,title))paneMenu(false);else page.hint="Already selected or unavailable";
                        });continue;
                    }
                    if(!web(s) && s.find("/mnt/")!=0 && s.find("/data/")!=0)continue;
                    add(web(s)?"Stream "+std::to_string(i+1):s.substr(s.rfind('/')+1),
                        pleazyng::origin(s.c_str()),"Add",[this,s]{back();addPane(s);});
                }
            });
        }
        for(size_t i=0;i<panes.size();++i)add("Pane "+std::to_string(i+1),paneTitle(panes[i]),"Remove",[this,i]{
            restorePending=false;paneTitles.erase(panes[i]);paneStarts.erase(panes[i]);panes.erase(panes.begin()+i);paneMenu(false);
        });
    }
    void addPane(const string& s){
        if((!web(s) && s.find("/mnt/")!=0 && s.find("/data/")!=0) || s.size()>=sizeof(recent_files[0].path)){
            page.hint="Use a direct stream URL under 512 bytes";return;
        }
        if(std::find(panes.begin(),panes.end(),s)!=panes.end()){page.hint="Already selected";return;}
        if(panes.size()<4)panes.push_back(s);
        paneMenu(false);
    }
    void streaming(bool remember=true){
        show("Game streaming","Connect directly to your PC or use a paired gateway.",remember);
        directChoices();
        gameChoices();
        add("Moonlight","Pair with a Sunshine host","ProsperoLight",[this]{startClient("/app0/moonlight.bin");});
        add("Steam Remote Play","Pair with Steam on your PC","Steam Link",[this]{startClient("/app0/steam.bin");});
    }
    void startClient(const char* path){
        show("Switch to game streaming","Reopen Pleazyng to return to your media.");
        add("Cancel","Keep browsing","",[this]{back();});
        add("Start streaming client","Sign out locally and close the media player","Start",[this,path]{
            session.clear();apiKey.clear();login.clear();panes.clear();paneTitles.clear();paneStarts.clear();
            int code=sceSystemServiceLoadExec(path,nullptr);
            home();
            page.hint="Console returned from the streaming client ("+std::to_string(code)+")";
        });
    }
    void home(){
        cancelPairing();
        libraryLinks.clear();dashboard.reset();refreshHome=false;sensitive=overlay=startPending=false;load();visible=true;history.clear();section=tabIndex("discover");
        show("PLEAZYNG","Browse your library. Square reopens this menu from Home.",false);
        // Use the TV rail order. Each generated route has exactly one row.
        for(string id:pleazyng_tv_tabs){
            if(id=="discover")add("Home","Continue watching, favorites and sources","icon_home",[this]{openHome();});
            if(id=="libraries")add("Libraries","Browse media and reading sources","icon_folder_tree",[this]{
                show("Libraries","Choose a library");
                add("Media servers","Plex, Jellyfin, Emby and other sources","",[this]{connectors();});
                add("Watch Together","Create or join a room","",[this]{partyMenu();});
                add("Remote libraries","Jellyfin, Komga, BookOrbit, OPDS and Audiobookshelf","",[this]{remote();});
                add("Photos and home videos","Start a slideshow or play a video","",[this]{photoSources();});
                add("Podcasts","Subscriptions and episodes","",[this]{podcasts();});
                add("Music","Browse albums and tracks on console or USB","",[this]{musicHome();});
                add("Audiobooks","Local audio and saved positions","",[this]{shelf("Audiobooks",true);});
                add("Books","Read EPUB, PDF and text files","",[this]{shelf("Books",false);});
                add("Comics","Read image archives","CBZ, CB7, CBR",[this]{shelf("Comics",false);});
                add("Magazines","Read PDF, comics and EPUB issues","",[this]{shelf("Magazines",false);});
            });
            if(id=="requests")add("Requests","Discover titles and send requests to Seerr","icon_list_video",[this]{seerr();});
            if(id=="liveTv")add("Live TV","Channels, guide and recordings","icon_tv",[this]{liveSources();});
            if(id=="explore")add("Explore","Browse libraries and discover new titles","icon_globe",[this]{explore();});
            if(id=="search")add("Search","All libraries and local files. Options opens recent searches.","icon_keyboard",[this]{search();});
            if(id=="downloads")add("Downloads","Movies, episodes, books and audio saved on this console","icon_download",[this]{
                string root=evo_data_path("Downloads");mkdir(root.c_str(),0700);folder(root,false,true);
            });
            if(id=="games")add("Games","Moonlight and Steam Remote Play","icon_gamepad",[this]{streaming();});
            if(id=="profile")add("Pleazyng account","Manage sign-in and lifetime access","icon_link",[this]{account();});
            if(id=="music")add("Music","Albums, playlists, servers and the play queue","icon_speaker",[this]{musicHome();});
            if(id=="find-next")add("Find your next","Choose something to watch","icon_sparkles",[this]{findNext();});
            if(id=="saved-picks")add("Saved picks","Your list on this console","icon_favorites",[this]{savedPicks();});
            if(id=="connectors")add("Connectors","Connect or switch sources","icon_cable",[this]{connectors();});
            if(id=="multiview")add("Multiview","Watch up to four sources","icon_rows_2",[this]{paneMenu();});
            if(id=="settings"){
                add("Settings","Playback, display, audio and account","icon_settings",[this]{
                    show("Settings","Choose an area");
                    add("Appearance","Poster size, navigation, clock and labels","",[this]{appearanceMenu();});
                    add("Home layout","Show, hide and reorder shelves. Control spotlight rotation.","",[this]{customizeHome();});
                    add("Startup section","Choose where Pleazyng opens","",[this]{startupMenu();});
                    add("Playback","Dolby Vision, motion and picture settings","",[this]{playbackSettings();});
                    add("Player settings","Upscaling, display, audio and subtitles","",[]{
                        if(auto sm=Application::getInstance().getScreenManager())sm->navigateTo(ScreenId::Settings);
                    });
                    add("Pleazyng account","Account and lifetime access","",[this]{account();});
                    add("Private connection","Use a saved phone route on this console","",[this]{privateConnection();});
                });
            }
        }
        page.pos=section;destinations=page;
    }
    bool input(uint32_t keys){
        if(game.live())return true;
        if(!privatePairCode.empty()){
            if(keys&PadButtons::Circle)cancelPrivatePairing();
            return true;
        }
        if(evo_keyboard_is_open())return true;
        if(auto p=pairing.provider){
            if(keys&PadButtons::Circle)back();
            else if(!busy && (keys&PadButtons::Triangle))startPairing(p,false);
            else if(!busy && (keys&PadButtons::Square) && p->sign_in)passwordLogin(p,false);
            return true;
        }
        if(toolsOpen && !busy && (keys&PadButtons::Options)){closeTools();return true;}
        if(letterInput(keys) || railInput(keys) || deckInput(keys))return true;
        if(mosaic.active && !reading && editStack(keys))return true;
        if(mosaic.active && !reading && ((keys&PadButtons::TouchPad) ||
           (mosaic.fullscreen && (keys&PadButtons::Circle)))){
            mosaic.fullscreen=!mosaic.fullscreen;return true;
        }
        if(keys & PadButtons::Circle){back();return true;}
        if(busy)return true;
        if(!reading && !mosaic.active && (keys&PadButtons::Options) && size_t(page.pos)<page.rows.size() &&
           (page.rows[page.pos].kind=="Track" || (page.rows[page.pos].kind=="Download" && audible(extension(page.rows[page.pos].label))))){
            auto row=page.rows[page.pos];
            string dir=page.downloadsDir.empty()?page.audioDirectory:page.downloadsDir;
            show(row.label,"Queue and playlist actions");
            loadMusic();songActions({dir+"/"+row.label,row.label,{}});
            if(row.kind=="Download")add("Remove download","Delete the saved copy","",[this,dir,row]{
                back();removeDownload(dir,row.label);
            });
            return true;
        }
        if(!reading && !mosaic.active && !page.downloadsDir.empty() && (keys&PadButtons::Options) &&
           size_t(page.pos)<page.rows.size() && page.rows[page.pos].kind=="Download"){
            removeDownload(page.downloadsDir,page.rows[page.pos].label);return true;
        }
        if(page.queryHistory && (keys&PadButtons::Options) && page.pos<int(recentQueries.size())){
            recentQueries.erase(recentQueries.begin()+page.pos);
            historyMenu(false);return true;
        }
        if(homeInput(keys) || galleryInput(keys))return true;
        if(mosaic.active && !reading){
            if(keys&PadButtons::Triangle)mosaic.cycle();
            if(keys&PadButtons::Square)mosaic.lockAudio();
            if(keys&PadButtons::R3)mosaic.mute();
            if(keys&PadButtons::L1)mosaic.mix();
            if(keys&PadButtons::R1)mosaic.shift();
            if(keys&PadButtons::L2)mosaic.adjustGain(-10);
            if(keys&PadButtons::R2)mosaic.adjustGain(10);
            if(keys&PadButtons::L3)mosaic.swapNext();
            if(keys&PadButtons::Options){
                captureGrid();string result=page.hint;
                mosaic.close();paneMenu(false);page.hint=result;return true;
            }
            if(keys&(PadButtons::Left|PadButtons::Up))mosaic.move(-1);
            if(keys&(PadButtons::Right|PadButtons::Down))mosaic.move(1);
            if(keys&PadButtons::Cross){
                promote(mosaic.focus);
            }
        }else if(reading && !toolsOpen){
            if(photoActive)photoInput(keys);else readerInput(keys);
        }else if(!page.rows.empty()){
            int count=(int)page.rows.size();
            if(keys&PadButtons::Up)page.pos=(page.pos+count-1)%count;
            if(keys&PadButtons::Down)page.pos=(page.pos+1)%count;
            if(keys&PadButtons::Left)page.pos=std::max(0,page.pos-(page.details?1:EVO_RMLUI_LIST_ROWS));
            if(keys&PadButtons::Right)page.pos=std::min(count-1,page.pos+(page.details?1:EVO_RMLUI_LIST_ROWS));
            if(keys&PadButtons::Cross){Action fn=page.rows[page.pos].choose;fn();}
        }
        return true;
    }
    void render(uint32_t* fb,int w,int h){
        string where=std::to_string(part+1)+" / "+std::to_string(parts.size());
        if(game.live() && !busy && (game.large || mosaic.active)){
            evo_rmlui_image_params_t p{};
            string title=game.large?"Touchpad + Options  Close":
                "Hold Touchpad    Triangle  Fullscreen    L1 / R1  Pane    Left  Mix    L2 / R2  Volume  "+
                std::to_string(mosaic.gain[mosaic.focus])+"%";
            if(game.direct && pw>0 && ph>0)
                title+="   "+std::to_string(pw)+" × "+std::to_string(ph)+(computer.hardware()?"  Native":"  FFmpeg");
            p.title=title.c_str();
            p.pixels=game.large && !picture.empty()?picture.data():nullptr;
            p.w=game.large?pw:Mosaic::width;p.h=game.large?ph:Mosaic::height;p.loaded=p.pixels!=nullptr;
            evo_rmlui_update_image(&p);evo_rmlui_render_image(fb,w,h);return;
        }
        if(reading && !photoActive && !toolsOpen && markIndex()>=0)where+="   •   Bookmarked";
        const bool grid=mosaic.active && !reading;
        if(grid || (reading && !toolsOpen && (comic || illustration) && !busy)){
            evo_rmlui_image_params_t p{};
            string title=grid?gridStatus():bookName+"   /   "+where;
            if(photoActive)title=bookName+"   /   "+std::to_string(page.pos+1)+" of "+std::to_string(page.rows.size());
            if(illustration && line<int(text.size()))title+="   /   "+text[line];
            if(mosaic.reading)title+="   /   L3  Pane    L2 / R2  Volume  "+std::to_string(mosaic.gain[mosaic.focus])+"%    R3  Mute    Touchpad  Move";
            else if(photoActive){
                if(zoom)title+="     D-pad  Pan    L1 / R1  Turn    Triangle  Zoom";
                else if(slideshow)title+="     Cross  Pause    Options  "+std::to_string(slideSeconds)+"s    Circle  Close";
                else title+="     Cross  Slideshow    Left / Right  Turn    Triangle  Zoom";
            }
            else if(!grid)title+=zoom?"   /   D-pad  Pan     L1 / R1  Turn     Triangle  Zoom":"   /   Triangle  Zoom     Options  Reading menu";
            p.title=title.c_str();
            p.pixels=!grid && !picture.empty()?picture.data():nullptr;
            p.w=grid?Mosaic::width:pw;p.h=grid?Mosaic::height:ph;p.loaded=p.pixels!=nullptr;
            evo_rmlui_update_image(&p);evo_rmlui_render_image(fb,w,h);return;
        }
        if(reading && !toolsOpen && !busy){
            evo_rmlui_reader_params_t p{};
            p.title=bookName.c_str();p.subtitle=where.c_str();p.badge="READING";p.face=large?2:0;
            p.line_count=std::max(0,std::min(visibleLines(),pastRow-line));
            for(int i=0;i<p.line_count;i++)p.lines[i]=text[line+i].c_str();
            p.progress=(double)line/std::max(1,int(text.size())-1);
            p.visible_frac=std::min(1.,(double)p.line_count/std::max(1,(int)text.size()));
            p.footnote=mosaic.reading?"L3  Pane    L2 / R2  Volume    R3  Mute    Touchpad  Move    Options  Menu    Circle  Stop panes":"Left / Right  Page    Triangle  Size    Square  Bookmark    Options  Reading menu    Circle  Close";
            if(text.empty())p.notice="No readable text on this page. R1 skips to the next chapter.";
            evo_rmlui_update_reader(&p);evo_rmlui_render_reader(fb,w,h);return;
        }
        evo_rmlui_list_params_t p{};
        p.title=page.title.c_str();p.subtitle=page.hint.c_str();p.section=EVO_SECTION_HOME;
        p.total_count=(int)page.rows.size();p.cursor_index=p.total_count?page.pos:-1;
        p.row_count=std::min(EVO_RMLUI_LIST_ROWS,p.total_count);
        int first=std::clamp(page.pos-4,0,p.total_count-p.row_count);
        for(int i=0;i<p.row_count;i++){
            auto& src=page.rows[first+i];auto& row=p.rows[i];
            row.title=src.label.c_str();row.detail=src.detail.c_str();row.badge=src.badge.c_str();
            row.icon_path=src.label=="Games"?"../icons/icon_gamepad.png":
                       src.label=="Downloads"?"../icons/icon_download.png":
                       src.label=="Pleazyng account"?"../icons/icon_link.png":
                       src.label=="Player settings"?"../icons/icon_settings.png":
                       src.label=="Multiview"?"../icons/icon_rows_2.png":
                       src.label=="Remote libraries"?"../icons/icon_globe.png":
                       src.label=="Search"?"../icons/icon_keyboard.png":"../icons/icon_folder.png";
            row.progress=-1;row.has_chevron=1;row.is_focused=first+i==page.pos;
        }
        p.loading=busy;p.loading_text=loading.c_str();p.is_empty=!p.total_count;
        p.empty_title="No items found";p.empty_hint=page.hint.c_str();
        p.hint_count=2;p.hints[0]={"../icons/btn_cross.png","Select"};p.hints[1]={"../icons/btn_circle.png","Back"};
        if(pairing.provider && !busy){
            p.is_empty=1;
            p.empty_title=pairing.code.empty()?"Requesting code…":pairing.code.c_str();
            p.empty_hint=page.hint.c_str();p.subtitle="Link this console";
            p.hints[0]={"../icons/btn_triangle.png","New code"};
            if(pairing.provider->sign_in){
                p.hint_count=3;p.hints[2]={"../icons/btn_square.png","Use password"};
            }
        }
        if(page.browse && !busy){
            p.hint_count=3;p.hints[2]={"../icons/btn_options.png","Sort and filter"};
        }
        if(page.gallery && catalogList && !busy){
            p.hints[p.hint_count++]={"../icons/btn_triangle.png","Poster view"};
        }
        if(page.details && !page.rows.empty()){
            auto &view=*page.details;
            view.actions.clear();
            for(auto& row:page.rows)view.actions.push_back(row.label);
            view.focus=page.pos;
            view.status=busy?loading:page.hint;
            view.caption=page.rows[page.pos].detail;
        }
        syncGallery();
        inList=true;
        evo_rmlui_update_list(&p);evo_rmlui_render_list(fb,w,h);
        if(!privatePairCode.empty())drawPrivateQr(fb,w,h);
        inList=false;
    }

    void privateConnection(){
        show("Private connection","WireGuard, Tailscale, Headscale or Tailcat stays active on Pleazyng on your phone.",false);
        if(privateGateway().hasProfile()){
            add("Saved route",privateGateway().savedOrigin(),"Encrypted",[]{});
            add("Pair a different server","Scan this console from Private Connections on your phone","",[this]{startPrivatePairing();});
            add("Forget saved route","Remove the encrypted console copy","",[this]{
                privateGateway().forget();privateConnection();page.hint="The paired route was forgotten.";
            });
        }else if(privateGateway().hasRecord()){
            add("Saved route is locked","Private requests are blocked until the saved route is repaired","Repair needed",[]{});
            add("Forget locked route","Remove the damaged encrypted copy before pairing again","",[this]{
                privateGateway().forget();privateConnection();page.hint="The locked route was forgotten.";
            });
        }else{
            add("Pair with your phone","Open Private Connections, scan this console's code, and choose a saved route","",[this]{startPrivatePairing();});
        }
        add("Back","Return to Settings","",[this]{back();});
    }

    void startPrivatePairing(){
        privatePairCode=privateGateway().beginPairing();
        privateQr.clear();privateQrSize=0;
        if(privatePairCode.empty()){
            privateConnection();page.hint=privateGateway().status();return;
        }
        uint8_t temp[qrcodegen_BUFFER_LEN_FOR_VERSION(20)];
        uint8_t qr[qrcodegen_BUFFER_LEN_FOR_VERSION(20)];
        if(!qrcodegen_encodeText(privatePairCode.c_str(),temp,qr,qrcodegen_Ecc_MEDIUM,
            qrcodegen_VERSION_MIN,20,qrcodegen_Mask_AUTO,true)){
            privateGateway().cancelPairing();privatePairCode.clear();
            privateConnection();page.hint="Could not draw a pairing code. Try again.";return;
        }
        const int modules=qrcodegen_getSize(qr), box=440, scale=box/(modules+8);
        if(scale<2){privateGateway().cancelPairing();privatePairCode.clear();privateConnection();page.hint="Pairing code is too dense to scan.";return;}
        privateQrSize=box;privateQr.assign(size_t(box)*box,0xffffffffu);
        const int start=(box-modules*scale)/2;
        for(int y=0;y<modules;y++)for(int x=0;x<modules;x++)if(qrcodegen_getModule(qr,x,y))
            for(int py=0;py<scale;py++)for(int px=0;px<scale;px++)
                privateQr[size_t(start+y*scale+py)*box+start+x*scale+px]=0xff000000u;
        string id=privateGateway().pairingId();
        string shortId=id.size()>=8?id.substr(0,4)+"-"+id.substr(4,4):"";
        show("Pair private connection","Scan with Pleazyng on your phone. Compare code "+shortId+" on both screens before sharing. It expires in three minutes.",false);
        add("Cancel pairing","Close this one-time code","",[this]{cancelPrivatePairing();});
    }

    void cancelPrivatePairing(){
        privateGateway().cancelPairing();privatePairCode.clear();privateQr.clear();privateQrSize=0;
        privateConnection();page.hint="Pairing cancelled.";
    }

    void pollPrivatePairing(){
        if(privatePairCode.empty())return;
        if(privateGateway().pending()){page.hint=privateGateway().status();return;}
        string state=privateGateway().status();
        privatePairCode.clear();privateQr.clear();privateQrSize=0;
        privateConnection();page.hint=state;
    }

    void drawPrivateQr(uint32_t* fb,int width,int height){
        if(!fb || privateQrSize<=0 || privateQr.size()!=size_t(privateQrSize)*privateQrSize ||
           width<privateQrSize || height<privateQrSize)return;
        const int left=width-privateQrSize-72, top=(height-privateQrSize)/2;
        if(left<0 || top<0)return;
        for(int y=0;y<privateQrSize;y++)
            std::copy_n(privateQr.data()+size_t(y)*privateQrSize,privateQrSize,fb+size_t(top+y)*width+left);
    }
};
inline Hub& hub(){static Hub instance;return instance;}
}

extern "C" int pleazyng_private_gateway_route(const char* url,char* mapped,size_t mappedSize,
                                                char* token,size_t tokenSize,char* ca,size_t caSize){
    return plz::privateGateway().route(url,mapped,mappedSize,token,tokenSize,ca,caSize);
}
