// SPDX-License-Identifier: GPL-3.0-or-later
// The player headers, feed parser, cJSON, reader and controller code are real.
// Simulate the OS, a single queued HTTP response and the keyboard close order.
#include <cassert>
#include <cstdio>
#include <filesystem>
#include <iomanip>
#include "edid.hpp"
#include <fstream>
#include <sys/stat.h>
#include <unistd.h>
#include "evo/Common.hpp"
#include "evo_nav.h"
#include "evo_recent.h"
#include "evo_rmlui_bridge.h"
#include "pleazyng_home.hpp"
namespace evo {
struct TestSettingsService {
    int resets=0;
    bool save=true;
    bool acceptImport=true;
    bool failNextImport=false;
    bool validPortable=true;
    bool exportOkay=true;
    int imports=0;
    std::string portable="{\"schema\":1,\"motionSmoothing\":0}";
    bool resetSettings(){++resets;if(!save)return false;portable="{\"schema\":1,\"motionSmoothing\":0}";return true;}
    bool validatePortableSettings(const std::string&)const{return validPortable;}
    bool exportPortableSettings(std::string& data)const{if(!exportOkay)return false;data=portable;return true;}
    bool importPortableSettings(const std::string& data){
        ++imports;
        if(!acceptImport)return false;
        portable=data;
        if(failNextImport){failNextImport=false;return false;}
        return true;
    }
};
struct Application {
    static Application& getInstance(){static Application app;return app;}
    Application* getScreenManager(){return this;}
    TestSettingsService* getSettingsService(){return &settings;}
    void navigateTo(ScreenId){}
    TestSettingsService settings;
    std::string played,subsonicItem;
    bool startPlaybackAsync(const std::string& path,double,const std::string&,const std::string& id){played=path;subsonicItem=id;return true;}
    bool startPlaybackAsync(const std::string& path,double,const std::string&){played=path;return true;}
};
struct ProviderHostScreen {
    static inline std::string promoted;
    static inline double at=-1;
    static inline bool pickingVersion=false;
    static bool launchRecent(const char* ref,const char*,double start,bool pick=false){pickingVersion=pick;promoted=ref;at=start;return true;}
    static void setPendingProvider(const std::string&){}};
}
#define PLZ_COMPANION_LOOPBACK_TEST
#include "pleazyng/hub.hpp"
#include "pleazyng/subtitle_upload.hpp"
#include "pleazyng/lyric_source.hpp"
#include "pleazyng/music_panel.hpp"
int pleazyng_plex_pin_seconds(){return 93;}
const char* pleazyng_plex_pin_client(){return "pleazyng-ps5-0123456789abcdef";}
static int pmsWrites=0;
const char *pleazyng_direct_plex_id(void){return "";}
int pleazyng_plex_save_address(const char* base,const char* id,const char* credential){
    assert(std::string(base)=="https://library.example:32400");
    assert(std::string(id)=="server-A" && std::string(credential)=="server-key");
    ++pmsWrites;return 0;
}
static bool otherCloudAccount=false;
int pleazyng_plex_discover_auth(char *auth,size_t,char *device,size_t){
    std::strcpy(auth,otherCloudAccount?"X-Plex-Token: switched":"X-Plex-Token: cloud");std::strcpy(device,"X-Plex-Client-Identifier: fixture");return 1;
}
int pleazyng_plex_album(const char *id,char *base,size_t,char *auth,size_t){
    if(std::string(id)!="first")return 0;
    std::strcpy(base,"https://plex.example");std::strcpy(auth,"X-Plex-Token: sample");return 1;
}
static bool allowPlex=true;
int pleazyng_plex_download(const char *id,const char *url){
    return allowPlex && !std::strcmp(id,"video:@first:42") &&
        (!url || std::string(url).find("https://plex.example/library/parts/")==0);
}
static bool switchedAccount=false;
int pleazyng_media_server(int emby,char* base,size_t,char* auth,size_t,char* user,size_t){
    if(emby){
        std::strcpy(base,"https://emby.example.org/emby");std::strcpy(user,"user2");
        std::strcpy(auth,"X-Emby-Token: test");return 1;
    }
    std::strcpy(base,"https://jelly.example.org/media");std::strcpy(user,switchedAccount?"other":"user1");
    std::strcpy(auth,"Authorization: MediaBrowser test");return 1;
}
static std::string presentedCode, pairingHint;
void evo_rmlui_update_list(const evo_rmlui_list_params_t *p){
    presentedCode=p->empty_title?p->empty_title:"";pairingHint=p->empty_hint?p->empty_hint:"";
}
void evo_rmlui_render_list(uint32_t*,int,int){}
void evo_rmlui_update_reader(const evo_rmlui_reader_params_t*){}
void evo_rmlui_render_reader(uint32_t*,int,int){}
void evo_rmlui_update_image(const evo_rmlui_image_params_t*){}
void evo_rmlui_render_image(uint32_t*,int,int){}
static evo_provider_t server;
void evo_provider_set_enabled(const char*,int){}
static int providerRebinds=0;
void evo_provider_mgr_rebind(){++providerRebinds;}
static evo_provider_items_cb searchDone;
static void *searchArg;
static evo_provider_items_cb sourceProbeDone;
static void *sourceProbeArg;
static int sourceProbeCalls;
static bool sourceProbeReject;
static void answerSourceProbe(int okay,int count){
    assert(sourceProbeDone);
    auto done=sourceProbeDone;void* arg=sourceProbeArg;
    sourceProbeDone=nullptr;sourceProbeArg=nullptr;
    done(okay,nullptr,count,0,arg);
}
extern "C" int evo_plex_art_auth_header(const char*,char*,size_t){return 0;}
static int rowLimit=0;
int evo_provider_row_limit(){return rowLimit;}
void evo_provider_set_row_limit(int rows){rowLimit=rows;}
int evo_provider_count(){return 1;}
const evo_provider_t *evo_provider_at(int){return &server;}
const evo_provider_t *evo_provider_find(const char*){return &server;}
static evo_provider_resolve_cb resolved;
static void* pending;
int evo_provider_resolve_chain(const char* provider,const char* item,evo_provider_resolve_cb cb,void* arg){
    assert(std::string(provider)=="plex" || std::string(provider)=="jellyfin");
    assert(std::string(item).find("v:")==0 || std::string(item)=="video:@first:42");
    resolved=cb;pending=arg;return 0;
}
RecentFileEntry recent_files[MAX_RECENT_FILES];
int recent_file_count;
double recent_lookup(const char*){return 0;}
int recent_forget(const char*){return 1;}
const char* evo_data_dir(){return ".";}
const char* evo_data_path(const char* file){return file;}
static std::string localAddress="192.0.2.20";
extern "C" void evo_keyboard_local_ip(char* out,size_t cap){
    if(!out || !cap)return;
    std::snprintf(out,cap,"%s",localAddress.c_str());
}
static int savedReportRun=-1;
static int saveReportFixture(char* out,size_t cap,int lastRun){
    savedReportRun=lastRun;
    if(out && cap)std::snprintf(out,cap,"/mnt/usb0/%s",lastRun?"evo_report_last_run.txt":"evo_report.txt");
    return 1;
}
static std::string client;
extern "C" int sceSystemServiceLoadExec(const char* path,const char**){client=path;return -1;}
static evo_keyboard_cb kb;
static void* context;
static bool secret;
int evo_keyboard_is_open(){return kb!=nullptr;}
void evo_keyboard_open(const char*,const char*,int,evo_keyboard_cb callback,void* user){
    assert(!kb);kb=callback;context=user;secret=false;
}
void pleazyng_secret_input(const char* title,evo_keyboard_cb callback,void* user,int limit){
    assert(limit==(std::string(title)=="Spotify access token" || std::string(title)=="Service access token"?2048:256));
    assert(!kb);kb=callback;context=user;secret=true;
}
static evo_net_cb callback;
static void* request;
static std::string url,post,header,range,verb,codec;
int evo_net_request_async(const char* method,const char* path,const char* body,const char** headers,int n,evo_net_cb cb,void* arg){
    assert(!callback);verb=method;url=path;post=body?body:"";header=n>=2?headers[1]:"";range=n>=3?headers[2]:"";codec=n>=4?headers[3]:"";
    if(n)assert(std::string(headers[0])=="X-Pleazyng-Private: 1" && url.find("https://")==0);
    callback=cb;request=arg;return 0;
}
int evo_net_request_async_image(const char* method,const char* path,const char* body,const char** headers,
                             int n,evo_net_cb cb,void* arg){
    return evo_net_request_async(method,path,body,headers,n,cb,arg);
}
static std::atomic<unsigned> privateReads{0};
int evo_net_http_get_sync(const char *url,const char **headers,int count,char **body,size_t *len,int *status){
    assert(std::string(url)=="https://media.example/library/parts/1/test.mp4" && count==3);
    assert(std::string(headers[0])=="X-Pleazyng-Private: 1");
    assert(std::string(headers[1])=="X-Plex-Token: sample-only");
    size_t first,last;
    assert(std::sscanf(headers[2],"Range: bytes=%zu-%zu",&first,&last)==2);
    assert(last>=first && last-first<(2u<<20));
    *len=last-first+1;*body=static_cast<char*>(std::malloc(*len));assert(*body);
    std::ifstream file("direct.mp4",std::ios::binary);
    assert(file.seekg(first).read(*body,*len));
    ++privateReads;*status=206;return 0;
}
static evo_provider_done_cb flagResponse;
static void* flagArg;
static std::string actionName;
static void reply(const std::string& body,int code=200){
    assert(callback);auto fn=callback;callback=nullptr;fn(code<300,code,body.data(),body.size(),request);
}
extern "C" unsigned pleazyng_neural_count(){return 0;}
extern "C" unsigned pleazyng_anvil_count(){return 0;}
static std::string appliedOrder;
extern "C" void pleazyng_subtitle_order(const char* codes){appliedOrder=codes;}
static bool nightEnabled=false;
extern "C" void pleazyng_set_night(int enabled){nightEnabled=enabled!=0;}
static int displayMode=0;
extern "C" int pleazyng_last_display(int* range,int* w,int* h){
    if(displayMode){*range=2;*w=3840;*h=2160;}
    return displayMode;
}
extern "C" int pleazyng_source_sample(plz_source_stats* s,plz_anvil_stats* a){
    s->width=3840;s->height=2160;s->frames=43201;s->fel=43201;
    s->cadence={1800000,43201,24000,24000,360};
    s->last=s->last_pts=1800000000;s->longest=41667;
    pleazyng_anvil_sample(a);return 1;
}
extern "C" int pleazyng_anvil_sample(plz_anvil_stats* v){
    if(!displayMode)return 0;
    *v={3840,2160,displayMode==2?PLZ_ANVIL_COMPACT_QUALITY:4,
        5000000,41666,3,1,5000000,5080000,124998,1,
        displayMode==2?3840:240,displayMode==2?2160:144,2,1,1,4,2,1};return 1;
}
static int felAuto=1;
extern "C" void pleazyng_fel_set(int mode){felAuto=mode;}
extern "C" unsigned pleazyng_fel_count(int){return 0;}
static int liveEdidRead=PLZ_EDID_UNAVAILABLE;
extern "C" int pleazyng_read_videoout_edid(uint8_t* reply){
    if(liveEdidRead==PLZ_EDID_READ){
        auto edid=fixture::standard();
        reply[0]=2;
        std::copy(edid.begin(),edid.end(),reply+1);
    }
    return liveEdidRead;
}
static plz_dv_report dvReport{};
extern "C" int pleazyng_dv_tiled(){return 1;}
extern "C" plz_flip_stats pleazyng_flip_stats(){return {17,16,2,3,2,1};}
extern "C" int pleazyng_dv_observed(){return 0;}
extern "C" uint64_t pleazyng_dv_observed_token(){return 0;}
static plz_link_report liveLink{};
extern "C" plz_link_report pleazyng_videoout_link(){return liveLink;}
static plzdv::SequenceReport sequenceFixture;
static plzdv::BridgeReport bridgeFixture;
plzdv::BridgeReport plzdv::bridgeReport(){return bridgeFixture;}
bool plzdv::armBridge(const Sink& sink,const plz_output_sample&){
    if(!sink.allows(97))return false;
    bridgeFixture={};bridgeFixture.state=BridgeState::Armed;
    return true;
}
bool plzdv::armTransmitter(const Sink&,const plz_output_sample&){assert(false);return false;}
bool plzdv::armDirect(const Sink& sink,const plz_output_sample& mode){
    if(!armBridge(sink,mode))return false;
    bridgeFixture.directRequested=true;
    return true;
}
bool plzdv::armRehearsal(const Sink& sink,const plz_output_sample& mode,bool direct){
    if(!armBridge(sink,mode))return false;
    bridgeFixture.directRequested=direct;
    bridgeFixture.rehearsal=true;
    return true;
}
void plzdv::stopBridge(){bridgeFixture.state=BridgeState::Stopped;}
static plzdv::BarReport barsFixture;
plzdv::BarReport plzdv::barReport(){return barsFixture;}
bool plzdv::startBars(const Sink& sink,const plz_output_sample&,BarRoute route){
    barsFixture.route=route;
    barsFixture.state=BarState::Running;
    return !sink.edid.empty();
}
void plzdv::cancelBars(){barsFixture.state=BarState::Cancelled;}
extern "C" int pleazyng_dv_bars_active(){return barsFixture.state==plzdv::BarState::Running;}
static plzdv::WireReport wireFixture;
plzdv::WireReport plzdv::wireReport(){return wireFixture;}
bool plzdv::armWire(const Sink& sink,const plz_output_sample&){
    if(!sink.allows(97))return false;
    wireFixture.state=WireState::Armed;
    return true;
}
void plzdv::cancelWire(){wireFixture.state=WireState::Cancelled;}
plzdv::SequenceReport plzdv::sequenceReport(){return sequenceFixture;}
void plzdv::startSequence(const plzdv::Sink& sink,unsigned,unsigned){
    sequenceFixture={};
    sequenceFixture.state=SequenceState::Sampling;
    sequenceFixture.virtualSink=!sink.allows(93);
}
bool plzdv::armAnalyzerSequence(const Sink& sink,const plz_output_sample&){
    if(!sink.allows(97))return false;
    sequenceFixture={};
    sequenceFixture.state=SequenceState::Sampling;
    sequenceFixture.analyzer=true;
    return true;
}
void plzdv::stopSequence(){sequenceFixture.state=SequenceState::Cancelled;}
void plzdv::requestProbe(const plzdv::Sink&,unsigned,std::optional<unsigned>){dvReport.state=PLZ_DV_ARMED;}
std::optional<plzdv::ProbeReference> plzdv::probeReference(const plzdv::Sink& live){
    if(!live.allows(93) || dvReport.state!=PLZ_DV_PACKED)return {};
    return plzdv::ProbeReference{0xded7a860u,9007199254740993LL,93};
}
extern "C" plz_dv_report pleazyng_dv_status(){return dvReport;}
// Resolve four independent provider references, including a server fallback.
// Separate colors and tones. One protected Direct Play file and three HTTP feeds.
static void networkGrid(const std::string& base){
    plz::Hub h;h.home();h.paneMenu();
    for(int i=0;i<4;i++){
        std::string ref=i%2?"evo://jellyfin/":"evo://plex/";
        auto item=std::make_shared<plz::TitleItem>();
        item->resume=i==0?1:0;
        assert(h.pin(ref+"v:"+std::to_string(i),"Stream",item));
    }
    h.watch();
    for(int i=0;i<4;i++){
        assert(h.busy && resolved);
        evo_stream_choice_t choices[4]{};
        std::strcpy(choices[0].url,"https://invalid.invalid/secret");
        std::strcpy(choices[0].headers,"Authorization: Bearer private");
        std::strcpy(choices[1].url,"https://invalid.invalid/oversize");
        choices[1].width=8192;choices[1].height=4320;
        std::strcpy(choices[2].url,"https://invalid.invalid/lower");
        choices[2].width=1280;choices[2].height=720;choices[2].fallback=i%2;
        auto& pick=choices[3];
        pick.width=i==1?3840:1920;pick.height=i==1?2160:1080;pick.fallback=i%2;
        std::snprintf(pick.url,sizeof pick.url,"%s/%d.mp4",base.c_str(),i);
        std::snprintf(pick.headers,sizeof pick.headers,"User-Agent: pane-%d",i);
        if(i==0){
            std::strcpy(pick.url,"https://media.example/library/parts/1/test.mp4");
            std::strcpy(pick.headers,"X-Plex-Token: sample-only\r\n");
            std::ifstream file("direct.mp4",std::ios::binary|std::ios::ate);
            pick.size_bytes=file.tellg();assert(pick.size_bytes>0);
        }
        auto fn=resolved;resolved=nullptr;fn(1,choices,4,pending);
    }
    auto& grid=h.mosaic;
    assert(grid.active && !h.busy);
    const unsigned rgb[]={0x0000ff,0xff0000,0x00ffff,0x00ff00};
    for(int i=0;i<4;i++){
        int16_t samples[9600]{};
        bool received=false;
        for(int retry=0;retry<300 && !received;retry++){
            received=grid.ready(i) && plz::previewAudio.take(samples,9600);
            if(!received)std::this_thread::sleep_for(std::chrono::milliseconds(10));
        }
        assert(received && grid.focus==i);
        int crossings=0;
        for(int k=2;k<9600;k+=2)if(samples[k-2]<=0 && samples[k]>0)crossings++;
        assert(std::abs(crossings-33*(i+1))<6);
        unsigned pixel=0;
        assert(grid.visit([&](int n,const uint32_t* data,int w,int h,int x,int y,int width,int height,
                              bool focus,bool audio,unsigned,bool){
            if(n!=i)return;
            assert(focus && audio && data && x==n%2*960 && y==n/2*540 && width==960 && height==540);
            assert(w==(i==1?3840:1920) && h==(i==1?2160:1080));
            pixel=data[w*(h/2)+w/2];
        }));
        for(int k=0;k<3;k++)assert(std::abs(int((pixel>>(8*k))&255)-int((rgb[i]>>(8*k))&255))<10);
        h.input(evo::PadButtons::Right);
        assert(!plz::previewAudio.token(i));
    }
    assert(privateReads>0 && h.partKeys.empty());
    using namespace evo::PadButtons;
    h.input(L1);assert(grid.locked && grid.mixed==1 && grid.audible==0);
    h.input(Right);h.input(L2);assert(grid.gain[1]==90 && grid.gain[0]==100);
    h.input(L3);assert(grid.order[1]==2 && grid.order[2]==1);
    h.input(TouchPad);assert(grid.fullscreen);
    int paints=0;
    grid.visit([&](int n,const uint32_t* data,int w,int h,int x,int y,int width,int height,
                   bool focus,bool audio,unsigned,bool){
        assert(n==1 && data && w==3840 && h==2160 && focus && audio);
        assert(!x && !y && width==1920 && height==1080);++paints;
    });
    assert(paints==1);
    h.input(Circle);assert(!grid.fullscreen && grid.active);
    h.input(R2);assert(grid.gain[1]==100);
    h.input(L1);assert(grid.mixed==-1);
    h.input(Square);h.input(Left);assert(!grid.locked && grid.focus==2);
    h.input(Left);assert(grid.focus==0);
    h.input(Triangle);h.input(L3);assert(grid.editing);
    h.input(Up);h.input(Left);h.input(R1);assert(grid.focus==0);
    for(int n=0;n<32;n++)h.input(R1);
    auto box=grid.stack();
    assert(box.x>=0 && box.y>=0 && box.x+box.w<=1920 && box.y+3*box.h+24<=1080);
    assert(grid.visit([](auto...){ }));h.input(Cross);assert(!grid.editing && grid.active);
    double position=grid.position(0);
    assert(position>=1);
    h.input(Cross);
    assert(!grid.active && evo::ProviderHostScreen::promoted=="evo://plex/v:0");
    assert(evo::ProviderHostScreen::at>=position && evo::ProviderHostScreen::at<6);

    plz::Hub reader;reader.home();
    std::ofstream("read.txt")<<"A short chapter.";
    reader.readBook("read.txt","Book");assert(reader.reading);
    assert(reader.pin("evo://plex/v:42","Video"));
    reader.input(Options);assert(reader.toolsOpen);
    auto &rows=reader.page.rows;
    auto it=std::find_if(rows.begin(),rows.end(),[](auto& row){return row.label=="Read with Multiview";});
    assert(it!=rows.end());reader.page.pos=int(it-rows.begin());reader.input(Cross);
    assert(reader.busy && resolved);
    evo_stream_choice_t movie{};
    std::strcpy(movie.url,"https://media.example/library/parts/1/test.mp4");
    std::strcpy(movie.headers,"X-Plex-Token: sample-only\r\n");
    std::ifstream file("direct.mp4",std::ios::binary|std::ios::ate);
    movie.size_bytes=file.tellg();resolved(1,&movie,1,pending);
    assert(reader.mosaic.reading && !reader.toolsOpen && reader.reading);
    for(int n=0;n<300 && !reader.mosaic.ready(0);n++)std::this_thread::sleep_for(std::chrono::milliseconds(10));
    int left=0;
    assert(reader.mosaic.ready(0) && reader.bookPane(left) && !left);
    assert(reader.mosaic.visit([](int,const uint32_t* data,int w,int h,auto...){
        assert(data && (data[(h/2)*w+w/2]&255)>230);
    }));
    reader.input(TouchPad);assert(reader.bookPane(left) && left);
    reader.input(R3);assert(reader.mosaic.muted);
    reader.input(Options);assert(reader.toolsOpen && !reader.bookPane(left));
    reader.input(Circle);assert(!reader.toolsOpen && reader.bookPane(left));
    reader.input(Circle);assert(!reader.mosaic.active && reader.reading);
    reader.input(Circle);assert(!reader.reading);
}
static void discoveryChecks(){
    using namespace evo::PadButtons;
    plz::Hub h;h.home();h.beginFeed();
    assert(!h.validPick("local:Books/../Music/item.mp3","Item"));
    assert(!h.validPick("local:Books/.private.pdf","Item"));
    assert(!h.validPick("local:Music/file.mp3?token=bad","Item"));
    assert(h.validPick("evo://plex/show:0:123","Show"));
    assert(h.validPick("evo://plex/show:@living-room:123","Show"));
    assert(h.restorable("evo://plex/video:@server1:42"));
    assert(!h.restorable("evo://plex/video:@server1/extra:42"));
    assert(!h.restorable("evo://plex/video:@:42"));
    assert(h.validPick("evo://jellyfin/ser:abc","Show"));
    mkdir("Books",0700);std::ofstream("Books/Ice.txt")<<"Chapter one\nNorth";
    evo_provider_item_t movie{},song{};
    std::strcpy(movie.id,"i:34");std::strcpy(movie.title,"On the coast");
    std::strcpy(song.id,"a:44");std::strcpy(song.title,"Summer");song.resume_pos_sec=14;
    h.homeCatalog({"jellyfin","Library","v:latest","latest"},&movie,1);
    h.homeCatalog({"jellyfin","Library","v:resume","resume"},&song,1);
    h.findNext();assert(h.inDeck() && h.choices.size()==3 && h.choices[h.deckPos].title=="Summer");
    auto click=[&](std::string name){
        auto it=std::find_if(h.page.rows.begin(),h.page.rows.end(),[&](auto &r){return r.label==name;});
        assert(it!=h.page.rows.end());h.page.pos=int(it-h.page.rows.begin());h.input(Cross);
    };
    h.input(Right);assert(h.page.details->title=="On the coast");
    click("Show me another");assert(h.choices.size()==2 && h.page.details->undo);
    h.input(Circle);assert(h.choices.size()==3 && h.page.details->title=="On the coast");
    click("Don't suggest");assert(h.choices.size()==2);
    {plz::Hub restored;restored.load();assert(restored.decisions.size()==1 && restored.decisions.front().action=="Hidden");}
    h.input(Triangle);click("On the coast");h.back();assert(h.choices.size()==3);
    h.input(Options);click("Listen");click("In progress");h.back();
    assert(h.choices.size()==1 && h.page.details->title=="Summer");
    h.input(Options);click("Reset filters");assert(h.choices.size()==3);
    h.input(Options);click("Read");h.back();assert(h.page.details->title=="Ice.txt");
    click("Save for later");assert(h.choices.empty() && h.picks.size()==1);
    click("Saved picks");click("Ice.txt");click("Open");assert(h.reading);h.input(Circle);
    click("Remove from picks");h.back();assert(h.inDeck() && h.choices.size()==1 && h.decisions.empty());
    h.input(Options);click("Reset filters");h.back();
    assert(h.setPick("evo://jellyfin/i:34","On the coast",true));
    assert(h.setPick("evo://jellyfin/a:44","Summer",true));
    h.savedPicks();
    assert(h.page.gallery && h.page.rows.size()==2);h.input(Options);
    click("Compare picks");click("On the coast");click("Summer");click("Compare");
    assert(h.page.rows.size()==3);click("Choose together");click("2 people");
    assert(h.page.title=="Summer");
    click("Yes");click("Maybe");assert(h.page.title=="Pass the controller" && h.sensitive);
    click("Ready");click("Not tonight");click("Yes");
    assert(h.page.rows.front().label=="On the coast" && !h.sensitive);
    h.back();h.back();h.back();
    assert(h.page.title=="Saved picks");click("Summer");click("Remove from picks");h.input(Options);click("Undo removal");
    assert(h.picks.size()==2);
    plz::Hub::Ballot tie(h.picks,2);
    tie.cast(2);tie.cast(1);tie.cast(1);assert(tie.winner()<0);tie.cast(2);assert(tie.winner()==0);
    plz::Hub::Ballot veto(h.picks,2);
    veto.cast(0);veto.cast(2);veto.cast(2);veto.cast(0);assert(veto.winner()<0);
    assert(h.setPick("evo://jellyfin/i:34","On the coast",false));
    assert(h.setPick("evo://jellyfin/a:44","Summer",false));
    remove("Books/Ice.txt");rmdir("Books");
}
static void dashboardChecks(){
    using namespace evo::PadButtons;
    struct Queued {std::string parent;int limit;evo_provider_items_cb deliver;void *arg;};
    static std::vector<Queued> jobs;
    auto original=server;
    server.id="jellyfin";server.name="Jellyfin";server.caps=EVO_PROVIDER_CAP_CATALOG;
    server.list_catalog=[](const char *parent,int page,evo_provider_items_cb cb,void *arg){
        assert(page==0);jobs.push_back({parent,rowLimit,cb,arg});return 0;
    };
    plz::Hub h;
    rowLimit=37;
    h.start();h.update();h.update();h.update();
    assert(jobs.size()==2 && jobs[0].parent=="v:resume" && jobs[0].limit==24 && rowLimit==37);
    auto answer=[](int i,const evo_provider_item_t *rows,int n){
        auto job=jobs[i];job.deliver(n>=0,rows,std::max(0,n),0,job.arg);
    };
    evo_provider_item_t episodes[2]{};
    std::strcpy(episodes[0].id,"i:7");std::strcpy(episodes[0].title,"Summit");
    episodes[0].duration_sec=120;episodes[0].resume_pos_sec=60;
    std::strcpy(episodes[1].id,"i:8");std::strcpy(episodes[1].title,"Glacier");
    answer(1,episodes,2);h.update();assert(h.dashboard->view.hero.title=="Summit");
    auto &d=*h.dashboard;
    h.updateHome(d.rotated+std::chrono::seconds(plztv::heroInterval+1));
    assert(d.view.hero.title=="Glacier" && d.view.previous.title=="Summit");
    h.input(Right);answer(0,episodes,2);h.update();
    assert(d.view.rows.front().name=="Next Up" && d.view.hero.title=="Glacier");
    h.input(Up);assert(d.view.rows.front().name=="Continue Watching");
    assert(d.view.rows.front().posters.front()->progress==.5f);
    h.input(Up);assert(d.onHero);h.input(Down);assert(!d.onHero);
    answer(2,nullptr,-1);h.update();assert(jobs.size()==5 && !jobs[4].limit && rowLimit==37);
    answer(3,nullptr,0);h.input(Left);assert(h.overlay);
    evo_provider_item_t libs[3]{};
    for(int i=0;i<3;i++){
        snprintf(libs[i].id,sizeof libs[i].id,"lib:movies:%d",i);
        snprintf(libs[i].title,sizeof libs[i].title,"Cinema %d",i);
        libs[i].is_folder=1;
    }
    answer(4,libs,3);h.update();
    assert(h.libraryLinks.size()==1 && h.libraryLinks[0].label=="Reconnect libraries");h.input(Right);h.input(Square);
    assert(h.libraryLinks.size()==4 && !h.secondaryTabs.empty());
    assert(h.drawerCount()==int(h.destinations.rows.size()+h.libraryLinks.size()+h.shelfLinks.size()-h.secondaryTabs.size()+1));
    const int folded=h.drawerCount(),prior=h.railCursor;
    h.railCursor=h.drawerPosition(h.secondaryTabs.front());
    assert(h.drawerRow(h.railCursor).label=="More");
    h.input(Cross);
    assert(h.overlay && h.moreShown && h.drawerCount()==folded+int(h.secondaryTabs.size()));
    for(int tab:h.secondaryTabs)
        assert(h.drawerRow(h.drawerPosition(tab)).label==h.routeRow(tab).label);
    h.input(Cross);
    assert(h.overlay && !h.moreShown && h.drawerCount()==folded);
    const auto oldSunshine=h.sunshine;
    const auto oldPicks=h.picks;
    h.sunshine="pc.example.invalid";h.picks.push_back({"example","Example"});
    // A change in configuration takes effect only on reopening the menu.
    assert(h.drawerCount()==folded);
    h.openDrawer();
    for(int tab:h.secondaryTabs)assert(tab>=int(h.destinations.rows.size()));
    for(auto id:{"saved-picks","games","connectors"}){
        int tab=h.tabIndex(id);
        assert(h.drawerRow(h.drawerPosition(tab)).label==h.routeRow(tab).label);
    }
    h.sunshine=oldSunshine;h.picks=oldPicks;
    h.openDrawer();h.railCursor=prior;
    assert(h.drawerRow(h.drawerCount()-1).label=="Settings");
    h.input(Down);assert(h.drawerRow(h.railCursor).label=="Watchlist");
    h.input(Down);h.input(Down);h.input(Cross);
    assert(h.page.title=="Cinema 0" && jobs[5].parent=="plzview:recent::lib:movies:0");
    assert(jobs[6].parent=="plzview:rated::lib:movies:0" && jobs[5].limit==24 && rowLimit==37);
    answer(6,episodes+1,1);assert(h.busy);
    answer(5,episodes,2);h.syncGallery();
    assert(h.gallery.second==2 && h.gallery.cards.size()==3 && h.gallery.control==0);
    assert(h.gallery.cards[0]->title=="Summit" && h.gallery.cards[2]->title=="Glacier");
    h.input(Down);h.input(Right);h.input(Down);h.syncGallery();
    assert(h.gallery.focus==2 && h.gallery.slot==2);
    h.input(Circle);h.input(Right);h.settleLibraryTab();
    assert(jobs.size()==7 && h.page.browse->settling==1);
    h.input(Right);h.input(Left);
    h.page.browse->settleAt={};h.settleLibraryTab();
    assert(jobs[7].parent=="lib:movies:0");
    answer(7,episodes,2);h.input(Down);h.input(Right);assert(h.page.pos==1);
    h.input(Cross);assert(h.page.details && h.page.title=="Glacier");h.input(Circle);
    assert(h.page.browse && h.page.pos==1 && h.page.browse->control==-1);
    h.input(Up);h.input(Right);h.input(Cross);assert(jobs[8].parent=="plzview:collections::lib:movies:0");
    answer(8,nullptr,0);assert(h.page.rows.empty());h.input(Up);assert(h.page.title=="Library");
    h.page.pos=4;h.input(Cross);assert(jobs[9].parent=="plzview:genres::lib:movies:0");
    evo_provider_item_t genre{};
    std::strcpy(genre.id,"plzgenre:45");std::strcpy(genre.title,"Drama");genre.is_folder=1;
    answer(9,&genre,1);h.input(Down);h.input(Cross);assert(jobs[10].parent=="plzview:genre:45:lib:movies:0");
    answer(10,episodes,2);h.back();assert(h.page.browse->tab==4);
    h.input(TouchPad);assert(kb);kb("A & B",context);kb=nullptr;h.update();
    assert(jobs[11].parent=="plzview:search:A%20%26%20B:lib:movies:0");
    answer(11,episodes,2);h.input(Circle);assert(h.overlay);
    assert(h.railCursor==h.firstLibrary() && h.selectedRoute()==h.firstLibrary());
    h.activateTab(h.drawerPosition(h.tabIndex("search")));
    assert(h.page.route==plz::Route::Search && h.section==h.tabIndex("search"));
    h.input(Circle);assert(h.page.browse && h.page.browse->tab==5 && h.section==h.tabIndex("libraries"));
    for(int i=0;i<4;++i)h.input(Left);
    h.input(Cross);assert(jobs[12].parent=="lib:movies:0");
    evo_provider_item_t reordered[]={episodes[1],episodes[0]};
    answer(12,reordered,2);
    assert(h.page.pos==0 && h.page.rows[h.page.pos].label=="Glacier");
    h.input(Down);h.input(Right);h.input(Up);assert(h.page.browse->control==1);
    h.input(Right);h.input(Cross);answer(13,&genre,1);
    h.input(Left);h.input(Cross);answer(14,reordered,2);
    assert(h.page.pos==1 && h.page.rows[h.page.pos].label=="Summit");
    h.back();assert(h.page.homeFeed && h.section==h.tabIndex("discover"));
    h.input(Cross);assert(h.page.details && h.page.title=="Summit");h.back();
    h.input(L3);assert(h.panes.size()==1 && h.panes[0]=="evo://jellyfin/i:7");h.back();
    h.input(Options);h.input(Down);h.input(Cross);assert(h.page.title=="Home layout");
    h.input(Down);h.input(Right);h.input(Cross);
    {plz::Hub other;other.load();assert(other.homeOrder[1]=="resume" && other.hiddenBands.count("resume"));}
    h.input(Cross);h.input(Left);h.back();h.back();
    assert(h.page.homeFeed && d.visible[0]=="resume");
    assert(!h.libraryKey("evo://plex/lib:@server:1?X-Plex-Token=x"));
    assert(!h.libraryKey("evo://emby/lib:movies:http://invalid"));
    assert(h.libraryKey("evo://plex/lib:@server-1:8"));
    h.input(Options);h.input(Down);h.input(Down);h.input(Cross);
    assert(h.page.title=="Library layout" && h.page.rows[0].label=="Cinema 0");
    h.input(Right);assert(h.page.pos==1 && h.page.rows[0].label=="Cinema 1");
    h.input(Cross);assert(h.page.rows[1].badge=="Hidden");
    {plz::Hub other;other.load();assert(other.libraryOrder[0]=="evo://jellyfin/lib:movies:1");
        assert(other.hiddenLibraries.count("evo://jellyfin/lib:movies:0"));}
    h.back();h.back();assert(h.page.homeFeed);
    assert(d.bands["libraries"].cards.size()==3 && d.bands["libraries"].cards[1].row.label=="Cinema 1");
    h.input(Square);assert(h.overlay && h.libraryLinks[2].label.find("Hidden")==0);
    h.railCursor=h.firstLibrary()+2;h.input(Cross);
    assert(h.overlay && h.libraryLinks[3].label.find("Cinema 0")==0);
    h.input(Cross);assert(h.overlay && h.libraryLinks[3].label=="Reconnect libraries");
    h.input(Down);h.input(Cross);assert(h.page.title=="Reconnect libraries");
    h.back();assert(h.page.homeFeed);
    evo_provider_item_t otherLib{};
    std::strcpy(otherLib.id,"lib:@server-2:1");std::strcpy(otherLib.title,"Cinema 1");otherLib.is_folder=1;
    h.homeCatalog({"plex","Upstairs","srv:2","libraries"},&otherLib,1);
    h.input(Square);assert(h.overlay && h.libraryLinks.size()==7 && h.libraryLinks[3].label.find("Upstairs")==0);
    h.railCursor=h.firstLibrary();h.input(Cross);
    assert(h.overlay && h.libraryLinks.size()==5 && h.libraryLinks[1].label.find("Upstairs")==0);
    h.input(Cross);assert(h.libraryLinks.size()==7);h.input(Right);
    h.input(Options);h.input(Cross);assert(jobs.size()==16);
    h.home();answer(15,episodes,2);
    assert(!h.dashboard && h.rail());
    h.singleCatalog("Test playlist","jellyfin","","plzplaylist:1",0);
    auto first=episodes[0],second=first;
    std::strcpy(first.plz_entry,"E1");std::strcpy(second.plz_entry,"E2");
    evo_provider_item_t duplicate[]={first,second};
    answer(int(jobs.size())-1,duplicate,2);h.page.pos=1;h.input(Options);
    auto choose=[&](std::string label){
        auto it=std::find_if(h.page.rows.begin(),h.page.rows.end(),[&](auto& row){return row.label==label;});
        assert(it!=h.page.rows.end());h.page.pos=int(it-h.page.rows.begin());h.input(Cross);
    };
    const auto order=R"({"Items":[{"PlaylistItemId":"E1"},{"PlaylistItemId":"E2"}]})";
    choose("Move up");assert(verb=="GET" && url.find("/Playlists/1/Items?UserId=user1&StartIndex=0&Limit=4")!=std::string::npos);
    reply(R"({"Items":[{"PlaylistItemId":"changed"},{"PlaylistItemId":"E2"}]})");
    assert(!callback && h.page.hint.find("changed")!=std::string::npos);
    choose("Move up");reply(order);
    assert(verb=="POST" && url.find("/Playlists/1/Items/E2/Move/0")!=std::string::npos);
    reply("",204);answer(int(jobs.size())-1,duplicate,2);
    h.page.pos=0;h.input(Options);choose("Remove from server playlist");choose("Confirm");
    assert(verb=="GET");reply(order);
    assert(verb=="DELETE" && url.find("/Playlists/1/Items?entryIds=E1")!=std::string::npos);
    reply("",403);assert(h.page.hint.find("403")!=std::string::npos);
    h.back();assert(h.page.rows.size()==2);
    h.openLibrary("Tunes","jellyfin","lib:music:abc","Music");choose("Artists");
    assert(jobs.back().parent=="plzview:artists::lib:music:abc");
    std::strcpy(genre.id,"plzartist:8");answer(int(jobs.size())-1,&genre,1);
    h.syncGallery();assert(h.gallery.grid.height==h.gallery.grid.width);
    h.input(Cross);assert(jobs.back().parent=="plzview:artist:8:lib:music:abc");
    answer(int(jobs.size())-1,nullptr,0);
    server.id="plex";server.name="Plex";
    auto user=R"({"id":"89","home":false,"restricted":false})";
    auto owned=R"([{"clientIdentifier":"first","owned":true}])";
    auto access=R"([{"id":410,"invited":{"id":37,"title":"Kai"},"sharedItems":[{"uri":"server://first/com.plexapp.plugins.library/playlists/55/items","id":405},{"uri":"server://first/com.plexapp.plugins.library/playlists/56/items","id":404}]}])";
    auto list=R"({"MediaContainer":{"Metadata":[{"playlistType":"audio","ratingKey":"55","title":"Work mix","smart":false}]}})";
    auto invite=R"([{"id":27,"owner":{"id":"3","title":"Alex"},"invited":{"id":89},"status":"pending"}])";
    auto received=R"([{"id":34,"status":"accepted","owner":{"id":21,"title":"Jay"},"sharedItems":[{"id":20,"title":"Travel","uri":"server://first/com.plexapp.plugins.library/playlists/55/items"},{"id":22,"title":"Wrong host","uri":"server://first@foreign/com.plexapp.plugins.library/playlists/55/items"},{"id":23,"title":"Wrong type","uri":"https://first/com.plexapp.plugins.library/playlists/55/items"}]},{"id":35,"status":"pending","owner":{"id":23,"title":"Guest"},"sharedItems":[{"id":19,"uri":"server://first/com.plexapp.plugins.library/playlists/44/items"}]}])";
    h.openLibrary("Records","plex","lib:@first:2","Music");
    choose("Shared playlists");assert(url=="https://plex.tv/api/v2/user");
    reply(R"({"id":89,"home":true})");assert(url=="https://plex.tv/api/v2/home/users");
    reply(R"({"users":[{"id":89,"admin":false}]})");assert(!callback && h.page.hint.find("administrator")!=std::string::npos);
    choose("Shared playlists");otherCloudAccount=true;reply(user);otherCloudAccount=false;
    assert(!callback && h.page.hint.find("Account or server changed")!=std::string::npos);
    choose("Shared playlists");reply(R"({"id":89,"home":true})");
    reply(R"({"users":[{"id":89,"admin":true,"restricted":false}]})");
    choose("Sharing invitations");assert(url=="https://plex.tv/api/v2/shared_sources/invites/received/pending");
    reply(R"([{"id":27,"owner":{"id":"3","title":"Alex"},"invited":{"id":90}}])");
    assert(!callback && h.page.hint.find("verify")!=std::string::npos);
    choose("Sharing invitations");reply(invite);choose("Alex");choose("Accept invitation");choose("Cancel");assert(!callback);
    choose("Accept invitation");choose("Confirm");reply(user);
    reply(R"([{"id":27,"owner":{"id":4,"title":"Alex"},"invited":{"id":89}}])");
    assert(!callback && h.page.hint.find("changed")!=std::string::npos);
    choose("Accept invitation");choose("Confirm");reply(user);reply(invite);
    assert(verb=="POST" && url=="https://plex.tv/api/v2/shared_sources/27/accept");
    reply("",204);reply("[]");choose("Refresh");reply(invite);
    choose("Alex");choose("Decline invitation");choose("Confirm");reply(user);reply(invite);
    assert(verb=="DELETE" && url=="https://plex.tv/api/v2/shared_sources/27");
    reply("",204);reply("[]");h.back();
    choose("Received playlists");reply(received);
    assert(h.page.rows.size()==2);
    choose("Travel");reply("[]");assert(!callback && h.page.hint.find("changed")!=std::string::npos);
    choose("Travel");reply(received);assert(header=="X-Plex-Token: sample" && url=="https://plex.example/playlists/55");
    reply(list);assert(jobs.back().parent=="plzplaylist:@first:55");
    auto song=first;std::strcpy(song.id,"track:@first:123");std::strcpy(song.plz_entry,"7");
    answer(int(jobs.size())-1,&song,1);assert(h.page.browse->receivedPage && h.page.browse->musicView);
    h.input(Options);
    for(auto& row:h.page.rows)assert(row.label!="Remove from server playlist");
    h.back();h.back();h.back();
    choose("Playlist access");reply(user);reply(R"([{"clientIdentifier":"first","owned":false}])");
    assert(!callback && h.page.hint.find("owner")!=std::string::npos);
    choose("Playlist access");reply(user);reply(owned);reply(list);
    choose("Work mix");reply(list);reply(access);choose("Kai");choose("Confirm");
    reply(user);reply(owned);reply(list);reply("[]");assert(!callback);
    choose("Kai");choose("Confirm");reply(user);reply(owned);reply(list);reply(access);
    assert(verb=="DELETE" && url=="https://plex.tv/api/v2/shared_items/405" && header=="X-Plex-Token: cloud");
    reply("",204);reply("[]");
    auto grant=[&]{
        choose("Invite someone");assert(kb);kb(" guest@example.org ",context);kb=nullptr;h.update();
        choose("Confirm");reply(user);reply(owned);
    };
    grant();reply(R"({"MediaContainer":{"Metadata":[{"playlistType":"audio","ratingKey":"55","title":"Renamed"}]}})");
    assert(!callback);
    grant();reply(list);assert(verb=="POST" && url=="https://plex.tv/api/v2/shared_items");
    assert(post.find("guest@example.org")!=std::string::npos && post.find("server://first/com.plexapp.plugins.library/playlists/55/items")!=std::string::npos);
    assert(post.find("Token")==std::string::npos);
    reply("",503);assert(!callback && h.page.hint.find("unconfirmed")!=std::string::npos);
    grant();reply(list);reply(R"([{"sharedSourceId":310}])");assert(!callback && h.page.hint.find("acknowledged")!=std::string::npos);
    server=original;rowLimit=0;
}
static void lyricChecks(plz::Hub& h){
    using namespace plz;
    using Source=LyricSource;
    assert(Source::open(h,"emby","a:abc")->lines.empty() && !callback);
    assert(Source::open(h,"jellyfin","a:../other")->lines.empty() && !callback);
    auto view=Source::open(h,"jellyfin","a:abc");
    assert(url=="https://jelly.example.org/media/Audio/abc/Lyrics" && header=="Authorization: MediaBrowser test");
    reply(R"({"Lyrics":[{"Start":15000000,"Text":"A"},{"Start":"23100000","Text":"B"}]})");
    assert(view->lines.size()==2 && view->lines[0].start==1500 && view->lines[1].start==2310);
    view->update(1.6);assert(view->active==0);
    view->adjust(100);
    view=Source::open(h,"jellyfin","a:abc");assert(view->offset==100);
    switchedAccount=true;reply(R"({"Lyrics":[{"Text":"old"}]})");
    assert(view->lines.empty());switchedAccount=false;
    const auto metadata=R"({"MediaContainer":{"Metadata":[{"ratingKey":"9","Media":[{"Part":[{"Stream":[
        {"streamType":4,"key":"https://external.example/private","format":"lrc"},
        {"streamType":4,"key":"/library/streams/8","format":"txt"},
        {"streamType":"4","key":"/library/streams/11","codec":"lrc"}]}]}]}]}})";
    assert(Source::plexStream(metadata,"8").empty());
    view=Source::open(h,"plex","track:@first:9");
    assert(url=="https://plex.example/library/metadata/9?checkFiles=1&includeStreams=1");
    reply(metadata);
    assert(url=="https://plex.example/library/streams/11?format=xml" && header=="X-Plex-Token: sample");
    reply(R"(<MediaContainer><Lyrics><Line><Span startOffset="1000" text="A "/><Span startOffset="1700" text="B"/></Line></Lyrics></MediaContainer>)");
    assert(view->lines.size()==1 && view->lines.front().text=="A B" && view->lines.front().words.size()==2);
    assert(view->lines[0].start==1000 && view->lines[0].words[1].start==1700);
    view=Source::open(h,"plex","track:@first:9");view.reset();reply(metadata);
    assert(!callback);
    plztv::Lyrics plain;
    Source::parsePlex(plain,R"({"MediaContainer":{"Lyrics":[{"Line":["one",{"Span":[{"text":"two","startOffset":450}]}]}]}})");
    assert(plain.lines.size()==2 && plain.lines[1].start==450);
    std::ofstream("Music/2.lrc")<<"[00:10][0:4.26]A\n[0:8.7]<0:8.7>B <0:9.02>C\n[OFFSET:+100]";
    view=Source::open(h,"","./Music/2.flac");
    assert(view->lines.size()==3 && view->lines[0].start==4160 && view->lines[2].start==9900);
    assert(view->lines[1].text=="B C" && view->lines[1].words[1].start==8920);
    std::remove("Music/2.lrc");
    assert(!symlink("2.flac","Music/2.lrc"));
    assert(Source::open(h,"","./Music/2.flac")->lines.empty());
    std::remove("Music/2.lrc");
}
static void musicChecks(){
    using namespace plz;
    Hub h;h.home();
    auto click=[&](string label){
        auto &rows=h.page.rows;
        auto it=std::find_if(rows.begin(),rows.end(),[&](auto &r){return r.label==label;});
        if(it==rows.end())std::fprintf(stderr,"Missing %s in %s\n",label.c_str(),h.page.title.c_str());
        assert(it!=rows.end());h.page.pos=int(it-rows.begin());h.input(evo::PadButtons::Cross);
    };
    {
        plztv::MusicPanel panel;
        auto track=[&](string ref){return Hub::Song{ref,"Song",h.songIdentity(ref)};};
        auto& m=h.music;
        m.queue={track("evo://plex/track:@first:33"),track("evo://jellyfin/a:11"),track("evo://emby/a:22")};
        m.bound=true;panel.refresh(h);h.refreshMusicArt(panel);
        assert(url.find("https://plex.example/photo/:/transcode?width=640")==0 && header=="X-Plex-Token: sample");
        std::ifstream file("play.jpg",std::ios::binary);
        string jpg(std::istreambuf_iterator<char>(file),{});
        reply(jpg);assert(panel.primary->width==320);
        m.index=1;h.refreshMusicArt(panel);
        assert(url=="https://jelly.example.org/media/Items/11/Images/Primary?maxWidth=640&maxHeight=640");
        assert(header=="Authorization: MediaBrowser test");
        reply(jpg);assert(panel.primary->width==320);
        m.index=2;h.refreshMusicArt(panel);
        assert(url.find("https://emby.example.org/emby/Items/22/Images/Primary?")==0 && header=="X-Emby-Token: test");
        std::weak_ptr<plztv::MusicPanel::Thumbnail> old=panel.primary;
        m.queue.pop_back();m.index=1;switchedAccount=true;panel.refresh(h);h.refreshMusicArt(panel);
        assert(old.expired() && !panel.primary);
        reply(jpg);assert(!*h.pendingMusicArt);
        switchedAccount=false;
        plztv::Panel history;
        h.visibleHistoryCovers(history,{m.queue[1],m.queue[1]});
        assert(history.albumArt[0]==history.albumArt[1] && callback);
        reply(jpg);assert(history.albumArt[1]->width==128 && history.albumArt[1]->height==72);
        history={};h.visibleHistoryCovers(history,{});
        assert(h.historyCovers.empty());
        m={};
    }
    click("Music");
    std::ofstream("Music/10.flac")<<"file10";std::ofstream("Music/2.flac")<<"file2";
    lyricChecks(h);
    assert(!h.musicPath("./Music/../2.flac",false) && !h.musicPath("https://invalid/audio.mp3",false));
    assert(!h.musicPath("/mnt/usb0/.hidden/work.mp3",false));
    click("Console");click("Play");
    assert(h.music.queue.size()==2 && h.music.queue[0].title=="2.flac");
    struct Player {
        struct Source {string provider,item_id;} source;
        bool isActive(){return true;}
        bool isLiveSource(){return false;}
        bool paused=false;
        void setPaused(bool p){paused=p;}
        void seekTo(double){}
        double getPositionSeconds(){return 12.5;}
        string getCurrentFilePath(){return evo::Application::getInstance().played;}
        Source& getSource(){return source;}
    } player;
    h.musicTick(&player,false);assert(h.music.bound && h.music.history.size()==1);
    {
        using Panel=plztv::MusicPanel;
        Panel panel;
        assert(panel.act(h,Panel::ChangeShuffle) && panel.shuffled && panel.total==2);
        assert(panel.act(h,Panel::CycleRepeat) && h.music.repeat);
        assert(panel.act(h,Panel::CycleRepeat) && h.music.one);
        Hub restored;restored.home();restored.loadMusic();
        assert(restored.music.original.size()==2 && restored.music.one && !restored.music.repeat);
        auto& tools=plztv::playbackTools;
        tools.owner=h.profileStore.activeId();tools.key="Music/2.flac";tools.timer(30,7000);
        assert(h.musicFinished() && !h.music.index);
        tools={};h.restoreQueueSleep();assert(!tools.sleepAt);
        h.musicTick(&player,false);assert(h.music.bound);
        tools.owner=h.profileStore.activeId();tools.key="Music/2.flac";
        h.restoreQueueSleep();assert(tools.sleepAt==1807000 && tools.minutes==30 && !h.music.sleep.until);
        tools={};
        assert(panel.act(h,Panel::CycleRepeat) && !h.music.repeat && !h.music.one);
        assert(panel.act(h,Panel::ChangeShuffle) && !panel.shuffled && !h.music.index);
    }
    assert(h.musicFinished() && h.music.index==1 && player.getCurrentFilePath()=="./Music/10.flac");
    h.musicTick(&player,false);assert(h.music.bound && h.music.history.size()==3);
    assert(h.music.history[1].title=="2.flac" && h.music.history[2].title=="2.flac");
    assert(h.music.history[1].finished && h.music.history[2].finished);
    assert(Hub::listenId(h.music.history[1].occurrence));
    assert(h.music.history[1].occurrence!=h.music.history[2].occurrence);
    // A running clock and a second tick must not generate new occurrences.
    h.musicTick(&player,false);assert(h.music.history.size()==3 && h.music.history.front().playedAt>0);
    assert(h.musicFinished() && h.music.index==1);h.back();
    click("Listening history");
    {
        plztv::Panel panel;
        assert(h.panelView(panel) && panel.historyCount=="3 songs" && panel.historyTabs==2);
        assert(panel.rows.size()==3 && panel.rows.front().selected && panel.rows[1].badge=="2 plays");
        assert(panel.rows[1].description.find("today")!=string::npos);
        h.input(evo::PadButtons::Up);assert(h.page.pos==0);
        h.input(evo::PadButtons::Right);h.input(evo::PadButtons::Cross);
        assert(h.panelView(panel) && panel.historyTab==1 && panel.rows.size()==1);
        assert(panel.rows.front().title=="2.flac" && panel.rows.front().badge=="2 plays");
        h.input(evo::PadButtons::Options);assert(h.page.title=="2.flac");h.back();
        click("Clear");click("Cancel");assert(h.music.history.size()==3);
        Hub persisted;persisted.home();persisted.loadMusic();
        assert(persisted.music.history.size()==3 && persisted.music.history.front().playedAt==h.music.history.front().playedAt);
        click("Clear");click("Confirm");assert(h.music.history.empty() && h.music.queue.size()==2);
        assert(h.panelView(panel) && !panel.total && h.page.pos==1);
    }
    h.back();
    h.listeningHistory("Records","lib:@first:2");
    {
        auto owner=R"([{"clientIdentifier":"first","owned":true}])";
        auto account=R"({"id":89,"home":false})";
        auto record=R"({"MediaContainer":{"size":1,"offset":0,"totalSize":2,"Metadata":[{"type":"track","accountID":1,"librarySectionID":"2","historyKey":"/status/sessions/history/55","ratingKey":"777","title":"Listen","grandparentTitle":"Artist","viewedAt":1764000000}]}})";
        click("Everywhere (Records)");reply(account);reply(R"([{"clientIdentifier":"first","owned":false}])");
        assert(!callback && !h.page.historyTab && h.page.hint.find("owner")!=string::npos);
        click("Everywhere (Records)");reply(account);reply(owner);
        assert(url.find("/status/sessions/history/all?accountID=1&librarySectionID=2")!=string::npos);
        reply(R"({"MediaContainer":{"Metadata":[{"type":"track","accountID":2,"librarySectionID":"2"}]}})");
        assert(!h.page.historyTab && h.page.hint.find("verify")!=string::npos);
        click("Everywhere (Records)");reply(account);reply(owner);reply(record);
        assert(h.page.historyTab==1 && h.page.rows[h.page.pos].label=="Listen");
        click("Loading more");assert(url.find("Container-Start=1")!=string::npos);
        reply(R"({"MediaContainer":{"offset":1,"totalSize":2,"Metadata":[{"type":"track","accountID":1,"librarySectionID":2,"historyKey":"/status/sessions/history/55","ratingKey":777,"title":"Duplicate","viewedAt":"1764000000"}]}})");
        assert(h.page.rows.size()==size_t(h.page.listStart+1) && h.music.history.empty());
        click("Listen");assert(url=="https://plex.example/library/metadata/777");
        reply(R"({"MediaContainer":{"librarySectionID":"2","Metadata":[{"ratingKey":"777","type":"movie"}]}})");
        assert(h.page.hint.find("changed")!=string::npos && h.music.queue.size()==2);
        click("Everywhere (Records)");reply(account);reply(owner);h.back();reply(record);
        assert(h.page.title=="Music");
    }
    click("Play queue");
    {plztv::Panel v;assert(h.panelView(v) && !v.downloads && v.total==2 && v.actions.size()==5);
        h.page.pos=0;h.input(evo::PadButtons::Right);assert(h.page.pos==5);
        h.input(evo::PadButtons::Down);h.input(evo::PadButtons::Left);assert(h.page.pos==0);
        h.input(evo::PadButtons::Right);assert(h.page.pos==6);}
    click("Repeat queue");assert(h.musicFinished() && h.music.index==0);
    click("10.flac");click("Move up");assert(h.music.index==1 && h.music.queue.front().title=="10.flac");
    click("Save as playlist");assert(kb);kb("Favorites",context);kb=nullptr;h.update();
    assert(h.music.lists.at("Favorites").size()==2);
    click("Clear queue");assert(!h.musicFinished());h.back();
    click("Playlists");click("Favorites");click("Play all");
    {
        assert(h.music.playlistTitle=="Favorites");
        Hub restored;restored.loadMusic();assert(restored.music.playlistTitle=="Favorites");
        Hub::MusicOffer offer;
        h.exchangeMusic(offer);assert(h.music.playlistTitle.empty());
        h.exchangeMusic(offer);assert(h.music.playlistTitle=="Favorites");
    }
    assert(player.getCurrentFilePath()=="./Music/10.flac");
    click("10.flac");click("Remove");assert(h.music.lists.at("Favorites").size()==1);
    auto t=std::make_shared<TitleItem>();t->provider="plex";t->id="track:@first:777";t->title="Plex track";
    h.titleScreen(t);click("Sonically similar");
    assert(url=="https://plex.example/library/metadata/777/nearest?limit=50&maxDistance=0.25");
    auto plexMix=R"({"MediaContainer":{"librarySectionID":"2","Metadata":[{"type":"track","ratingKey":"17","title":"Track 17","duration":63000,"librarySectionID":"2"}]}})";
    reply(plexMix);assert(h.page.rows.back().label=="Track 17");h.back();
    click("Start station");assert(verb=="POST" && url.find("/playQueues?uri=")!=string::npos &&
        url.find("%2Fmetadata%2F777%2Fstation%2F")!=string::npos);
    reply(plexMix);h.back();click("Add to queue");h.back();
    h.musicLibrary("Records","plex","lib:@first:2");click("Stations");
    assert(url.find("/hubs/sections/2?includeStations=1")!=string::npos);
    reply(R"({"MediaContainer":{"Hub":[{"title":"My mixes","Metadata":[{"type":"playlist","playlistType":"audio","radio":true,"key":"/library/sections/2/station/1?type=10","title":"Selected mix"},{"type":"playlist","playlistType":"audio","radio":1,"key":"/library/sections/3/station/1","title":"Wrong section"}]}]}})");
    assert(h.page.rows.size()==1 && h.page.rows[0].label=="Selected mix");
    for(auto key:{"//foreign/path","/library/sections/2/stations/..","/library/metadata/1/station?token=bad",
                  "/library/sections/2/station/%2e%2e"})assert(!Hub::stationKey(key,"2"));
    click("Selected mix");assert(verb=="POST" && url.find("%3Ftype%3D10&type=audio")!=string::npos);
    reply(plexMix);h.back();h.back();h.back();
    t->provider="jellyfin";t->id="a:1234";t->title="Jellyfin track";
    h.titleScreen(t);click("Start station");assert(url.find("/Items/1234/InstantMix?userId=user1")!=string::npos);
    switchedAccount=true;reply(R"({"Items":[{"Id":"11","Type":"Audio","Name":"Never import"}]})");switchedAccount=false;
    click("Start station");reply(R"({"Items":[{"Id":"11","Type":"Audio","Name":"Another song"}]})");
    assert(h.page.rows.back().label=="Another song");h.back();click("Add to queue");h.back();
    assert(h.music.queue.size()==4 && h.startSong(2));
    assert(evo::ProviderHostScreen::promoted=="evo://plex/track:@first:777");
    player.source={"plex","track:@first:777"};h.musicTick(&player,false);
    assert(h.music.bound && h.musicFinished() && evo::ProviderHostScreen::promoted=="evo://jellyfin/a:1234");
    player.source={"jellyfin","a:1234"};h.musicTick(&player,false);assert(h.music.bound);
    auto mediaFile=Hub::castFile("plex","12","https://media.example","header",
        R"({"MediaContainer":{"Metadata":[{"type":"track","ratingKey":"12","Media":[{"Part":[{"key":"/library/parts/123/file.mp3","size":3000,"container":"mp3"}]}]}]}})");
    assert(mediaFile.mime=="audio/mpeg" && mediaFile.bytes==3000 && mediaFile.path=="https://media.example/library/parts/123/file.mp3");
    assert(Hub::castFile("plex","12","https://media.example","header",
        R"({"MediaContainer":{"Metadata":[{"type":"track","ratingKey":"12","Media":[{"Part":[{"key":"https://foreign/","size":3000,"container":"mp3"}]}]}]}})").path.empty());
    assert(Hub::castFile("emby","42","https://server","auth",
        R"({"Id":"42","Type":"Audio","MediaSources":[{"Id":"live","Container":"flac","Size":8192}]})").path==
        "https://server/Audio/42/stream?Static=true&MediaSourceId=live");
    assert(Hub::castFile("subsonic","12","https://server/stream","",
        R"({"subsonic-response":{"song":{"id":"12","size":7000,"suffix":"ogg"}}})").mime=="audio/ogg");
    assert(h.sender.phase==CastSender::Idle);
    auto beforePicker=h.page;
    h.castChoice=h.music.queue[3];h.castPicker(h.castChoice,false);
    plztv::Panel outputs;
    assert(h.panelView(outputs) && outputs.outputSheet && outputs.rows[0].badge=="tv-current");
    click("Advanced");assert(h.page.outputSheet && h.page.rows.size()==2);h.back();
    h.outputMusic.profile=h.profileStore.activeId();
    assert(h.castPrepare(h.music.queue[3]) && url.find("Items/1234?Fields=MediaSources")!=string::npos);
    reply(R"({"Id":"1234","Type":"Audio","MediaSources":[{"Id":"audio","Container":"flac","Size":1200}]})");
    assert(h.castLookup && h.castLookup->bytes==1200);
    h.castEnd();h.page=std::move(beforePicker);
    {
        auto video=std::make_shared<TitleItem>();
        video->title="Film";video->provider="jellyfin";video->id="i:9";
        video->resume=12;video->duration=110;video->video=true;video->movie=true;
        h.titleScreen(video);click("Play on");
        assert(h.castChoice.video==video && h.page.outputSheet);
        h.castBrowser.close();
        click("This TV");
        assert(evo::ProviderHostScreen::promoted=="evo://jellyfin/i:9" && evo::ProviderHostScreen::at==12);
        h.back();h.back();
        auto& out=h.outputMusic;
        out.profile=h.profileStore.activeId();out.song=h.castChoice;
        assert(h.castPrepare(out.song) && url.find("/Users/user1/Items/9?Fields=MediaSources")!=string::npos);
        reply(R"({"Id":"9","Type":"Movie","MediaSources":[{"Id":"bad","Container":"mp4","Size":100,"SupportsDirectStream":false},{"Id":"movie","Container":"mp4","Size":160000}]})");
        assert(h.castLookup && h.castLookup->path=="https://jelly.example.org/media/Videos/9/stream?Static=true&MediaSourceId=movie");
        out.source=h.castLookup->source;out.session="session";out.resolving=false;
        h.sender.position=26.25;h.castProgress();
        assert(url=="https://jelly.example.org/media/Sessions/Playing" && verb=="POST" &&
            post.find(R"("PositionTicks":262500000)")!=string::npos && post.find(R"("MediaSourceId":"movie")")!=string::npos);
        reply("",204);h.castProgress();assert(!callback);
        h.sender.paused=true;h.castProgress();
        assert(url.find("/Sessions/Playing/Progress")!=string::npos && post.find(R"("IsPaused":true)")!=string::npos);
        reply("",204);
        switchedAccount=true;h.castProgress(true);assert(!callback && !h.castAuthorized(out.song));
        switchedAccount=false;h.castEnd();assert(url.find("/Sessions/Playing/Stopped")!=string::npos);reply("",204);
        video->provider="plex";video->id="video:@first:42";
        h.titleScreen(video);click("Play on");h.castBrowser.close();
        out.song=h.castChoice;out.profile=h.profileStore.activeId();
        assert(h.castPrepare(out.song) && url=="https://plex.example/library/metadata/42");
        reply(R"({"MediaContainer":{"Metadata":[{"ratingKey":"42","type":"episode","Media":[{"container":"webm","Part":[{"size":6000,"key":"/library/parts/98/1/e.webm"}]}]}]}})");
        assert(h.castLookup && h.castLookup->mime=="video/webm");
        h.sender.position=12;h.castProgress();
        assert(url.find("/:/timeline?ratingKey=42&key=/library/metadata/42&state=playing&time=12000&duration=110000")!=string::npos);
        reply("");h.sender.phase=CastSender::Finished;h.castEnd();
        assert(url.find("state=stopped&time=110000")!=string::npos);reply("");
        h.parentalLockNow();assert(!h.castPlayable(h.castChoice));
        h.back();h.back();
        assert(Hub::castFile("emby","1","https://server","auth",
            R"({"Id":"1","Type":"Audio","MediaSources":[{"Id":"x","Container":"mp4","Size":6000}]})",true).path.empty());
        assert(Hub::castFile("emby","1","https://server","auth",
            R"({"Id":"1","Type":"Movie","MediaSources":[{"Id":"x","Container":"mp4","Size":6000}]})").path.empty());
        assert(Hub::castFile("emby","1","https://server","auth",
            R"({"Id":"1","Type":"Episode","MediaSources":[{"Id":"x","Container":"mp4","Size":6000}]})",true).mime=="video/mp4");
    }
    {
        plztv::MusicPanel panel;panel.first=2;
        h.musicThumbnails(panel);
        assert(callback && url.find("https://plex.example/photo/:/transcode?width=96") == 0);
        assert(header=="X-Plex-Token: sample");
        panel.first=3;h.musicThumbnails(panel); // clear the previous request before it completes
        reply(plz::readSmall("play.jpg",512<<10));
        assert(*h.pendingPosters==0 && !panel.thumbnails[0]);
        h.musicThumbnails(panel);
        assert(callback && url.find("/Items/1234/Images/Primary?maxWidth=96")!=string::npos);
        reply(plz::readSmall("play.jpg",512<<10));
        assert(panel.thumbnails[0]->width==320 && panel.thumbnails[0]->height==180);
        h.musicThumbnails(panel);assert(!callback && panel.thumbnails[0]->width==320);
    }
    const char *receiver=R"([{"Id":"session","UserId":"user1","DeviceId":"one","DeviceName":"Lounge","SupportsRemoteControl":true,"PlayableMediaTypes":["Audio"]},{"Id":"blocked","UserId":"user2","DeviceId":"two","DeviceName":"Other user","SupportsRemoteControl":true,"PlayableMediaTypes":["Audio"]}])";
    h.speakers(h.music.queue[3]);assert(url=="https://jelly.example.org/media/Sessions?ControllableByUserId=user1");
    reply(receiver);assert(h.page.rows.size()==2);click("Lounge");click("Move playback");
    reply("[]");assert(!callback && !player.paused);
    click("Move playback");reply(receiver);
    assert(verb=="POST" && url=="https://jelly.example.org/media/Sessions/session/Playing?PlayCommand=PlayNow&ItemIds=1234&StartPositionTicks=125000000&ControllingUserId=user1");
    reply("",204);reply(receiver);h.musicTick(&player,false);assert(!player.paused);
    click("Check playback");
    reply(R"([{"Id":"session","UserId":"user1","DeviceId":"one","DeviceName":"Lounge","SupportsRemoteControl":true,"PlayableMediaTypes":["Audio"],"NowPlayingItem":{"Id":"1234"},"PlayState":{"IsPaused":false}}])");
    h.musicTick(&player,false);assert(player.paused);
    click("Stop");reply(receiver);assert(!callback);
    switchedAccount=true;click("Play next");assert(!callback);switchedAccount=false;h.back();h.back();
    player.source.item_id="i:other";h.musicTick(&player,false);assert(!h.musicFinished());
    switchedAccount=true;assert(!h.startSong(3));switchedAccount=false;
    Hub restored;restored.loadMusic();
    assert(restored.music.queue.size()==4 && restored.music.lists.at("Favorites").size()==1 && restored.music.repeat);
    click("Duplicate playlist");assert(kb);kb("New mix",context);kb=nullptr;h.update();
    click("Rename playlist");assert(kb);kb("Road mix",context);kb=nullptr;h.update();
    assert(!h.music.lists.count("New mix") && h.music.lists.at("Road mix").size()==1 && h.music.lists.count("Favorites"));
    h.titleScreen(t);click("Add to server playlist");
    assert(url.find("IncludeItemTypes=Playlist")!=string::npos && url.find("MediaTypes=Audio")!=string::npos);
    reply(R"({"Items":[{"Id":"4","Type":"Playlist","Name":"Remote mix"}]})");
    switchedAccount=true;click("Remote mix");assert(!callback);switchedAccount=false;
    click("Remote mix");assert(verb=="POST" && url=="https://jelly.example.org/media/Playlists/4/Items?Ids=1234&UserId=user1");
    reply("",204);h.back();
    h.home();
    auto localMovie=std::make_shared<TitleItem>();
    localMovie->id="video:@first:42";localMovie->provider="plex";localMovie->movie=true;
    localMovie->title="Another film";localMovie->name="Plex";
    h.titleScreen(localMovie);click("Service watchlists");assert(!callback);
    click("Search Plex Discover");assert(url.find("/library/search?query=Another%20film")!=string::npos);
    reply(R"({"MediaContainer":{"SearchResults":[{"SearchResult":[{"Metadata":{"ratingKey":"cloud7","type":"movie","title":"Another film","year":2020}}]}]}})");
    click("Another film");click("Add to watchlist");click("Confirm");
    assert(url.find("addToWatchlist?ratingKey=cloud7")!=string::npos);
    reply("",204);click("Another film");click("Remove from watchlist");click("Confirm");
    assert(url.find("removeFromWatchlist?ratingKey=cloud7")!=string::npos);
    reply("",204);
    h.home();h.watchSources();click("Plex Discover");
    assert(header=="X-Plex-Token: cloud" && url.find("https://discover.provider.plex.tv/library/sections/watchlist/all?")==0);
    reply(R"({"MediaContainer":{"totalSize":2,"Metadata":[{"ratingKey":"film1","type":"movie","title":"Cloud film"},{"ratingKey":"../bad","type":"show","title":"Bad"}]}})");
    assert(h.page.gallery && h.page.rows.size()==1);
    click("Cloud film");click("Remove from watchlist");click("Cancel");assert(!callback);
    click("Remove from watchlist");click("Confirm");
    assert(verb=="PUT" && url=="https://discover.provider.plex.tv/actions/removeFromWatchlist?ratingKey=film1");
    reply("",204);assert(!h.page.gallery);h.back();
    click("Connect Trakt");
    if(!*plz_trakt_client){assert(kb);kb("trakt-client",context);kb=nullptr;h.update();}
    assert(url=="https://api.trakt.tv/oauth/device/code");
    reply(R"({"user_code":"ABC1","device_code":"device","expires_in":100})");
    h.update();assert(!callback);
    h.traktPair.next={};h.update();assert(url=="https://api.trakt.tv/oauth/device/token");
    reply("",400);h.update();assert(!callback && h.traktPair.interval==5);
    h.traktPair.next={};h.update();reply("",429);assert(h.traktPair.interval==10);
    h.traktPair.next={};h.update();reply(R"({"access_token":"private-token","refresh_token":"rotate","expires_in":3600})");
    assert(h.traktPair.code.empty() && !h.keepTrakt);
    click("Remember Trakt");assert(h.keepTrakt);
    h.restoreServices();assert(h.keepTrakt && h.traktAccess=="private-token");
    h.traktExpiry=1;
    bool resumed=false;
    h.traktRequest("GET","/sync/watchlist","",[&](const string&){resumed=true;});
    h.back();reply(R"({"access_token":"late-renewal","refresh_token":"rotate-2","expires_in":3600})");
    h.restoreServices();assert(!callback && !resumed && h.traktAccess=="late-renewal");
    h.watchSources();h.traktExpiry=1;
    click("Trakt");assert(url=="https://api.trakt.tv/oauth/token" && post.find("rotate")!=string::npos);
    reply(R"({"access_token":"new-token","refresh_token":"rotated","expires_in":3600})");
    assert(verb=="GET" && header=="Authorization: Bearer new-token");
    reply(R"([{"type":"show","show":{"title":"Test series","ids":{"trakt":11}}}])");
    h.input(evo::PadButtons::TouchPad);assert(kb);kb("series",context);kb=nullptr;h.update();
    reply(R"([{"type":"show","show":{"title":"Next series","ids":{"trakt":12}}},{"type":"show","show":{"title":"Test series","ids":{"trakt":11}}}])");
    assert(url=="https://api.trakt.tv/sync/watchlist" && verb=="GET");
    reply(R"([{"type":"movie","movie":{"ids":{"trakt":12}}},{"type":"show","show":{"ids":{"trakt":11}}}])");
    click("Test series");click("Remove from watchlist");click("Cancel");h.back();
    click("Next series");click("Add to watchlist");click("Confirm");
    assert(post==R"({"shows":[{"ids":{"trakt":12}}]})");reply(R"({"added":{"shows":1}})");
    h.back();h.restoreServices();
    assert(h.traktAccess=="new-token" && h.traktRefresh=="rotated" && h.traktExpiry>std::time(nullptr));
    click("Disconnect Trakt");h.restoreServices();assert(h.traktAccess.empty() && !h.keepTrakt);
    click("Connect Trakt");if(kb){kb("client",context);kb=nullptr;h.update();}
    reply(R"({"user_code":"ABC2","device_code":"cancel","expires_in":60})");
    h.traktPair.next={};h.update();h.back();reply(R"({"access_token":"late"})");h.update();
    assert(h.traktAccess.empty() && h.traktPair.code.empty());
    h.home();click("Music");click("OpenSubsonic");click("API key");assert(kb);
    kb("https://music.example/media/rest/",context);kb=nullptr;h.update();assert(kb && secret);
    kb("private-sonic-key",context);kb=nullptr;h.update();
    assert(verb=="POST" && url=="https://music.example/media/rest/ping.view" && post.find("apiKey=private-sonic-key")!=string::npos);
    reply(R"({"subsonic-response":{"status":"ok"}})");assert(!h.keepSonic);
    click("Remember OpenSubsonic");assert(h.keepSonic);
    auto scoped=h.sonic.owner;h.restoreServices();
    assert(h.keepSonic && h.sonic.owner==scoped && h.sonic.apiKey=="private-sonic-key");
    click("Forget saved API key");assert(!h.keepSonic && h.sonic.owner==scoped);
    click("Artists");assert(url.find("/getArtists.view")!=string::npos);
    reply(R"({"subsonic-response":{"status":"ok","artists":{"index":[{"artist":[{"id":"../bad","name":"Unsafe"}]},{"artist":[{"id":"12","name":"Indexed"}]}]}}})");
    assert(h.page.rows.size()==1);click("Indexed");assert(post.find("&id=12")!=string::npos);
    reply(R"({"subsonic-response":{"status":"ok","artist":{"album":[]}}})");h.back();h.back();
    click("Albums");assert(post.find("&type=alphabeticalByName&size=50&offset=0")!=string::npos);
    string albums;
    for(int n=0;n<50;++n)albums+=(n?",":"")+string(R"({"id":"7","name":"Album"})");
    reply(R"({"subsonic-response":{"status":"ok","albumList2":{"album":[)"+albums+"]}}}");
    click("Next page");assert(post.find("&type=alphabeticalByName&size=50&offset=50")!=string::npos);
    reply(R"({"subsonic-response":{"status":"ok","albumList2":{"album":[]}}})");h.back();h.back();
    Hub::Song sample{"evo://subsonic/99","Opening",scoped};
    sample.coverId="al-33";string artUrl,auth;
    assert(h.musicArtRequest(sample,96,artUrl,auth) && auth.empty());
    assert(artUrl.find("/rest/getCoverArt.view?")!=string::npos && artUrl.find("&id=al-33&size=96")!=string::npos);
    click("Search");assert(kb);
    kb("A & B",context);kb=nullptr;h.update();assert(post.find("query=A%20%26%20B")!=string::npos);
    reply(R"({"subsonic-response":{"status":"ok","searchResult3":{"artist":[{"id":"12","name":"Artist"}]}}})");
    click("Artist");assert(url.find("/getArtist.view")!=string::npos);
    reply(R"({"subsonic-response":{"status":"ok","artist":{"album":[{"id":"7","name":"Live album"}]}}})");
    click("Live album");
    reply(R"({"subsonic-response":{"status":"ok","album":{"artist":"Artist","year":2012,"song":[{"id":"99","title":"Opening","artist":"Guest","suffix":"flac","samplingRate":44100,"bitDepth":16},{"id":"../broken","title":"Bad"}]}}})");
    {
        auto savedMusic=h.music;
        h.music.queue={{"evo://subsonic/99","Opening","other-account"}};
        h.music.bound=true;h.music.index=0;
        plztv::Panel other;
        assert(h.panelView(other) && other.albumYear==2012 && other.albumFormat=="FLAC 44.1 kHz · 16 bit");
        assert(other.rows.size()==1 && other.rows[0].description=="Guest" && other.playingTrack==-1);
        h.music.queue[0].scope=scoped;
        plztv::Panel current;
        assert(h.panelView(current) && current.playingTrack==0);
        h.music=std::move(savedMusic);
    }
    click("Opening");click("Add to server playlist");
    reply(R"({"subsonic-response":{"status":"ok","playlists":{"playlist":[{"id":"88","name":"Drive"}]}}})");
    click("Drive");assert(url.find("/updatePlaylist.view")!=string::npos && post.find("playlistId=88&songIdToAdd=99")!=string::npos);
    reply(R"({"subsonic-response":{"status":"ok"}})");
    const char *sonicList=R"({"subsonic-response":{"status":"ok","playlist":{"id":"88","name":"Drive","songCount":3,"public":false,"entry":[{"id":"4","title":"One"},{"id":"6","title":"Two"},{"id":"4","title":"One again"}]}}})";
    const char *shorter=R"({"subsonic-response":{"status":"ok","playlist":{"id":"88","name":"Drive","songCount":2,"public":true,"entry":[{"id":"4","title":"One"},{"id":"6","title":"Two"}]}}})";
    h.openSonicList("88");reply(sonicList);click("Share with server users");click("Confirm");reply(sonicList);
    assert(post.find("playlistId=88&public=true")!=string::npos);reply(R"({"subsonic-response":{"status":"ok"}})");reply(sonicList);
    click("One again");click("Move up");reply(sonicList);
    assert(url.find("/createPlaylist.view")!=string::npos && post.find("playlistId=88&songId=4&songId=4&songId=6")!=string::npos);
    reply(R"({"subsonic-response":{"status":"ok"}})");reply(sonicList);
    click("One again");click("Remove from server playlist");click("Confirm");reply(shorter);
    assert(!callback && h.page.hint.find("changed")!=string::npos);
    click("Remove from server playlist");click("Confirm");reply(sonicList);
    assert(post.find("playlistId=88&songIndexToRemove=2")!=string::npos);
    reply(R"({"subsonic-response":{"status":"ok"}})");reply(shorter);
    click("Make private");click("Cancel");h.back();
    click("Start station");assert(post.find("id=99")!=string::npos);
    reply(R"({"subsonic-response":{"status":"ok","similarSongs2":{"song":[{"id":"111","title":"Second","duration":201}]}}})");
    {
        plztv::Panel preview;
        assert(h.panelView(preview) && preview.actionGrid && preview.rows.size()==1 && preview.actions.size()==4);
        assert(preview.duration=="3 min" && preview.rows[0].badge=="3:21" && !callback);
        h.input(evo::PadButtons::Right);assert(h.page.pos==1);
        h.input(evo::PadButtons::Down);assert(h.page.pos==3);
        h.input(evo::PadButtons::Right);assert(h.page.pos==h.page.listStart);
        h.input(evo::PadButtons::Left);assert(h.page.pos==1);
    }
    click("Play");
    assert(h.music.expected=="evo://subsonic/111" && evo::Application::getInstance().subsonicItem=="111");
    assert(evo::Application::getInstance().played.find("/rest/stream.view?")!=string::npos);
    player.source.provider="subsonic";player.source.item_id="111";
    h.musicTick(&player,false);
    assert(!h.music.history.empty() && h.music.history.front().scope==scoped);
    auto listenedAt=h.music.history.front().started;
    h.sonicRequest("ping","",[](cJSON*){});
    assert(callback && h.busy);
    assert(h.musicFinished() && h.music.history.front().finished && h.music.scrobbles.size()==1);
    reply(R"({"subsonic-response":{"status":"ok"}})");
    assert(!h.busy && !callback);
    h.update();
    assert(callback && verb=="POST" && url=="https://music.example/media/rest/scrobble.view");
    assert(url.find("private-sonic-key")==string::npos && post.find("apiKey=private-sonic-key")!=string::npos);
    assert(post.find("&id=111&time="+std::to_string(listenedAt)+"&submission=true")!=string::npos);
    assert(h.musicFinished() && h.music.scrobbles.empty() && url=="https://music.example/media/rest/scrobble.view");
    reply(R"({"subsonic-response":{"status":"ok"}})");
    h.restoreServices();assert(!h.keepSonic && h.sonic.owner.empty() && !h.startSong(0));
    h.home();click("Music");click("OpenSubsonic");click("Username and password");assert(kb);
    kb("https://music.example/media",context);kb=nullptr;h.update();assert(kb);
    kb("DJ & Friends",context);kb=nullptr;h.update();assert(kb && secret);
    kb("my-password",context);kb=nullptr;h.update();
    assert(post.find("&u=DJ%20%26%20Friends&t=")!=string::npos && post.find("my-password")==string::npos);
    auto salt=post.substr(post.find("&s=")+3,32);
    assert(CompanionProtocol::validHex(salt));
    reply(R"({"subsonic-response":{"status":"ok"}})");assert(!h.keepSonic);
    auto signedUrl=h.sonic.stream("1");
    assert(signedUrl.find("&t=")!=string::npos && signedUrl.find("my-password")==string::npos &&
           signedUrl.find(salt)==string::npos && signedUrl!=h.sonic.stream("1"));
    click("Remember OpenSubsonic");h.restoreServices();
    assert(h.keepSonic && h.sonic.user=="DJ & Friends" && h.sonic.password=="my-password");
    click("Forget saved password");h.restoreServices();assert(h.sonic.owner.empty());
    assert(h.playbackBookmark("album/111",43.5)==43.5 && h.playbackBookmark("album/111",-2)==43.5);
    assert(h.playbackBookmark("album/111",-1)==-1 && h.playbackBookmark("album/111",-2)==-1);
    auto raw=readSmall("pleazyng-music.json",65536);
    for(auto value:{"example.org","Authorization","X-Plex","MediaBrowser","https://","sample","private-sonic-key","apiKey="})assert(raw.find(value)==string::npos);
    std::remove("Music/10.flac");std::remove("Music/2.flac");std::remove("pleazyng-music.json");
}
#include "party.cpp"
static void profileStoreChecks(){
    char temp[]="/tmp/pleazyng-profile-test-XXXXXX";
    char* dir=mkdtemp(temp);assert(dir);
    const std::string path=std::string(dir)+"/profiles.json";
    plz::ProfileStore profiles(path);
    assert(profiles.load() && profiles.profiles().size()==1);
    assert(profiles.active() && profiles.active()->id=="default");
    const std::vector<std::string> customOrder={"browse","resume","nextup","recent","latest","saved","favorites","libraries"};
    plz::PortableSettings preferences;
    preferences.appLanguage="fr-CA";preferences.catalogList=true;preferences.libraryDensity=5;
    preferences.textSize=2;preferences.directHeight=1440;preferences.directFps=120;
    preferences.directHevc=false;preferences.keepPictures=false;preferences.autoFel=false;
    preferences.groupByServer=false;preferences.startup="games";preferences.homeOrder=customOrder;
    preferences.hiddenBands={"recent"};preferences.rotateHome=false;
    preferences.hasPlayerSettings=true;
    preferences.playerSettingsJson="{\"schema\":1,\"motionSmoothing\":6,\"subtitleSize\":3}";
    assert(profiles.setPreferences("default",preferences));
    assert(profiles.setCollections("default",{{"evo://plex/one","One"}},{}));
    assert(profiles.setDiscovery("default","Watch","Revisit",{{"evo://plex/history:1","Earlier","Hidden"}}));
    assert(profiles.setRecentQueries("default",{"  Series  ","series","Film",std::string(257,'x'),"\xc0\x80"}));
    assert((profiles.find("default")->recentQueries==std::vector<std::string>{"Series","Film"}));
    const std::string emoji="\xf0\x9f\x8e\xac";
    assert(plz::ProfileStore::normalizeRecentQuery(std::string(252, 'x')+emoji+emoji).size()==260);
    assert(plz::ProfileStore::normalizeRecentQuery(std::string(253, 'x')+emoji+emoji).empty());
    const auto pin=plz::parental::hashPin("2468");assert(!pin.empty());
    std::string second;
    assert(profiles.create("  Kids  ",pin,&second));
    assert(second.size()==32 && second!="default" && profiles.activeId()=="default");
    assert(profiles.setCollections(second,{{"evo://plex/two","Two"}},{{"evo://plex/show","Show"}}));
    assert(profiles.setDiscovery(second,"Listen","In progress",{{"evo://plex/history:2","Later","Skipped"}}));
    assert(profiles.setRecentQueries(second,{"Kids","series"}));
    assert(profiles.setActive(second));
    assert(profiles.rename(second,"Young viewers"));
    plz::ProfileStore restored(path);
    assert(restored.load() && restored.activeId()==second);
    assert(restored.active()->name=="Young viewers" && restored.active()->pinHash==pin);
    assert(plz::parental::verifyPin("2468",restored.active()->pinHash));
    assert(!plz::parental::verifyPin("1357",restored.active()->pinHash));
    assert(restored.active()->picks.size()==1 && restored.active()->picks.front().title=="Two");
    assert(restored.active()->watchlist.size()==1 && restored.active()->watchlist.front().title=="Show");
    assert(restored.active()->discoveryPresent && restored.active()->discoveryFamily=="Listen" &&
           restored.active()->discoveryFamiliarity=="In progress" &&
           restored.active()->discoveryHistory.size()==1 && restored.active()->discoveryHistory.front().title=="Later");
    assert((restored.active()->recentQueries==std::vector<std::string>{"Kids","series"}));
    assert(restored.find("default")->picks.front().title=="One");
    assert((restored.find("default")->recentQueries==std::vector<std::string>{"Series","Film"}));
    assert(restored.find("default")->discoveryPresent && restored.find("default")->discoveryFamily=="Watch" &&
           restored.find("default")->discoveryFamiliarity=="Revisit" &&
           restored.find("default")->discoveryHistory.front().action=="Hidden");
    plz::PortableSettings stored;
    assert(restored.find("default")->preferencesPresent &&
           plz::parsePortableSettings(restored.find("default")->preferencesJson,stored));
    assert(stored.appLanguage=="fr-CA" && stored.catalogList && stored.libraryDensity==5 &&
           stored.textSize==2 && stored.directHeight==1440 && stored.directFps==120 && !stored.directHevc &&
           !stored.keepPictures && !stored.autoFel && !stored.groupByServer && stored.startup=="games" &&
           stored.homeOrder==customOrder && stored.hiddenBands==std::vector<std::string>{"recent"} &&
           !stored.rotateHome && stored.hasPlayerSettings && stored.playerSettingsJson==preferences.playerSettingsJson);
    auto invalid=preferences;invalid.startup="invalid";
    assert(!restored.setPreferences("default",invalid));
    invalid=preferences;invalid.homeOrder={"browse","browse"};
    assert(!restored.setPreferences("default",invalid));
    invalid=preferences;invalid.hiddenBands={"not-a-home-row"};
    assert(!restored.setPreferences("default",invalid));
    assert(!restored.create("\n",""));
    assert(!restored.rename(second,std::string(97,'x')));
    assert(!restored.setCollections(second,{{"evo://plex/bad","unsafe://title"}},{}));
    assert(!restored.setDiscovery(second,"Games","Any",{}));
    assert(!restored.setDiscovery(second,"Anything","Any",{{"evo://plex/duplicate","One","Hidden"},
                                                                {"evo://plex/duplicate","Two","Skipped"}}));
    std::vector<std::string> moreQueries;
    for(int i=0;i<25;i++)moreQueries.push_back("Query "+std::to_string(i));
    assert(restored.setRecentQueries(second,moreQueries));
    assert(restored.find(second)->recentQueries.size()==plz::ProfileStore::maxRecentQueries);
    assert(restored.find(second)->recentQueries.front()=="Query 0" && restored.find(second)->recentQueries.back()=="Query 19");
    assert(!restored.remove(second));
    assert(restored.setActive("default") && restored.remove(second));
    assert(!restored.remove("default"));
    struct stat info{};assert(stat(path.c_str(),&info)==0 && (info.st_mode&0777)==0600);
    const auto corrupt=std::string(dir)+"/corrupt.json";
    {FILE* file=std::fopen(corrupt.c_str(),"wb");assert(file);std::fputs("{broken",file);std::fclose(file);}
    plz::ProfileStore bad(corrupt);assert(!bad.load());
    const auto legacyPath=std::string(dir)+"/legacy.json";
    {
        std::ofstream legacy(legacyPath);
        assert(legacy);
        legacy<<R"({"version":1,"activeId":"default","profiles":[{"id":"default","name":"Default","pinHash":"","collectionsPresent":true,"preferencesPresent":true,"startup":"games","homeOrder":["browse","resume","nextup","recent","latest","saved","favorites","libraries"],"hiddenHome":["recent"],"rotateHome":false}]})";
    }
    plz::ProfileStore upgraded(legacyPath);
    plz::PortableSettings migrated;
    assert(upgraded.load() && upgraded.active()->preferencesPresent &&
           plz::parsePortableSettings(upgraded.active()->preferencesJson,migrated) &&
           migrated.startup=="games" && migrated.homeOrder.front()=="browse" &&
           migrated.hiddenBands==std::vector<std::string>{"recent"} && !migrated.rotateHome &&
           !migrated.hasPlayerSettings);
    std::filesystem::remove_all(dir);
}

static void profilePreferenceMigrationChecks(){
    char temp[]="/tmp/pleazyng-profile-migration-test-XXXXXX";
    char* dir=mkdtemp(temp);assert(dir);
    plz::Hub h;
    h.profileStore=plz::ProfileStore(std::string(dir)+"/profiles.json");
    assert(h.profileStore.load() && !h.profileStore.active()->preferencesPresent);
    auto& player=evo::Application::getInstance().settings;
    player.portable="{\"schema\":1,\"motionSmoothing\":4,\"subtitleSize\":2}";
    player.exportOkay=false;
    {
        std::ofstream legacy("pleazyng-library.json");
        assert(legacy);
        legacy<<R"({"startup":"games","rotateHome":false,"discoveryFamily":"Watch","discoveryFamiliarity":"Revisit",
            "discoveryHistory":[{"ref":"evo://plex/video:0:710","title":"Legacy decision","action":"Hidden"}],"homeRows":[
            {"id":"browse"},{"id":"favorites","hidden":true},{"id":"resume"},
            {"id":"nextup"},{"id":"recent"},{"id":"latest"},{"id":"saved"},{"id":"libraries"}]})";
    }
    const int providerRebindsBefore=providerRebinds;
    h.load();
    assert(providerRebinds==providerRebindsBefore+1);
    const auto* active=h.profileStore.active();
    assert(active && !active->preferencesPresent && h.startup=="games" &&
           h.homeOrder.front()=="browse" &&
           player.portable=="{\"schema\":1,\"motionSmoothing\":4,\"subtitleSize\":2}");
    assert(active->discoveryPresent && active->discoveryFamily=="Watch" &&
           active->discoveryFamiliarity=="Revisit" && active->discoveryHistory.size()==1 &&
           active->discoveryHistory.front().title=="Legacy decision");
    player.exportOkay=true;
    assert(h.save());
    active=h.profileStore.active();
    plz::PortableSettings migrated;
    assert(active && active->preferencesPresent &&
           plz::parsePortableSettings(active->preferencesJson,migrated) && migrated.startup=="games" &&
           migrated.homeOrder.front()=="browse" && migrated.hiddenBands==std::vector<std::string>{"favorites"} &&
           !migrated.rotateHome && migrated.hasPlayerSettings &&
           migrated.playerSettingsJson=="{\"schema\":1,\"motionSmoothing\":4,\"subtitleSize\":2}");
    assert(h.startup=="games" && h.homeOrder.front()=="browse" && h.hiddenBands.count("favorites") && !h.rotateHome);
    assert(h.family=="Watch" && h.familiar=="Revisit" && h.decisions.size()==1 &&
           h.decisions.front().title=="Legacy decision");
    std::remove("pleazyng-library.json");
    std::filesystem::remove_all(dir);
}

static void profileSwitchChecks(){
    char temp[]="/tmp/pleazyng-profile-switch-test-XXXXXX";
    char* dir=mkdtemp(temp);assert(dir);
    plz::Hub h;
    h.loaded=true;
    h.profileStore=plz::ProfileStore(std::string(dir)+"/profiles.json");
    h.profileStoreReady=h.profileStore.load();assert(h.profileStoreReady);
    auto click=[&](const std::string& name){
        auto it=std::find_if(h.page.rows.begin(),h.page.rows.end(),[&](const auto& row){return row.label==name;});
        assert(it!=h.page.rows.end());h.page.pos=int(it-h.page.rows.begin());h.input(evo::PadButtons::Cross);
    };
    auto enter=[&](const std::string& value){
        assert(kb);auto callback=kb;kb=nullptr;callback(value.c_str(),context);h.update();
    };
    h.picks={{"evo://plex/video:0:101","Default film"}};
    h.watchlist={{"evo://plex/video:0:102","Default queue"}};
    auto pad=[&](std::string value){
        using namespace evo::PadButtons;
        assert(!kb && h.companionBlocked());
        for(auto c:value){
            const int key=c=='0'?10:c-'1';
            assert(!h.entryPin.id.empty());
            while(h.entryPin.key>=3)h.input(Up);
            while(h.entryPin.key%3>key%3)h.input(Left);
            while(h.entryPin.key%3<key%3)h.input(Right);
            while(h.entryPin.key/3<key/3)h.input(Down);
            assert(h.entryPin.key==key);h.input(Cross);
        }
    };
    auto& player=evo::Application::getInstance().settings;
    const std::string defaultPlayer="{\"schema\":1,\"motionSmoothing\":5,\"subtitleSize\":2}";
    const std::string childPlayer="{\"schema\":1,\"motionSmoothing\":8,\"subtitleSize\":4}";
    player.portable=defaultPlayer;
    assert(h.setPlaybackSteps({45,15,2}));
    h.videoPolicy={8000,720,true};
    std::string movieKey(32,'a'),editionKey(32,'b');
    assert(!h.profileStore.rememberVersion(movieKey,"invalid"));
    assert(h.profileStore.rememberVersion(movieKey,editionKey));
    h.appLanguage="fr-CA";h.catalogList=true;h.appearance.density=5;h.appearance.textSize=2;
    h.appearance.solid=true;h.appearance.still=true;h.appearance.strongFocus=true;
    h.appearance.clock=false;h.appearance.clockFormat=plztv::ClockFormat::TwelveHour;
    h.appearance.display.percent=110;h.appearance.display.theme=3;
    h.appearance.display.inset={30,20,20,20};h.appearance.display.saver=true;
    h.appearance.display.libraries={h.serviceScope("evo://jellyfin/lib:movies:main")};
    h.appearance.badges=false;h.pcQuality.height=1440;h.pcQuality.fps=120;h.pcQuality.hevc=false;
    h.mosaic.keepPictures=false;h.autoFel=false;h.groupByServer=false;
    h.startup="games";h.homeOrder={"browse","resume","nextup","recent","latest","saved","favorites","libraries"};
    h.hiddenBands={"recent"};h.rotateHome=false;
    h.family="Watch";h.familiar="Revisit";
    h.decisions={{"evo://plex/video:0:103","Default decision","Hidden"}};
    h.recentQueries={"Default search","Series"};
    assert(h.save());
    std::string child;
    assert(h.profileStore.create("Child", "", &child));
    assert(!h.profileStore.find(child)->preferencesPresent);

    PlzParametric correction{1,-20,1,{{1,60,-50,74}}};
    assert(h.saveCorrection("default",correction));
    assert(h.changeSubtitleOrder("engfra") && appliedOrder=="engfra");
    h.lastRemoval={"evo://plex/video:0:999","Removed in Default"};
    h.removalOwner="default";h.feeds={"https://example.org/default.rss"};
    h.positions["Default book"]={2,10};
    h.parentalUnlockedUntil=std::chrono::steady_clock::now()+std::chrono::hours(1);
    h.home();h.profileMenu();click("Child");
    assert(!h.correction.count && !h.saveCorrection("default",correction));
    assert(appliedOrder.empty() && h.subtitleOrder.empty());
    assert(!h.videoPolicy.last && h.videoPolicy.home==0 && h.videoPolicy.away==-1);
    assert(h.profileStore.videoVersion(movieKey).empty());
    assert(h.steps.forward==30 && plz::activeSteps.backward==10 && plz::activeSteps.intro==-1);
    assert(h.lastRemoval.title.empty() && h.removalOwner.empty());
    assert(h.feeds.empty() && h.positions.empty() && h.parentalUnlockedUntil.time_since_epoch().count()==0);
    h.savedPicks();
    assert(std::none_of(h.page.rows.begin(),h.page.rows.end(),[](const auto& r){return r.label=="Undo removal";}));
    h.back();h.feeds={"https://example.org/child.rss"};
    assert(h.profileStore.activeId()==child && h.picks.empty() && h.watchlist.empty());
    assert(h.recentQueries.empty());
    assert(h.family=="Anything" && h.familiar=="Any" && h.decisions.empty() && h.skips.empty());
    assert(h.appLanguage=="en" && !h.catalogList && h.appearance.density==3 && h.appearance.textSize==0 &&
           !h.appearance.solid && !h.appearance.still && !h.appearance.strongFocus && h.appearance.clock &&
           h.appearance.clockFormat==plztv::ClockFormat::System && h.appearance.badges &&
           h.appearance.display.percent==100 && h.appearance.display.libraries.empty() && !h.appearance.display.saver &&
           h.pcQuality.height==2160 && h.pcQuality.fps==60 && h.pcQuality.hevc && h.mosaic.keepPictures &&
           h.autoFel && h.groupByServer && h.startup=="discover" && h.homeOrder.front()=="resume" &&
           h.hiddenBands.empty() && h.rotateHome && player.portable=="{\"schema\":1,\"motionSmoothing\":0}");
    h.picks={{"evo://plex/video:0:201","Child film"}};
    h.watchlist={{"evo://plex/video:0:202","Child queue"}};
    h.appLanguage="es";h.catalogList=true;h.appearance.density=2;h.appearance.textSize=1;
    h.appearance.solid=true;h.appearance.still=false;h.appearance.strongFocus=true;
    h.appearance.clock=false;h.appearance.clockFormat=plztv::ClockFormat::TwentyFourHour;
    h.appearance.badges=false;h.pcQuality.height=1080;h.pcQuality.fps=30;h.pcQuality.hevc=false;
    h.mosaic.keepPictures=false;h.autoFel=false;h.groupByServer=false;
    player.portable=childPlayer;
    h.startup="search";h.homeOrder={"favorites","resume","nextup","recent","latest","saved","libraries","browse"};
    h.hiddenBands={"latest"};h.rotateHome=false;
    h.family="Listen";h.familiar="In progress";
    h.decisions={{"evo://plex/video:0:104","Child decision","Skipped"}};
    h.skips={"evo://plex/video:0:104"};
    h.recentQueries={"Kids search"};
    assert(h.save());

    const auto pin=plz::parental::hashPin("2468");assert(h.profileStore.setPinHash(child,pin));
    h.profileMenu(false);click("Default");
    assert(h.profileStore.activeId()=="default" && h.picks.front().title=="Default film");
    assert(h.correction.count==1 && h.correction.bands[0].hz==60);
    assert(h.subtitleOrder=="engfra" && appliedOrder=="engfra");
    assert(h.videoPolicy.last && h.videoPolicy.home==8000 && h.videoPolicy.away==720);
    assert(h.profileStore.videoVersion(movieKey)==editionKey);
    assert(h.steps.forward==45 && plz::activeSteps.backward==15 && plz::activeSteps.intro==2);
    assert(h.feeds.size()==1 && h.feeds.front()=="https://example.org/default.rss" && h.positions.at("Default book").second==10);
    assert((h.recentQueries==std::vector<std::string>{"Default search","Series"}));
    assert(h.appLanguage=="fr-CA" && h.catalogList && h.appearance.density==5 && h.appearance.textSize==2 &&
           h.appearance.solid && h.appearance.still && h.appearance.strongFocus && !h.appearance.clock &&
           h.appearance.clockFormat==plztv::ClockFormat::TwelveHour && !h.appearance.badges &&
           h.appearance.display.percent==110 && h.appearance.display.theme==3 && h.appearance.display.saver &&
           h.appearance.display.inset[0]==30 && h.appearance.display.libraries.size()==1 &&
           h.pcQuality.height==1440 && h.pcQuality.fps==120 && !h.pcQuality.hevc && !h.mosaic.keepPictures &&
           !h.autoFel && !h.groupByServer && player.portable==defaultPlayer);
    assert(h.startup=="games" && h.homeOrder.front()=="browse" && h.hiddenBands.count("recent") && !h.rotateHome);
    assert(h.family=="Watch" && h.familiar=="Revisit" && h.decisions.size()==1 &&
           h.decisions.front().title=="Default decision" && h.skips.empty());
    h.profileMenu(false);click("Child");pad("1357");assert(h.entryPin.wrong);
    h.input(evo::PadButtons::Circle);assert(h.entryPin.id.empty());
    assert(h.profileStore.activeId()=="default");
    h.profileMenu(false);click("Child");pad("2468");
    assert(h.profileStore.activeId()==child && h.picks.front().title=="Child film" &&
           h.watchlist.front().title=="Child queue");
    assert((h.recentQueries==std::vector<std::string>{"Kids search"}));
    assert(h.positions.empty() && h.feeds.size()==1 && h.feeds.front()=="https://example.org/child.rss");
    h.start();h.update();assert(h.page.route==plz::Route::StartupPicker);
    h.input(evo::PadButtons::Square);h.input(evo::PadButtons::Circle);assert(!h.overlay && h.page.route==plz::Route::StartupPicker);
    h.input(evo::PadButtons::Left);assert(h.page.pos==0);
    h.input(evo::PadButtons::Right);assert(h.page.pos==1);
    h.input(evo::PadButtons::Cross);pad("70");
    plztv::Panel pinView;assert(h.panelView(pinView) && pinView.picker.pad && pinView.picker.dots==2);
    h.input(evo::PadButtons::Right);h.input(evo::PadButtons::Cross);assert(h.entryPin.filled==1);
    h.input(evo::PadButtons::Square);assert(h.entryPin.filled==0);
    pad("1234");assert(h.page.route==plz::Route::StartupPicker && h.entryPin.wrong);
    assert(h.panelView(pinView) && pinView.picker.wrong && !pinView.picker.dots);
    pad("2468");assert(h.page.route!=plz::Route::StartupPicker && h.entryPin.id.empty());
    h.home();const int last=h.section;
    h.activateTab(h.tabIndex("watchlist"));assert(kb && secret);enter("1234");
    assert(h.rail() && last==h.section);
    h.activateTab(h.tabIndex("watchlist"));assert(kb && secret);enter("2468");
    assert(h.section==h.tabIndex("watchlist") && h.catalogGrant==child);
    h.openDrawer();h.activateTab(h.drawerPosition(h.tabIndex("explore")));
    assert(!kb && h.section==h.tabIndex("explore"));
    h.openDrawer();h.activateTab(h.drawerPosition(h.tabIndex("libraries")));
    assert(h.catalogGrant.empty());
    h.openDrawer();h.activateTab(h.drawerPosition(h.tabIndex("settings")));
    assert(kb && secret);enter("");
    assert(h.overlay && h.section==h.tabIndex("libraries"));
    h.input(evo::PadButtons::Circle);
    h.removeDownload("Downloads","test.mp4");assert(kb && secret);enter("1234");
    assert(h.page.route==plz::Route::Libraries);
    h.profileMenu(false);
    assert(h.appLanguage=="es" && h.catalogList && h.appearance.density==2 && h.appearance.textSize==1 &&
           h.appearance.solid && !h.appearance.still && h.appearance.strongFocus && !h.appearance.clock &&
           h.appearance.clockFormat==plztv::ClockFormat::TwentyFourHour && !h.appearance.badges &&
           h.pcQuality.height==1080 && h.pcQuality.fps==30 && !h.pcQuality.hevc && !h.mosaic.keepPictures &&
           !h.autoFel && !h.groupByServer && player.portable==childPlayer);
    assert(h.startup=="search" && h.homeOrder.front()=="favorites" && h.hiddenBands.count("latest") && !h.rotateHome);
    assert(h.family=="Listen" && h.familiar=="In progress" && h.decisions.size()==1 &&
           h.decisions.front().title=="Child decision" && h.skips.size()==1 &&
           h.skips.front()=="evo://plex/video:0:104");
    plz::Hub restarted;
    restarted.profileStore=plz::ProfileStore(std::string(dir)+"/profiles.json");
    restarted.profileStoreReady=restarted.profileStore.load();
    assert(restarted.profileStoreReady && restarted.profileStore.activeId()==child);
    restarted.recentQueries=restarted.profileStore.active()->recentQueries;
    assert((restarted.recentQueries==std::vector<std::string>{"Kids search"}));
    restarted.readDecisions(nullptr,false);
    assert(restarted.decisions.size()==1 && restarted.decisions.front().action=="Skipped" &&
           restarted.skips.size()==1 && restarted.skips.front()=="evo://plex/video:0:104");
    restarted.dashboard=std::make_shared<plz::Hub::HomeState>();
    restarted.overlay=true;restarted.busy=true;
    restarted.findNext();
    assert(restarted.skips.size()==1 && restarted.skips.front()=="evo://plex/video:0:104");
    restarted.busy=false;
    assert(restarted.deckInput(evo::PadButtons::Circle));
    assert(restarted.decisions.empty() && restarted.skips.empty());
    h.profileMenu(false);click("Default");
    assert(h.profileStore.activeId()=="default" && h.picks.front().title=="Default film" &&
           h.watchlist.front().title=="Default queue");
    assert((h.recentQueries==std::vector<std::string>{"Default search","Series"}));
    assert(h.appLanguage=="fr-CA" && h.catalogList && h.appearance.density==5 && h.appearance.textSize==2 &&
           h.appearance.solid && h.appearance.still && h.appearance.strongFocus && !h.appearance.clock &&
           h.appearance.clockFormat==plztv::ClockFormat::TwelveHour && !h.appearance.badges &&
           h.appearance.display.percent==110 && h.appearance.display.theme==3 && h.appearance.display.saver &&
           h.appearance.display.inset[0]==30 && h.appearance.display.libraries.size()==1 &&
           h.pcQuality.height==1440 && h.pcQuality.fps==120 && !h.pcQuality.hevc && !h.mosaic.keepPictures &&
           !h.autoFel && !h.groupByServer && player.portable==defaultPlayer);
    assert(h.startup=="games" && h.homeOrder.front()=="browse" && h.hiddenBands.count("recent") && !h.rotateHome);
    assert(h.family=="Watch" && h.familiar=="Revisit" && h.decisions.size()==1 &&
           h.decisions.front().title=="Default decision");
    player.failNextImport=true;
    h.profileMenu(false);click("Child");pad("2468");
    assert((h.profileStore.activeId()=="default" && h.appLanguage=="fr-CA" &&
           h.appearance.density==5 && h.startup=="games" && player.portable==defaultPlayer &&
           h.recentQueries==std::vector<std::string>{"Default search","Series"}));
    std::remove("pleazyng-library.json");
    std::filesystem::remove_all(dir);
}

static void profileSearchHistoryChecks(){
    char temp[]="/tmp/pleazyng-search-history-test-XXXXXX";
    char* dir=mkdtemp(temp);assert(dir);
    const auto previous=std::filesystem::current_path();
    assert(chdir(dir)==0);
    {
        plz::Hub history;
        history.load();
        assert(history.profileStoreReady && history.recentQueries.empty());
        history.rememberRecentQuery("Series");
        history.rememberRecentQuery("series");
        history.rememberRecentQuery("Films");
        history.rememberRecentQuery(std::string(257,'x'));
        history.rememberRecentQuery("\xc0\x80");
        assert((history.recentQueries==std::vector<std::string>{"Films","series"}));
        {
            plz::Hub restored;
            restored.load();
            assert((restored.recentQueries==std::vector<std::string>{"Films","series"}));
            restored.removeRecentQuery(0);
            assert((restored.recentQueries==std::vector<std::string>{"series"}));
        }
        assert(mkdir("pleazyng-profiles.json.tmp",0700)==0);
        history.runSearch("Only in memory");
        assert(history.recentQueries.front()=="Only in memory");
        assert(history.recentQueriesDirty &&
               history.page.hint.find("Recent searches are available now, but could not be saved to this profile.")!=std::string::npos);
        assert((history.profileStore.active()->recentQueries==std::vector<std::string>{"Films","series"}));
        assert(rmdir("pleazyng-profiles.json.tmp")==0);
        assert(history.save());
        assert(!history.recentQueriesDirty);
        plz::Hub persisted;
        persisted.load();
        assert((persisted.recentQueries==std::vector<std::string>{"Only in memory","Films","series"}));
        persisted.historyMenu(false);
        assert(mkdir("pleazyng-profiles.json.tmp",0700)==0);
        persisted.page.pos=1;
        persisted.input(evo::PadButtons::Options);
        assert(persisted.recentQueriesDirty &&
               persisted.page.hint.find("Recent searches are available now, but could not be saved to this profile.")!=std::string::npos);
        assert((persisted.recentQueries==std::vector<std::string>{"Only in memory","series"}));
        assert((persisted.profileStore.active()->recentQueries==
                std::vector<std::string>{"Only in memory","Films","series"}));
        assert(rmdir("pleazyng-profiles.json.tmp")==0);
        assert(persisted.save());
        assert(!persisted.recentQueriesDirty);
        persisted.historyMenu(false);
        assert(persisted.page.hint.find("Saved to this profile.")!=std::string::npos);
        const auto clear=std::find_if(persisted.page.rows.begin(),persisted.page.rows.end(),
            [](const auto& row){return row.label=="Clear recent searches";});
        assert(clear!=persisted.page.rows.end());
        persisted.page.pos=int(clear-persisted.page.rows.begin());
        assert(mkdir("pleazyng-profiles.json.tmp",0700)==0);
        persisted.input(evo::PadButtons::Cross);
        assert(persisted.recentQueries.empty());
        assert(persisted.recentQueriesDirty &&
               persisted.page.hint.find("Recent searches are available now, but could not be saved to this profile.")!=std::string::npos);
        assert((persisted.profileStore.active()->recentQueries==
                std::vector<std::string>{"Only in memory","series"}));
        assert(rmdir("pleazyng-profiles.json.tmp")==0);
        assert(persisted.save());
        assert(!persisted.recentQueriesDirty);
        plz::Hub cleared;
        cleared.load();
        assert(cleared.recentQueries.empty());
    }
    std::filesystem::current_path(previous);
    std::filesystem::remove_all(dir);
}

static void pickPersistenceChecks(){
    char temp[]="/tmp/pleazyng-pick-save-test-XXXXXX";
    char* dir=mkdtemp(temp);assert(dir);
    const auto previous=std::filesystem::current_path();
    assert(chdir(dir)==0);
    {
        plz::Hub h;
        h.load();
        assert(h.profileStoreReady && h.picks.empty() && h.watchlist.empty());
        assert(mkdir("pleazyng-library.json.tmp",0700)==0);
        assert(!h.setPick("evo://plex/video:0:710","Not persisted",true));
        assert(h.picks.empty() && !h.picked("evo://plex/video:0:710"));
        assert(h.profileStore.active()->picks.empty());
        assert(rmdir("pleazyng-library.json.tmp")==0);

        assert(mkdir("pleazyng-library.json.tmp",0700)==0);
        assert(!h.setBookmark({"evo://plex/video:0:711","Not persisted"},true));
        assert(h.watchlist.empty() && !h.bookmarked("evo://plex/video:0:711"));
        assert(h.profileStore.active()->watchlist.empty());
        assert(rmdir("pleazyng-library.json.tmp")==0);

        h.choices={{"evo://plex/video:0:712","Not decided","Watch","Watch","Plex","",nullptr,false,false}};
        assert(mkdir("pleazyng-library.json.tmp",0700)==0);
        h.deckDecision("Skipped");
        assert(h.decisions.empty() && h.skips.empty());
        assert(h.profileStore.active()->picks.empty());
        assert(rmdir("pleazyng-library.json.tmp")==0);
    }
    std::filesystem::current_path(previous);
    std::filesystem::remove_all(dir);
}

static void subtitleUploadChecks(){
    using H=plz::Hub;
    plztv::SubtitleUpload dest;
    auto result=std::make_shared<plztv::SubtitleReview::Receipt>();
    assert(!dest.resolve<H>("local","i:42","default"));
    assert(!dest.resolve<H>("plex","track:@first:42","default"));
    assert(!dest.resolve<H>("jellyfin","i:../../42","default"));
    assert(dest.resolve<H>("plex","video:@first:42","default"));
    assert(!dest.send(dest.scope,"abc","../",true,false,result));
    assert(dest.send(dest.scope,"abc","fra",true,false,result));
    assert(verb=="POST" && header=="X-Plex-Token: sample" && post=="abc");
    assert(range=="Content-Type: application/octet-stream");
    assert(url=="https://plex.example/library/metadata/42/subtitles?title=Pleazyng.fra.srt&format=srt&language=fra&forced=1&hearingImpaired=0");
    reply("",403);assert(result->message.find("refused")!=std::string::npos);
    for(bool emby:{false,true}){
        auto type=emby?"emby":"jellyfin";
        assert(dest.resolve<H>(type,"i:42","default"));
        auto scope=dest.scope;
        assert(dest.resolve<H>(type,"i:42","second"));
        assert(!dest.send(scope,"abc","eng",false,true,result));
        switchedAccount=true;
        if(!emby){
            assert(dest.resolve<H>(type,"i:42","default"));
            assert(!dest.send(scope,"abc","eng",false,true,result));
        }
        switchedAccount=false;
        assert(!callback && dest.resolve<H>(type,"i:42","default"));
        result->message.clear();
        assert(dest.send(scope,"abc","eng",false,true,result));
        assert(url==(emby?"https://emby.example.org/emby/Videos/42/Subtitles":"https://jelly.example.org/media/Videos/42/Subtitles"));
        assert(verb=="POST" && range=="Content-Type: application/json");
        assert(header==(emby?"X-Emby-Token: test":"Authorization: MediaBrowser test"));
        assert(post==R"({"Language":"eng","Format":"srt","IsForced":false,"IsHearingImpaired":true,"Data":"YWJj"})");
        reply("",204);assert(result->message=="Version attached to server");
    }
    // Other Hub checks expect an unused request fixture on startup.
    verb.clear();url.clear();post.clear();range.clear();header.clear();request=nullptr;
}

static void subtitleStoreChecks(){
    using Store=plztv::SubtitleStore;
    using H=plz::Hub;
    auto path=H::subtitleDirectory("one");
    Store movie{path,H::serviceScope("movie")};
    Store other{path,H::serviceScope("other")};
    Store profile{H::subtitleDirectory("two"),movie.media};
    assert(path!=profile.root && movie.list().empty());
    assert(movie.save<H>("one") && movie.save<H>("two"));
    auto versions=movie.list();
    assert(versions.size()==2 && movie.read<H>(versions.front())=="two");
    assert(movie.read<H>(versions.back())=="one");
    assert(other.list().empty() && profile.list().empty());
    assert(!other.remove(versions[0]) && !profile.remove(versions[0]));
    assert(!movie.remove("../test") && movie.read<H>("../test").empty());
    auto first=movie.path(versions.back());
    assert(H::writeSettingsBackupFile(first,"tampered"));
    assert(movie.read<H>(versions.back()).empty());
    assert(movie.remove(versions.back()));
    assert(!symlink("target",first.c_str()));
    assert(!movie.remove(versions.back()) && movie.list().size()==1);
    assert(!unlink(first.c_str()));
    for(int i=1;i<20;i++)assert(movie.save<H>("copy"));
    assert(movie.list().size()==20 && !movie.save<H>("too many"));
    assert(other.save<H>("different title") && profile.save<H>("different owner"));
    assert(movie.purge() && movie.list().empty() && other.list().empty());
    assert(profile.list().size()==1 && profile.purge());
}

static int levelFixture=100;
int pleazyng_volume(){return levelFixture;}
void pleazyng_set_volume(int level){levelFixture=level;}

struct CompanionPlayer {
    struct Source {std::string provider,item_id;bool no_history=false;} source;
    bool paused=true,live=false,active=true;
    double pos=2;
    bool isActive(){return active;}
    bool isPaused(){return paused;}
    bool isMusicMode(){return audio;}
    bool audio=true;
    void setPaused(bool value){paused=value;}
    std::string getCurrentFilePath(){return {};}
    bool isScrubbing(){return false;}
    bool isLiveSource(){return live;}
    double getDurationSeconds(){return 9;}
    double getPositionSeconds(){return pos;}
    Source& getSource(){return source;}
    void seekTo(double target){pos=target;}
    void togglePause(){paused=!paused;}
    void stopPlayback(){active=false;}
    bool playNextVideo(){return false;}
    void jumpChapter(int){}
};

static void ambientChecks(){
    using namespace std::chrono;
    using Hub=plz::Hub;
    plztv::ThemeColors palette{};
    for(auto& preset:plztv::presets){
        assert(plztv::readableTheme(preset));
        for(auto color:preset){uint32_t parsed{};assert(plztv::themeColor(plztv::themeHex(color),parsed) && parsed==color);}
    }
    std::string data=R"({"schemaVersion":1,"id":"theme.1","name":"Portable","palette":{"bg":"000000","surface":"#111111","text":"#FFFFFFFF","outline":"#33FFFFFF","textMuted":"#CCCCCC","accent":"#FFAAAA"}})";
    assert(plz::importThemeColors(data,palette) && palette[2]==0x33ffffff && plztv::readableTheme(palette));
    assert(!plz::importThemeColors(data.substr(0,data.size()-1)+R"(,"layout":{"navigation":"invalid"}})",palette));
    assert(!plz::importThemeColors(R"({"schemaVersion":1,"id":"abc","name":"Test","palette":{}})",palette));
    assert(!plz::importThemeColors(std::string(131073,' '),palette));
    assert(!plztv::readableTheme({}));
    Hub h;h.home();h.visible=true;h.page.homeFeed=true;
    h.dashboard=std::make_shared<Hub::HomeState>();auto& d=*h.dashboard;
    const std::string key="evo://jellyfin/lib:movies:main";
    for(std::string k:{"evo://jellyfin/lib:music:main","evo://jellyfin/lib:movies:kids","evo://jellyfin/lib:movies:main"})
        d.libraries.push_back({k,{},-1,{}});
    h.appearance.display.saver=true;h.appearance.display.libraries={h.serviceScope(key)};
    auto now=d.lastInput+minutes(5);
    h.ambientTick(now-seconds(1));assert(d.todo.empty());
    h.parentalEnabled=true;h.ambientTick(now);assert(!d.ambient.active);
    h.parentalEnabled=false;h.hiddenLibraries.insert(key);h.ambientTick(now);assert(d.todo.empty());
    h.hiddenLibraries.clear();now+=seconds(31);h.ambientTick(now);
    assert(d.todo.size()==1 && d.todo.front().parent=="plzview:recent::lib:movies:main");
    auto query=d.todo.front();d.todo.clear();
    h.ambientCatalog(query,nullptr,0);h.ambientTick(now+seconds(2));assert(d.todo.empty());
    evo_provider_item_t item{};std::strcpy(item.art_url,"poster");std::strcpy(item.backdrop_url,"wide");
    h.ambientCatalog(query,&item,1);assert(d.ambient.images.front().first=="wide");
    d.ambient.loading=std::make_shared<plztv::Poster>();d.ambient.loading->pixels={0xff000000};
    h.ambientTick(now+seconds(3));assert(d.view.saver && !d.ambient.loading);
    h.input(evo::PadButtons::Cross);
    assert(!d.view.saver && !d.ambient.active && h.page.homeFeed);
    h.ambientCatalog(query,&item,1);assert(d.ambient.images.empty());
}

static void videoTrackingChecks(){
    using namespace plz;
    using Shelf=Hub::Shelf;
    Hub h;h.home();
    CompanionPlayer p;p.source={"jellyfin","i:42"};p.audio=false;p.paused=false;p.pos=3;
    auto clock=Hub::HomeClock::now();
    auto pump=[&]{h.videoTrackingTick(&p,false,clock);};
    pump();assert(!callback);
    h.traktClient="client";h.traktAccess="session";h.traktReporting=true;
    p.live=true;pump();p.live=false;p.audio=true;pump();p.audio=false;
    p.source.no_history=true;pump();assert(!callback);
    p.source.no_history=false;pump();
    assert(url=="https://jelly.example.org/media/Users/user1/Items/42?Fields=ProviderIds" &&
           header=="Authorization: MediaBrowser test");
    const string movie=R"({"Id":"42","Type":"Movie","ProviderIds":{"Imdb":"tt2345","Tmdb":"18"}})";
    reply(movie);pump();
    assert(url=="https://api.trakt.tv/scrobble/start" && header=="Authorization: Bearer session");
    assert(post==R"({"movie":{"ids":{"imdb":"tt2345","tmdb":18}},"progress":33.33})");
    reply("{}");pump();assert(!callback);
    p.paused=true;pump();assert(url=="https://api.trakt.tv/scrobble/pause");
    reply("{}",503);pump();assert(!callback);
    p.paused=false;pump();assert(url=="https://api.trakt.tv/scrobble/start");reply("{}");
    p.pos=8.8;clock+=std::chrono::seconds(1);pump();assert(!callback);
    p.active=false;pump();assert(url=="https://api.trakt.tv/scrobble/stop" && post.find("97.78")!=string::npos);
    reply("{}");pump();assert(!callback && h.closingReports.empty());
    p.active=true;pump();assert(callback);switchedAccount=true;reply(movie);pump();
    assert(!callback);switchedAccount=false;p.active=false;pump();
    h.traktReporting=false;
    auto& sim=h.shelves[size_t(Shelf::Simkl)];sim.token="key";sim.client="client";sim.reporting=true;
    auto& mdb=h.shelves[size_t(Shelf::Mdb)];mdb.token="second";mdb.reporting=true;
    assert(h.rememberShelf(Shelf::Simkl,true));h.restoreShelves();
    assert(sim.reporting && !mdb.reporting);assert(h.rememberShelf(Shelf::Simkl,false));
    mdb.token="second";mdb.reporting=true;
    p.source={"plex","video:@first:42"};p.active=true;pump();
    assert(url=="https://plex.example/library/metadata/42?includeGuids=1" && header=="X-Plex-Token: sample");
    reply(R"({"MediaContainer":{"Metadata":[{"ratingKey":"42","type":"episode","index":3,"parentIndex":0,"grandparentRatingKey":"51","Guid":[{"id":"tmdb://99"}]}]}})");
    pump();assert(url=="https://plex.example/library/metadata/51?includeGuids=1");
    reply(R"({"MediaContainer":{"Metadata":[{"ratingKey":"51","type":"show","Guid":[{"id":"tmdb://8"},{"id":"tvdb://2"}]}]}})");
    pump();assert(url.find("https://api.simkl.com/scrobble/start?client_id=client")==0 &&
        post==R"({"show":{"ids":{"tmdb":8,"tvdb":2}},"episode":{"season":0,"number":3},"progress":97.78})");
    reply("{}");pump();assert(url=="https://api.mdblist.com/scrobble/start" &&
        post==R"({"show":{"ids":{"tmdb":8},"season":{"number":0,"episode":{"number":3}}},"progress":97.78})");
    sim.token="switched";mdb.reporting=false;
    reply("{}");p.active=false;pump();assert(!callback && h.closingReports.empty());
    sim.reporting=false;
    auto& mal=h.shelves[size_t(Shelf::Mal)];mal.token="mal";mal.reporting=true;
    auto& ani=h.shelves[size_t(Shelf::AniList)];ani.token="ani";ani.reporting=true;
    p.source={"emby","i:42"};p.active=true;pump();assert(url.find("https://emby.example.org/emby/Users/user2/Items/42")==0);
    reply(R"({"Id":"42","Type":"Episode","SeriesId":"series","ParentIndexNumber":1,"IndexNumber":4})");pump();
    assert(url.find("/Items/series?")!=string::npos);
    reply(R"({"Id":"series","Type":"Series","ProviderIds":{"AniList":"21","MyAnimeList":"52"}})");
    pump();assert(!callback);
    p.active=false;pump();assert(url=="https://graphql.anilist.co" && post.find("Media(id:21")!=string::npos);
    reply(R"({"data":{"Media":{"id":21,"episodes":12,"mediaListEntry":{"status":"CURRENT","progress":6}}}})");
    pump();assert(verb=="GET" && url.find("https://api.myanimelist.net/v2/anime/52?")==0);
    reply(R"({"id":52,"num_episodes":4,"my_list_status":{"status":"watching","num_watched_episodes":3}})");
    pump();assert(verb=="PUT" && url=="https://api.myanimelist.net/v2/anime/52/my_list_status" &&
                  post=="status=completed&num_watched_episodes=4");
    reply("{}");pump();assert(!callback && h.closingReports.empty());
    p.active=true;pump();reply(R"({"Id":"42","Type":"Movie","ProviderIds":{"Anilist":"27"}})");pump();
    p.active=false;pump();assert(post.find("Media(id:27")!=string::npos);
    reply(R"({"data":{"Media":{"id":27,"episodes":1,"mediaListEntry":null}}})");pump();
    assert(post.find("SaveMediaListEntry(mediaId:27,progress:1,status:COMPLETED)")!=string::npos);
    reply("{}");pump();assert(!callback);
    p.active=true;pump();h.resetVideoTracking();reply(movie);p.active=false;pump();assert(!callback);
}

static void trackerChecks(){
    using namespace plz;
    using Shelf=Hub::Shelf;
    Hub h;h.home();
    auto click=[&](const string& name){
        for(const auto& r:h.page.rows)if(r.label==name){auto run=r.choose;run();return;}
        std::fprintf(stderr,"Missing %s in %s (%s)\n",name.c_str(),h.page.title.c_str(),h.page.hint.c_str());assert(false);
    };
    auto enter=[&](const char* input){assert(kb);kb(input,context);kb=nullptr;h.update();};
    assert(h.vaultReady() && !h.needsCatalogPin());
    {
        using namespace evo::PadButtons;
        auto prior=server;
        static evo_provider_items_cb result;
        static void* data;
        server.id="plex";server.name="Plex";server.caps=EVO_PROVIDER_CAP_CATALOG;
        server.list_catalog=[](const char*,int,evo_provider_items_cb cb,void* user){result=cb;data=user;return 0;};
        plztv::LinkView view;
        h.openConnectedCatalog(&server);
        assert(h.linkView(view) && view.selecting && view.finding);
        h.input(Cross);result(0,nullptr,0,0,data);assert(!h.page.plexServers);
        h.openConnectedCatalog(&server);result(0,nullptr,0,0,data);
        assert(h.linkView(view) && !view.finding && view.servers.front().title=="Try again");
        h.input(Cross);assert(h.linkView(view) && view.finding);
        evo_provider_item_t row{};row.is_folder=1;
        std::strcpy(row.title,"Tower");std::strcpy(row.id,"srv:1");
        result(1,&row,1,0,data);
        assert(h.linkView(view) && !view.finding && view.servers.front().title=="Tower");
        h.input(Down);assert(h.linkView(view) && view.selected==1 && view.servers[1].action);
        h.input(Up);h.input(Cross);assert(!h.page.plexServers && h.busy);
        result(1,nullptr,0,0,data);h.back();assert(h.page.plexServers);
        h.input(Circle);server=prior;
    }
    h.settingsMenu();click("Notifications");assert(!h.episodeAlerts);
    plztv::Panel notifications;assert(h.panelView(notifications) && !notifications.notificationsUnavailable);
    click("New episodes of shows I follow");h.loadAlerts();assert(h.episodeAlerts);
    h.dashboard=std::make_shared<Hub::HomeState>();
    auto& home=*h.dashboard;
    {
        evo_provider_item_t lib{};
        lib.is_folder=1;std::strcpy(lib.title,"Shows");std::strcpy(lib.id,"lib:tvshows:one");
        h.homeCatalog({"jellyfin","Test","","libraries"},&lib,1);
        std::strcpy(lib.id,"lib:movies:movies");
        h.homeCatalog({"jellyfin","Test","","libraries"},&lib,1);
        assert(home.alertSources.size()==1);
        std::strcpy(lib.id,"lib:@first:2");std::strcpy(lib.subtitle,"TV Shows");
        assert(Hub::episodeLibrary("plex",lib));
        std::strcpy(lib.subtitle,"Movies");assert(!Hub::episodeLibrary("plex",lib));
        std::strcpy(lib.id,"lib:folder:all");assert(Hub::episodeLibrary("emby",lib));
    }
    auto popAlert=[&]{
        assert(!home.todo.empty());auto q=home.todo.front();home.todo.pop_front();return q;
    };
    auto alertEpisode=[](int n){
        evo_provider_item_t ep{};
        std::strcpy(ep.plz_series,"Show");std::strcpy(ep.plz_series_id,"series-a");
        std::snprintf(ep.id,sizeof ep.id,"i:%d",n);ep.plz_season1=2;ep.plz_episode1=n+1;
        return ep;
    };
    auto recent=[&](int n){
        assert(home.todo.empty());h.alertDue={};h.scheduleAlerts(Hub::HomeClock::now());
        assert(home.todo.size()==1);auto query=popAlert();
        assert(query.parent=="plzview:episodes::"+home.alertSources.begin()->second);
        auto ep=alertEpisode(n);h.homeCatalog(query,&ep,1);
    };
    recent(1);assert(home.todo.empty() && home.episodeNotices.empty());
    recent(2);auto staleAlert=popAlert();
    assert(staleAlert.parent=="plzview:history:series-a:lib:tvshows:one");
    auto nextAlert=alertEpisode(2);
    switchedAccount=true;h.homeCatalog(staleAlert,&nextAlert,1);switchedAccount=false;
    assert(home.episodeNotices.empty());
    // A missing second page must leave the previous snapshot available for retry.
    recent(2);h.homeCatalog(popAlert(),&nextAlert,1,true);
    auto retryPage=popAlert();assert(retryPage.page==1 && home.episodeNotices.empty());
    recent(2);h.homeCatalog(popAlert(),&nextAlert,1,true);
    auto earlier=alertEpisode(1);earlier.played=1;h.homeCatalog(popAlert(),&earlier,1);
    assert(home.episodeNotices.size()==1 && home.episodeNotices.front().find("Show")!=string::npos);
    home.episodeNotices.clear();recent(2);assert(home.todo.empty() && home.episodeNotices.empty());
    h.scheduleAlerts(Hub::HomeClock::now());assert(home.todo.empty());
    // Same series name and ID in another library still needs a quiet baseline.
    home.alertSources={{"jellyfin","lib:tvshows:two"}};
    recent(3);assert(home.todo.empty() && home.episodeNotices.empty());
    home.alertSources={{"jellyfin","lib:tvshows:one"}};
    recent(3);auto third=alertEpisode(3);h.homeCatalog(popAlert(),&third,1,true);
    earlier.played=0;h.homeCatalog(popAlert(),&earlier,1);
    assert(home.todo.empty() && home.episodeNotices.empty());
    recent(4);auto priorEpoch=popAlert();
    assert(h.enableAlerts(false) && h.enableAlerts(true));
    auto fourth=alertEpisode(4);h.homeCatalog(priorEpoch,&fourth,1);
    recent(4);assert(home.todo.empty() && home.episodeNotices.empty());
    assert(h.enableAlerts(false));h.loadAlerts();assert(!h.episodeAlerts);
    h.back();click("Services");assert(h.page.rows.size()==10 && !callback);
    click("Simkl");click("Connect");enter("bad&key");assert(!callback && !kb);
    click("Connect");enter("client");assert(secret);enter("sample.token");
    assert(verb=="GET" && url.find("https://api.simkl.com/sync/all-items/all/plantowatch?client_id=client")==0 &&
           url.find("sample.token")==string::npos && header=="Authorization: Bearer sample.token" && range=="simkl-api-key: client");
    reply(R"({"movies":[{"movie":{"title":"Film"}}],"shows":[{"show":{"title":"Season"}}],"anime":[{"show":{"title":"Anime"}}]})");
    assert(h.page.rows.size()==3 && h.page.rows[2].label=="Anime");
    h.back();click("Remember sign-in");h.restoreShelves();
    assert(h.shelves[0].token=="sample.token" && h.shelves[0].remember);
    click("Disconnect");h.restoreShelves();assert(h.shelves[0].token.empty());
    h.watchSources();click("MyAnimeList");click("Connect");assert(secret);enter("token");
    assert(url.find("https://api.myanimelist.net/v2/users/@me/animelist?status=plan_to_watch")==0);
    reply(R"({"data":[{"node":{"title":"One"}}],"paging":{"next":"https://other.example/test"}})");
    click("Next page");assert(url.find("https://api.myanimelist.net/")==0 && url.find("&offset=100")!=string::npos);
    h.back();reply(R"({"data":[{"node":{"title":"Stale"}}]})");
    assert(h.page.rows[0].label=="Watchlist" && !h.busy);
    click("Watchlist");reply("{}",401);assert(h.shelves[size_t(Shelf::Mal)].token.empty());
    h.watchSources();click("AniList");click("Connect");enter("token");
    assert(verb=="POST" && url=="https://graphql.anilist.co" && post.find("Viewer")!=string::npos);
    reply(R"({"data":{"Viewer":{"id":12}}})");
    assert(post.find("userId:12")!=string::npos && post.find("chunk:1,")!=string::npos);
    reply(R"({"data":{"MediaListCollection":{"hasNextChunk":true,"lists":[{"entries":[{"media":{"title":{"romaji":"First"}}}]},{"isCustomList":true,"entries":[{"media":{"title":{"english":"Duplicate"}}}]}]}}})");
    assert(h.page.rows.size()==2 && h.page.rows.front().label=="First");
    click("Next page");assert(post.find("chunk:2,")!=string::npos);
    reply(R"({"errors":[{"message":"error"}]})");assert(h.page.hint=="Could not read the service list.");
    h.watchSources();click("MDBList");click("Connect");enter("token");
    assert(url=="https://api.mdblist.com/watchlist/items?limit=100&offset=0");
    reply(R"({"movies":[{"title":"Movie"}],"shows":[],"pagination":{"has_more":true}})");
    click("Next page");assert(url.find("offset=100")!=string::npos);reply("{}",429);
    assert(h.page.hint=="Service busy. Try again later.");
    h.watchSources();click("Hardcover");click("Connect");enter("token");
    assert(url=="https://api.hardcover.app/v1/graphql" && post.find("me(limit:1)")!=string::npos);
    reply(R"({"data":{"me":[{"id":23}]}})");assert(post.find("user_id:{_eq:23}")!=string::npos);
    reply(R"({"data":{"user_books":[{"book":{"title":"A book"},"user_book_status":{"status":"Reading"}}]}})");
    assert(h.page.rows.size()==1 && h.page.rows[0].detail=="Reading");
    auto stale=h.page.rows[0].choose;
    h.restoreShelves();stale();assert(!callback && h.page.rows.front().label=="A book");
    for(auto& a:h.shelves)assert(a.token.empty() && !a.remember && !a.user);
    assert(!Hub::validShelfAccess(Shelf::Mdb,"a\nb","") && !Hub::validShelfAccess(Shelf::Simkl,"key",""));
    auto tick=[&](){h.shelfPair.next={};h.shelfTick();assert(callback);};
    auto start=[&](Shelf k){
        h.watchSources();click(Hub::shelfName(k));click("Sign in with a code");
        if(k==Shelf::AniList)enter("https://relay.example/");
        else if(Hub::shelfClient(k).empty())enter("app");
        assert(callback && verb=="POST");
    };
    const char* device=R"({"device_code":"private","user_code":"TV-123","verification_uri":"https://simkl.com/pin/","expires_in":300,"interval":2})";
    start(Shelf::Simkl);
    assert(url=="https://api.simkl.com/oauth2/device" && post.find("scope=media%3Aread%20media%3Awrite")!=string::npos);
    reply(device);assert(h.companionBlocked() && h.shelfPair.active());
    plztv::LinkView login;
    tick();assert(h.linkView(login) && login.qr && login.code=="TV-123" && post.find("device_code=private")!=string::npos);
    reply(R"({"error":"authorization_pending"})",400);h.shelfTick();assert(!callback);
    tick();reply(R"({"error":"slow_down"})",400);assert(h.shelfPair.interval==7);
    tick();h.input(evo::PadButtons::Circle);
    reply(R"({"access_token":"ignored","scope":"media:write"})");
    assert(!h.shelfPair.active() && h.shelves[0].token.empty() && !h.busy);
    start(Shelf::Simkl);reply(device);h.shelfPair.expires={};h.shelfTick();
    assert(!h.shelfPair.active() && h.page.hint.find("expired")!=string::npos && !callback);
    start(Shelf::Simkl);reply(device);tick();reply(R"({"error":"access_denied"})",400);
    assert(!h.shelfPair.active() && h.shelves[0].token.empty());
    start(Shelf::Simkl);reply(device);tick();reply(R"({"access_token":"readonly","scope":"media:read"})");
    assert(!h.shelfPair.active() && h.shelves[0].token.empty());
    start(Shelf::Simkl);reply(device);tick();
    reply(R"({"access_token":"first","scope":"media:read media:write","refresh_token":"rotate+1","expires_in":3600})");
    assert(header=="Authorization: Bearer first" && h.shelves[0].expiry>std::time(nullptr));reply(R"({"movies":[]})");
    h.back();click("Remember sign-in");h.restoreShelves();click("Watchlist");reply("{}",401);
    assert(url=="https://api.simkl.com/oauth2/token" && post.find("refresh_token=rotate%2B1")!=string::npos);
    reply(R"({"access_token":"second","refresh_token":"rotate2","expires_in":3600})");
    assert(header=="Authorization: Bearer second");reply(R"({"movies":[]})");
    h.back();h.restoreShelves();assert(h.shelves[0].refresh=="rotate2");
    h.shelves[0].expiry=1;click("Watchlist");assert(post.find("refresh_token=rotate2")!=string::npos);
    h.back();reply(R"({"access_token":"third","refresh_token":"rotate3"})");h.restoreShelves();
    assert(!callback && h.shelves[0].token=="third" && h.shelves[0].refresh=="rotate3");
    click("Simkl");click("Disconnect");
    start(Shelf::Mdb);reply(R"({"user_code":"ABC","device_code":"d","expires_in":600,"verification_uri":"https://mdblist.com.bad.example/"})");
    assert(!h.shelfPair.active());
    start(Shelf::Mdb);reply(R"({"user_code":"ABC","device_code":"d","expires_in":600})");
    tick();assert(url=="https://api.mdblist.com/oauth/token/");reply(R"({"access_token":"mdb","refresh_token":"refresh"})");
    assert(header=="Authorization: Bearer mdb");reply(R"({"movies":[]})");
    start(Shelf::AniList);assert(url=="https://relay.example/auth/start");
    reply(R"({"session":"s+1","url":"https://anilist.co/api/v2/oauth/authorize?state=x"})");
    tick();assert(url=="https://relay.example/auth/result?session=s%2B1");reply("",204);
    tick();reply(R"({"accessToken":"ani","expiresIn":6000})");assert(header=="Authorization: Bearer ani");
    reply(R"({"data":{"Viewer":{"id":4}}})");reply(R"({"data":{"MediaListCollection":{"lists":[]}}})");
    start(Shelf::Mal);assert(url=="https://pleazyng-api.snape.tech/auth/pkce/start");
    string app=Hub::shelfClient(Shelf::Mal);if(app.empty())app="app";
    auto authorize="https://myanimelist.net/v1/oauth2/authorize?response_type=code&client_id="+app+
        "&redirect_uri=https%3A%2F%2Fpleazyng-api.snape.tech%2Fauth%2Fmal%2Fcallback&state=state";
    string verifyUrl;
    assert(Hub::malAuthorize(authorize+"&code_challenge=other",app,verifyUrl).empty());
    assert(Hub::malAuthorize(authorize+"&client_id=other",app,verifyUrl).empty());
    reply(Hub::object({{"url",authorize},{"session","mal-session"}}));
    auto verifier=h.shelfPair.verifier;assert(verifier.size()==64);tick();
    assert(header=="Authorization: Bearer mal-session" && url=="https://pleazyng-api.snape.tech/auth/result");
    reply(R"({"authorizationCode":"short+code"})");
    assert(url=="https://myanimelist.net/v1/oauth2/token" && post.find("code=short%2Bcode")!=string::npos &&
        post.find("code_verifier="+verifier)!=string::npos);
    reply(R"({"access_token":"mal","refresh_token":"new"})");assert(header=="Authorization: Bearer mal");
    reply(R"({"data":[]})");
    h.restoreShelves();assert(!callback && !h.shelfPair.active());
    auto openWatch=[&](Shelf k){
        h.shelves[size_t(k)]={"token",k==Shelf::Simkl?"app":"",false,1};
        h.shelfMenu(k);click(k==Shelf::Hardcover?"My books":"Watchlist");
    };
    auto remove=[&](){click("Remove from watchlist");assert(!callback);click("Confirm");};
    openWatch(Shelf::Simkl);
    const char* film=R"({"movies":[{"movie":{"title":"Film","ids":{"simkl":"100"}}}]})";
    reply(film);click("Film");remove();
    assert(verb=="GET" && url.find("plantowatch")!=string::npos);reply(R"({"movies":[]})");
    assert(!callback && h.page.hint.find("changed")!=string::npos);
    remove();reply(film);assert(verb=="POST" && url.find("/sync/history/remove?")!=string::npos &&
        post==R"({"movies":[{"ids":{"simkl":100}}]})" && codec=="simkl-api-key: app");
    reply("{}");reply(R"({"movies":[]})");assert(h.page.hint=="No saved titles");
    h.back();click("Search Simkl");click("TV shows");enter("A Show");
    assert(url.find("/search/tv?q=A%20Show")!=string::npos);
    reply(R"([{"title":"Show","ids":{"simkl":11}}])");click("Show");click("Add to watchlist");
    assert(url.find("sync/add-to-list")!=string::npos && post==R"({"shows":[{"to":"plantowatch","ids":{"simkl":11}}]})");reply("{}");

    openWatch(Shelf::Mal);reply(R"({"data":[{"node":{"title":"Anime","id":5}}]})");
    click("Anime");remove();assert(url.find("anime/5?fields=my_list_status")!=string::npos);
    reply(R"({"id":5,"my_list_status":{"status":"plan_to_watch","num_episodes_watched":1}})");
    assert(!callback && h.page.hint.find("kept")!=string::npos);
    click("Mark as watching");reply(R"({"id":5,"my_list_status":{"status":"plan_to_watch"}})");
    assert(verb=="PUT" && post=="status=watching" && range==Hub::shelfForm);reply(R"({"status":"watching"})");
    reply(R"({"data":[]})");h.back();click("Search MyAnimeList");enter("Anime");
    reply(R"({"data":[{"node":{"title":"Anime","id":5}}]})");click("Anime");click("Add to watchlist");
    reply(R"({"id":5,"my_list_status":{"status":"completed"}})");assert(!callback);

    openWatch(Shelf::AniList);
    reply(R"({"data":{"MediaListCollection":{"lists":[{"entries":[{"id":25,"media":{"id":7,"title":{"english":"Animation"}}}]}]}}})");
    click("Animation");remove();assert(post.find("Media(id:7")!=string::npos);
    reply(R"({"data":{"Media":{"mediaListEntry":{"id":25,"status":"PLANNING","notes":"keep me"}}}})");
    assert(!callback && h.page.hint.find("kept")!=string::npos);
    remove();reply(R"({"data":{"Media":{"mediaListEntry":{"id":26,"status":"PLANNING"}}}})");assert(!callback);
    remove();reply(R"({"data":{"Media":{"mediaListEntry":{"id":25,"status":"PLANNING"}}}})");
    assert(post.find("DeleteMediaListEntry(id:25)")!=string::npos);reply(R"({"data":{"DeleteMediaListEntry":{"deleted":true}}})");
    reply(R"({"data":{"MediaListCollection":{"lists":[]}}})");h.back();click("Search AniList");enter("Anime");
    assert(post.find("variables")!=string::npos);reply(R"({"data":{"Page":{"media":[{"id":71,"title":{"native":"Anime"}}]}}})");
    click("Anime");click("Add to watchlist");reply(R"({"data":{"Media":{"mediaListEntry":null}}})");
    assert(post.find("mediaId:71,status:PLANNING")!=string::npos);reply(R"({"data":{"SaveMediaListEntry":{"id":1,"mediaId":71}}})");
    assert(h.page.hint=="Added to watchlist");

    openWatch(Shelf::Mdb);reply(R"({"movies":[{"title":"Movie","ids":{"imdbid":"tt1234567"}}]})");
    click("Movie");remove();
    assert(url=="https://api.mdblist.com/watchlist/items/remove" && post==R"({"movies":[{"imdb":"tt1234567"}]})");
    reply("{}");reply(R"({"movies":[]})");h.back();click("Search MDBList");enter("Series");
    reply(R"({"search":[{"title":"Series","type":"series","id":123}]})");click("Series");click("Add to watchlist");
    assert(post==R"({"shows":[{"tmdb":123}]})");reply("{}",401);assert(!callback);

    openWatch(Shelf::Hardcover);const char* books=R"({"data":{"user_books":[{"id":123,"book":{"title":"Book"}}]}})";
    reply(books);click("Book");click("Change reading status");reply(R"({"data":{"user_book_statuses":[{"id":9,"status":"Reading"}]}})");
    click("Reading");assert(post.find("update_user_book(id:123,object:{status_id:9}")!=string::npos);
    reply(R"({"data":{"update_user_book":{"user_book":{"id":123,"status_id":9}}}})");reply(books);
    click("Book");click("Remove from my books");click("Cancel");assert(!callback);
    click("Remove from my books");click("Confirm");assert(post.find("delete_user_book(id:123)")!=string::npos);
    reply(R"({"data":{"delete_user_book":{"id":111}}})");assert(!callback && h.page.hint.find("confirm")!=string::npos);
    auto delayed=h.page.rows.back().choose;h.restoreShelves();delayed();click("Confirm");assert(!callback);
}

static void subscriptionChecks(){
    using namespace plz;
    Hub h;h.home();
    h.musicSites("B & C/é","GB");
    assert(h.page.rows.size()==16 && !callback);
    for(auto& site:plztv::musicDestinations){
        auto link=Hub::musicDestination(site,"B & C/é","GB");
        assert(link.find("https://")==0 && link.find("B%20%26%20C%2F%C3%A9")!=string::npos);
        if(string(site.id)=="amazon-music")assert(link.find("https://music.amazon.co.uk/search?k=")==0);
        if(string(site.id)=="apple-music")assert(link.find("https://music.apple.com/gb/search?term=")==0);
        if(string(site.id)=="deezer")assert(link.find("https://www.deezer.com/search/B%20")==0);
        assert(Hub::musicDestination(site,"","CA").back()=='/');
    }
    h.page.pos=3;h.input(evo::PadButtons::Cross);
    plztv::LinkView view;
    assert(h.linkView(view) && view.external && view.qr && !view.qr->runs.empty() && view.code=="music.apple.com");
    h.input(evo::PadButtons::Circle);assert(h.page.title=="Music services" && h.page.pos==3 && !callback);
    h.back();
    h.spotifyHome();
    auto connect=h.page.rows.front().choose;
    connect();assert(kb && secret);
    string token(700,'x');
    kb(token.c_str(),context);kb=nullptr;h.update();
    assert(verb=="GET" && url=="https://api.spotify.com/v1/me/player/devices" &&
        header=="Authorization: Bearer "+token);
    reply(R"({"devices":[{"id":"a","name":"Hidden","is_restricted":true},{"id":"../b","name":"Invalid","is_restricted":false},{"id":"d1","name":"Den","is_restricted":false}]})");
    assert(h.page.rows.size()==1 && h.page.rows[0].label=="Den");
    h.spotifyCommand("d1","play","1234567890123456789012");
    assert(verb=="PUT" && url=="https://api.spotify.com/v1/me/player/play?device_id=d1" &&
        post==R"({"uris":["spotify:track:1234567890123456789012"]})");reply("",204);
    h.spotifyCommand("../d2","next");assert(!callback);
    h.spotifyCommand("d1","next");assert(verb=="POST");reply("",401);
    assert(h.spotifyToken.empty() && h.page.hint.find("expired")!=string::npos);
    h.appleMenu();assert(!h.appleShared && h.page.rows.front().label=="Companion remote");
    h.appleSend("search","test");assert(!h.appleRequest.id);
}

static void castTransferChecks(){
    using namespace plz;
    const string movie=R"({"Id":"9","Type":"Movie","MediaSources":[{"Id":"original","Container":"mkv","Size":12345}]})";
    auto source=Hub::castStream("jellyfin","9","https://example.org/media","header",movie,"test",false);
    assert(source.path.find("/Videos/9/master.m3u8?MediaSourceId=original&PlaySessionId=test")!=string::npos);
    auto capped=Hub::castStream("jellyfin","9","https://example.org/media","header",movie,"test",false,{20000,2000,false});
    assert(capped.path.find("VideoBitrate=2000000")!=string::npos && capped.path.find("MaxHeight=720")!=string::npos);
    assert(source.scope=="https://example.org/media/Videos/9/" && source.path.find("header")==string::npos);
    assert(Hub::castStream("jellyfin","8","https://example.org","header",movie,"test",true).path.empty());
    assert(Hub::castStream("emby","9","https://example.org","header",
        R"({"Id":"9","Type":"Episode","MediaSources":[{"Id":"x","SupportsTranscoding":false}]})","test",true).path.empty());
    auto plex=Hub::castStream("plex","42","https://example.org","header",
        R"({"MediaContainer":{"Metadata":[{"ratingKey":"42","type":"episode","Media":[{"Part":[{"key":"/library/parts/1/test.mkv"}]}]}]}})","id",false);
    assert(plex.path.find("/video/:/transcode/universal/start.m3u8")!=string::npos && plex.path.find("protocol=hls")!=string::npos);
    Hub h;h.home();
    CompanionPlayer p;p.audio=false;p.source={"jellyfin","i:9"};p.pos=8.75;p.paused=false;
    auto ref=h.videoReference(&p);
    auto v=std::make_shared<TitleItem>();v->provider="jellyfin";v->id="i:9";v->title="Cast";v->duration=9;
    auto& out=h.outputMusic;
    out.song=Hub::Song{ref,"Cast",h.songIdentity(ref)};out.song.video=v;out.song.gate=h.parentalGeneration;
    out.profile=h.profileStore.activeId();out.name="Room";
    using Move=Hub::VideoMove;
    h.videoMove={Move::Prepare,ref,out.profile,false,0,Hub::HomeClock::now()+std::chrono::seconds(20)};
    h.sender.phase=CastSender::Playing;h.sender.paused=true;
    string command;
    auto act=[&](string kind,double pos){command=kind;if(kind=="SEEK")assert(pos==p.pos);return true;};
    h.transferStep(&p,act);assert(command=="SEEK" && p.paused && h.videoMove.step==Move::Seek);
    h.sender.position=p.pos;h.sender.awaiting=7;h.transferStep(&p,act);assert(command=="SEEK");
    h.sender.awaiting=0;h.transferStep(&p,act);assert(command=="PLAY" && h.videoMove.step==Move::Play);
    h.sender.paused=false;h.transferStep(&p,act);assert(h.videoMove.step==Move::Remote && p.paused);
    h.traktClient="client";h.traktAccess="session";h.traktReporting=true;
    auto now=Hub::HomeClock::now();
    h.sampleReport(h.reportingVideo,"jellyfin","i:9",6,9,false,now);
    auto local=h.reportingVideo;assert(local && local->events.size()==1);
    out.song.transfer=true;
    h.castTracking(false,false,now);
    assert(!h.reportingVideo && h.reportingCast==local && local->progress==9722);
    h.videoTrackingTick(&p,false,now);
    assert(!h.reportingVideo && callback && url.find("/Items/9?Fields=ProviderIds")!=string::npos);
    reply(R"({"Id":"9","Type":"Movie","ProviderIds":{"Tmdb":"32"}})");
    h.videoTrackingTick(&p,false,now);assert(url=="https://api.trakt.tv/scrobble/start");
    reply("{}");h.videoTrackingTick(&p,false,now);
    h.castTracking(true,true,now);
    h.videoTrackingTick(&p,false,now);
    assert(!h.reportingCast && url=="https://api.trakt.tv/scrobble/stop" && post.find("100.00")!=string::npos);
    reply("{}");h.videoTrackingTick(&p,false,now);assert(h.closingReports.empty() && !callback);
    h.sender.device="192.168.1.22";h.sender.fingerprint=string(64,'a');
    out.song.noHistory=true;h.checkpointCast();h.castTracking(false,false,now);
    assert(!h.reportingCast);out.song.noHistory=false;
    h.clearAccount();h.traktReporting=false;h.checkpointCast();
    Hub::CastResume saved;
    assert(h.savedCast(saved) && saved.seconds==p.pos && saved.ip=="192.168.1.22" && saved.item.video->id=="i:9");
    switchedAccount=true;assert(!h.savedCast(saved));switchedAccount=false;
    h.forgetCast();assert(!h.savedCast(saved));
    h.videoMove.step=Move::Seek;h.sender.phase=CastSender::Failed;
    h.transferStep(&p,act);assert(!p.paused && h.videoMove.step==Move::None);
    p.paused=true;h.sender.phase=CastSender::Playing;h.sender.paused=true;
    h.videoMove={Move::Prepare,ref,out.profile,false,0,Hub::HomeClock::now()+std::chrono::seconds(20)};
    h.transferStep(&p,act);h.transferStep(&p,act);
    assert(command=="SEEK" && h.videoMove.step==Move::Remote && p.paused);
    h.videoMove.step=Move::Prepare;p.source.item_id="i:10";h.transferStep(&p,act);
    assert(h.sender.phase==CastSender::Failed && p.paused);
}

static void musicPeerFixture(const std::string& provider){
    bool plex=provider=="plex",emby=provider=="emby";
    using namespace plz;
    Hub h;h.home();
    auto code=CompanionProtocol::randomId(),install=CompanionProtocol::randomId();
    CompanionProtocol::Identity account{Hub::Backend::MediaBrowser,"ServerA",emby?"user2":"user1",{}};
    if(plex){account={Hub::Backend::PlexHome,"12","owner",{"owner","other"}};h.companionListener="owner";}
    h.companionSource=provider;h.companionServer=account.server;
    h.companionAccount=h.companionCredentials(h.companionSource).binding;
    assert(!h.companionAccount.empty() && h.companion.start("127.0.0.1",account,code,install,h.companionListener));
    CompanionProtocol protocol;assert(protocol.configure(account,code,install));
    std::printf("%s %s %s\n%s\n",h.companion.address().c_str(),code.c_str(),install.c_str(),
                protocol.beacon("192.168.1.2",5151,1800000000).c_str());
    std::fflush(stdout);
    CompanionPlayer p;p.active=false;
    plztv::MusicPanel panel;panel.outputs.visible=true;
    h.playerOutputs(panel,plztv::MusicPanel::Refresh,&p);
    assert(panel.outputs.rows.size()==1 && panel.outputs.rows.front().selected);
    h.playerOutputs(panel,plztv::MusicPanel::PickOutput,&p);assert(!panel.outputs.visible);
    bool stopped=false;
    auto until=Hub::HomeClock::now()+std::chrono::seconds(20);
    while(Hub::HomeClock::now()<until){
        auto event=h.companionTick();
        if(event.action==CompanionHost::Right){
            assert(h.appleShared);h.appleMenu();h.appleSend("search","synthetic");
            assert(h.appleRequest.id);
        }
        if(event.action==CompanionHost::Left){
            assert(h.page.rows.size()==1 && h.page.rows.front().label=="Example");
            h.input(evo::PadButtons::Cross);assert(h.appleRequest.id==2);
        }
        if(event.action==CompanionHost::Up)assert(h.toggleGroup(&p));
        if(event.action==CompanionHost::Select)assert(h.companion.requestCastPicker());
        if(stopped && event.action==CompanionHost::MusicGroup && h.music.history.size()==2){
            assert(h.page.hint=="Listening history synced.");
            Hub persisted;persisted.home();persisted.loadMusic();
            assert(persisted.music.history.size()==2 && persisted.music.history.back().listened==4300);
            auto duplicate=persisted.music.history.back();
            duplicate.listened=3000;duplicate.finished=true;
            assert(persisted.mergeListens({duplicate}) && persisted.music.history.size()==2);
            assert(persisted.music.history.back().listened==4300 && persisted.music.history.back().finished);
            ++duplicate.started;assert(!persisted.mergeListens({duplicate}));
            assert(persisted.music.history.back().started!=duplicate.started);stopped=false;
        }
        if(!stopped && !h.companion.connected() && h.oldGroups.size()==2){
            assert(h.group.id.empty() && p.paused);return;
        }
        // Deliver the metadata reply in the very frame that asks for
        // history, so the test cannot pass only because of socket timing.
        if(callback && (!h.listenSync.checking || event.action==CompanionHost::MusicHistory)){
            if(plex){
                assert(url=="https://plex.example/library/metadata/11,22" && header=="X-Plex-Token: sample");
                reply(R"({"MediaContainer":{"Metadata":[{"ratingKey":"11","type":"track"},{"ratingKey":"22","type":"track"}]}})");
            }else{
                assert(url.find("IncludeItemTypes=Audio&Ids=11,22")!=string::npos);
                if(emby)assert(url.find("https://emby.example.org/emby/")==0 && header=="X-Emby-Token: test");
                reply(R"({"Items":[{"Id":"11","Type":"Audio"},{"Id":"22","Type":"Audio"}]})");
            }
        }
        if(h.musicPeerTick(&p,event,false,p.active,!p.active,true)){
            stopped=true;h.listeningHistory();
            auto click=[&](const string& name){
                auto& rows=h.page.rows;
                auto it=std::find_if(rows.begin(),rows.end(),[&](const Row& r){return r.label==name;});
                assert(it!=rows.end());h.page.pos=int(it-rows.begin());h.input(evo::PadButtons::Cross);
            };
            click("More");click("Sync with Phone");assert(!h.listenSync.request.empty());
        }
        if(!h.startingMusic.offer.songs.empty()){
            p.active=true;p.source={h.companionSource,plex?"track:@first:22":"a:22"};
            assert(evo::ProviderHostScreen::promoted=="evo://"+p.source.provider+"/"+p.source.item_id);
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(1));
    }
    assert(false && "Music Connect transaction did not complete");
}

static void companionChecks(){
    using namespace plz;
    using R=CompanionHost;
    Hub::MusicGroup clock;
    clock.probe=100;
    assert(!clock.observe(99,230,231,121) && !clock.observe(100,230,229,121));
    assert(clock.observe(100,230,231,121) && clock.best==20 && clock.offset==120);
    clock.probe=200;
    assert(clock.observe(200,500,501,260) && clock.offset==120);
    clock.probe=400;
    assert(!clock.observe(400,800,801,1500));
    Hub h;h.home();
    const auto oldAddress=localAddress;
    localAddress="127.0.0.1";
    auto click=[&](std::string name){
        auto row=std::find_if(h.page.rows.begin(),h.page.rows.end(),[&](const auto& r){return r.label==name;});
        assert(row!=h.page.rows.end());h.page.pos=int(row-h.page.rows.begin());h.input(evo::PadButtons::Cross);
    };
    assert(!h.companion.enabled());
    h.settingsMenu();click("Remote and buttons");click("Change what a button does");click("Companion remote");click("Plex Home");
    assert(verb=="GET" && url=="https://clients.plex.tv/api/v2/home/users" && header=="X-Plex-Token: cloud");
    reply(R"({"id":1,"users":[{"uuid":"guest"}]})");
    assert(!h.companion.enabled());
    click("Plex Home");
    auto home=R"({"id":1,"users":[{"uuid":"owner","admin":true},{"uuid":"user"}]})";
    otherCloudAccount=true;reply(home);assert(!h.companion.enabled());
    otherCloudAccount=false;click("Plex Home");reply(home);
    assert(url=="https://plex.tv/api/v2/user" && header=="X-Plex-Token: cloud");
    reply(R"({"uuid":"owner"})");assert(h.companionListener=="owner");
    auto libraries=std::make_shared<Hub::ListenView>();
    libraries->sources.push_back({"Records","first","2"});
    libraries->sources.push_back({"Revoked","second","3"});
    auto accounts=h.listenAccounts(libraries);
    auto hash=plz::Hub::serviceScope(R"(["plex","first","plex.owner","owner"])");
    assert(accounts.size()==1 && accounts.count(hash));
    auto entry=CompanionProtocol::parse(R"({"id":"12345678-1234-1234-1234-123456789abc","started":1700000000000,"listened":250,"finished":false,"item":{"kind":"track","id":"43","title":"Sample","serverId":"first","backend":"plex"}})");
    cJSON_AddStringToObject(entry.get(),"account",hash.c_str());
    Hub::Song song;
    assert(h.readListen(entry.get(),song,accounts) && song.ref=="evo://plex/track:@first:43");
    auto wrong=accounts;wrong.at(hash).first="second";
    assert(!h.readListen(entry.get(),song,wrong));
    h.companionListener="user";
    assert(!h.readListen(entry.get(),song,h.listenAccounts(libraries)));
    h.companionListener="owner";otherCloudAccount=true;
    assert(h.listenAccounts(libraries).empty());otherCloudAccount=false;
    plztv::LinkView view;
    assert(h.companion.enabled() && h.linkView(view) && view.companion && view.code.size()==32);
    auto code=view.code;
    assert(h.page.hint.find(code)==std::string::npos);
    h.input(evo::PadButtons::Circle);
    assert(!h.linkView(view) && h.page.companionMenu);
    click("Stop receiving");assert(!h.companion.enabled());
    click("Plex Home");reply(home);reply(R"({"uuid":"owner"})");
    assert(h.companion.enabled() && !h.companionShowing());
    click("Show pairing code");assert(h.linkView(view) && code==view.code);
    h.companionUntil=Hub::HomeClock::now();assert(!h.linkView(view));
    otherCloudAccount=true;h.companionCheck={};h.companionTick();
    assert(!h.companion.enabled());otherCloudAccount=false;
    click("Jellyfin");assert(url.find("/System/Info/Public")!=std::string::npos);
    reply(R"({"Id":"jelly-one"})");
    assert(h.linkView(view) && view.code!=code);code=view.code;
    h.input(evo::PadButtons::Cross);click("Forget paired devices");
    assert(!h.companion.enabled() && !pleazyng_profile_credentials_has(h.profileStore.activeId().c_str(),"companion"));
    click("Jellyfin");reply(R"({"Id":"jelly-one"})");assert(h.linkView(view) && view.code!=code);
    h.input(evo::PadButtons::Circle);click("Forget paired devices");
    click("Emby");h.back();reply(R"({"Id":"late"})");assert(!h.companion.enabled());
    localAddress=oldAddress;
    h.companionVolume({R::Quieter,{}});assert(levelFixture==95);
    h.companionVolume({R::Mute,{}});assert(!levelFixture);
    h.companionVolume({R::Mute,{}});assert(levelFixture==95);
    h.companionVolume({R::Volume,R"({"d":{"volume":37}})"});assert(levelFixture==37);
    h.companionVolume({R::Volume,R"({"d":{"volume":101}})"});assert(levelFixture==37);
    assert(h.companionButton(R::Select)==evo::PadButtons::Cross);
    assert(h.companionButton(R::Back)==evo::PadButtons::Circle);
    CompanionPlayer p;
    h.companionTransport(&p,R::Play);h.companionTransport(&p,R::Play);assert(!p.paused);
    h.companionTransport(&p,R::Pause);h.companionTransport(&p,R::Pause);assert(p.paused);
    h.companionTransport(&p,R::Forward);assert(p.pos==9);
    p.live=true;h.companionTransport(&p,R::Rewind);assert(p.pos==9);
    p.live=false;h.companionTransport(&p,R::Rewind);assert(!p.pos);
    assert(h.companionTransport(&p,R::Stop) && !p.active);
    // Dart MusicConnectChannel sends ordered 16 KiB fragments. Check a split
    // through a multi-byte codepoint, interleaving, stale and short frames.
    string id(32,'a'),token,body;
    using Channel=Hub::MusicChannel;
    auto now=Hub::HomeClock::now();
    auto incoming=[](string s){
        auto i=s.find("\"reply\":true");assert(i!=string::npos);
        s.replace(i,12,"\"reply\":false");return s;
    };
    Channel tx,rx;
    auto large=string(Channel::chunk-1,'x')+"🎧"+string(Channel::chunk,'y');
    tx.answer(id,large);
    auto first=incoming(tx.pull()),second=incoming(tx.pull()),last=incoming(tx.pull());
    assert(tx.pull().empty() && !rx.receive(second,token,body,now));
    assert(!rx.receive(first,token,body,now));
    assert(!rx.receive(last,token,body,now) && rx.request.empty());
    assert(!rx.receive(first,token,body,now));
    assert(!rx.receive(second,token,body,now+std::chrono::seconds(16)) && rx.request.empty());
    assert(!rx.receive(first,token,body,now) && !rx.receive(second,token,body,now));
    assert(rx.receive(last,token,body,now) && token==id && body==large);
    auto malformed=first.substr(0,first.find("\"data\":"))+R"("data":"eA=="}})";
    assert(!rx.receive(malformed,token,body,now) && rx.request.empty());

    h.companionSource="jellyfin";h.companionServer="jelly-one";
    bool stopped=false;
    auto parse=[](const string& data){return CompanionProtocol::parse(data);};
    auto call=[&](const string& data,bool allowed=true){
        auto msg=parse(data);assert(msg);
        return h.musicRequest(&p,id,msg.get(),allowed,true,stopped);
    };
    auto accepted=[&](const string& text){return bool(cJSON_IsTrue(prop(parse(text).get(),"ok")));};
    auto result=[&](){
        auto value=h.channel.body;assert(!h.channel.pull().empty() && h.channel.reply.empty());
        return value;
    };
    string state=R"({"op":"state"})";
    assert(!accepted(call(state,false)) && str(parse(call(state)).get(),"revision")=="idle");
    const string queue=R"({"version":1,"items":[{"id":"11","server":"jelly-one","backend":"jellyfin","title":"Alpha","duration":9000},{"id":"22","server":"jelly-one","backend":"jellyfin","title":"Beta"},{"id":"11","server":"jelly-one","backend":"jellyfin","title":"Again"}],"order":[2,1,0],"cursor":1,"repeat":"all","shuffled":true,"position":1234,"playing":false})";
    auto prepare=R"({"op":"prepare","queue":)"+queue+"}";
    for(auto change:std::vector<std::pair<string,string>>{{"2,1,0","1,1,0"},{"jelly-one","unpaired"},
           {"Alpha","https://server/path"},{"\"duration\":9000","\"url\":\"file\""},{"\"11\"","\"..\""}}){
        auto invalid=prepare;invalid.replace(invalid.find(change.first),change.first.size(),change.second);
        assert(!accepted(call(invalid)) && !callback);
    }
    assert(call(prepare).empty());
    assert(url=="https://jelly.example.org/media/Users/user1/Items?IncludeItemTypes=Audio&Ids=11,22");
    reply(R"({"Items":[{"Id":"11","Type":"Audio"},{"Id":"22","Type":"Movie"}]})");
    h.pumpCheck(&p,true);assert(!accepted(result()) && h.readyMusic.ticket.empty());
    auto verified=R"({"Items":[{"Id":"22","Type":"Audio"},{"Id":"11","Type":"Audio"}]})";
    assert(call(prepare).empty());
    h.resetMusicPeer(false);reply(verified);
    assert(h.readyMusic.ticket.empty() && !h.checking);
    assert(call(prepare).empty());reply(verified);switchedAccount=true;
    h.pumpCheck(&p,true);assert(!accepted(result()));switchedAccount=false;
    auto reserve=[&](){
        assert(call(prepare).empty());reply(verified);h.pumpCheck(&p,true);
        auto value=parse(result());auto ticket=str(value.get(),"ticket");
        assert(CompanionProtocol::validHex(ticket));return ticket;
    };
    auto commit=[](string ticket){
        return R"({"op":"commit","position":1250,"playing":false,"ticket":")"+ticket+R"("})";
    };
    auto ticket=reserve();
    assert(accepted(call(R"({"op":"cancel","ticket":")"+ticket+R"("})")) && !accepted(call(commit(ticket))));
    ticket=reserve();h.readyMusic.until={};assert(!accepted(call(commit(ticket))));
    ticket=reserve();assert(h.music.queue.empty() && call(commit(ticket)).empty());
    assert(evo::ProviderHostScreen::promoted=="evo://jellyfin/a:22");
    assert(call(commit(ticket))==R"({"pending":true})");
    p.active=true;p.paused=false;p.source={"jellyfin","a:11"};
    h.confirmMusic(&p,false,true);assert(h.music.queue.empty() && h.channel.body.empty());
    p.source.item_id="a:22";p.audio=false;h.confirmMusic(&p,false,true);assert(!h.music.bound);
    p.audio=true;h.confirmMusic(&p,false,true);h.confirmMusic(&p,false,true);
    assert(accepted(result()) && h.music.bound && p.paused && p.pos==1.25);
    assert(h.music.queue.front().title=="Again" && h.music.index==1 && h.music.repeat);
    auto serial=h.music.serial;h.resetMusicPeer(false);
    assert(accepted(call(commit(ticket))) && serial==h.music.serial);
    auto snapshot=call(state);auto doc=parse(snapshot);
    assert(snapshot.find("evo://")==string::npos && snapshot.find("Authorization")==string::npos);
    auto q=prop(doc.get(),"queue");
    assert(str(prop(q,"items")->child,"title")=="Alpha" && prop(q,"order")->child->valueint==2);
    auto rev=str(doc.get(),"revision");
    assert(!prop(parse(call(R"({"op":"state","revision":")"+rev+R"("})")).get(),"queue"));
    auto control=[&](string action,string args="{}",string known=""){
        if(known.empty())known=h.musicRevision(&p);
        return call(R"({"op":"control","revision":")"+known+R"(","action":")"+action+R"(","args":)"+args+"}");
    };
    assert(accepted(control("play")) && !p.paused && !accepted(control("pause","{}",rev)));
    auto held=parse(call(R"({"op":"freeze","revision":")"+h.musicRevision(&p)+R"("})"));
    auto resume=R"({"op":"resume","ticket":")"+str(held.get(),"ticket")+R"("})";
    assert(p.paused && accepted(call(resume)) && !p.paused && !accepted(call(resume)));
    assert(accepted(control("volume",R"({"volume":32.8})")) && levelFixture==33);
    assert(accepted(control("sleep",R"({"endOfTrack":true})")) && plztv::playbackTools.endSleep);
    assert(accepted(control("sleep",R"({"endOfTrack":false,"milliseconds":5000})")));
    assert(Party::number(parse(call(state)).get(),"sleepMs",5000)>0);
    assert(accepted(control("sleep",R"({"endOfTrack":false})")));
    assert(accepted(control("reorder",R"({"index":1,"to":0})")) && !h.music.index);
    assert(accepted(control("remove",R"({"index":2})")) && h.music.queue.size()==2);
    assert(accepted(control("shuffle")) && h.music.original.empty() && h.music.index==0);
    assert(accepted(control("repeat",R"({"mode":"one"})")) && h.music.one);
    assert(accepted(control("clear")) && h.music.queue.size()==1);
    assert(control("addNext",R"({"tracks":)"+queue+"}").empty());
    reply(verified);h.pumpCheck(&p,true);assert(accepted(result()) && h.music.queue[1].title=="Alpha");
    assert(control("jump",R"({"index":1})").empty());
    p.source.item_id="a:11";h.confirmMusic(&p,false,true);h.confirmMusic(&p,false,true);
    assert(accepted(result()) && h.music.bound && h.music.index==1);
    assert(accepted(control("stop")) && stopped && !p.active);
    h.resetMusicPeer(true);assert(!accepted(call(commit(ticket))));
    h.companionSource="direct";h.companionServer="first";
    auto plex=R"({"op":"prepare","queue":{"version":1,"items":[{"id":"33","server":"first","backend":"plex"}],"order":[0],"cursor":0,"repeat":"off","shuffled":false,"position":0,"playing":true}})";
    assert(call(plex).empty() && url=="https://plex.example/library/metadata/33");
    reply(R"({"MediaContainer":{"Metadata":[{"ratingKey":"33","type":"track"}]}})");
    h.pumpCheck(&p,true);assert(accepted(result()));
    h.companionServer="other";assert(!accepted(call(plex)) && !callback);
    std::remove(h.musicFile().c_str());levelFixture=100;
}

// Export the panels produced by the application itself. These exercise
// real route builders and focus transitions, without parsing screenshot text.
static void settingsPanels(){
    plz::Hub hub;
    hub.home();
    // Exercise the fields exported by the embedded settings service on a
    // clean profile. Its minimal test double otherwise has only smoothing.
    evo::Application::getInstance().settings.portable=R"({
        "schema":1,"resumePlayback":true,"autoPlayNext":true,"skipSegments":0,
        "networkBuffer":0,"matchVideoRate":false,"askStream":true,
        "decoderPreference":0,"upscaler":1,"aiNetwork":0,"aiRestore":false,"motionSmoothing":0,
        "hdrOutputMode":0,"hdrPeak":0,"deepBlacks":0,"refreshRateMode":0,
        "audioLanguage":0,"audioOutputChannels":0,"audioPassthrough":false,
        "stereoUpmix":false,"volumeBoost":0,"audioDelayMs":0,"autoSubtitles":true,
        "subtitleLanguage":0,"subtitleFontFace":0,"subtitleSize":1,"subtitleColor":0,
        "subtitleBackground":0,"subtitleLift":0,"secondarySubtitlePosition":0,
        "secondarySubtitleSize":1,"secondarySubtitleColor":0,"secondarySubtitleBackground":0
    })";
    // The reference fixture exposes the unlocked theme presets.
    hub.session="fixture";hub.lifetimeOwned=true;
    hub.settingsMenu();
    assert(hub.page.categories.size()==16);
    for(int category=1;category<=16;++category){
        if(category==2)continue; // Connection management has its own route.
        // Flutter set-27 has no active profile. Exercise the connected case separately.
        const bool active=hub.profileStoreReady;
        if(category==13)hub.profileStoreReady=false;
        hub.page.pos=category;
        if(category!=1)hub.input(evo::PadButtons::Right);
        auto capture=[&](const std::string& name){
            plztv::Panel panel;
            assert(hub.panelView(panel) && panel.sections.size()==17);
            assert(panel.settings==(category==1));
            std::ofstream file("set-"+name);
            file<<std::quoted(panel.title)<<' '<<std::quoted(panel.heading)<<' '<<std::quoted(panel.hint)<<' '<<std::quoted(panel.version)
                <<' '<<panel.settings<<' '<<panel.first<<' '<<panel.total<<'\n';
            auto& sample=panel.example;
            file<<panel.notificationsUnavailable<<'\n';
            if(category==13)assert(panel.notificationsUnavailable);
            file<<sample.size<<' '<<sample.color<<' '<<sample.face<<' '<<sample.background<<' '<<sample.lift<<'\n';
            for(auto rows:{&panel.sections,&panel.rows}){
                file<<rows->size()<<'\n';
                for(const auto& row:*rows)
                    file<<std::quoted(row.title)<<' '<<std::quoted(row.description)<<' '<<std::quoted(row.badge)
                        <<' '<<row.selected<<' '<<row.toggle<<' '<<row.stepper<<'\n';
            }
            assert(file.good());
        };
        capture(std::to_string(category));
        auto subpage=[&](const std::string& label,const char* name){
            int pos=0;
            while(pos<int(hub.page.rows.size()) && hub.page.rows[pos].label!=label)++pos;
            assert(pos<int(hub.page.rows.size()));hub.page.pos=pos;
            hub.input(evo::PadButtons::Cross);assert(hub.page.settingsChild);
            plztv::Panel view;assert(hub.panelView(view));
            if(label=="Subtitle style")assert(view.example.size==1 && view.rows.size()==6);
            if(label=="Video and HDR"){
                assert(view.rows.at(2).toggle==-1 && view.rows.at(3).toggle==0 && view.rows.size()==6);
                assert(view.rows[1].title=="Dolby Vision" && view.rows[4].title=="Motion smoothing");
            }
            capture(name);
            if(label=="Video and HDR"){
                hub.page.pos=5;hub.input(evo::PadButtons::Cross);
                assert(hub.page.rows.size()==6 && hub.page.rows.front().label=="HDR peak brightness");
                hub.back();hub.page.pos=0;
            }
            if(label=="Theme"){
                assert(view.rows.size()==12);
                for(int i=0;i<3;i++)hub.input(evo::PadButtons::Down);
                hub.input(evo::PadButtons::Cross);assert(hub.page.editor);
                capture("custom");hub.input(evo::PadButtons::Circle);
                hub.page.pos=0;
            }
            hub.input(evo::PadButtons::Left);assert(hub.page.pos==pos);
        };
        if(category==6)subpage("Theme","theme");
        if(category==3){subpage("Video and HDR","video");subpage("Sound output","sound");}
        if(category==4)subpage("Subtitle style","style");
        if(category!=1)hub.input(evo::PadButtons::Left);
        assert(hub.page.route==plz::Route::Settings && hub.page.pos==category);
        hub.profileStoreReady=active;
    }
}

int main(int argc,char** argv){
    if(argc==2 && !std::strcmp(argv[1],"settings-panels")){settingsPanels();return 0;}
    if(argc==2 && !std::strcmp(argv[1],"music-peer")){musicPeerFixture("jellyfin");return 0;}
    if(argc==2 && !std::strcmp(argv[1],"emby-peer")){musicPeerFixture("emby");return 0;}
    if(argc==2 && !std::strcmp(argv[1],"plex-peer")){musicPeerFixture("plex");return 0;}
    companionChecks();
    subtitleStoreChecks();
    subtitleUploadChecks();
    profileStoreChecks();
    profilePreferenceMigrationChecks();
    profileSwitchChecks();
    profileSearchHistoryChecks();
    pickPersistenceChecks();
    assert(plztv::showWatchedCheck(true,true,-1.f));
    assert(plztv::showWatchedCheck(true,true,1.f));
    assert(!plztv::showWatchedCheck(true,true,.25f));
    assert(!plztv::showWatchedCheck(false,true,0.f));
    assert(!plztv::showWatchedCheck(true,false,0.f));
    {
        plz::PortableSettings original;
        original.appLanguage="fr-CA";
        original.homeKeys="1023";original.foldedTabs={"games","liveTv"};
        original.catalogList=true;original.libraryDensity=5;original.textSize=2;
        original.reduceTransparency=true;original.reduceMotion=true;original.strongFocus=true;
        original.homeClock=false;original.clockFormat=2;original.posterBadges=false;
        original.titleLogos=false;original.qualityBadges=false;original.unwatchedCounts=false;
        original.directHeight=1440;original.directFps=120;original.directHevc=false;
        original.steps={90,20,1};
        original.video={12000,0,true};
        original.keepPictures=false;original.autoFel=false;original.groupByServer=false;
        original.rotateHome=false;original.startup="libraries";
        original.homeOrder={"browse","resume","nextup","recent","latest","saved","favorites","libraries"};
        original.hiddenBands={"recent","saved"};
        original.hasPlayerSettings=true;
        original.playerSettingsJson="{\"schema\":1,\"motionSmoothing\":6,\"subtitleSize\":3}";
        original.nightMode=true;original.subtitleOrder="deufraeng";
        original.correction.enabled=1;original.correction.db10=-45;original.correction.count=2;
        original.correction.bands[0]={2,18000,-113,123};
        original.correction.bands[1]={0,50,30,10};
        original.display.theme=9;original.display.hasCustom=true;original.display.custom=plztv::presets[5];
        original.display.inset={20,40,0,0};original.display.percent=110;
        std::string encoded=plz::portableSettingsJson(original);
        plz::PortableSettings restored;
        assert(!encoded.empty() && plz::parsePortableSettings(encoded,restored));
        assert(restored.display.custom==original.display.custom && restored.display.theme==9 &&
               restored.display.inset==original.display.inset && restored.display.percent==110);
        for(int n=0;n<4;n++){
            auto invalid=original;
            if(n==0)invalid.display.inset[0]=-2;
            if(n==1)invalid.display.custom={};
            if(n==2)invalid.display.libraries={"invalid"};
            if(n==3)invalid.display.percent=105;
            assert(!plz::parsePortableSettings(plz::portableSettingsJson(invalid),restored));
        }
        assert(restored.homeKeys=="1023" && restored.foldedTabs==original.foldedTabs);
        assert(restored.subtitleOrder=="deufraeng" && restored.nightMode && restored.correction.enabled && restored.correction.count==2 && restored.correction.db10==-45 &&
               restored.correction.bands[0].type==2 && restored.correction.bands[0].q100==123 &&
               restored.correction.bands[1].hz==50 && restored.correction.bands[1].db10==30);
        auto corruptBand=encoded;
        auto hzAt=corruptBand.find("18000");assert(hzAt!=std::string::npos);
        corruptBand.replace(hzAt,5,"22001");
        assert(!plz::parsePortableSettings(corruptBand,restored));
        corruptBand.replace(hzAt,5,"123.5");
        assert(!plz::parsePortableSettings(corruptBand,restored));
        auto invalidButtons=original;invalidButtons.homeKeys="0023";
        assert(!plz::parsePortableSettings(plz::portableSettingsJson(invalidButtons),restored));
        invalidButtons=original;invalidButtons.foldedTabs={"settings"};
        assert(!plz::parsePortableSettings(plz::portableSettingsJson(invalidButtons),restored));
        assert(restored.catalogList && restored.libraryDensity==5 && restored.textSize==2 &&
               restored.appLanguage=="fr-CA" &&
               restored.reduceTransparency && restored.reduceMotion && restored.strongFocus &&
               !restored.homeClock && restored.clockFormat==2 && !restored.posterBadges &&
               !restored.titleLogos && !restored.qualityBadges && !restored.unwatchedCounts &&
               restored.directHeight==1440 && restored.directFps==120 && !restored.directHevc &&
               !restored.keepPictures && !restored.autoFel && !restored.groupByServer &&
               !restored.rotateHome && restored.startup=="libraries" &&
               restored.homeOrder==original.homeOrder && restored.hiddenBands==original.hiddenBands &&
               restored.hasPlayerSettings && restored.playerSettingsJson.find("motionSmoothing")!=std::string::npos);
        assert(restored.video.last && restored.video.home==12000 && restored.video.away==0);
        assert(encoded.find("videoVersions")==std::string::npos);
        for(int invalid:{-2,8001,100000}){
            auto corrupt=original;corrupt.video.away=invalid;
            assert(!plz::parsePortableSettings(plz::portableSettingsJson(corrupt),restored));
        }
        assert(restored.steps.forward==90 && restored.steps.backward==20 && restored.steps.intro==1);
        for(auto invalid:{plz::PlaybackSteps{7,5,1},{30,11,2},{30,10,3},{30,10,0}}){
            auto copy=original;copy.steps=invalid;
            assert(!plz::parsePortableSettings(plz::portableSettingsJson(copy),restored));
        }
        for(auto privateField:{"server","apiKey","parentalPinHash","parentalLockedChannels","progress","subscriptions","password"})
            assert(encoded.find(privateField)==std::string::npos);
        auto bad=encoded;auto at=bad.find("\"schema\":1");assert(at!=std::string::npos);bad.replace(at,10,"\"schema\":2");
        assert(!plz::parsePortableSettings(bad,restored));
        bad=encoded;at=bad.find("\"directHeight\":1440");assert(at!=std::string::npos);
        auto end=bad.find(',',at);assert(end!=std::string::npos);
        bad.replace(at,end-at,"\"directHeight\":999");
        assert(!plz::parsePortableSettings(bad,restored));
        bad=encoded;at=bad.find("\"startup\":\"libraries\"");assert(at!=std::string::npos);
        bad.replace(at,std::strlen("\"startup\":\"libraries\""),"\"startup\":\"settings\"");
        assert(!plz::parsePortableSettings(bad,restored));
        bad=encoded;at=bad.find("\"player\":{");assert(at!=std::string::npos);
        auto playerEnd=bad.find('}',at);assert(playerEnd!=std::string::npos);
        bad.replace(at,playerEnd-at+1,"\"player\":[]");
        assert(!plz::parsePortableSettings(bad,restored));
        auto legacy=encoded;at=legacy.find("\"appLanguage\":\"fr-CA\",");assert(at!=std::string::npos);
        legacy.erase(at,std::strlen("\"appLanguage\":\"fr-CA\","));
        assert(plz::parsePortableSettings(legacy,restored) && restored.appLanguage=="en");
        plz::PortableSettings old=original;old.hasPlayerSettings=false;old.playerSettingsJson.clear();
        assert(plz::parsePortableSettings(plz::portableSettingsJson(old),restored) && !restored.hasPlayerSettings);
    }
    assert(plz::i18n::supportsLanguage("fr-CA") && !plz::i18n::supportsLanguage("xx-XX"));
    assert(std::string(plz::i18n::text("Settings","fr"))=="Paramètres");
    assert(std::string(plz::i18n::text("Settings","es"))=="Settings");
    {
        std::remove("pleazyng-library.json");
        plz::Hub languageView;languageView.home();languageView.languageMenu();
        auto french=std::find_if(languageView.page.rows.begin(),languageView.page.rows.end(),
            [](const plz::Row& row){return row.label=="Français";});
        assert(french!=languageView.page.rows.end());french->choose();
        assert(languageView.appLanguage=="fr" && languageView.page.title=="Langue");
        auto invalid=languageView.portableSettings();invalid.appLanguage="xx-XX";
        assert(!languageView.applyPortableSettings(invalid) && languageView.appLanguage=="fr");
        auto portable=languageView.portableSettings();portable.hasPlayerSettings=true;
        portable.playerSettingsJson="{\"schema\":1,\"motionSmoothing\":6}";
        assert(languageView.applyPortableSettings(portable));
        assert(evo::Application::getInstance().settings.portable==portable.playerSettingsJson);
        plz::PortableSettings profileSettings;
        assert(languageView.profileStore.active()->preferencesPresent &&
               plz::parsePortableSettings(languageView.profileStore.active()->preferencesJson,profileSettings) &&
               profileSettings.hasPlayerSettings &&
               profileSettings.playerSettingsJson==portable.playerSettingsJson);
        auto rejected=portable;rejected.appLanguage="en";rejected.playerSettingsJson="{\"schema\":1}";
        auto& player=evo::Application::getInstance().settings;
        player.validPortable=false;int importsBefore=player.imports;
        assert(!languageView.applyPortableSettings(rejected) && languageView.appLanguage=="fr" &&
               player.imports==importsBefore);
        player.validPortable=true;
        evo::Application::getInstance().settings.acceptImport=false;
        assert(!languageView.applyPortableSettings(rejected) && languageView.appLanguage=="fr");
        evo::Application::getInstance().settings.acceptImport=true;
        auto saved=plz::readSmall("pleazyng-library.json",512*1024);
        assert(saved.find("\"appLanguage\":\"fr\"")!=std::string::npos);
        std::remove("pleazyng-library.json");
        std::remove("pleazyng-profiles.json");
    }
    if(argc==3 && !std::strcmp(argv[1],"room")){partyClient(argv[2]);return 0;}
    if(argc==2){networkGrid(argv[1]);return 0;}
    {
        plz::Hub view;
        view.home();view.playbackSettings();view.input(evo::PadButtons::Cross);
        assert(view.page.rows[0].detail=="No video observed" && view.page.rows[5].label=="ANVIL");
        displayMode=1;view.input(evo::PadButtons::Cross);
        assert(view.page.rows[0].detail=="HDR10" && view.page.rows[5].badge=="Late");
        assert(view.page.rows[5].label=="ANVIL-M Fast  3840 x 2160");
        assert(view.page.rows[6].badge=="240 x 144");
        assert(view.page.rows[7].badge=="1 stopped  /  1 late of 3");
        assert(view.page.rows[8].detail=="2 applied" && view.page.rows[8].badge=="2 skipped during recovery");
        assert(view.page.rows[9].label=="Neural Pixel recovery" && view.page.rows[9].badge=="1 late");
        assert(view.page.rows[10].detail=="1 GPU  /  1 CPU corrections" && view.page.rows[10].badge=="4 unavailable");
        displayMode=2;view.input(evo::PadButtons::Cross);
        assert(view.page.rows[5].label=="ANVIL-Compact  3840 x 2160");
        assert(view.page.rows[6].badge=="3840 x 2160");
        displayMode=1;view.input(evo::PadButtons::Cross);
        assert(view.page.rows[3].label=="Test Dolby Vision carrier");
        view.page.pos=3;view.input(evo::PadButtons::Cross);
        assert(dvReport.state==PLZ_DV_ARMED && view.page.rows[4].badge=="Unavailable");
        dvReport={PLZ_DV_PACKED,3840,2160,2,93};
        view.page.pos=0;view.input(evo::PadButtons::Cross);
        assert(view.page.rows[3].badge=="Packed" && view.page.rows[0].detail=="HDR10");
        auto capture=fixture::standard();
        std::ofstream("hdmi-edid.bin",std::ios::binary).write(reinterpret_cast<char*>(capture.data()),capture.size());
        liveEdidRead=PLZ_EDID_READ;
        view.input(evo::PadButtons::Cross);
        assert(view.page.rows[view.page.rows.size()-3].label=="Connected HDMI display");
        assert(view.page.rows[view.page.rows.size()-3].badge=="VIC 93 97");
        assert(view.page.rows[view.page.rows.size()-2].badge=="VIC 93 97");
        for(auto label:{"Auto","24 Hz","60 Hz"}){
            int pos=int(view.page.rows.size())-4;
            assert(view.page.rows[pos].badge==label);
            view.page.pos=pos;view.input(evo::PadButtons::Cross);
        }
        assert(!view.dvProbeRate);
        auto diagnostic=[&](const std::string& name){
            for(size_t n=0;n<view.page.rows.size();++n)if(view.page.rows[n].label==name)return int(n);
            assert(false);return -1;
        };
        int simulation=diagnostic("Simulate Dolby Vision HDMI");
        int analyzer=diagnostic("HDMI analyzer frame");
        assert(view.page.rows[analyzer-3].label=="Onboard HDMI");
        auto& mode=liveLink.active;
        mode.width=3840;mode.height=2160;mode.mode.resolution=12;
        mode.mode.size=sizeof(mode.mode);mode.mode.refresh=mode.portRefresh=3;mode.dynamicRange=1;
        view.page.pos=analyzer-3;view.input(evo::PadButtons::Cross);
        assert(view.page.title=="Onboard HDMI" && view.page.rows[0].label=="Back");
        assert(view.page.rows.back().label=="ALLM control unavailable");
        assert(view.page.rows[3].detail.find("Firmware unknown")!=std::string::npos);
        assert(view.page.rows[4].label=="Rehearse onboard Dolby Vision");
        assert(view.page.rows[6].label=="Onboard Dolby Vision" && view.page.rows[6].badge=="Unavailable");
        assert(view.page.rows[6].detail.find("No driver")!=std::string::npos);
        for(const auto& row:view.page.rows)assert(row.label!="Onboard test bars");
        assert(view.page.rows[7].label=="Rehearse test bars");
        assert(view.page.rows[8].label=="Check display and save");
        auto check=[&]{
            auto data=plz::readSmall("pleazyng-hdmi-check.json",8192);
            plz::Json json(cJSON_Parse(data.c_str()),cJSON_Delete);
            assert(json && cJSON_IsFalse(plz::prop(json.get(),"hardwareVerified")));
            assert(cJSON_IsFalse(plz::prop(json.get(),"dolbyVsifSubmitted")));
            assert(!std::strcmp(plz::prop(json.get(),"dvDriverFirmwareStatus")->valuestring,"unknown"));
            return std::string(plz::prop(json.get(),"check")->valuestring);
        };
        view.page.pos=8;
        mode.mode.depth++;
        view.input(evo::PadButtons::Cross);
        assert(!pleazyng_dv_bars_active() && check()=="changed");
        mode.mode.depth--;
        liveEdidRead=PLZ_EDID_READ_FAILED;
        view.input(evo::PadButtons::Cross);
        assert(!pleazyng_dv_bars_active() && check()=="no-live-edid");
        liveEdidRead=PLZ_EDID_READ;
        view.input(evo::PadButtons::Cross);
        assert(pleazyng_dv_bars_active() && barsFixture.route==plzdv::BarRoute::Rehearsal);
        view.input(evo::PadButtons::Circle);
        view.update();
        assert(check()=="cancelled");
        view.input(evo::PadButtons::Cross);
        assert(pleazyng_dv_bars_active());
        barsFixture.state=plzdv::BarState::Ended;
        barsFixture.retired=120;barsFixture.vic=97;
        barsFixture.revealed=barsFixture.restored=true;
        barsFixture.controller.sent=barsFixture.controller.replies=5;
        view.update();
        assert(check()=="rehearsal passed");
        view.input(evo::PadButtons::Cross);
        barsFixture.state=plzdv::BarState::Ended;
        barsFixture.controller.replies=4;
        view.update();
        assert(check()=="rehearsal failed");
        // A separate driver report must never overwrite a rehearsal or
        // equate successful controller replies with physical reception.
        barsFixture.route=plzdv::BarRoute::Onboard;
        barsFixture.controller.replies=5;
        view.displayCheck=plz::Hub::DisplayCheck{plzdv::sony::observe(),barsFixture.route};
        view.update();
        auto onboardData=plz::readSmall("pleazyng-hdmi-onboard.json",8192);
        plz::Json onboard(cJSON_Parse(onboardData.c_str()),cJSON_Delete);
        assert(onboard && cJSON_IsTrue(plz::prop(onboard.get(),"dolbyVsifSubmitted")));
        assert(cJSON_IsFalse(plz::prop(onboard.get(),"hardwareVerified")));
        assert(check()=="rehearsal failed");
        std::remove("pleazyng-hdmi-onboard.json");
        std::remove("pleazyng-hdmi-check.json");
        barsFixture={};
        view.page.pos=7;view.input(evo::PadButtons::Cross);
        assert(pleazyng_dv_bars_active() && barsFixture.route==plzdv::BarRoute::Rehearsal);
        view.input(evo::PadButtons::Circle);
        assert(!pleazyng_dv_bars_active());
        view.page.pos=4;view.input(evo::PadButtons::Cross);
        assert(bridgeFixture.active() && bridgeFixture.rehearsal);
        view.page.pos=analyzer-3;view.input(evo::PadButtons::Cross);
        view.page.pos=4;view.input(evo::PadButtons::Cross);
        assert(!bridgeFixture.active());
        view.page.pos=analyzer-3;view.input(evo::PadButtons::Cross);
        assert(view.page.rows[5].label=="Rehearse with direct buffers");
        view.page.pos=5;view.input(evo::PadButtons::Cross);
        assert(bridgeFixture.active() && bridgeFixture.rehearsal && bridgeFixture.directRequested);
        view.page.pos=analyzer-3;view.input(evo::PadButtons::Cross);
        view.page.pos=4;view.input(evo::PadButtons::Cross);
        assert(!bridgeFixture.active());
        liveLink={};
        assert(view.page.rows[analyzer-2].label=="External Dolby Vision");
        view.page.pos=analyzer-2;view.input(evo::PadButtons::Cross);
        assert(!view.page.pos && view.page.rows[0].label=="Cancel");
        view.input(evo::PadButtons::Cross);
        assert(!bridgeFixture.active());
        view.page.pos=analyzer-2;view.input(evo::PadButtons::Cross);
        view.page.pos=1;view.input(evo::PadButtons::Cross);
        assert(bridgeFixture.active() && view.page.rows[analyzer-2].badge=="Stop");
        view.page.pos=analyzer-2;view.input(evo::PadButtons::Cross);
        assert(!bridgeFixture.active());
        view.page.pos=analyzer-2;view.input(evo::PadButtons::Cross);
        assert(view.page.rows[2].label=="Try direct video buffers");
        view.page.pos=2;view.input(evo::PadButtons::Cross);
        assert(bridgeFixture.active() && bridgeFixture.directRequested);
        view.page.pos=analyzer-2;view.input(evo::PadButtons::Cross);
        assert(!bridgeFixture.active());
        bridgeFixture.profile=7;bridgeFixture.shown=24;bridgeFixture.felShown=17;
        bridgeFixture.marker=9007199254740995ULL;
        view.page.pos=2;view.input(evo::PadButtons::Cross);
        assert(view.page.rows[2].detail=="17 of 24 unique pictures used FEL reconstruction.");
        assert(view.page.rows[2].badge=="Last run");
        bridgeFixture.recordTime(95000,40000);
        bridgeFixture.recordTime(99000,80000);
        bridgeFixture.recordTime(124000,130000);
        // A Profile 7 report adds a row ahead of the controls on refresh.
        simulation=diagnostic("Simulate Dolby Vision HDMI");
        analyzer=diagnostic("HDMI analyzer frame");
        assert(view.page.rows[analyzer-1].label=="4K HDMI test bars");
        view.page.pos=analyzer-1;view.input(evo::PadButtons::Cross);
        assert(!view.page.pos && view.page.rows[0].label=="Cancel");
        view.input(evo::PadButtons::Cross);
        assert(!pleazyng_dv_bars_active());
        view.page.pos=analyzer-1;view.input(evo::PadButtons::Cross);
        view.page.pos=1;view.input(evo::PadButtons::Cross);
        assert(pleazyng_dv_bars_active());
        view.input(evo::PadButtons::Cross);
        assert(pleazyng_dv_bars_active());
        view.input(evo::PadButtons::Circle);
        assert(!pleazyng_dv_bars_active());
        assert(view.page.rows[analyzer].label=="HDMI analyzer frame");
        view.page.pos=analyzer;view.input(evo::PadButtons::Cross);
        assert(!view.page.pos && view.page.rows[0].label=="Cancel");
        view.input(evo::PadButtons::Cross);
        assert(wireFixture.state==plzdv::WireState::Idle);
        view.page.pos=analyzer;view.input(evo::PadButtons::Cross);
        view.page.pos=1;view.input(evo::PadButtons::Cross);
        assert(wireFixture.waiting() && view.page.rows[analyzer].badge=="Cancel");
        view.page.pos=analyzer;view.input(evo::PadButtons::Cross);
        assert(wireFixture.state==plzdv::WireState::Cancelled);
        view.page.pos=analyzer;view.input(evo::PadButtons::Cross);
        assert(view.page.rows[2].label=="Send 24 test frames");
        view.page.pos=2;view.input(evo::PadButtons::Cross);
        assert(sequenceFixture.analyzer && sequenceFixture.active());
        assert(view.page.rows[analyzer].badge=="Cancel" && view.page.rows[simulation].badge=="Busy");
        view.page.pos=simulation;view.input(evo::PadButtons::Cross);
        assert(sequenceFixture.active() && sequenceFixture.analyzer);
        view.page.pos=analyzer;view.input(evo::PadButtons::Cross);
        assert(!sequenceFixture.active());
        assert(view.page.rows[simulation].label=="Simulate Dolby Vision HDMI");
        view.page.pos=simulation;view.input(evo::PadButtons::Cross);
        assert(sequenceFixture.active() && !sequenceFixture.virtualSink && view.page.rows[simulation].badge=="Stop");
        view.page.pos=simulation;view.input(evo::PadButtons::Cross);
        assert(!sequenceFixture.active());
        sequenceFixture.vic=93;
        sequenceFixture.count=1;
        sequenceFixture.samples[0]={9007199254740993LL,9007199254740995ULL,1234,2,0,7};
        view.session="SECRET_TOKEN";view.server="https://private/";
        view.page.pos=int(view.page.rows.size())-1;view.input(evo::PadButtons::Cross);
        auto raw=plz::readSmall("pleazyng-playback.json",32768);
        assert(raw.find("SECRET_TOKEN")==std::string::npos && raw.find("private")==std::string::npos);
        plz::Json saved(cJSON_Parse(raw.c_str()),cJSON_Delete);
        assert(plz::prop(saved.get(),"dvBridgeShown")->valueint==24);
        assert(plz::prop(saved.get(),"dvBridgeFelShown")->valueint==17);
        assert(plz::prop(saved.get(),"dvBridgeMissedNextPts")->valueint==1);
        assert(plz::prop(saved.get(),"dvBridgeMaxLateUs")->valueint==55000);
        assert(plz::prop(saved.get(),"dvBridgeMaxEarlyUs")->valueint==6000);
        assert(plz::prop(saved.get(),"dvBridgeMinIntervalUs")->valueint==40000);
        assert(plz::prop(saved.get(),"dvBridgeMaxIntervalUs")->valueint==50000);
        assert(cJSON_IsFalse(plz::prop(saved.get(),"dvBridgeConsoleVsif")));
        assert(cJSON_IsFalse(plz::prop(saved.get(),"dvControllerBound")));
        assert(!std::strcmp(plz::prop(saved.get(),"dvDriverFirmwareStatus")->valuestring,"unknown"));
        assert(cJSON_IsFalse(plz::prop(saved.get(),"dvControllerReady")));
        assert(!std::strcmp(plz::prop(saved.get(),"dvControllerStatus")->valuestring,"no-transport"));
        assert(plz::prop(saved.get(),"dvControllerEdidBytes")->valueint==int(capture.size()));
        assert(plz::prop(saved.get(),"dvControllerVic")->valueint==0);
        assert(cJSON_IsTrue(plz::prop(saved.get(),"dvBridgeDirectRequested")));
        assert(cJSON_IsFalse(plz::prop(saved.get(),"dvBridgeRehearsal")));
        assert(std::string(plz::prop(saved.get(),"dvBridgeMarker")->valuestring)=="9007199254740995");
        auto sequence=plz::prop(saved.get(),"dvSequence");
        assert(cJSON_IsTrue(plz::prop(sequence,"simulation")) && cJSON_IsFalse(plz::prop(sequence,"dolbyVsifSubmitted")));
        auto example=cJSON_GetArrayItem(plz::prop(sequence,"samples"),0);
        assert(std::string(plz::prop(example,"compatibilityMarker")->valuestring)=="9007199254740995");
        auto foreground=plz::prop(saved.get(),"source");
        assert(plz::prop(foreground,"cadenceWindows")->valueint==360);
        assert(plz::prop(foreground,"minMilliFps")->valueint==24000);
        assert(plz::prop(foreground,"frames")->valueint==43201);
        assert(plz::prop(foreground,"sourceSpanUs")->valueint==1800000000);
        auto anvil=plz::prop(saved.get(),"anvil");
        assert(plz::prop(anvil,"quality")->valueint==4);
        assert(plz::prop(anvil,"graphWidth")->valueint==240 && plz::prop(anvil,"graphHeight")->valueint==144);
        assert(plz::prop(anvil,"skipped")->valueint==2);
        assert(plz::prop(anvil,"pixelRecovery")->valueint==2);
        assert(plz::prop(anvil,"pixelRecoveryLate")->valueint==1);
        assert(plz::prop(anvil,"late")->valueint==1);
        assert(plz::prop(anvil,"aborted")->valueint==1);
        assert(plz::prop(anvil,"gpuApplied")->valueint==1);
        assert(plz::prop(anvil,"cpuApplied")->valueint==1);
        assert(plz::prop(anvil,"unavailable")->valueint==4);
        assert(cJSON_IsArray(plz::prop(saved.get(),"panes")));
        assert(plz::prop(saved.get(),"gridOverlapMs")->valueint==0);
        assert(plz::prop(saved.get(),"dvCarrierPackets")->valueint==2);
        assert(plz::prop(saved.get(),"dvEdidLiveRead")->valueint==PLZ_EDID_READ);
        assert(plz::prop(saved.get(),"dvEdidLive")->valueint==int(plzdv::SinkStatus::Standard));
        assert(plz::prop(saved.get(),"dvTiledVerified")->valueint==1);
        assert(plz::prop(saved.get(),"dvReferenceVic")->valueint==93);
        assert(plz::prop(saved.get(),"dvReferenceRgbCrc32")->valuedouble==0xded7a860u);
        assert(!std::strcmp(plz::prop(saved.get(),"dvReferencePts")->valuestring,"9007199254740993"));
        assert(plz::prop(saved.get(),"dvCompatibilityFlip")->valueint==0);
        assert(plz::prop(saved.get(),"videoOutRetired")->valueint==16);
        assert(plz::prop(saved.get(),"videoOutLate")->valueint==2);
        auto link=plz::prop(saved.get(),"videoOutLink");
        assert(link && !plz::prop(link,"dolbyVsifSubmitted")->valueint);
        auto signals=plz::prop(saved.get(),"dvInfoFrames");
        assert(cJSON_GetArraySize(signals)==2);
        auto liveSignals=plz::prop(saved.get(),"dvLiveInfoFrames");
        assert(cJSON_GetArraySize(liveSignals)==2);
        auto liveFrame=cJSON_GetArrayItem(liveSignals,0);
        assert(cJSON_GetArraySize(plz::prop(liveFrame,"vendorIsland"))==32);
        assert(cJSON_GetArraySize(plz::prop(liveFrame,"aviIsland"))==32);
        auto frame=cJSON_GetArrayItem(signals,0);
        assert(cJSON_GetArraySize(plz::prop(frame,"vendor"))==31);
        assert(cJSON_GetArraySize(plz::prop(frame,"avi"))==17);
        assert(!plz::prop(saved.get(),"dvOfferGeneration"));
        auto prior=bridgeFixture;
        bridgeFixture.automatic=bridgeFixture.signalAccepted=bridgeFixture.onboard=true;
        bridgeFixture.generation=9007199254740997ULL;
        bridgeFixture.offerEdidBytes=256;
        bridgeFixture.firstAcceptedMarker=9007199254740993ULL;
        bridgeFixture.firstReplies=3;
        view.exportPlayback();
        auto stopped=plz::readSmall("pleazyng-playback.json",32768);
        plz::Json history(cJSON_Parse(stopped.c_str()),cJSON_Delete);
        assert(history && cJSON_IsFalse(plz::prop(history.get(),"dvControllerReady")));
        assert(!std::strcmp(plz::prop(history.get(),"dvOfferGeneration")->valuestring,"9007199254740997"));
        assert(!std::strcmp(plz::prop(history.get(),"dvFirstAcceptedMarker")->valuestring,"9007199254740993"));
        assert(plz::prop(history.get(),"dvOfferEdidBytes")->valueint==256);
        assert(plz::prop(history.get(),"dvFirstAcceptedReplies")->valueint==3);
        bridgeFixture=prior;
        std::remove("hdmi-edid.bin");
        liveEdidRead=PLZ_EDID_READ_FAILED;
        view.page.pos=0;displayMode=2;view.input(evo::PadButtons::Cross);
        assert(view.page.rows[0].detail=="SDR  /  HDR10 unavailable");
        assert(view.page.rows[1].detail=="HDR  /  3840 x 2160"); // SDR scanout, system HDR
        assert(view.page.rows[view.page.rows.size()-2].detail=="VideoOut could not read the connected display");
        view.back();assert(view.page.title=="Playback");displayMode=0;
        liveEdidRead=PLZ_EDID_UNAVAILABLE;
    }
    using namespace evo;
    plz::Hub h;
    auto click=[&](std::string name){
        auto& rows=h.page.rows;
        auto it=std::find_if(rows.begin(),rows.end(),[&](auto& row){return row.label==name;});
        if(it==rows.end()){
            std::fprintf(stderr,"controller test: row '%s' missing on '%s'; available:",name.c_str(),h.page.title.c_str());
            for(const auto& row:rows)std::fprintf(stderr," [%s]",row.label.c_str());
            std::fputc('\n',stderr);
        }
        assert(it!=rows.end());
        h.page.pos=int(it-rows.begin());h.input(PadButtons::Cross);
    };
    auto enter=[&](const char* value){
        assert(kb);kb(value,context);kb=nullptr;h.update();
    };
    h.home();click("Search");
    assert(!kb && h.page.route==plz::Route::Search);
    h.input(PadButtons::Cross);h.input(PadButtons::Right);h.input(PadButtons::Cross);
    assert(h.page.queryText=="AB");h.page.key=37;h.input(PadButtons::Cross);assert(h.page.queryText=="A");
    h.page.key=5;h.input(PadButtons::Right);assert(!h.page.keyboard);
    h.input(PadButtons::Circle);assert(h.page.keyboard && h.page.route==plz::Route::Search);
    h.input(PadButtons::Circle);assert(h.rail());
    for(const auto& language:plz::i18n::languages){
        h.appLanguage=language.code;
        h.customizeHome();h.page.pos=1;
        auto initial=h.homeOrder;
        h.input(PadButtons::Right);assert(h.homeOrder[1]==initial[0]);
        h.input(PadButtons::Left);assert(h.homeOrder==initial);h.back();
        h.savedPicks();assert(h.page.route==plz::Route::SavedPicks);h.back();
    }
    h.appLanguage="en";h.save();
    {
        h.home();h.show("Test results","");
        auto movie=std::make_shared<plz::TitleItem>();
        movie->provider="plex";movie->id="video:@first:42";movie->name="Plex";
        movie->movie=true;movie->title="Same title";movie->year=2026;movie->video=true;
        auto other=std::make_shared<plz::TitleItem>(*movie);
        other->provider="jellyfin";other->id="i:84";other->name="Jellyfin";other->resume=35;
        auto remake=std::make_shared<plz::TitleItem>(*other);
        remake->id="i:85";remake->year=1989;
        for(const auto& row:{movie,other,other,remake})h.add(row->title,"","",[]{},{},row);
        h.titleScreen(movie);click("Compare sources");
        assert(h.page.rows.size()==2 && h.page.rows[1].badge=="Resume 0:35");
        h.input(PadButtons::Down);h.input(PadButtons::Cross);
        assert(h.page.details && h.page.rows.front().label=="Resume" && !movie->resume);
        h.back();assert(h.page.title=="Test results");
    }
    h.home();click("Live TV");click("Record a live stream");
    assert(h.page.recordingPage && !h.recorder.active());
    h.recordAddress("http://host.invalid/unsafe.ts",15);
    assert(!h.recorder.active() && h.page.hint.find("HTTPS")!=std::string::npos);
    h.home();click("Games");click("Saved games");click("Add a Steam game");enter("1234");enter("Controller game");
    click("Controller game");click("Favorite");
    h.back();h.streaming(false);assert(h.page.rows.front().label=="Controller game");
    click("Controller game");click("Saved games");click("Show games");
    click("Controller game");click("Unfavorite");click("Show games");click("Show games");
    click("Search games");enter("cOnTroLLer");click("Controller game");click("Remove from library");
    assert(h.page.title=="Saved games" && h.page.hint.find("No matching games")!=std::string::npos);
    assert(plz::Hub::guideTime("2026-12-25T23:30:00.0000000+02:30")==plz::Hub::guideTime("2026-12-25T21:00:00Z"));
    assert(plz::Hub::guideTime("2026-02-29T12:00:00Z")==-1 && plz::Hub::guideTime("2024-02-29T12:00:00Z")>0);
    // Exercise the actual rail, provider references, server DVR defaults and
    // confirmation screens. Both server families must preserve proxy paths.
    for(bool emby:{false,true}){
        std::string name=emby?"Emby":"Jellyfin";
        std::string endpoint=emby?"https://emby.example.org/emby/LiveTv/":"https://jelly.example.org/media/LiveTv/";
        std::string provider=emby?"emby":"jellyfin";
        std::string base="evo://"+provider+"/";
        h.home();click("Live TV");click(name);click("Program guide");
        assert(url.find(endpoint+"Channels?")==0);
        reply(R"({"Items":[{"Id":"239","Name":"Nine","Number":"9"},{"Id":"42","Name":"World"},{"Id":"../x","Name":"Invalid"}]})");
        assert(url.find("ChannelIds=239,42")!=std::string::npos && url.find("MinEndDate=")!=std::string::npos);
        int64_t now=std::time(nullptr);
        auto channel=[&](std::string id,std::string ch,std::string name,int64_t start,int64_t end){
            return R"({"Id":")"+id+R"(","ChannelId":")"+ch+R"(","Name":")"+name+
                R"(","StartDate":")"+plz::Hub::guideDate(start)+R"(","EndDate":")"+plz::Hub::guideDate(end)+"\"}";
        };
        auto current=channel("20","239","Current",now-3600,now+1200);
        auto next=channel("21","239","Later",now+1200,now+2800);
        auto world=channel("22","42","Earth",now-1200,now+1900);
        reply("{\"TotalRecordCount\":4,\"Items\":["+next+","+current+"]}");
        assert(url.find("StartIndex=2")!=std::string::npos);
        reply("{\"TotalRecordCount\":4,\"Items\":["+world+","+current+"]}");
        auto grid=h.page.guide;
        assert(grid && grid->stations.size()==2 && grid->stations[0].shows.size()==2 && grid->col==0);
        h.input(PadButtons::Up);assert(grid->control==0);
        ProviderHostScreen::promoted.clear();
        h.input(PadButtons::Cross);assert(ProviderHostScreen::promoted==base+"tv:239" && grid->control<0);
        h.input(PadButtons::Up);h.input(PadButtons::Up);h.input(PadButtons::Right);
        assert(grid->control==4);h.input(PadButtons::Cross);
        assert(url.find("IsAiring=true")!=std::string::npos);reply(R"({"Items":[]})");h.back();
        assert(h.page.guide==grid && grid->control<0);
        h.input(PadButtons::Up);h.input(PadButtons::Up);
        for(int i=0;i<5;++i)h.input(PadButtons::Right);
        h.input(PadButtons::Cross);assert(kb);enter("Curr");click("Current");
        assert(h.page.guide==grid && grid->col==0);
        h.input(PadButtons::Up);h.input(PadButtons::Circle);assert(grid->control<0);
        h.input(PadButtons::Right);h.input(PadButtons::Cross);
        assert(h.page.title=="Later" && std::none_of(h.page.rows.begin(),h.page.rows.end(),[](auto& r){return r.label=="Watch channel";}));
        h.back();assert(h.page.guide==grid && grid->col==1);
        h.input(PadButtons::Down);assert(grid->row==1 && grid->col==0);
        h.input(PadButtons::Options);click("Search guide");enter("Curr");click("Current");
        assert(h.page.guide==grid && grid->row==0 && grid->col==0);
        h.input(PadButtons::Cross);click("Watch channel");assert(ProviderHostScreen::promoted==base+"tv:239");
        h.back();h.input(PadButtons::R1);assert(h.busy);
        h.back();reply("{}");assert(h.page.title==name+" Live TV");
        click("Channels");
        assert(url.find(endpoint+"Channels?UserId="+(emby?"user2":"user1"))==0);
        assert(header==(emby?"X-Emby-Token: test":"Authorization: MediaBrowser test"));
        reply(R"({"Items":[{"Id":"239","Number":"9","Name":"Nine","CurrentProgram":{"Name":"Climb","Id":"99"}}]})");
        click("9  Nine");click("Watch channel");
        assert(ProviderHostScreen::promoted==base+"tv:239");
        click("Add to Multiview");assert(h.panes.size()==1 && h.panes[0]==base+"tv:239" && h.paneStart(h.panes[0])<0);
        h.back();h.panes.clear();h.paneStarts.clear();h.paneTitles.clear();
        click("Channel schedule");
        assert(url.find(endpoint+"Programs?")==0 && url.find("ChannelIds=239")!=std::string::npos);
        auto guide=R"({"Items":[{"Id":"100","ChannelId":"239","Name":"Mountain","IsSeries":true},{"Id":"../x","ChannelId":"239","Name":"Broken"}]})";
        reply(guide);click("Mountain");click("Record program");
        assert(url==endpoint+"Timers/Defaults?ProgramId=100" && verb=="GET");
        reply(R"({"ProgramId":"101","Name":"Wrong program"})");
        assert(h.page.title=="Mountain" && !callback && h.page.hint.find("match")!=std::string::npos);
        auto defaults=R"({"ProgramId":"100","ChannelId":"239","StartDate":"2026-12-25T21:00:00Z","EndDate":"2026-12-25T22:00:00Z","PrePaddingSeconds":60})";
        click("Record program");reply(defaults);click("Cancel");assert(!callback);
        click("Record program");reply(defaults);click("Confirm");
        assert(url==endpoint+"Timers" && verb=="POST" && post==defaults);
        reply("",403);assert(h.page.hint.find("403")!=std::string::npos);
        click("Record series");reply(defaults);click("Start early");click("120 s");
        click("New episodes only");click("On");click("Confirm");
        assert(post.find("\"PrePaddingSeconds\":120")!=std::string::npos &&
               post.find("\"RecordNewOnly\":true")!=std::string::npos &&
               post.find("\"ChannelId\":\"239\"")!=std::string::npos);
        assert(verb=="POST" && url==endpoint+"SeriesTimers");
        reply("",204);assert(h.page.hint=="Series scheduled");
        for(bool series:{true,false}){
            click(series?"Series recordings":"Scheduled recordings");
            auto route=endpoint+(series?"SeriesTimers":"Timers");
            assert(url==route && verb=="GET");
            reply(R"({"Items":[{"Id":"T91","Name":"Mountain"},{"Id":"../bad","Name":"Hidden"}]})");
            assert(h.page.rows.size()==2);
            if(series){
                click("Mountain");click("Edit series");click("Keep episodes");click("5");click("Confirm");
                assert(verb=="POST" && url==route+"/T91" && post.find("\"KeepUpTo\":5")!=std::string::npos);
                reply("",403);assert(h.page.hint.find("403")!=std::string::npos);
            }
            click("Mountain");click("Cancel");assert(!callback);
            click("Mountain");click("Confirm");assert(url==route+"/T91" && verb=="DELETE" && post.empty());
            reply("",204);assert(h.page.title==name+" Live TV");
        }
        click("Recordings");reply(R"({"Items":[{"Id":"024","Name":"Summit","UserData":{"PlaybackPositionTicks":620000000}}]})");
        click("Summit");click("Resume");assert(ProviderHostScreen::promoted==base+"i:024" && ProviderHostScreen::at==62);
        h.back();h.back();click("Sports");assert(url.find("IsSports=true")!=std::string::npos);
        h.back();reply(guide);assert(h.page.title=="Live TV");
        h.back();assert(h.rail());
    }
    server.id="plex";server.name="Plex";server.caps=EVO_PROVIDER_CAP_SEARCH;
    static int issued=0,polls=0,cancelled=0,linked=0;
    server.is_configured=[](){return linked;};
    server.is_signed_in=server.is_configured;
    server.qc_start=[](evo_provider_qc_code_cb done,void* arg){
        ++issued;
        done(issued>1,issued==1?"Unable to request code":issued==2?"C0DE":"PLAY",arg);return 0;
    };
    server.qc_cancel=[](){++cancelled;};
    server.qc_poll=[](evo_provider_qc_cb done,void* arg){
        linked=++polls==2;done(linked,"",arg);return 0;
    };
    h.home();h.welcome();
    plztv::Panel setup;
    assert(h.panelView(setup) && setup.setup && setup.rows.front().badge=="plex" && setup.steps.size()==3);
    for(int i=0;i<setup.total;i++){
        assert(h.panelView(setup) && setup.key==i && i>=setup.first);
        float offset=0;
        for(int row=0;row<=i-setup.first;row++)offset+=setup.rows[row].description.empty()?67.2f:76.8f;
        assert(offset<=728.1f && setup.rows[i-setup.first].selected);
        h.input(PadButtons::Down);
    }
    assert(h.panelView(setup) && setup.policy && setup.key==setup.total-1);
    h.input(PadButtons::Left);
    for(int i=setup.total-1;i>1;--i)h.input(PadButtons::Up);
    h.input(PadButtons::Right);
    assert(h.panelView(setup) && setup.policy && setup.key==1);
    h.input(PadButtons::Left);assert(h.page.pos==1);
    click("Plex server by address");click("Server address");enter("https://user@library.example");
    assert(!callback && h.page.hint.find("HTTPS")!=std::string::npos);
    click("Server address");enter("https://library.example:32400/");
    click("Connect without a token");
    assert(url=="https://library.example:32400/?format=json" && header=="Accept: application/json");
    reply("{}",401);assert(pmsWrites==0);
    click("Enter access token");assert(secret);enter("server-key");
    assert(header=="X-Plex-Token: server-key" && url.find("server-key")==std::string::npos);
    reply(R"({"MediaContainer":{"machineIdentifier":"server-A"}})");
    assert(url=="https://library.example:32400/library/sections?format=json" && header=="X-Plex-Token: server-key");
    h.back();reply(R"({"MediaContainer":{"Directory":[]}})");
    assert(!pmsWrites && h.page.route==plz::Route::Setup);
    click("Plex server by address");click("Server address");enter("https://library.example:32400");
    click("Enter access token");enter("server-key");
    reply(R"({"MediaContainer":{"machineIdentifier":"server-A"}})");
    reply(R"({"MediaContainer":{"Directory":[]}})");assert(pmsWrites==1);
    // A callback from the previous code must not enter the replacement session.
    const auto initialStart=server.qc_start;
    static std::vector<std::pair<evo_provider_qc_code_cb,void*>> pendingLinks;
    server.qc_start=[](evo_provider_qc_code_cb cb,void* user){pendingLinks.emplace_back(cb,user);return 0;};
    h.home();click("Connectors");click("Plex");h.input(PadButtons::Circle);click("Plex");
    pendingLinks.front().first(1,"OLD1",pendingLinks.front().second);
    assert(h.pairing.waiting && h.pairing.code.empty());
    pendingLinks.back().first(1,"NEW1",pendingLinks.back().second);
    assert(!h.pairing.waiting && h.pairing.code=="NEW1");
    h.input(PadButtons::Circle);server.qc_start=initialStart;
    h.home();click("Connectors");click("Plex");assert(h.page.hint=="Unable to request code");
    plztv::LinkView link;
    assert(h.linkView(link) && link.mode==plztv::LinkView::Mode::Failed && !link.qr && link.newCode);
    h.input(PadButtons::Right);assert(h.linkView(link) && link.address);
    h.input(PadButtons::Left);
    h.input(PadButtons::Cross);h.render(nullptr,3840,2160);
    assert(h.linkView(link) && link.service=="Plex" && link.code=="C0DE" && link.seconds>90 && link.seconds<=93);
    assert(presentedCode=="C0DE" && pairingHint.find("plex.tv/link")!=std::string::npos);
    assert(link.plex && link.qr && !link.newCode);
    // Verify the exact modules sent to the UI, including the matching client,
    // code and encoded context. No test URL is sent to an external service.
    {
        uint8_t work[qrcodegen_BUFFER_LEN_FOR_VERSION(10)],expected[qrcodegen_BUFFER_LEN_FOR_VERSION(10)];
        assert(qrcodegen_encodeText("https://app.plex.tv/auth#?clientID=pleazyng-ps5-0123456789abcdef&code=C0DE"
                                     "&context%5Bdevice%5D%5Bproduct%5D=Pleazyng",work,expected,qrcodegen_Ecc_LOW,
                                     qrcodegen_VERSION_MIN,10,qrcodegen_Mask_AUTO,false));
        int n=link.qr->size;
        assert(n==qrcodegen_getSize(expected));
        std::vector<bool> modules(n*n);
        for(auto r:link.qr->runs)for(int x=r.x;x<r.x+r.length;x++)modules.at(r.y*n+x)=true;
        for(int y=0;y<n;y++)for(int x=0;x<n;x++)
            assert(modules[y*n+x]==qrcodegen_getModule(expected,x,y));
    }
    auto oldQr=link.qr;
    h.input(PadButtons::Left);assert(h.linkView(link) && link.newCode);
    h.input(PadButtons::Cross);h.render(nullptr,3840,2160);
    assert(presentedCode=="PLAY" && issued==3);
    assert(h.linkView(link) && link.qr && link.qr!=oldQr && !link.newCode);
    h.input(PadButtons::Triangle);assert(issued==4);
    h.input(PadButtons::Cross);assert(!h.pairing.provider && h.page.title=="Connectors");
    click("Plex");
    h.input(PadButtons::Circle);assert(!h.pairing.provider && h.page.title=="Connectors");
    assert(!h.linkView(link));
    click("Plex");h.pairing.expires={};h.pairing.waiting=true;
    assert(h.linkView(link) && link.code.empty() && !link.qr);h.update();
    assert(h.linkView(link) && link.mode==plztv::LinkView::Mode::Expired && !link.qr && link.newCode);
    h.input(PadButtons::Right);assert(h.linkView(link) && !link.newCode);
    h.input(PadButtons::Left);
    assert(!h.pairing.provider && h.page.hint.find("expired")!=std::string::npos);
    click("Request a new code");h.pairing.next={};h.update();
    assert(polls==1 && h.pairing.code=="PLAY");
    assert(h.linkView(link) && link.notice=="Waiting for approval");
    h.pairing.next={};h.update();
    assert(polls==2 && !h.pairing.provider && h.page.title=="Connectors" && cancelled>=3);
    assert(h.page.rows[0].badge=="Connected");h.home();
    {
        const auto old=server;
        h.connectionError(&server,"Cannot connect to plex.tv. Check network access.");
        assert(h.linkView(link) && link.seconds>0);
        h.input(PadButtons::Right);assert(h.linkView(link) && !link.seconds);
        h.connectionError(&server,"Cannot connect to plex.tv. Check network access.");
        h.page.plexRetry=plz::Hub::Pairing::Clock::now();h.update();
        assert(h.linkView(link) && link.code=="PLAY");
        h.input(PadButtons::Circle);
        server.id="jellyfin";server.name="Jellyfin";
        server.get_source=[]()->const char*{return "https://tower.local:8096/path?token=hidden";};
        server.qc_start=[](evo_provider_qc_code_cb cb,void* user){cb(1,"482913",user);return 0;};
        server.sign_in=[](const char*,const char*,evo_provider_auth_cb,void*){return -1;};
        h.startPairing(&server);
        assert(h.linkView(link) && link.quick && link.code=="482913" && !link.newCode);
        assert(link.server=="tower.local:8096");
        h.input(PadButtons::Right);assert(h.linkView(link) && link.newCode);
        h.input(PadButtons::Cross);assert(h.linkView(link) && !link.newCode);
        h.input(PadButtons::Circle);assert(!h.linkView(link));
        server=old;
    }
    server.qc_start=nullptr;server.qc_poll=nullptr;server.qc_cancel=nullptr;server.is_signed_in=nullptr;
    server.is_configured=[](){return 1;};
    server.id="jellyfin";server.name="Jellyfin";server.caps=EVO_PROVIDER_CAP_CATALOG;
    server.list_catalog=[](const char* parent,int page,evo_provider_items_cb done,void* arg){
        assert(!parent[0] && page==0);++sourceProbeCalls;
        if(sourceProbeReject)return -1;
        sourceProbeDone=done;sourceProbeArg=arg;return 0;
    };
    h.home();click("Connectors");click("Test configured sources");
    assert(h.page.title=="Test source connections" && h.page.rows.size()==2);
    click("Jellyfin");assert(h.page.title=="Testing connection" && sourceProbeCalls==1);
    h.input(PadButtons::Circle);assert(h.page.title=="Test source connections");
    answerSourceProbe(0,0);assert(h.page.title=="Test source connections");
    click("Jellyfin");answerSourceProbe(1,2);
    assert(h.page.title=="Connection test" && h.page.rows[0].badge=="Available");
    click("Try again");assert(h.page.title=="Testing connection" && sourceProbeCalls==3);
    answerSourceProbe(0,0);
    assert(h.page.rows[0].badge=="Unavailable" && h.page.rows[0].detail.find("secure connection")!=std::string::npos);
    sourceProbeReject=true;click("Try again");
    assert(h.page.title=="Connection test" && h.page.rows[0].badge=="Unavailable");
    sourceProbeReject=false;click("Back");assert(h.page.title=="Test source connections");
    h.back();assert(h.page.title=="Connectors");h.home();
    server.id="plex";server.name="Plex";server.caps=EVO_PROVIDER_CAP_SEARCH;
    server.list_catalog=nullptr;
    server.search=[](const char* q,int page,evo_provider_items_cb done,void* arg){
        assert(!page && std::string(q)=="series");searchDone=done;searchArg=arg;return 0;
    };
    uint32_t grey=0xff777777u, red=0xff0000ffu;
    assert(plztv::accent(&grey,1,1)==plztv::neutralAccent);
    assert((plztv::accent(&red,1,1)>>16)>230);
    plz::PartAccess access;
    const std::string directPath="https://media.example/library/parts/1/test.mp4";
    assert(!access.bind("jellyfin",directPath,"X-Plex-Token: a",2,evo_net_http_get_sync));
    assert(!access.bind("plex",directPath,"X-Plex-Token: a\r\nCookie: value",2,evo_net_http_get_sync));
    assert(!access.bind("plex","http://media.example/library/parts/1/file","X-Plex-Token: a",2,evo_net_http_get_sync));
    assert(!access.bind("plex",directPath,"X-Plex-Token: a",0,evo_net_http_get_sync));
    assert(!access.bind("plex",directPath+"?a=1","X-Plex-Token: a",2,evo_net_http_get_sync));
    dashboardChecks();ambientChecks();discoveryChecks();musicChecks();castTransferChecks();subscriptionChecks();videoTrackingChecks();trackerChecks();
    h.start();h.update();assert(h.visible && h.page.homeFeed && h.dashboard && !h.dashboard->view.rows.empty());
    h.home();assert(h.page.rows[h.page.pos].label=="Home");
    {
        plz::Hub drawer;drawer.home();
        drawer.activateTab(drawer.tabIndex("libraries"));
        assert(drawer.page.route==plz::Route::Libraries && drawer.page.sectionRoot);
        drawer.podcasts();assert(!drawer.page.sectionRoot);
        drawer.openDrawer();drawer.activateTab(drawer.drawerPosition(drawer.tabIndex("libraries")));
        assert(!drawer.overlay && drawer.page.route==plz::Route::Libraries);
        drawer.home();drawer.openDrawer();
        assert(drawer.shelfLinks.size()==6);
        const int files=int(drawer.destinations.rows.size());
        drawer.railCursor=drawer.drawerPosition(files);
        if(drawer.drawerRow(drawer.railCursor).label=="More")drawer.input(PadButtons::Cross);
        drawer.railCursor=drawer.drawerPosition(files);
        assert(drawer.drawerRow(drawer.railCursor).label=="Files");
        drawer.input(PadButtons::Cross);
        assert(!drawer.overlay && drawer.page.title=="Files");
        drawer.input(PadButtons::Cross);
        assert(drawer.page.downloadsDir.empty());
    }
    h.input(PadButtons::Up);assert(h.page.rows[h.page.pos].label=="Search");
    h.input(PadButtons::Up);assert(h.page.pos==0 && h.page.rows[0].label=="Profiles");
    click("Libraries");h.input(PadButtons::Down);
    auto at=h.page.pos;
    h.input(PadButtons::Square);assert(h.overlay);
    h.input(PadButtons::Down);h.input(PadButtons::Right);
    assert(!h.overlay && h.page.title=="Libraries" && h.page.pos==at);
    h.input(PadButtons::Square);h.input(PadButtons::R1);h.input(PadButtons::Cross);
    assert(!h.overlay && h.page.title=="Settings");
    assert(h.page.rows.size()==17 && h.page.rows.front().label=="Search" && h.page.rows[1].label=="Profiles" && h.page.rows.back().label=="About");
    plztv::Panel settingsView;
    assert(h.panelView(settingsView) && settingsView.settings && settingsView.sections.size()==17);
    assert(settingsView.rows.size()==3 && settingsView.rows[0].title=="Switch profile");
    const auto rootSerial=h.generation;
    const auto stackSize=h.history.size();
    for(int i=1;i<=16;i++){
        h.page.pos=i;
        assert(h.panelView(settingsView) && settingsView.sections[i].selected && !settingsView.rows.empty());
        assert(h.page.pos==i && h.page.route==plz::Route::Settings && h.history.size()==stackSize &&
               h.generation==rootSerial && !h.busy && !callback);
    }
    h.page.pos=1;
    h.input(PadButtons::Right);assert(h.page.route==plz::Route::Profiles);
    h.input(PadButtons::Left);assert(h.page.route==plz::Route::Settings && h.page.pos==1);
    h.input(PadButtons::Up);h.input(PadButtons::Cross);assert(kb);enter("Reduce mot");
    click("Reduce motion");
    assert(h.page.title=="Appearance" && h.page.rows[h.page.pos].label=="Reduce motion");
    assert(h.panelView(settingsView) && !settingsView.settings && settingsView.rows.at(h.page.pos-settingsView.first).toggle==0);
    h.input(PadButtons::Left);assert(h.page.route==plz::Route::Settings && h.page.rows[h.page.pos].label=="Appearance");
    click("Appearance");click("Poster size");click("Comfortable");
    assert(h.page.title=="Appearance" && h.appearance.density==5);
    click("Display Scale");click("110%");assert(h.appearance.display.percent==110);
    click("Display Scale");click("100%");
    click("Theme");h.input(PadButtons::Right);h.input(PadButtons::Cross);
    assert(h.appearance.display.theme==1 && h.page.title=="Appearance");
    click("Theme");h.input(PadButtons::Left);h.input(PadButtons::Cross);
    assert(h.appearance.display.theme==0);
    click("Theme");click("Ember");assert(h.page.title=="Pleazyng account");h.back();
    assert(h.page.themeGrid && h.appearance.display.theme==0);h.back();
    h.session="fixture";h.lifetimeOwned=true;
    click("Theme");click("Plum");assert(h.appearance.display.theme==7);
    click("Theme");click("Make your own");assert(h.page.editor);
    click("Background");h.input(PadButtons::Right);assert(h.page.editor->hsva[0]==221);
    click("Enter hex color");enter("#14110F");click("Save and use");
    assert(h.page.themeGrid && h.appearance.display.theme==9 && h.appearance.display.custom[0]==0xff14110f);
    click("System");h.clearAccount();assert(!h.themeAccess());
    click("Fit the picture to this screen");
    h.input(PadButtons::Cross);h.input(PadButtons::Right);h.input(PadButtons::Right);h.input(PadButtons::Cross);
    assert(h.appearance.display.inset[1]==4 && h.appearance.display.fit().scale<1);
    h.input(PadButtons::Down);h.input(PadButtons::Down);h.input(PadButtons::Cross);
    assert(h.appearance.display.fit().scale==1);h.input(PadButtons::Circle);
    click("Screensaver");click("Show artwork when idle");click("Start after");click("1 min");
    assert(h.appearance.display.saver && h.appearance.display.delay==1);
    h.input(PadButtons::Circle);assert(h.page.title=="Appearance");
    assert(h.appearance.clockFormat==plztv::ClockFormat::System);
    click("Clock format");click("System");
    assert(h.appearance.clockFormat==plztv::ClockFormat::System);
    click("Clock format");click("12-hour");
    assert(h.appearance.clockFormat==plztv::ClockFormat::TwelveHour);
    std::tm clockSample{};clockSample.tm_hour=13;clockSample.tm_min=5;
    assert(plztv::formatClock(clockSample,plztv::ClockFormat::TwelveHour)=="01:05 PM");
    assert(plztv::formatClock(clockSample,plztv::ClockFormat::TwentyFourHour)=="13:05");
    auto systemClock=plztv::formatClock(clockSample,plztv::ClockFormat::System);
    assert(systemClock=="01:05 PM" || systemClock=="13:05");
    click("Reduce motion");click("Reduce transparency");click("Show clock");click("Show watched indicators");
    click("Title logos");click("Quality badges on posters");click("Show unwatched count");
    {plz::Hub restored;restored.load();auto a=restored.appearance;
        assert(!a.logos && !a.quality && !a.counts);
        assert(a.density==5 && a.still && a.solid && !a.clock && !a.badges &&
               a.clockFormat==plztv::ClockFormat::TwelveHour);}
    click("Restore appearance");assert(h.appearance.density==3 && h.appearance.textSize==0 && !h.appearance.still &&
                                         h.appearance.clockFormat==plztv::ClockFormat::System);
    {plz::Hub restored;restored.load();assert(restored.appearance.clockFormat==plztv::ClockFormat::System);}
    {
        auto& prefs=evo::Application::getInstance().settings;
        auto before=prefs.portable;
        prefs.portable=R"({"schema":1,"audioLanguage":2,"audioPassthrough":false,"subtitleSize":1,"audioDelayMs":0,"autoSubtitles":true,"skipSegments":0,"autoPlayNext":true,"motionSmoothing":5})";
        h.back();click("Audio and subtitles");
        click("Night mode");assert(h.nightMode && nightEnabled && h.portableSettings().nightMode);
        click("Send sound untouched to the receiver");assert(h.page.hint=="Turn off Night mode first.");
        click("Night mode");assert(!h.nightMode && !nightEnabled);
        click("Send sound untouched to the receiver");click("Night mode");
        assert(!h.nightMode && h.page.hint=="Turn off audio passthrough first.");
        click("Send sound untouched to the receiver");
        click("Advanced");click("Preferred audio");click("French");
        assert(prefs.portable.find("\"audioLanguage\":4")!=std::string::npos);
        h.back();click("Subtitle languages, in order");click("Add language");click("French");
        click("Add language");click("Japanese");assert(appliedOrder=="frajpn");
        click("Japanese");click("Move up");assert(appliedOrder=="jpnfra" && h.portableSettings().subtitleOrder==appliedOrder);
        click("French");click("Remove");assert(appliedOrder=="jpn");
        assert(!h.changeSubtitleOrder("engeng") && appliedOrder=="jpn");
        click("Use player default");assert(appliedOrder.empty());
        click("Automatic subtitles");click("Automatic subtitles");click("Off");assert(prefs.portable.find("\"autoSubtitles\":false")!=std::string::npos);
        h.back();h.back();click("Advanced");click("Audio delay");click("-50 ms");assert(prefs.portable.find("\"audioDelayMs\":-50")!=std::string::npos);
        h.back();click("Subtitle style");click("Subtitle size");auto snapshot=prefs.portable;
        prefs.failNextImport=true;click("Large");
        assert(prefs.portable==snapshot && h.page.title=="Subtitle size");
        h.back();h.back();h.back();click("Playback");
        assert(h.page.rows.front().label=="When I press Play");
        click("When I press Play");click("Last choice");assert(h.videoPolicy.last && h.page.pos==0);
        click("Quality at home");click("1080p 10 Mbps");assert(h.videoPolicy.home==10000 && h.page.pos==1);
        click("Quality away from home");click("720p 2 Mbps");assert(h.videoPolicy.limit(true).kbps==2000 && h.page.pos==2);
        click("Quality away from home");click("Same as default quality");assert(h.videoPolicy.limit(true).kbps==10000);
        click("Quality at home");click("Original");click("When I press Play");click("Best available");
        click("Play the next episode by itself");assert(prefs.portable.find("\"autoPlayNext\":false")!=std::string::npos);
        click("Play the next episode by itself");assert(prefs.portable.find("\"autoPlayNext\":true")!=std::string::npos);
        click("Skip intros by itself");
        assert(plz::activeSteps.segment(true,0)==2 && plz::activeSteps.segment(false,0)==0);
        click("Skip intros by itself");
        assert(plz::activeSteps.segment(true,2)==1 && plz::activeSteps.segment(false,2)==2);
        click("Skip back");click("15 s");assert(plz::activeSteps.delta(false)==-15);
        h.input(PadButtons::Left);assert(plz::activeSteps.delta(false)==-10 && h.page.playbackPane);
        click("Skip forward");click("120 s");h.input(PadButtons::Right);assert(plz::activeSteps.delta(true)==120);
        h.input(PadButtons::Left);assert(plz::activeSteps.delta(true)==90 && h.page.playbackPane);
        assert(!h.setPlaybackSteps({33,10,1}) && plz::activeSteps.delta(true)==90);
        click("Skip forward");click("30 s");
        click("Video and HDR");
        click("Motion smoothing");click("ANVIL-S");assert(prefs.portable.find("\"motionSmoothing\":4")!=std::string::npos);
        click("Motion smoothing");click("ANVIL-Compact");assert(prefs.portable.find("\"motionSmoothing\":9")!=std::string::npos);
        click("Motion smoothing");click("ANVIL-M");h.back();click("Sound output");
        assert(h.page.settingsChild);h.back();click("Advanced");click("Playback behavior");click("Intros and credits");click("Ask");
        assert(prefs.portable.find("\"skipSegments\":1")!=std::string::npos);
        assert(h.steps.intro==-1 && plz::activeSteps.segment(true,2)==2);
        assert(prefs.portable.find("\"motionSmoothing\":5")!=std::string::npos);
        prefs.portable=before;h.save();h.back();h.back();
    }
    h.back();click("Language");assert(h.page.route==plz::Route::Locale);
    h.page.pos=1;h.input(PadButtons::Right);assert(h.appearance.textSize==1 && h.page.pos==1);
    h.input(PadButtons::Left);assert(h.appearance.textSize==0 && h.page.route==plz::Route::Locale);
    click("Text size");click("Large");assert(h.appearance.textSize==1 && h.page.pos==1);
    click("Text size");click("Default");assert(h.appearance.textSize==0);
    bool priorFocus=h.appearance.strongFocus;
    click("Stronger focus outline");assert(h.appearance.strongFocus!=priorFocus);
    click("Stronger focus outline");assert(h.appearance.strongFocus==priorFocus);
    click("Clock");click("System");assert(h.page.route==plz::Route::Locale);
    click("Advanced");click("Show clock");assert(!h.appearance.clock);
    click("Show clock");assert(h.appearance.clock);h.back();
    h.back();click("Live TV");assert(h.page.rows.size()==3);
    click("Channel order");click("Name A to Z");
    assert(h.tvChannelSort()=="&SortBy=SortName&SortOrder=Ascending");
    {plz::Hub restored;restored.load();assert(restored.tvChannelOrder==1);}
    click("Channel order");click("Server order");assert(h.tvChannelSort().empty());
    h.back();click("Remote and buttons");assert(h.page.rows.size()==2);click("Change what a button does");
    click("Search");click("Options");click("Cancel");assert(h.homeKeys=="0123");
    click("Options");click("Swap");assert(h.homeKeys=="1023");
    {plz::Hub restored;restored.start();restored.update();assert(restored.homeKeys=="1023");
        restored.openHome();assert(restored.mapHomeButtons(PadButtons::Options)==PadButtons::Triangle);
        restored.controller(PadButtons::Options,PadButtons::Options,0,1600);
        assert(restored.page.route==plz::Route::Search && restored.mapHomeButtons(PadButtons::Options)==PadButtons::Options);}
    click("Reset shortcuts");click("Reset");assert(h.homeKeys=="0123");
    h.back();h.back();click("Home and sidebar");click("Sidebar shortcuts");
    click("Music");click("Multiview");assert(h.foldedTabs.size()==2);
    {plz::Hub restored;restored.home();restored.openDrawer();assert(restored.foldedTabs.size()==2);
        for(auto id:{"music","multiview"})
            assert(restored.drawerRow(restored.drawerPosition(restored.tabIndex(id))).label=="More");
        assert(restored.drawerRow(restored.drawerCount()-1).label=="Settings");}
    click("Restore sidebar");assert(h.foldedTabs.empty());h.back();
    click("Startup section");click("Libraries");
    plz::Hub boot;boot.start();boot.update();
    assert(boot.visible && boot.page.title=="Libraries");
    click("Startup section");click("Home");
    h.home();assert(h.rail());h.input(PadButtons::R1);assert(h.page.rows[h.page.pos].label=="Settings");
    assert(h.page.rows.size()==std::size(pleazyng_tv_tabs));
    click("Settings");click("Appearance");click("Accessibility");
    assert(h.page.title=="Accessibility" && h.page.rows.size()==4);
    assert(h.appearance.textSize==0 && h.appearance.textScale()==1.f);
    click("Text size");click("Large");
    assert(h.page.title=="Accessibility" && h.appearance.textSize==1 && h.appearance.textScale()==1.2f);
    click("Text size");click("Larger");
    assert(h.page.title=="Accessibility" && h.appearance.textSize==2 && h.appearance.textScale()==1.4f);
    assert(plztv::focusOutlineWidthPixels(true)-plztv::focusOutlineWidthPixels(false)>3.19f);
    click("Reduce motion");click("Reduce transparency");click("Stronger focus outline");
    assert(h.appearance.still && h.appearance.solid && h.appearance.strongFocus);
    {plz::Hub restored;restored.load();assert(restored.appearance.still && restored.appearance.solid &&
                                              restored.appearance.strongFocus && restored.appearance.textSize==2 &&
                                              restored.appearance.textScale()==1.4f);}
    h.back();assert(h.page.title=="Appearance");h.back();assert(h.page.title=="Settings");
    click("Help");
    assert(h.page.title=="Help" && h.page.rows.front().label=="Test my connection");
    click("Test my connection");assert(!callback);h.back();
    click("Controls and shortcuts");
    assert(std::any_of(h.page.rows.begin(),h.page.rows.end(),[](const auto& row){return row.label=="Multiview";}));
    h.back();
    assert(std::any_of(h.page.rows.begin(),h.page.rows.end(),[](const auto& row){return row.label=="Activity log";}));
    assert(std::any_of(h.page.rows.begin(),h.page.rows.end(),[](const auto& row){return row.label=="Report a problem";}));
    {
        plz::Hub report;
        report.problemReport();
        assert(report.reportQrSize==400 && report.reportQr.size()==400u*400u);
        auto phone=std::find_if(report.page.rows.begin(),report.page.rows.end(),[](const auto& row){return row.label=="Phone report link";});
        assert(phone!=report.page.rows.end() && phone->detail.find("192.0.2.20:9780/report")!=std::string::npos);
        assert(std::any_of(report.page.rows.begin(),report.page.rows.end(),[](const auto& row){return row.label=="Previous run report" && row.badge=="Unavailable";}));
        localAddress.clear();report.problemReport();
        assert(report.reportQrSize==0 && report.reportQr.empty());
        phone=std::find_if(report.page.rows.begin(),report.page.rows.end(),[](const auto& row){return row.label=="Phone report link";});
        assert(phone!=report.page.rows.end() && phone->badge=="Offline");
        localAddress="192.0.2.20";
        report.problemReport();
        auto current=std::find_if(report.page.rows.begin(),report.page.rows.end(),[](const auto& row){return row.label=="Save current report";});
        assert(current!=report.page.rows.end());current->choose();
        assert(report.page.title=="Report not saved");
        report.saveProblemReport(0,&saveReportFixture);
        assert(report.page.title=="Problem report saved" && savedReportRun==0);
        assert(report.page.rows.front().detail=="/mnt/usb0/evo_report.txt");
        {
            std::ofstream previous("report-run.log");
            previous<<"INFO  log session start: previous fixture\nsoft close: parked\n";
        }
        assert(evo_prev_run_save("report-run.log","report-prev.log",4096)==EVO_PREV_RUN_CLOSED);
        report.problemReport();
        auto last=std::find_if(report.page.rows.begin(),report.page.rows.end(),[](const auto& row){return row.label=="Save previous run report";});
        assert(last!=report.page.rows.end());
        report.saveProblemReport(1,&saveReportFixture);
        assert(report.page.title=="Previous run report saved" && savedReportRun==1);
        assert(report.page.rows.front().detail=="/mnt/usb0/evo_report_last_run.txt");
        std::remove("report-run.log");std::remove("report-prev.log");
    }
    {
        std::ofstream log("evo.log",std::ios::binary);
        for(int i=0;i<100;i++){
            if(i==99)log<<"entry 99 https://media.example/item?token=stale-secret&view=1\n";
            else log<<"entry "<<i<<'\n';
        }
    }
    click("Activity log");
    assert(h.page.title=="Activity log" && h.page.rows.size()==96);
    assert(h.page.rows.front().label=="entry 4" && h.page.rows.back().label==
           "entry 99 https://media.example/item?token=***&view=1");
    std::remove("evo.log");
    h.back();assert(h.page.title=="Help");
    h.back();assert(h.page.title=="Settings");
    click("About");
    assert(h.page.title=="About Pleazyng" && h.page.rows[0].label=="Open-source licenses");
    assert(std::any_of(h.page.rows.begin(),h.page.rows.end(),[](const auto& row){return row.badge=="PS5" && row.detail=="PPSA98637";}));
    assert(std::any_of(h.page.rows.begin(),h.page.rows.end(),[](const auto& row){return row.label=="Playback diagnostics";}));
    assert(std::any_of(h.page.rows.begin(),h.page.rows.end(),[](const auto& row){return row.label=="Privacy policy";}));
    assert(std::any_of(h.page.rows.begin(),h.page.rows.end(),[](const auto& row){return row.label=="Open-source licenses";}));
    assert(std::any_of(h.page.rows.begin(),h.page.rows.end(),[](const auto& row){return row.label=="Project notices";}));
    click("Privacy policy");assert(h.page.title=="Privacy policy" && !h.page.rows.empty());
    h.back();assert(h.page.title=="About Pleazyng");
    {
        const std::string longLine(120,'x');
        std::ofstream notice("notice-fixture.txt",std::ios::binary);
        notice<<"# Privacy\n  First line\n"<<longLine<<"\n\n";
        notice.close();
        h.legalDocument("Fixture","notice-fixture.txt");
        assert(h.page.title=="Fixture" && h.page.rows.size()==4);
        assert(h.page.rows[0].label=="# Privacy" && h.page.rows[1].label=="First line");
        assert(h.page.rows[2].label==std::string(96,'x') && h.page.rows[3].label==std::string(24,'x'));
        std::remove("notice-fixture.txt");
        h.back();assert(h.page.title=="About Pleazyng");
    }
    h.back();assert(h.page.title=="Settings");h.home();
    click("Find your next");click("Saved picks");assert(h.picks.empty());h.back();h.back();
    {
        plz::Hub list;list.home();list.show("Series","");list.page.gallery=true;
        for(int i=0;i<50;i++)
            list.add(i==0?"#1":i>=31?"zebra":"Alpha","","",[]{},{},nullptr,"Folders",i==1?1998:0);
        for(int d=1;d<=5;d++){
            list.appearance.density=d;list.page.pos=0;list.syncGallery();
            auto& g=list.gallery;
            int cols=g.grid.columns;
            assert(cols>=6 && cols<=10 && int(g.cards.size())==2*cols);
            assert(g.grid.x+cols*g.grid.width+(cols-1)*g.grid.gap<=1818);
            assert(g.grid.headerBaseline()>=55 && g.grid.headerBaseline()+24<=g.grid.top && g.grid.top+g.grid.pitch+g.grid.height+36<900);
            const auto title=g.grid.captionBaseline(g.grid.top+g.grid.pitch+g.grid.height,true);
            const auto resting=g.grid.captionBaseline(g.grid.top+g.grid.pitch+g.grid.height,false);
            assert(std::abs(title-resting-g.grid.height*(plztv::focusScale-1))<.001f);
            assert(title+g.grid.titleLine+g.grid.yearLine-g.grid.yearSize<904);
            assert(g.letters=="#AZ");
            assert(!g.cards[0]->year && g.cards[1]->year==1998);
            list.input(PadButtons::R3);list.input(PadButtons::Up);list.input(PadButtons::Circle);
            assert(g.letter<0 && list.page.pos==0 && list.page.title=="Series");
            list.input(PadButtons::R3);list.input(PadButtons::Up);list.input(PadButtons::Cross);
            assert(list.page.pos==31 && g.focus==31 && g.letter<0);
            list.input(PadButtons::Up);assert(list.page.pos==31-cols);
            list.input(PadButtons::R1);assert(list.page.pos==31+cols);
        }
        list.page.browse=std::make_shared<plz::Browse>();
        const int columns=list.gallery.grid.columns;
        list.page.pos=columns-2;
        list.input(PadButtons::Right);
        assert(list.page.pos==columns-1 && list.gallery.letter<0);
        list.input(PadButtons::Right);
        assert(list.page.pos==columns-1 && list.gallery.letters.at(list.gallery.letter)=='A');
        list.input(PadButtons::Left);
        assert(list.page.pos==columns-1 && list.gallery.letter<0);
        list.page.pos=49;
        list.input(PadButtons::Right);
        assert(list.page.pos==49 && list.gallery.letters.at(list.gallery.letter)=='Z');
        list.input(PadButtons::Cross);
        assert(list.page.pos==31 && list.gallery.letter<0);
        list.page.pos=columns;
        list.input(PadButtons::Left);
        assert(list.overlay && list.page.pos==columns);
        list.input(PadButtons::Right);
        assert(!list.overlay && list.page.pos==columns);
    }
    auto candidate=std::make_shared<plz::TitleItem>();
    candidate->title="Remember me";candidate->id="video:0:512";candidate->provider="plex";candidate->name="Plex";
    candidate->art="https://library.example.org/poster?key=neverPersist";
    h.titleScreen(candidate);reply("bad image");click("Add to Watchlist");
    assert(h.watchlist.size()==1 && h.picks.empty());
    assert(!h.setBookmark({"evo://plex/video:0:512?key=private","Title"},true));
    click("Save for later");
    assert(h.picks.size()==1 && !h.validPick("evo://plex/video:0:512?key=private","Title"));
    assert(plz::readSmall("pleazyng-library.json",512*1024).find("neverPersist")==std::string::npos);
    {plz::Hub again;again.home();assert(again.picked("evo://plex/video:0:512"));}
    {plz::Hub again;again.home();assert(again.bookmarked("evo://plex/video:0:512"));}
    h.back();click("Watchlist");h.syncGallery();
    assert(h.page.gallery && h.gallery.cards.size()==1 && h.page.rows.front().cover==candidate->art);
    h.input(PadButtons::Options);click("Filter Watchlist");click("TV shows");
    assert(h.watchlistType==2 && h.page.rows.front().label!="Remember me");
    click("Filter Watchlist");click("All titles");click("Remember me");click("Remove from Watchlist");
    assert(h.watchlist.empty() && h.picks.size()==1 && h.page.title=="Watchlist");
    click("Undo removal");assert(h.watchlist.size()==1);
    h.controller(PadButtons::Cross,PadButtons::Cross,0,2100);
    h.controller(0,PadButtons::Cross,0,2650);
    assert(h.page.title=="Remove from Watchlist" && h.page.rows[0].label=="Cancel");
    click("Remove");assert(h.watchlist.empty());
    h.back();click("Saved picks");click("Remember me");click("Remove from picks");
    assert(h.picks.empty() && h.page.title=="Saved picks");h.back();
    click("Search");assert(h.page.route==plz::Route::Search);h.input(PadButtons::Triangle);enter("series");assert(h.busy && !h.rail());
    evo_provider_item_t item={};std::strcpy(item.id,"v:42");std::strcpy(item.title,"An episode");
    std::strcpy(item.facts,"2026");std::strcpy(item.cert,"PG");std::strcpy(item.overview,"One episode");
    std::strcpy(item.backdrop_url,"https://library.example.org/background");
    item.duration_sec=120;item.resume_pos_sec=30;item.plz_year=2026;
    server.item_action=[](const char *id,const char* name,evo_provider_done_cb done,void *arg){
        assert(std::string(id)=="v:42");actionName=name;flagResponse=done;flagArg=arg;return 0;
    };
    server.panel=[](const char *id,const char *kind,evo_provider_rows_cb done,void *arg){
        assert(std::string(id)=="v:42" && std::string(kind)=="details");
        evo_provider_row_t person{};std::strcpy(person.title,"Person");std::strcpy(person.group,"cast");
        done(1,&person,1,arg);return 0;
    };
    searchDone(1,&item,1,0,searchArg);
    h.update();assert(h.hasGallery() && h.gallery.cards.size()==1 && h.gallery.cards[0]->progress==.25f);
    assert(h.gallery.cards[0]->year==2026);
    h.controller(PadButtons::Cross,PadButtons::Cross,0,1000);
    h.controller(0,PadButtons::Cross,0,1550);
    assert(!h.page.details && h.page.rows[0].label=="Details");
    h.controller(0,0,PadButtons::Cross,1650);assert(!h.page.details);
    h.back();
    assert(url=="https://library.example.org/background");
    reply(plz::readSmall("poster.jpg",512<<10));
    assert(h.gallery.cards[0]->width==3840 && h.gallery.cards[0]->height==2160);
    assert(h.gallery.cards[0]->pixels.size()==3840*2160);
    h.input(PadButtons::Triangle);assert(!h.hasGallery());
    {plz::Hub restored;restored.load();assert(restored.catalogList);}
    h.input(PadButtons::Triangle);assert(h.hasGallery());
    click("An episode");
    assert(h.page.details && h.page.details->progress==.25f && h.page.details->summary[0]=="One episode");
    assert(h.page.rows.front().detail=="Continue from 0:30  ·  1:30 remaining");
    assert(plz::Hub::playbackClock(3662)=="1:01:02");
    assert(h.page.details->facts.find("PG")!=std::string::npos);
    reply(plz::readSmall("play.jpg",512<<10));assert(h.page.details->width==320);
    h.input(PadButtons::Right);assert(h.page.rows[h.page.pos].label=="Play");
    server.id="jellyfin";item.backdrop_url[0]=0;
    auto jelly=plz::Hub::toTitle(item,"jellyfin","Jellyfin");
    for(bool live:{false,true}){
        auto ended=std::make_shared<plz::TitleItem>(*jelly);
        ended->live=live;
        if(!live)ended->resume=ended->duration;
        h.titleScreen(ended);
        assert(h.page.rows.front().label=="Play" && h.page.details->progress<0);
        h.back();
    }
    h.titleScreen(jelly);
    click("Add favorite");assert(actionName=="fav");flagResponse(1,nullptr,flagArg);
    assert(h.page.rows[h.page.pos].label=="Remove favorite");
    h.back();server.id="plex";std::strcpy(item.backdrop_url,"https://library.example.org/background");
    click("Mark watched");assert(actionName=="played");flagResponse(0,nullptr,flagArg);
    assert(h.page.rows[h.page.pos].label=="Mark watched");
    click("Details and cast");assert(h.page.rows.front().label=="Person");h.back();
    click("Mark watched");h.back();flagResponse(1,nullptr,flagArg);assert(h.page.title=="Search");
    click("An episode");reply("bad image");assert(h.page.details->pixels.empty());
    click("Add to Multiview");
    assert(h.panes.size()==1 && h.panes.front()=="evo://plex/v:42");h.panes.clear();
    h.home();click("Search");assert(h.page.route==plz::Route::Search);h.input(PadButtons::Triangle);enter("series");
    std::vector<evo_provider_item_t> results(19,item);
    searchDone(1,results.data(),int(results.size()),0,searchArg);
    h.update();assert(h.gallery.cards.size()==16 && callback);
    std::weak_ptr<plztv::Poster> stale=h.gallery.cards[0];
    h.input(PadButtons::Right);h.input(PadButtons::Down);assert(h.page.pos==9);
    h.input(PadButtons::Down);h.syncGallery();assert(h.gallery.first==16 && h.gallery.focus==17 && stale.expired());
    reply(plz::readSmall("play.jpg",512<<10));assert(h.gallery.cards[0]->pixels.empty() && !*h.pendingPosters);
    h.input(PadButtons::Cross);reply("bad image");h.input(PadButtons::Circle);assert(h.page.pos==17);
    h.input(PadButtons::L1);assert(h.page.pos==1);h.input(PadButtons::R1);assert(h.page.pos==17);
    h.input(PadButtons::Right);h.input(PadButtons::Right);assert(h.page.pos==18 && h.gallery.letter<0);
    // Local books and provider results share one page. Keep the same
    // title selected across sorts, even if names collide across sources.
    h.home();h.runSearch("  series ");assert(h.busy);
    evo_provider_item_t catalog[4]{};
    for(int i=0;i<4;i++){
        std::snprintf(catalog[i].id,sizeof catalog[i].id,"video:0:%d",100+i);
        catalog[i].duration_sec=300+10*i;
    }
    std::strcpy(catalog[0].title,"A series");catalog[0].played=1;
    {
        plz::Row row{};
        row.item=plz::Hub::toTitle(catalog[0],"plex","test");
        assert(row.watched());
        row.item->resume=1;
        assert(!row.watched());
        row.item->resume=0;row.item->live=true;
        assert(!row.watched());
    }
    std::strcpy(catalog[1].title,"Series 10");catalog[1].favorite=1;catalog[1].kind=EVO_MEDIA_AUDIO;
    std::strcpy(catalog[2].title,"Series");catalog[2].detail=2;catalog[2].is_folder=1;
    std::strcpy(catalog[3].title,"Series 2");catalog[3].detail=1;catalog[3].resume_pos_sec=5;
    searchDone(1,catalog,4,0,searchArg);
    assert(h.page.rows.size()==4 && h.page.rows[0].label=="Series" && h.recentQueries.size()==1);
    h.input(PadButtons::Options);click("Title A–Z");
    assert(h.page.pos==1 && h.page.rows[2].label=="Series 2" && h.page.rows[3].label=="Series 10");
    h.input(PadButtons::Options);click("In progress");
    assert(h.page.rows.size()==1 && h.page.rows[0].label=="Series 2");
    h.input(PadButtons::Options);click("Audio");
    assert(h.page.rows.empty());h.input(PadButtons::Options);click("Reset filters");
    assert(h.page.rows.size()==4 && h.hasGallery());
    h.input(PadButtons::R2);assert(h.page.rows.size()==1 && h.page.rows[0].label=="A series");
    h.syncGallery();assert(h.gallery.kinds.size()==5 && h.gallery.currentKind=="Videos");
    h.input(PadButtons::L2);assert(h.page.rows.size()==4);
    h.input(PadButtons::Options);click("Favorites");click("Series 10");h.back();
    assert(h.page.rows.size()==1 && h.page.rows[0].item->favorite);
    h.input(PadButtons::Options);click("Reset filters");
    h.input(PadButtons::Options);click("Find in results");enter("10");
    assert(h.page.rows.size()==1 && h.page.rows[0].label=="Series 10");
    h.input(PadButtons::Options);click("Recent searches");h.input(PadButtons::Options);
    assert(h.recentQueries.empty());h.back();
    server.caps=0;
    mkdir("Books",0700);
    std::ofstream("Books/Offline Tale.txt")<<"Chapter one";
    h.input(PadButtons::TouchPad);assert(h.page.route==plz::Route::Search);h.page.queryText="Offline Tale";h.input(PadButtons::Options);
    assert(h.page.splitSearch && !h.page.keyboard);
    plztv::Panel resultsPanel;assert(h.panelView(resultsPanel) && resultsPanel.search);
    h.input(PadButtons::Left);assert(h.page.keyboard);h.page.key=5;
    h.input(PadButtons::Right);assert(!h.page.keyboard);
    assert(h.page.rows.size()==1 && h.page.rows.front().kind=="Reading");
    click("Offline Tale.txt");assert(h.reading);h.back();
    h.save();assert(plz::readSmall("pleazyng-library.json",512*1024).find("recentQueries")==std::string::npos);
    server.caps=EVO_PROVIDER_CAP_SEARCH;
    {
        // Do not update duplicates or non-video rows. Retry only rejected
        // writes. Canceling a pending write must stop the next dispatch.
        auto originalAction=server.item_action;
        auto originalSearch=server.search;
        static std::vector<std::string> writes;
        server.item_action=[](const char* id,const char* op,evo_provider_done_cb done,void* arg){
            writes.emplace_back(std::string(op)+":"+id);
            flagResponse=done;flagArg=arg;return 0;
        };
        server.search=[](const char* q,int n,evo_provider_items_cb done,void* arg){
            assert(std::string(q)=="series" && (n==0 || n==1));searchDone=done;searchArg=arg;return 0;
        };
        {
            plz::Hub queue;queue.home();
            queue.downloads.active=true;queue.downloads.remaining=1;
            plz::Episode pending{"A private feed episode","https://example.invalid/feed?token=test-only","","",0};
            queue.downloads.pending.push_back({"private folder key",0,{},pending});
            queue.downloadQueue();assert(queue.page.rows.back().label==pending.title);
            for(auto& row:queue.page.rows){
                auto text=row.label+row.detail+row.badge;
                assert(text.find("token=")==std::string::npos && text.find("private folder key")==std::string::npos);
            }
            queue.page.pos=1;queue.input(PadButtons::Cross);
            assert(!queue.downloads.active && queue.downloads.pending.empty());
        }
        h.home();h.runSearch("series");
        evo_provider_item_t batch[6]{};
        for(int i=0;i<6;++i){
            std::snprintf(batch[i].id,sizeof batch[i].id,"v:%d",i);
            std::snprintf(batch[i].title,sizeof batch[i].title,"Series %d",i);
            batch[i].kind=EVO_MEDIA_VIDEO;batch[i].resume_pos_sec=60;
        }
        batch[3]=batch[0];batch[4].kind=EVO_MEDIA_AUDIO;batch[5].is_live=1;
        searchDone(1,batch,6,1,searchArg);
        h.input(PadButtons::Options);click("Select titles");assert(h.page.rows.size()==6);
        click("Select all");click("Mark watched");click("Cancel");assert(writes.empty());
        click("Mark watched");click("Apply to selected");assert(h.busy && writes.size()==1);
        for(int i=0;i<3;++i){
            assert(writes.back()=="played:v:"+std::to_string(i));
            flagResponse(i!=1,nullptr,flagArg);h.update();
        }
        assert(!h.busy && h.page.title=="Select titles" && h.page.rows[1].badge=="1");
        click("Mark watched");click("Apply to selected");
        assert(writes.size()==4 && writes.back()=="played:v:1");flagResponse(1,nullptr,flagArg);h.update();
        assert(!h.busy && h.page.browse && h.page.rows[3].watched() && h.page.rows[0].item->resume==0);
        h.input(PadButtons::Options);click("Select titles");click("Select all");click("Mark unwatched");
        click("Apply to selected");assert(writes.size()==5);
        h.input(PadButtons::Circle);flagResponse(1,nullptr,flagArg);h.update();h.update();
        assert(!h.busy && writes.size()==5);h.back();
        h.input(PadButtons::Options);click("Title Z–A");
        click("More from Plex");assert(h.busy);searchDone(0,nullptr,0,0,searchArg);
        assert(h.page.browse->number==1 && h.page.browse->sort==2 && h.page.rows.size()==1);
        click("Retry");searchDone(1,batch,2,0,searchArg);
        assert(h.page.browse->number==1 && h.page.rows[0].label=="Series 1");
        h.input(PadButtons::Circle);assert(h.page.browse && h.page.browse->number==0);
        server.item_action=originalAction;server.search=originalSearch;
        plz::Browse season;
        season.provider="plex";season.parent="show:@first:abc";
        for(int i=25;i>=0;--i){
            auto ep=std::make_shared<plz::TitleItem>();ep->provider="plex";ep->series="Series";
            ep->id="video:@first:"+std::to_string(i);ep->title="Episode "+std::to_string(i);
            ep->season=std::min(24,i);ep->episode=i==25?7:1;
            plz::Row row{};row.item=ep;season.original.push_back(row);
        }
        auto groups=plz::Hub::episodeGroups(season);
        assert(groups.size()==25 && groups[24][0]->episode==1);
        h.seasonBrowser(groups,groups[24][1]);
        assert(h.page.rows.front().label=="Specials" && h.page.pos==24);
        h.input(PadButtons::Cross);assert(h.page.pos==1 && h.page.rows[1].label=="Episode 25");
        h.input(PadButtons::Cross);assert(h.page.details && h.page.title=="Episode 25");
        h.back();assert(h.page.pos==1);h.back();assert(h.page.pos==24);h.back();
        season.original.front().item->series="Different series";
        assert(plz::Hub::episodeGroups(season).empty());
    }
    h.home();click("Search");h.page.queryText="series";h.input(PadButtons::Options);
    searchDone(0,nullptr,0,0,searchArg);assert(h.page.splitSearch && h.page.browse->errors);
    h.input(PadButtons::Options);click("Retry");assert(h.busy);
    searchDone(1,&item,1,0,searchArg);assert(h.page.splitSearch && !h.page.browse->errors);
    h.input(PadButtons::Right);assert(!h.page.splitSearch);
    h.home();click("Search");assert(h.page.route==plz::Route::Search);h.input(PadButtons::Triangle);enter("series");h.back();searchDone(1,&item,1,0,searchArg);assert(h.page.route==plz::Route::Search);h.back();assert(h.rail());
    h.home();click("Profiles");click("Pleazyng account");click("Google Play");enter("tester");assert(kb && secret);
    enter("sample-password-for-test");
    assert(h.busy && url=="https://billing.pleazyng.app/account/v1/login?store=play");
    assert(post.find("sample-password-for-test")!=std::string::npos);
    std::string token(64,'a');
    reply("{\"handle\":\"tester\",\"token\":\""+token+"\"}");
    assert(header=="Authorization: Bearer "+token && url.find("/state?store=play")!=std::string::npos);
    reply("{\"owned\":true}");
    assert(h.page.hint.find("Lifetime")!=std::string::npos);
    click("Pair a gift");assert(url.find("/gift-pair?store=play")!=std::string::npos);
    reply(R"({"pair":"play.1234567890abcdef1234567890abcdef"})");
    assert(h.sensitive);click("Done");assert(!h.sensitive);
    click("Change password");assert(kb && secret);
    enter("sample-password-for-test");assert(kb && secret);enter("new-sample-password");assert(kb && secret);
    enter("different-password");assert(!callback);
    click("Change password");enter("sample-password-for-test");enter("new-sample-password");enter("new-sample-password");
    assert(url.find("/password?store=play")!=std::string::npos && header=="Authorization: Bearer "+token);
    assert(post.find("currentPassword")!=std::string::npos);
    std::string newToken(64,'c');
    auto msg="{\"handle\":\"tester\",\"token\":\""+newToken+"\",\"recoveryCode\":\"plr1-"+token+"\"}";
    reply(msg);assert(h.sensitive && h.session==newToken);click("Done");
    click("Replace recovery code");click("Confirm");enter("new-sample-password");
    assert(header=="Authorization: Bearer "+newToken);
    reply("{\"recoveryCode\":\"plr1-"+newToken+"\"}");assert(h.sensitive);click("Done");
    click("Sign out other devices");click("Confirm");enter("new-sample-password");
    assert(post.find("\"all\":false")!=std::string::npos);reply("{}");assert(h.session==newToken);
    click("Sign out everywhere");click("Confirm");enter("new-sample-password");
    assert(post.find("\"all\":true")!=std::string::npos);reply("{}");assert(h.session.empty());
    click("Recover account");click("Google Play");enter("tester");enter("wrong");assert(!callback);
    click("Recover account");click("Google Play");enter("tester");enter(("plr1-"+newToken).c_str());enter("last-sample-password");enter("last-sample-password");
    assert(url.find("/recover?store=play")!=std::string::npos && header.empty());
    reply(msg);click("Done");
    click("Delete account");click("Confirm");enter("somebody-else");assert(!callback);
    click("Delete account");click("Confirm");enter("tester");
    assert(url.find("/delete?store=play")!=std::string::npos);
    reply("{}");assert(h.session.empty() && h.login.empty());
    h.back();
    h.home();click("Profiles");click("Pleazyng account");click("Google Play");enter("tester");enter("sample-password-for-test");
    reply("{\"handle\":\"tester\",\"token\":\""+token+"\"}");reply("{}");
    click("Sign out");assert(h.session.empty());reply("{}");h.back();
    h.home();click("Profiles");click("Pleazyng account");click("Create account");click("Apple App Store");
    enter("reader");enter("test-new-password");enter("test-new-password");
    assert(url.find("register?store=apple")!=std::string::npos);
    reply("{\"handle\":\"reader\",\"token\":\""+token+"\",\"recoveryCode\":\"plr1-"+token+"\"}");
    assert(h.sensitive);click("Done");assert(!h.sensitive);
    click("Sign out other devices");click("Cancel");assert(!callback);
    click("Delete account");click("Confirm");enter("someone-else");assert(!callback);
    click("Check lifetime access");reply("{}",401);assert(h.session.empty());h.back();
    h.home();click("Multiview");assert(h.pin("evo://plex/v:42","Example"));
    assert(!h.pin("evo://plex/v:42","Duplicate"));
    assert(!h.pin("evo://../file","Invalid"));
    h.addPane("https://example.org/second");click("Start Multiview");
    assert(h.busy && resolved);h.back();
    resolved(0,nullptr,0,pending);assert(!h.busy && h.page.title=="PLEAZYNG");
    click("Multiview");click("Start Multiview");
    evo_stream_choice_t unsafe{};std::strcpy(unsafe.url,"https://example.org/video");
    std::strcpy(unsafe.headers,"Authorization: Bearer test");
    resolved(1,&unsafe,1,pending);assert(!h.busy && !h.mosaic.active);h.back();
    click("Requests");click("Set server");enter("http://bad");assert(!kb && !callback);
    click("Set server");enter("https://example.org/base/");assert(kb && secret);
    enter("example-secret");assert(header=="X-Api-Key: example-secret");reply(R"({"id":1,"permissions":32})");
    click("Requests");click("TV shows");
    assert(url.find("take=20&skip=0&requestedBy=1&mediaType=tv")!=std::string::npos);
    const std::string own=R"({"id":999,"type":"tv","status":1,"is4k":true,"requestedBy":{"id":1},"media":{"tmdbId":51,"status":5,"status4k":2}})";
    reply("{\"pageInfo\":{\"pages\":2},\"results\":["+own+
        R"(,{"id":1000,"type":"tv","requestedBy":{"id":2},"media":{"tmdbId":4,"name":"Private"}},
            {"id":1001,"type":"movie","requestedBy":{"id":1},"media":{"tmdbId":3}},
            {"id":1002,"type":"tv","status":2,"requestedBy":{"id":1},"media":{"tmdbId":12,"name":"Other","status":4}}]})");
    assert(url=="https://example.org/base/api/v1/tv/51" && !h.busy);
    reply(R"({"name":"A show","overview":"Description","posterPath":"/poster.jpg"})");
    assert(h.page.rows.size()==2 && h.page.rows[0].label=="A show" && h.page.rows[0].badge=="Pending");
    assert(h.page.rows[1].badge=="Partially available" && !h.page.rows[0].cover.empty());
    h.input(PadButtons::Options);click("4K");assert(h.page.rows.size()==1);
    h.input(PadButtons::Options);click("Next page");assert(url.find("skip=20")!=std::string::npos);
    reply(R"({"results":[]})");click("Request options");click("Previous page");
    reply("{\"results\":["+own+"]}");assert(!callback && h.page.rows[0].label=="A show");
    click("A show");click("Withdraw request");assert(h.page.rows.front().label=="Cancel");
    click("Withdraw");assert(verb=="GET" && url=="https://example.org/base/api/v1/request/999");
    reply(R"({"id":999,"type":"tv","status":1,"is4k":true,"requestedBy":{"id":2},"media":{"tmdbId":51}})");
    assert(!callback && h.page.hint.find("changed")!=std::string::npos);
    click("Withdraw");reply(own);assert(verb=="DELETE" && url=="https://example.org/base/api/v1/request/999");
    reply("",204);assert(!callback && h.page.hint=="Request withdrawn");h.back();
    click("Audiobooks");assert(url.find("request/status?")!=std::string::npos && url.find("&bookFormat=audiobook")!=std::string::npos);
    reply(R"({"results":[{"request":{"id":3,"type":"book","bookFormat":"both","status":2,"requestedBy":{"id":1},"media":{"status":5,"externalServiceId":"book","identifiers":[{"provider":"openlibrary","value":"OL1W"}]}}}]})");
    assert(url=="https://example.org/base/api/v1/book/OL1W");
    reply("{}",503);assert(h.page.rows.size()==1 && h.page.rows[0].badge!="Available");h.back();
    click("Find ebooks");enter("Library");assert(url.find("type=book&format=ebook")!=std::string::npos);
    reply(R"({"results":[{"id":"OL12W","mediaType":"book","title":"The library"}]})");
    click("The library");click("Request ebook");click("Send request");
    assert(post==R"({"mediaType":"book","mediaId":"OL12W","format":"ebook"})");
    reply("{}",201);h.back();h.back();
    click("Search");enter("a & b");assert(url.find("a%20%26%20b")!=std::string::npos);
    reply(R"({"results":[{"id":51,"mediaType":"tv","name":"Sample show","mediaInfo":{"status":4}}]})");
    const std::string partial=R"({"id":51,"seasons":[{"seasonNumber":0,"episodeCount":1},{"seasonNumber":1,"episodeCount":10},{"seasonNumber":2,"episodeCount":12},{"seasonNumber":3,"episodeCount":2},{"seasonNumber":4,"episodeCount":0}],"mediaInfo":{"status":4,"seasons":[{"seasonNumber":1,"status":5},{"seasonNumber":2,"status":2}],"requests":[{"status":4,"seasons":[{"seasonNumber":2}]},{"status":1,"seasons":[{"seasonNumber":3}]}]}})";
    click("Sample show");assert(url=="https://example.org/base/api/v1/tv/51" && post.empty());
    reply(partial);assert(h.page.rows.size()==3 && h.page.rows.back().label=="Season 2");
    click("Cancel");assert(!callback);
    click("Sample show");reply(partial);click("Review selected seasons");assert(!callback);
    click("Season 2");click("Review selected seasons");assert(!callback);
    click("Send request");assert(h.busy);
    assert(url=="https://example.org/base/api/v1/request" && post==R"({"mediaType":"tv","mediaId":51,"seasons":[2]})");
    reply("{}",201);
    h.requestPermissions=0;click("Sample show");assert(!callback);
    h.requestPermissions=2;click("Sample show");click("4K");reply(R"({"series4kEnabled":true})");
    reply(partial);click("Season 1");click("Request server");
    reply(R"([{"id":1,"name":"Standard server","is4k":false},{"id":2,"name":"TV UHD","is4k":true}])");
    assert(h.page.rows.size()==2);click("TV UHD");click("Review selected seasons");click("Send request");
    assert(post==R"({"mediaType":"tv","mediaId":51,"seasons":[1],"is4k":true,"serverId":2})");
    reply("{}",201);h.back();h.back();click("Trending");h.back();reply("{}");
    assert(!h.busy && h.page.title=="PLEAZYNG");
    click("Libraries");click("Remote libraries");click("OPDS");enter("https://library.example.org/feed/");
    assert(h.relative("https://books.test/a","//example.org/key").empty());
    reply(R"(<feed><entry><title>Local</title><link rel="http://opds-spec.org/acquisition" href="local.txt" type="text/plain"/></entry><entry><title>Other</title><link rel="http://opds-spec.org/acquisition" href="https://example.org/key.txt"/></entry></feed>)");
    assert(h.page.rows.size()==1);click("Local");assert(url=="https://library.example.org/feed/local.txt");
    reply("example book");assert(h.reading && h.text.front()=="example book");
    h.input(PadButtons::Square);assert(h.markIndex()==0);
    {plz::Hub restored;restored.load();assert(restored.bookmarks.size()==1);}
    h.input(PadButtons::Options);assert(h.toolsOpen);
    click("Find in book");enter("EXAMPLE");h.update();
    assert(h.page.rows.size()==2 && h.hits==1);click("example book");
    assert(!h.toolsOpen && h.reading && h.page.title=="OPDS");
    h.input(PadButtons::Options);click("Remove bookmark");assert(h.bookmarks.empty());
    click("Go to chapter");enter("2");assert(h.toolsOpen);
    click("Go to chapter");enter("1");assert(!h.toolsOpen);
    h.back();
    assert(h.opdsExt("item/127","application/pdf")=="pdf");
    h.acquire("https://library.example.org/feed/item/127","Magazine","pdf");
    std::ifstream sample("pages.pdf",std::ios::binary);
    reply(std::string(std::istreambuf_iterator<char>(sample),{}));
    auto pageReady=[&]{
        for(int i=0;i<30000 && h.busy;i++){h.update();std::this_thread::sleep_for(std::chrono::milliseconds(1));}
        assert(h.reading && !h.busy && h.parts.size()==2 && !h.picture.empty());
    };
    pageReady();assert(h.part==0);
    h.input(PadButtons::Right);pageReady();assert(h.part==1);
    h.input(PadButtons::Triangle);assert(h.zoom==1);
    h.input(PadButtons::Square);assert(h.markIndex()==0);
    auto pdfPath=h.book.path;
    h.input(PadButtons::Circle);assert(!h.reading && !h.pdf.doc);
    h.readBook(pdfPath,"Magazine");pageReady();assert(h.part==1 && h.markIndex()==0);
    h.input(PadButtons::Square);h.input(PadButtons::L1);h.input(PadButtons::Circle);
    assert(!h.reading && !h.busy && h.positions[pdfPath].first==1);
    h.back();
    click("Jellyfin books");assert(header=="Authorization: MediaBrowser test");
    assert(url.find("/media/Items?UserId=user1")!=std::string::npos);
    reply(R"({"Items":[{"Id":"item1","Name":"Comic","Container":"cbr","MediaSources":[{"Size":25}]}]})");
    click("Comic");assert(url=="https://jelly.example.org/media/Items/item1/Download");reply("short");
    h.back();click("BookOrbit");enter("https://books.example.org");enter("tester");assert(kb && secret);enter("orbit-pass");
    assert(url=="https://books.example.org/api/v1/auth/login" && header.empty());
    reply(R"({"accessToken":"orbit-token"})");assert(url.find("/api/v1/books/query")!=std::string::npos);
    assert(header=="Authorization: Bearer orbit-token");
    reply(R"({"items":[{"id":1,"title":"Novel"}],"total":1})");click("Novel");
    reply(R"({"files":[{"id":8,"format":"mp3","role":"primary","filename":"Listen.mp3","sizeBytes":3}]})");
    click("Listen.mp3");assert(url.find("/audiobooks/1/manifest")!=std::string::npos);
    reply(R"({"assets":[{"fileId":8,"assetId":"aud_00000000-0000-0000-0000-000000000000"}]})");
    assert(url.find("/assets/aud_")!=std::string::npos);reply("mp3");
    h.back();h.back();click("OPDS with token");enter("https://catalog.example.org/");enter("catalog-token");
    reply(R"({"navigation":[{"title":"Bad","href":"https://evil.example.org/"}],"publications":[{"metadata":{"title":"Novel"},"links":[{"href":"/acquire","type":"text/plain","rel":["http://opds-spec.org/acquisition/open-access"]}]}]})");
    assert(h.page.rows.size()==1);click("Novel");assert(url=="https://catalog.example.org/acquire");
    reply("OPDS 2 reading");assert(h.reading && h.text.front()=="OPDS 2 reading");h.back();h.back();
    click("Komga");enter("https://komga.example.org");enter("reader-key");assert(header=="X-API-Key: reader-key");
    reply(R"({"content":[{"id":"bk2","name":"Book","media":{"pagesCount":2}}]})");
    click("Libraries");assert(verb=="GET" && url=="https://komga.example.org/api/v1/libraries");
    reply(R"([{"id":"a1","name":"Manga"}])");click("Manga");
    assert(verb=="POST" && post.find("libraryId")!=std::string::npos);
    reply(R"({"content":[{"id":"s2","metadata":{"title":"Saga"}}]})");click("Saga");
    assert(post.find("seriesId")!=std::string::npos);reply(R"({"content":[]})");
    h.back();h.back();h.back();
    click("Reading lists");reply(R"({"content":[{"id":"r1","name":"Order"}]})");click("Order");
    assert(verb=="GET" && url.find("readlists/r1/books?")!=std::string::npos);
    reply(R"({"content":[{"id":"bk3","name":"Third","media":{"pagesCount":4},"readProgress":{"page":3}}]})");
    click("Third");assert(h.part==2);reply("bad");h.back();h.back();h.back();
    click("Book");assert(url.find("/books/bk2/pages/0?")!=std::string::npos);
    reply("unreadable");
    h.input(PadButtons::Options);click("Page direction");h.back();
    assert(h.rtl && h.reading && !h.toolsOpen);
    h.picture={0xff00ff00};h.input(PadButtons::Options);click("Save to Komga");
    assert(verb=="PATCH" && url=="https://komga.example.org/api/v1/books/bk2/read-progress");
    assert(post==R"({"page":1,"completed":false})");reply("",204);
    click("Resume from Komga");assert(verb=="GET" && url=="https://komga.example.org/api/v1/books/bk2");
    reply(R"({"readProgress":{"page":1}})");assert(!h.toolsOpen && callback);reply("bad");
    h.picture={0xff00ff00};h.input(PadButtons::Triangle);
    float x=0,y=0,w=1920,ht=1080;
    h.viewport(h.picture.data(),x,y,w,ht);
    assert(w==2880 && ht==1620 && y==0 && x==-480);
    h.input(PadButtons::Down);assert(h.panY>0 && !callback);
    for(int i=0;i<3;i++)h.input(PadButtons::Triangle);
    assert(!h.zoom);
    h.input(PadButtons::Left);assert(url.find("/books/bk2/pages/1?")!=std::string::npos);
    h.back();reply("late");assert(!h.reading && h.picture.empty());h.back();
    click("OPDS with password");enter("https://catalog.example.org/");enter("test");assert(kb && secret);enter("123");
    assert(header=="Authorization: Basic dGVzdDoxMjM=");reply("<feed/>");h.back();
    click("Audiobookshelf");enter("https://audio.example.org");enter("listen-key");
    assert(header=="Authorization: Bearer listen-key");
    reply(R"({"libraries":[{"id":"lib1","name":"Listen"}]})");click("Listen");
    reply(R"({"results":[{"id":"abc","media":{"metadata":{"title":"Sample"}}}]})");
    click("Sample");reply(R"({"media":{"audioFiles":[{"ino":"a123","metadata":{"filename":"audio.mp3","size":4}}]}})");
    click("audio.mp3");reply("abcd");
    assert(Application::getInstance().played.find("Downloads/audio - ")!=std::string::npos);
    auto saveLarge=[&]{h.acquire("https://audio.example.org/full","Long","mp3",2097155);};
    saveLarge();assert(range=="Range: bytes=0-2097151");
    reply(std::string(2097152,'a'),206);assert(range=="Range: bytes=2097152-2097154");
    reply("end",206);
    auto path=Application::getInstance().played;
    assert(plz::readSmall(path,3000000)==std::string(2097152,'a')+"end");
    saveLarge();reply("short",206);
    assert(!callback && plz::readSmall(path,3000000).size()==2097155);
    h.back();h.back();h.back();click("Disconnect");
    assert(h.remoteAuth.empty() && h.remoteBase.empty());
    click("Podcasts");click("Directory country");enter("ca");
    click("Search podcasts");enter("private.example.org/feed?secret=sensitive");assert(!callback);
    click("Search podcasts");enter("Host & show");assert(header.empty() && post.empty());
    assert(url=="https://itunes.apple.com/search?term=Host%20%26%20show&country=CA&media=podcast&entity=podcast&limit=40");
    reply(R"({"results":[{"collectionName":"Show","feedUrl":"https://example.org/sample"},{"collectionName":"Dup","feedUrl":"https://example.org/sample"},{"collectionName":"Secret","feedUrl":"https://example.org/other?secret=42"}]})");
    assert(h.page.rows.size()==1);click("Show");click("Browse episodes");
    reply(R"(<rss><channel><title>Host &amp; show</title><item><title>Preview</title><description>Mountain talk</description><enclosure url="https://example.org/preview.mp3"/></item></channel></rss>)");
    assert(h.page.title=="Host & show" && h.feeds.empty());
    click("Search episodes");enter("Mountain");h.page.pos=int(h.page.rows.size())-1;
    h.input(PadButtons::Options);click("Show notes");assert(h.page.rows[0].label=="Mountain talk");
    h.back();h.back();h.back();h.back();h.back();
    click("Import or export OPML");click("Import from URL");enter("https://example.org/podcasts.opml");
    reply(R"(<opml><body><outline text="Imported" xmlUrl="https://example.org/new"/><outline xmlUrl="https://example.org/new"/></body></opml>)");
    assert(h.page.rows.size()==3 && h.page.rows.front().label=="Cancel" && h.feeds.empty());
    click("Import");assert(h.feeds.size()==1 && h.feedName(h.feeds[0])=="Imported");
    {plz::Hub fresh;fresh.load();assert(fresh.feedName("https://example.org/new")=="Imported" && fresh.podcastCountry=="CA");}
    click("Manage feeds");click("Imported");click("Unsubscribe");assert(h.feeds.empty());
    click("Subscribe");enter("https://example.org/feed");
    assert(header.empty() && post.empty());
    reply(R"(<rss><channel><item><title>Test</title><enclosure url="https://example.org/e.mp3"/></item></channel></rss>)");
    click("Save episodes");click("Test");assert(url=="https://example.org/e.mp3" && header.empty());
    reply("mp3");assert(h.page.hint=="Saved in Downloads");h.back();
    click("Automatic downloads");click("Latest 3");
    h.syncTick();assert(!h.busy && url=="https://example.org/feed");
    reply(R"(<rss><channel><item><title>Test</title><enclosure url="https://example.org/e.mp3"/></item>
      <item><title>New</title><enclosure url="https://example.org/new.mp3"/></item></channel></rss>)");
    h.downloadQueue();click("Pause queue");
    h.syncTick();h.syncTick();
    assert(!callback && h.downloads.paused && h.downloads.active && !h.downloads.waiting && h.downloads.pending.size()==2);
    auto pausedSerial=h.downloads.serial;h.syncTick();assert(h.downloads.serial==pausedSerial);
    click("Resume queue");h.back();
    h.syncTick();h.syncTick();assert(callback && url=="https://example.org/new.mp3" && header.empty());
    reply("new");h.syncTick();
    assert(!h.downloads.active && h.downloads.existing==1 && h.downloads.saved==1 && !h.downloads.errors);
    h.startDownloads();h.syncTick();h.cancelDownloads();reply("late");h.syncTick();assert(!callback);
    {plz::Hub restored;restored.load();assert(restored.downloads.rules.size()==1 && restored.downloads.rules.front().count==3);}
    h.downloadRules();click("https://example.org/feed");click("Pause rule");click("Run now");h.syncTick();
    assert(!h.downloads.active && !callback);
    click("https://example.org/feed");click("Remove rule");assert(h.downloads.rules.empty());h.back();
    click("Test");assert(Application::getInstance().played=="https://example.org/e.mp3");h.back();h.back();
    {
        auto old=server;
        server.list_catalog=[](const char *folder,int page,evo_provider_items_cb done,void *arg){
            evo_provider_item_t items[2]{};
            std::strcpy(items[0].title,"Weekly");std::strcpy(items[1].title,"Duplicate");
            if(std::string(folder)=="ser:one"){
                items[0].is_folder=1;std::strcpy(items[0].id,"sea:one:2");
                done(1,items,1,0,arg);
            }else{
                assert(std::string(folder)=="sea:one:2");
                if(!page){
                    items[0].played=1;std::strcpy(items[0].id,"i:seen");done(1,items,1,1,arg);
                }else{
                    assert(page==1);
                    for(auto &item:items)std::strcpy(item.id,"i:current");
                    done(1,items,2,0,arg);
                }
            }
            return 0;
        };
        assert(plz::Hub::plexScope("plz:resume:srv:first")=="first");
        assert(plz::Hub::ruleFolder("plex","show:@first:42") && !plz::Hub::ruleFolder("plex","show:0:42"));
        auto series=std::make_shared<plz::TitleItem>();
        series->provider="jellyfin";series->id="ser:one";series->title="Show";series->folder=true;
        h.titleScreen(series);click("Automatic downloads");click("Next 3 unwatched");h.back();
        for(int n=0;n<4;++n)h.syncTick();
        assert(url.find("/Users/user1/Items/current?")!=std::string::npos);
        reply(R"({"Id":"current","Container":"mkv","Size":5})");
        assert(url.find("/Items/current/Download")!=std::string::npos);reply("video");h.syncTick();
        assert(!h.downloads.active && h.downloads.saved==1 && h.downloads.errors==0);
        switchedAccount=true;h.startDownloads();h.syncTick();h.syncTick();
        assert(!h.downloads.active && h.downloads.errors==1 && !callback);switchedAccount=false;
        assert(h.downloads.failedRules==std::set<size_t>{0});
        // An unrelated enabled source must never run as part of Retry failed.
        h.downloads.rules.push_back({"jellyfin","ser:unrelated","Other","invalid"});
        h.downloadQueue();
        plztv::Panel failed;
        assert(h.panelView(failed) && failed.rows.size()==1 && failed.rows[0].failed);
        click("Retry failed");
        assert(h.downloads.includes(0) && !h.downloads.includes(1));
        switchedAccount=true;h.syncTick();h.syncTick();
        assert(!h.downloads.active && h.downloads.errors==1 && !callback);switchedAccount=false;
        h.back();h.downloads.rules.pop_back();
        h.removeRule("jellyfin/ser:one");server=old;
        assert(!std::remove(("Downloads/"+h.filename("Weekly",url,"mkv")).c_str()));
    }
    {
        h.home();
        auto film=std::make_shared<plz::TitleItem>();
        film->title="Feature";film->provider="plex";film->id="video:@first:42";
        h.titleScreen(film);allowPlex=false;click("Download");
        assert(!h.busy && !callback);allowPlex=true;click("Download");assert(h.busy);
        evo_stream_choice_t options[3]{};
        for(int i=0;i<3;i++){
            auto &c=options[i];c.width=i?3840:1280;c.height=i?2160:720;c.size_bytes=2097155+i;
            std::strcpy(c.container,"mkv");std::strcpy(c.headers,"X-Plex-Token: t123\r\n");
            std::strcpy(c.url,i==0?"https://plex.example/library/parts/low/file":
                i==1?"https://plex.example/library/parts/hi/file":"https://bad.example/library/parts/evil/file");
        }
        resolved(1,options,3,pending);
        assert(url=="https://plex.example/library/parts/hi/file?download=1" && header=="X-Plex-Token: t123");
        reply(std::string(2097152,'x'),200);
        assert(!callback && !h.busy && h.page.hint.find("ignored")!=std::string::npos);
        click("Download");resolved(1,options,3,pending);h.input(PadButtons::Circle);
        reply(std::string(2097152,'x'),206);assert(!callback && h.rail());
        h.titleScreen(film);click("Download");resolved(1,options,3,pending);
        auto packet=[](char version,const std::string& payload){
            return std::string(1,char(3))+"\""+version+"\""+payload;
        };
        assert(range=="Range: bytes=0-2097151" && codec=="X-Pleazyng-Checkpoint: 2097156");
        reply(packet('a',std::string(2097152,'x')),206);
        assert(range=="Range: bytes=2097152-2097155");
        reply("",503);assert(h.activePartials.empty());
        h.downloadQueue();click("Unfinished downloads");click("Feature");click("Resume download");
        resolved(1,options,3,pending);reply(packet('b',std::string(2097152,'x')),206);
        assert(!callback && h.page.hint.find("Cannot resume")!=std::string::npos);
        click("Unfinished downloads");click("Feature");click("Resume download");resolved(1,options,3,pending);
        reply(packet('a',std::string(2097152,'x')),206);
        assert(range=="Range: bytes=2097152-2097155");
        reply(packet('a',"last"),206);
        assert(h.page.hint=="Saved in Downloads" && h.activePartials.empty());
        click("Unfinished downloads");assert(h.page.rows.empty());h.back();
        auto orphan=h.downloadsRoot()+"/.partial-"+std::string(64,'b')+".part";
        std::ofstream(orphan)<<"incomplete";
        click("Unfinished downloads");click("Incomplete transfer");click("Discard partial copy");click("Confirm");
        assert(h.page.rows.empty() && ::access(orphan.c_str(),F_OK)!=0);
        h.back();h.back();h.back();
        for(bool emby:{false,true}){
            film->provider=emby?"emby":"jellyfin";film->id="i:episode";film->title=emby?"Drama":"Comedy";
            h.titleScreen(film);click("Download");
            auto endpoint=emby?"https://emby.example.org/emby":"https://jelly.example.org/media";
            assert(url==std::string(endpoint)+(emby?"/Users/user2":"/Users/user1")+"/Items/episode?Fields=MediaSources,Path");
            reply(R"({"Id":"episode","CanDownload":false,"Container":"mkv","Size":1234})");
            assert(!callback && !h.busy);
            click("Download");
            reply(R"({"Id":"episode","UserData":{"PlaybackPositionTicks":0,"Played":false},"Path":"https://invalid.example/evil.mp4","MediaSources":[{"Size":5}]})");
            assert(url==std::string(endpoint)+"/Items/episode/Download" &&
                header==(emby?"X-Emby-Token: test":"Authorization: MediaBrowser test"));
            reply("12345");assert(h.page.hint=="Saved in Downloads");h.back();
        }
        struct LocalPlayer {
            struct Source {std::string provider;} source;
            bool isActive(){return !path.empty();}
            Source& getSource(){return source;}
            std::string path;
            std::string getCurrentFilePath(){return path;}
            double position=45;
            double getPositionSeconds(){return position;}
            double getDurationSeconds(){return 120;}
        } offlinePlayer;
        auto root=h.downloadsRoot();
        auto comedy=h.filename("Comedy","https://jelly.example.org/media/Items/episode/Download","mp4");
        offlinePlayer.path=root+"/"+comedy;
        h.offlineTick(&offlinePlayer,false);
        auto meta=h.loadOffline(offlinePlayer.path);
        assert(meta.pending && meta.position==45000 && meta.duration==120000 && meta.provider=="jellyfin");
        auto raw=plz::readSmall(h.offlineSidecar(offlinePlayer.path),16384);
        assert(raw.find("https:")==std::string::npos && raw.find("MediaBrowser")==std::string::npos);
        h.offlineMenu();click(comedy.c_str());switchedAccount=true;click("Send playback");
        assert(!callback && h.loadOffline(offlinePlayer.path).pending);
        const char *initial=R"({"Id":"episode","UserData":{"PlaybackPositionTicks":0,"Played":false}})";
        const char *changed=R"({"Id":"episode","UserData":{"PlaybackPositionTicks":510000000,"Played":false}})";
        switchedAccount=false;click(comedy.c_str());click("Send playback");
        assert(url=="https://jelly.example.org/media/Users/user1/Items/episode" && verb=="GET");
        reply(R"({"Id":"wrong","UserData":{"PlaybackPositionTicks":0,"Played":false}})");
        assert(!callback && h.loadOffline(offlinePlayer.path).pending);
        click(comedy.c_str());click("Send playback");reply(changed);
        assert(!callback && h.page.title=="Review playback");
        click("Use PS5 position");reply(initial);
        assert(!callback && h.page.title=="Review playback");
        click("Use PS5 position");reply(initial);
        assert(url=="https://jelly.example.org/media/Sessions/Playing/Stopped" && verb=="POST" &&
            post==R"({"ItemId":"episode","PositionTicks":450000000})");
        reply("",503);assert(h.loadOffline(offlinePlayer.path).pending);
        click(comedy.c_str());click("Send playback");reply(initial);offlinePlayer.position=68;h.offlineTick(&offlinePlayer,false);
        reply("",204);assert(h.loadOffline(offlinePlayer.path).pending);
        click("Refresh");click(comedy.c_str());click("Send playback");reply(initial);reply("",204);
        assert(h.loadOffline(offlinePlayer.path).baseline==68000);
        offlinePlayer.position=93;h.offlineTick(&offlinePlayer,false);click("Refresh");
        click(comedy.c_str());click("Send playback");reply(changed);click("Keep server position");reply(changed);
        assert(!callback && h.loadOffline(offlinePlayer.path).position==51000);
        offlinePlayer.position=68;
        assert(!h.loadOffline(offlinePlayer.path).pending);h.back();
        h.offlineTick(&offlinePlayer,true);
        h.downloadOwner="other";assert(!h.visibleDownload(offlinePlayer.path) && h.loadOffline(offlinePlayer.path).id.empty());
        assert(h.localPickFile("local:Downloads/"+comedy)=="Downloads-other/"+comedy);
        h.downloadOwner.clear();
        h.collectLocal();int films=0;
        for(auto &c:h.localChoices)if(c.category=="Watch")++films;
        assert(films==3);
        click("Downloads");
        {plztv::Panel v;assert(h.panelView(v) && v.downloads && !v.queue && v.total>=3);
            h.page.pos=0;h.input(PadButtons::Right);assert(h.page.pos==1);
            h.input(PadButtons::Down);assert(h.page.pos==h.page.listStart);}
        click("Download queue");click("Refresh queue");
        {plztv::Panel v;assert(h.panelView(v) && v.queue && !v.actions.empty());}
        assert(h.page.title=="Download queue" && !h.downloads.active);h.back();
        click("Filter downloads");click("Audio");assert(h.page.downloadFilter==2);
        for(const auto& row:h.page.rows)assert(row.label.find("Feature - ")!=0);
        click("Filter downloads");click("Videos");assert(h.page.downloadFilter==1);
        auto prefix=[](auto& r){return r.label.find("Feature - ")==0;};
        auto it=std::find_if(h.page.rows.begin(),h.page.rows.end(),prefix);
        assert(it!=h.page.rows.end());auto name=it->label;
        click(name);std::string file="Downloads/"+name;
        assert(Application::getInstance().played==file && plz::readSmall(file,3000000)==std::string(2097152,'x')+"last");
        offlinePlayer.path=file;h.offlineTick(&offlinePlayer,false);
        h.sendOffline(h.loadOffline(file));
        assert(url=="https://plex.example/library/metadata/42");
        const char *plexProgress=R"({"MediaContainer":{"Metadata":[{"ratingKey":"42","viewCount":0}]}})";
        reply(plexProgress);
        // Resuming through the queue has no fresh Plex title snapshot.
        // Even zero progress needs review before it can be replaced.
        assert(h.page.title=="Review playback" && !callback);
        click("Use PS5 position");assert(url=="https://plex.example/library/metadata/42");
        reply(plexProgress);
        assert(verb=="GET" && url=="https://plex.example/:/timeline?ratingKey=42&key=/library/metadata/42&state=stopped&time=68000&duration=120000");
        h.offlineTick(&offlinePlayer,true);reply("",503);assert(h.loadOffline(file).pending);
        h.input(PadButtons::Options);click("Cancel");assert(!plz::readSmall(file,3000000).empty());
        h.input(PadButtons::Options);click("Confirm");
        assert(h.page.downloadFilter==1);
        assert(plz::readSmall(file,3000000).empty() && std::none_of(h.page.rows.begin(),h.page.rows.end(),prefix));
        h.back();assert(h.rail());
    }
    click("Libraries");click("Photos and home videos");
    {
        auto large=plz::readSmall("poster.jpg",6<<20),small=plz::readSmall("play.jpg",6<<20);
        assert(!large.empty() && !small.empty());
        std::ofstream("Photos/Photo 10.jpg")<<small;
        std::ofstream("Photos/Photo 2.jpg")<<large;
        std::ofstream("Photos/video.mp4")<<"home";
        click("Console");h.update();
        assert(h.gallery.album && h.gallery.cards.size()==3 && h.gallery.cards[0]->width>0 &&
               h.gallery.cards[0]->title=="Photo 2.jpg");
        h.input(PadButtons::Options);
        assert(h.photoActive && h.slideshow && h.pw==3840 && h.ph==2160);
        h.input(PadButtons::Options);assert(h.slideSeconds==10);
        h.slideAt={};h.update();
        assert(h.page.pos==1 && h.pw==320 && h.ph==180);
        h.input(PadButtons::Cross);assert(!h.slideshow);
        h.input(PadButtons::Right);assert(h.page.pos==0 && h.pw==3840);
        h.input(PadButtons::Triangle);h.input(PadButtons::Left);
        assert(h.zoom==1 && h.panX<.5 && h.page.pos==0);
        h.input(PadButtons::Circle);assert(!h.reading && !h.photoActive && h.page.pos==0);
        click("video.mp4");assert(Application::getInstance().played=="Photos/video.mp4");h.back();
        h.openLibrary("Camera","jellyfin","lib:photos:album1","Photos");
        assert(url.find("https://jelly.example.org/media/Users/user1/Items?ParentId=album1")==0);
        reply(R"({"TotalRecordCount":3,"Items":[{"Type":"Photo","Id":"one","Name":"Photo A"},{"Type":"Video","Id":"clip","Name":"Clip"},{"Type":"Photo","Id":"../evil","Name":"Bad"}]})");
        assert(h.page.rows.size()==2);
        click("Photo A");assert(header=="Authorization: MediaBrowser test" &&
            url=="https://jelly.example.org/media/Items/one/Images/Primary");
        reply(large);assert(h.photoActive && h.pw==3840);h.back();
        click("Clip");assert(h.page.details && h.page.title=="Clip");h.back();h.back();
        h.openLibrary("Camera","plex","lib:@first:9","Photos");
        assert(url.find("https://plex.example/library/sections/9/all?")==0 && header=="X-Plex-Token: sample");
        reply(R"(<MediaContainer><Directory title="Trip" ratingKey="12"/></MediaContainer>)");
        click("Trip");assert(url.find("/library/metadata/12/children?")!=std::string::npos);
        reply(R"(<MediaContainer><Photo title="View" ratingKey="23"><Media><Part key="/library/parts/44/still.jpg"/></Media></Photo><Photo title="Foreign" ratingKey="42"><Media><Part key="https://example.invalid/photo"/></Media></Photo></MediaContainer>)");
        assert(h.page.rows.size()==1);click("View");
        assert(url=="https://plex.example/library/parts/44/still.jpg" && header=="X-Plex-Token: sample");
        h.input(PadButtons::Circle);reply(large);
        assert(!h.photoActive && h.page.title=="Camera");h.back();
        assert(h.page.title=="Photos and home videos");h.back();
    }
    click("Books");click("Console");
    std::ofstream file("Books/One.txt");
    for(int i=0;i<80;i++)file<<"Some text\n";
    file.close();h.back();click("Console");click("One.txt");assert(h.reading);
    h.input(PadButtons::Right);int line=h.line;assert(line>0);h.back();
    plz::Hub restored;restored.home();assert(restored.feeds.size()==1);
    restored.readBook("./Books/One.txt","One.txt");assert(restored.line==line);restored.back();
    h.readBook("illustrated.epub","Illustrated");
    assert(h.reading && h.text.size()==4 && h.figures.size()==2 && h.pastRow==1 && h.line==0);
    assert(h.rtl);h.input(PadButtons::Left);
    assert(h.illustration && h.line==1 && h.pw==320 && h.ph==180);
    h.input(PadButtons::Left);assert(h.illustration && h.line==2);
    h.input(PadButtons::Options);click("Page direction");h.back();assert(!h.rtl);
    h.input(PadButtons::Square);assert(h.markIndex()>=0);
    h.input(PadButtons::Right);assert(!h.illustration && h.line==3 && h.text[h.line]=="End");
    h.input(PadButtons::Left);assert(h.illustration && h.markIndex()>=0);
    h.back();h.readBook("illustrated.epub","Illustrated");
    assert(h.illustration && h.line==2 && h.markIndex()>=0);
    h.input(PadButtons::Options);click("Chapter illustrations");click("Map");
    assert(h.illustration && h.line==1 && !h.toolsOpen);
    h.input(PadButtons::Left);assert(!h.illustration && h.line==0);h.back();
    plz::Hub workspace;workspace.home();
    assert(workspace.pin("evo://plex/video:0:421","Movie"));
    assert(workspace.pin("evo://jellyfin/a:a4f8","Music"));
    workspace.mosaic.floating=true;workspace.mosaic.corner=3;workspace.mosaic.adjust(1,1,-1);
    workspace.mosaic.active=true;workspace.mosaic.locked=true;
    workspace.mosaic.mixed=1;workspace.mosaic.gain[1]=60;workspace.mosaic.order={1,0,2,3};
    workspace.captureGrid();workspace.mosaic.close();
    plz::Hub saved;saved.home();
    assert(saved.panes.empty() && !saved.mosaic.active && saved.savedGrid.items==workspace.panes);
    assert(saved.savedGrid.floating && saved.savedGrid.corner==3);
    assert(saved.savedGrid.mixed==1 && saved.savedGrid.gain[1]==60 && saved.savedGrid.order[0]==1);
    assert(saved.savedGrid.placement.width==workspace.mosaic.placement.width && saved.savedGrid.placement.left>0);
    assert(!saved.restorable("evo://jellyfin/i:abcd?api_key=private"));
    assert(!saved.restorable("https://example.invalid/key"));
    assert(!saved.restorable("evo://plex/video:1:1234:1234"));
    saved.panes={"evo://plex/video:0:421","https://example.invalid/key"};saved.captureGrid();
    assert(saved.savedGrid.items==workspace.panes);
    auto state=plz::readSmall("pleazyng-library.json",512*1024);
    for(std::string value:std::vector<std::string>{"example-secret","sample-password-for-test","orbit-pass","orbit-token","catalog-token",token})
        assert(state.find(value)==std::string::npos);
    const std::string webp="524946461e000000574542505650384c110000002f024000000750ac8634bcff8188e87f0000";
    std::string pageBytes;
    for(size_t i=0;i<webp.size();i+=2)pageBytes+=char(std::stoi(webp.substr(i,2),nullptr,16));
    h.drawPage(pageBytes);
    assert(h.pw==3 && h.ph==2 && h.picture.size()==6 && h.picture.front()==0xffe15821);
    h.picture.clear();h.drawPage(pageBytes.substr(0,23));assert(h.picture.empty());
    h.home();click("Settings");click("Playback");click("Advanced");assert(h.autoFel && h.mosaic.keepPictures);
    click("Multiview recordings");assert(!h.mosaic.keepPictures);
    {plz::Hub restored;restored.load();assert(!restored.mosaic.keepPictures);}
    click("Multiview recordings");assert(h.mosaic.keepPictures);
    click("Dolby Vision");
    assert(!felAuto);plz::Hub reload;reload.home();assert(!reload.autoFel);h.back();
    h.home();click("Games");click("Connect to Sunshine");enter("https://host.invalid/?token=x");
    assert(!h.pcMenu && h.sunshine.empty());
    assert(h.pcQuality.height==2160 && h.pcQuality.fps==60 && h.pcQuality.hevc);
    click("Direct stream quality");assert(h.pcQuality.height==1440);
    click("Frame rate");click("Video codec");click("Stream bitrate");click("50 Mbps");
    click("Streaming controls");click("Swap Cross and Circle");click("Stick dead zone");click("Invert right stick Y");
    click("Button mapping");click("Square");click("R3");click("Up");click("Disabled");h.back();
    click("Swap sticks");click("Swap triggers");click("Trigger dead zone");
    click("Vibration");click("Host light bar");click("Camera sensitivity");h.back();
    {plz::Hub restored;restored.load();
        assert(restored.pcQuality.bitrate()==50000 && restored.padControls.swap && restored.padControls.deadZone==5 && restored.padControls.invert);
        assert(restored.gameButtons(PadButtons::Square|PadButtons::Up|PadButtons::Down)==(PadButtons::R3|PadButtons::Down));
        auto &pad=restored.padControls;
        assert(pad.rumble==75 && !pad.light && pad.sensitivity==125 && pad.sticks && pad.triggers && pad.triggerZone==5);
        assert(restored.pcQuality.height==1440 && restored.pcQuality.fps==120 && !restored.pcQuality.hevc);}
    click("Stream bitrate");click("Automatic");click("Streaming controls");click("Reset controls");h.back();
    for(int height:{1080,720,2160}){click("Direct stream quality");assert(h.pcQuality.height==height);}
    click("Frame rate");click("Frame rate");click("Video codec");
    click("Connect to Sunshine");enter("127.0.0.1:1");
    assert(h.pcMenu && h.page.title=="Moonlight" && !h.game.live());
    h.input(PadButtons::Circle);assert(!h.pcMenu && h.page.title=="Game streaming");
    h.home();click("Games");click("Play Moonlight here");enter("https://games.example.net");
    assert(kb && secret);std::string gateway(64,'b');enter(gateway.c_str());
    assert(url=="https://games.example.net/roku/start" && header=="Authorization: Bearer "+gateway);
    assert(post==R"({"audio":true,"mode":"moonlight"})" && range=="X-Pleazyng-Video: source");
    assert(codec=="X-Pleazyng-Codec: h264");
    auto auth=std::string(64,'c');
    reply(R"({"session":")"+auth+R"(","gamepad":true,"audio":true})");
    assert(!h.game.live() && url=="https://games.example.net/roku/end");
    reply("",204);click("Legacy gateway fallback");assert(h.legacyGateway);
    click("Play Moonlight here");enter("https://games.example.net");enter(gateway.c_str());
    assert(range=="X-Pleazyng-Video: 720p");
    reply(R"({"session":")"+auth+R"(","gamepad":true,"audio":true})");
    assert(h.game.live() && h.game.analog && h.game.stereo);
    h.pumpGame();assert(range=="X-Pleazyng-Sequence: frame" && header=="Authorization: Bearer "+auth);
    auto packet=[](std::string data){return std::string(1,1)+std::string(7,0)+data;};
    reply(packet(plz::readSmall("play.jpg",512<<10)));assert(h.game.frame==1 && h.pw==320 && h.ph==180);
    h.game.videoPending=true;h.pumpGame();assert(range=="X-Pleazyng-Sequence: audio");
    std::string wav(19244,0);
    std::memcpy(wav.data(),"RIFF",4);std::memcpy(wav.data()+8,"WAVEfmt ",8);
    std::memcpy(wav.data()+20,"\1\0\2\0\x80\xbb\0\0",8);wav[34]=16;
    std::memcpy(wav.data()+36,"data",4);wav[44]=7;reply(packet(wav));
    int16_t samples[9600];assert(plz::previewAudio.take(samples,9600) && samples[0]==7);
    h.game.audioPending=true;
    h.gamePad(PadButtons::Cross|PadButtons::L1,0,128,128,128,255,0);
    h.gamePad(0,128,128,128,128,0,0);h.pumpGame();
    assert(post==R"({"mask":513,"axes":[-32767,0,0,0,32767,0]})");reply("",204);
    h.pumpGame();assert(post==R"({"mask":0,"axes":[0,0,0,0,0,0]})");reply("",204);
    h.padControls.swap=true;h.padControls.invert=true;h.padControls.deadZone=15;
    h.gamePad(PadButtons::Cross,138,128,128,255,0,0);h.pumpGame();
    assert(post==R"({"mask":2,"axes":[0,0,0,-32766,0,0]})");reply("",204);
    h.padControls.sticks=h.padControls.triggers=true;
    h.padControls.triggerZone=10;h.padControls.sensitivity=150;
    h.gamePad(PadButtons::R2,160,128,128,128,255,20);h.pumpGame();
    assert(post==R"({"mask":0,"axes":[0,0,12384,0,0,32767]})");reply("",204);
    h.gamePad(PadButtons::Triangle,128,128,128,128,0,0);assert(!h.game.input.empty());
    h.gamePad(PadButtons::TouchPad|PadButtons::L3,0,128,128,128,255,0);h.pumpGame();
    assert(h.game.suspended && post==R"({"mask":0,"axes":[0,0,0,0,0,0]})");reply("",204);
    h.gamePad(PadButtons::Cross,0,128,128,128,0,0);assert(h.game.input.empty());
    h.gamePad(PadButtons::TouchPad|PadButtons::L3,128,128,128,128,0,0);
    assert(!h.game.suspended);h.padControls={};
    h.game.alongside=true;h.game.large=false;
    h.mosaic.active=h.mosaic.floating=true;h.mosaic.fullscreen=h.mosaic.editing=false;
    auto localPad=[&](uint32_t buttons){h.gamePad(buttons,128,128,128,128,0,0);};
    localPad(0);localPad(PadButtons::TouchPad|PadButtons::L3);
    assert(h.mosaic.editing && !h.game.suspended);
    localPad(PadButtons::L3);assert(h.game.input.empty());
    localPad(0);localPad(PadButtons::TouchPad|PadButtons::Cross);
    assert(!h.mosaic.editing && !h.game.suspended);
    localPad(0);localPad(PadButtons::TouchPad|PadButtons::R3);
    assert(h.game.suspended);
    localPad(0);localPad(PadButtons::TouchPad|PadButtons::R3);
    assert(!h.game.suspended);
    h.mosaic.active=h.mosaic.floating=h.game.alongside=false;
    h.gamePad(PadButtons::TouchPad|PadButtons::Options,128,128,128,128,0,0);
    assert(!h.game.live() && h.picture.empty() && url=="https://games.example.net/roku/end");
    reply("",204);h.back();assert(h.rail());
    h.home();click("Games");click("Play Steam here");enter("https://games.example.net");enter(gateway.c_str());
    reply(R"({"session":")"+auth+R"(","h264":true})");
    h.pumpGame();assert(range=="X-Pleazyng-Sequence: h264");
    // Same Annex B access unit as the Steam and Moonlight worker fixtures.
    std::string redUnit="0000000109f0000000016742d00b8c8d4212403c2211a80000000168ce3c800000000165b80004000009fffff8228a000201be38000815c700010be93159393ac56baebaebaeba92baebc0";
    uint32_t bytes=redUnit.size()/2;
    std::string unit(reinterpret_cast<const char*>(&bytes),4);
    for(size_t i=0;i<redUnit.size();i+=2)unit+=char(std::stoi(redUnit.substr(i,2),nullptr,16));
    auto batch=packet(unit+unit);batch[0]=2;reply(batch);
    assert(h.game.frame==2 && h.pw==64 && h.ph==64 && h.picture.size()==4096 && (h.picture[0]&255)>230);
    h.pumpGame();assert(post==R"({"after":2})");
    auto bad=packet(unit.substr(0,16));bad[0]=3;reply(bad);
    assert(!h.game.live() && h.picture.empty() && url=="https://games.example.net/roku/end");
    reply("",204);
    h.home();click("Games");click("Moonlight");assert(client.empty());click("Start streaming client");
    assert(client=="/app0/moonlight.bin");
    click("Games");click("Steam Remote Play");click("Start streaming client");
    assert(client=="/app0/steam.bin");
    h.home();click("Settings");click("Parental controls");click("Lock with PIN");
    assert(kb && secret);enter("0246");assert(kb && secret);enter("0246");
    assert(h.parentalEnabled && h.parentalMaxAge==13 && h.parentalBlockUnrated && !h.parentalUnlocked());
    auto title=std::make_shared<plz::TitleItem>();
    title->provider="plex";title->id="video:0:882";title->title="Restricted feature";title->video=true;title->rating="R";
    const auto previous=ProviderHostScreen::promoted;
    h.titleScreen(title);click("Play");assert(kb && secret && ProviderHostScreen::promoted==previous);
    enter("1111");assert(!kb && ProviderHostScreen::promoted==previous);
    assert(h.page.hint.find("Incorrect PIN")!=std::string::npos);
    h.titleScreen(title);click("Play");assert(kb && secret);enter("0246");
    assert(ProviderHostScreen::promoted=="evo://plex/video:0:882" && h.parentalUnlocked());
    h.parentalLockNow();h.titleScreen(title);click("Play");assert(kb && secret);
    const auto beforeLockedPrompt=ProviderHostScreen::promoted;
    h.parentalLockNow();enter("0246");
    assert(!kb && ProviderHostScreen::promoted==beforeLockedPrompt && !h.parentalUnlocked());
    auto allAges=std::make_shared<plz::TitleItem>(*title);allAges->id="video:0:883";allAges->rating="PG";
    h.parentalLockNow();h.titleScreen(allAges);click("Play");
    assert(!kb && ProviderHostScreen::promoted=="evo://plex/video:0:883");
    h.parentalLockNow();
    auto lastPlayback=Application::getInstance().played;
    h.play("clip.mp4","Local clip");assert(kb && secret && Application::getInstance().played==lastPlayback);
    enter("0246");assert(Application::getInstance().played=="clip.mp4");
    const auto settingsText=plz::readSmall(evo_data_path("pleazyng-library.json"),512*1024);
    assert(settingsText.find("0246")==std::string::npos);
    assert(settingsText.find("pbkdf2-sha256:210000:")!=std::string::npos);
    {plz::Hub restored;restored.load();assert(restored.parentalEnabled && restored.parentalMaxAge==13 &&
        restored.parentalBlockUnrated && plz::parental::verifyPin("0246",restored.parentalPinHash));}
    h.play("track.mp3","Audio track");assert(!kb && Application::getInstance().played=="track.mp3");
    h.parentalSettings();click("Maximum rating");assert(kb && secret);enter("0246");
    click("16+");assert(h.parentalMaxAge==16 && !h.parentalUnlocked());
    {plz::Hub restored;restored.load();assert(restored.parentalMaxAge==16);}
    h.parentalSettings();click("Block unrated videos");assert(kb && secret);enter("0246");
    assert(!h.parentalBlockUnrated && !h.parentalUnlocked());
    h.play("unrated.mp4","Unrated clip");assert(!kb && Application::getInstance().played=="unrated.mp4");
    h.parentalSettings();click("Block unrated videos");assert(kb && secret);enter("0246");
    assert(h.parentalBlockUnrated && !h.parentalUnlocked());
    auto mature=std::make_shared<plz::TitleItem>(*title);mature->id="video:0:884";mature->rating="TV-MA";
    h.titleScreen(mature);click("Play");assert(kb && secret);enter("0246");assert(h.parentalUnlocked());
    h.parentalSettings();click("Lock now");assert(!h.parentalUnlocked());
    h.parentalSettings();click("Change PIN");assert(kb && secret);enter("0246");
    assert(kb && secret);enter("1357");assert(kb && secret);enter("1357");
    assert(plz::parental::verifyPin("1357",h.parentalPinHash));
    auto beforeMissingPin=Application::getInstance().played;
    const auto savedHash=h.parentalPinHash;h.parentalPinHash.clear();h.play("blocked.mp4","Blocked without PIN");
    assert(!kb && Application::getInstance().played==beforeMissingPin);
    assert(h.page.hint.find("no saved PIN")!=std::string::npos);h.parentalPinHash=savedHash;
    h.parentalLockNow();h.play("clip.mp4","Local clip");assert(kb && secret);enter("0246");
    assert(!h.parentalUnlocked() && Application::getInstance().played==beforeMissingPin);
    assert(h.page.hint.find("Incorrect PIN")!=std::string::npos);
    h.parentalLockNow();h.play("clip.mp4","Local clip");assert(kb && secret);enter("1357");
    assert(Application::getInstance().played=="clip.mp4");
    h.tvProgram({"jellyfin","",""},"239","Nine","","","","","","PG",false);
    click("Lock channel");assert(kb && secret);enter("1357");
    const std::string lockedChannel="evo://jellyfin/tv:239";
    assert(h.parentalChannelLocked(lockedChannel));
    {plz::Hub restored;restored.load();assert(restored.parentalChannelLocked(lockedChannel));}
    h.tvProgram({"jellyfin","",""},"239","Nine","","","","","","PG",false);
    const auto channelBefore=ProviderHostScreen::promoted;
    click("Watch channel");assert(kb && secret && ProviderHostScreen::promoted==channelBefore);
    enter("0246");assert(ProviderHostScreen::promoted==channelBefore);
    h.tvProgram({"jellyfin","",""},"239","Nine","","","","","","PG",false);
    click("Watch channel");assert(kb && secret);enter("1357");
    assert(ProviderHostScreen::promoted==lockedChannel);
    h.parentalLockNow();h.parentalSettings();click("Lock with PIN");assert(kb && secret);enter("1357");
    assert(!h.parentalEnabled && !h.parentalPinHash.empty() && h.parentalChannelLocked(lockedChannel));
    h.tvProgram({"jellyfin","",""},"239","Nine","","","","","","PG",false);
    const auto channelBeforeOffGate=ProviderHostScreen::promoted;
    click("Watch channel");assert(kb && secret && ProviderHostScreen::promoted==channelBeforeOffGate);
    enter("1357");assert(ProviderHostScreen::promoted==lockedChannel);
    h.parentalSettings();click("Lock with PIN");assert(kb && secret);enter("1357");
    assert(h.parentalEnabled && h.parentalChannelLocked(lockedChannel));
    h.tvProgram({"jellyfin","",""},"239","Nine","","","","","","PG",false);
    click("Unlock channel");assert(kb && secret);enter("1357");
    assert(!h.parentalChannelLocked(lockedChannel));
    h.parentalSettings();click("Lock with PIN");assert(kb && secret && h.parentalEnabled);
    enter("1111");assert(h.parentalEnabled && !h.parentalUnlocked());
    h.parentalSettings();click("Lock with PIN");assert(kb && secret);enter("1357");
    assert(!h.parentalEnabled && h.parentalPinHash.empty());
    {plz::Hub restored;restored.load();assert(!restored.parentalEnabled && restored.parentalPinHash.empty());}

    // Reset preferences across the Hub and player while preserving user data.
    h.parentalEnabled=true;h.parentalPinHash="preserved-pin-hash";
    h.parentalLockedChannels.insert("evo://jellyfin/tv:239");
    h.picks={{"evo://plex/video:0:999","Saved film"}};
    h.watchlist={{"evo://plex/video:0:998","Watch later"}};
    h.feeds={"https://feeds.example/podcast.xml"};h.positions["book.epub"]={2,7};
    h.appearance.density=5;h.appearance.textSize=2;h.catalogList=true;
    h.homeOrder={"browse","recent"};h.hiddenBands.insert("recent");
    h.libraryOrder={"evo://jellyfin/lib:movies:1"};
    h.hiddenLibraries.insert("evo://jellyfin/lib:movies:1");
    h.groupByServer=false;h.rotateHome=false;h.startup="games";
    h.pcQuality.height=720;h.mosaic.keepPictures=false;h.autoFel=false;
    const int previousPlayerResets=Application::getInstance().settings.resets;
    h.home();click("Settings");click("System");click("Restore default settings");
    assert(h.page.title=="Restore default settings");click("Restore defaults");
    assert(h.page.title=="Settings reset" && Application::getInstance().settings.resets==previousPlayerResets+1);
    assert(h.appearance.density==3 && h.appearance.textSize==0 && !h.catalogList);
    assert(h.homeOrder.front()=="resume" && h.hiddenBands.empty() && h.libraryOrder.empty() &&
           h.hiddenLibraries.empty() && h.groupByServer && h.rotateHome);
    assert(h.startup=="discover" && h.pcQuality.height==2160 && h.pcQuality.fps==60 &&
           h.mosaic.keepPictures && h.autoFel);
    assert(h.parentalEnabled && h.parentalPinHash=="preserved-pin-hash" &&
           h.parentalChannelLocked("evo://jellyfin/tv:239"));
    assert(h.picks.size()==1 && h.watchlist.size()==1 && h.feeds.size()==1 && h.positions.at("book.epub").first==2);
    {plz::Hub restored;restored.load();
        assert(restored.parentalEnabled && restored.parentalPinHash=="preserved-pin-hash" &&
               restored.parentalChannelLocked("evo://jellyfin/tv:239"));
        assert(restored.picks.size()==1 && restored.watchlist.size()==1 && restored.feeds.size()==1 &&
               restored.positions.at("book.epub").second==7);
        assert(restored.appearance.density==3 && restored.homeOrder.front()=="resume" && restored.startup=="discover");}
}
