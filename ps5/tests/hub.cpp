// SPDX-License-Identifier: GPL-3.0-or-later
// The player headers, feed parser, cJSON, reader and controller code are real.
// Simulate the OS, a single queued HTTP response and the keyboard close order.
#include <cassert>
#include "edid.hpp"
#include <fstream>
#include "evo/Common.hpp"
#include "evo_nav.h"
#include "evo_recent.h"
#include "evo_rmlui_bridge.h"
#include "pleazyng_home.hpp"
namespace evo {
struct Application {
    static Application& getInstance(){static Application app;return app;}
    Application* getScreenManager(){return this;}
    void navigateTo(ScreenId){}
    std::string played;
    bool startPlaybackAsync(const std::string& path,double,const std::string&){played=path;return true;}
};
struct ProviderHostScreen {
    static inline std::string promoted;
    static inline double at=-1;
    static bool launchRecent(const char* ref,const char*,double start){promoted=ref;at=start;return true;}
    static void setPendingProvider(const std::string&){}};
}
#include "pleazyng/hub.hpp"
int pleazyng_plex_pin_seconds(){return 93;}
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
static evo_provider_items_cb searchDone;
static void *searchArg;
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
static std::string client;
extern "C" int sceSystemServiceLoadExec(const char* path,const char**){client=path;return -1;}
static evo_keyboard_cb kb;
static void* context;
static bool secret;
int evo_keyboard_is_open(){return kb!=nullptr;}
void evo_keyboard_open(const char*,const char*,int,evo_keyboard_cb callback,void* user){
    assert(!kb);kb=callback;context=user;secret=false;
}
void pleazyng_secret_input(const char*,evo_keyboard_cb callback,void* user){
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
static int displayMode=0;
extern "C" int pleazyng_last_display(int* range,int* w,int* h){
    if(displayMode){*range=2;*w=3840;*h=2160;}
    return displayMode;
}
extern "C" int pleazyng_anvil_sample(plz_anvil_stats* v){
    if(!displayMode)return 0;
    *v={3840,2160,4,5000000,41666,3,1,5000000,5080000,124998,1,240,144,2};return 1;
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
void plzdv::requestProbe(const plzdv::Sink&){dvReport.state=PLZ_DV_ARMED;}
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
    click("Compare picks");click("On the coast");click("Summer");click("Compare");
    assert(h.page.rows.size()==3);click("Choose together");click("2 people");
    assert(h.page.title=="Summer");
    click("Yes");click("Maybe");assert(h.page.title=="Pass the controller" && h.sensitive);
    click("Ready");click("Not tonight");click("Yes");
    assert(h.page.rows.front().label=="On the coast" && !h.sensitive);
    h.back();h.back();h.back();
    assert(h.page.title=="Saved picks");click("Summer");click("Remove from picks");click("Undo removal");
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
    h.input(Down);h.input(Down);h.input(Cross);
    assert(h.page.title=="Cinema 0" && jobs.back().parent=="lib:movies:0");
    answer(5,episodes,2);h.back();assert(h.page.homeFeed && h.section==h.tabIndex("discover"));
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
    h.input(Options);h.input(Cross);assert(jobs.size()==7);
    h.home();answer(6,episodes,2);
    assert(!h.dashboard && h.rail());
    server=original;rowLimit=0;
}
static void musicChecks(){
    using namespace plz;
    Hub h;h.home();
    auto click=[&](string label){
        auto &rows=h.page.rows;
        auto it=std::find_if(rows.begin(),rows.end(),[&](auto &r){return r.label==label;});
        assert(it!=rows.end());h.page.pos=int(it-rows.begin());h.input(evo::PadButtons::Cross);
    };
    click("Music");
    std::ofstream("Music/10.flac")<<"file10";std::ofstream("Music/2.flac")<<"file2";
    assert(!h.musicPath("./Music/../2.flac",false) && !h.musicPath("https://invalid/audio.mp3",false));
    assert(!h.musicPath("/mnt/usb0/.hidden/work.mp3",false));
    click("Console");click("Play all");
    assert(h.music.queue.size()==2 && h.music.queue[0].title=="2.flac");
    struct Player {
        struct Source {string provider,item_id;} source;
        bool isActive(){return true;}
        bool isLiveSource(){return false;}
        string getCurrentFilePath(){return evo::Application::getInstance().played;}
        Source& getSource(){return source;}
    } player;
    h.musicTick(&player,false);assert(h.music.bound && h.music.history.size()==1);
    assert(h.musicFinished() && h.music.index==1 && player.getCurrentFilePath()=="./Music/10.flac");
    h.musicTick(&player,false);assert(h.music.bound && h.music.history.size()==2);
    assert(h.musicFinished() && h.music.index==1);h.back();
    click("Play queue");click("Repeat queue");assert(h.musicFinished() && h.music.index==0);
    click("10.flac");click("Move up");assert(h.music.index==1 && h.music.queue.front().title=="10.flac");
    click("Save as playlist");assert(kb);kb("Favorites",context);kb=nullptr;h.update();
    assert(h.music.lists.at("Favorites").size()==2);
    click("Clear queue");assert(!h.musicFinished());h.back();
    click("Playlists");click("Favorites");click("Play all");
    assert(player.getCurrentFilePath()=="./Music/10.flac");
    click("10.flac");click("Remove");assert(h.music.lists.at("Favorites").size()==1);
    auto t=std::make_shared<TitleItem>();t->provider="plex";t->id="track:@first:777";t->title="Plex track";
    h.titleScreen(t);click("Add to queue");h.back();
    t->provider="jellyfin";t->id="a:1234";t->title="Jellyfin track";
    h.titleScreen(t);click("Add to queue");h.back();
    assert(h.music.queue.size()==4 && h.startSong(2));
    assert(evo::ProviderHostScreen::promoted=="evo://plex/track:@first:777");
    player.source={"plex","track:@first:777"};h.musicTick(&player,false);
    assert(h.music.bound && h.musicFinished() && evo::ProviderHostScreen::promoted=="evo://jellyfin/a:1234");
    player.source={"jellyfin","a:1234"};h.musicTick(&player,false);assert(h.music.bound);
    player.source.item_id="i:other";h.musicTick(&player,false);assert(!h.musicFinished());
    switchedAccount=true;assert(!h.startSong(3));switchedAccount=false;
    Hub restored;restored.loadMusic();
    assert(restored.music.queue.size()==4 && restored.music.lists.at("Favorites").size()==1 && restored.music.repeat);
    auto raw=readSmall("pleazyng-music.json",65536);
    for(auto value:{"example.org","Authorization","X-Plex","MediaBrowser","https://","sample"})assert(raw.find(value)==string::npos);
    std::remove("Music/10.flac");std::remove("Music/2.flac");std::remove("pleazyng-music.json");
}
#include "party.cpp"
int main(int argc,char** argv){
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
        view.session="SECRET_TOKEN";view.server="https://private/";
        view.page.pos=int(view.page.rows.size())-1;view.input(evo::PadButtons::Cross);
        auto raw=plz::readSmall("pleazyng-playback.json",32768);
        assert(raw.find("SECRET_TOKEN")==std::string::npos && raw.find("private")==std::string::npos);
        plz::Json saved(cJSON_Parse(raw.c_str()),cJSON_Delete);
        auto anvil=plz::prop(saved.get(),"anvil");
        assert(plz::prop(anvil,"quality")->valueint==4);
        assert(plz::prop(anvil,"graphWidth")->valueint==240 && plz::prop(anvil,"graphHeight")->valueint==144);
        assert(plz::prop(anvil,"skipped")->valueint==2);
        assert(plz::prop(anvil,"late")->valueint==1);
        assert(plz::prop(anvil,"aborted")->valueint==1);
        assert(cJSON_IsArray(plz::prop(saved.get(),"panes")));
        assert(plz::prop(saved.get(),"dvCarrierPackets")->valueint==2);
        assert(plz::prop(saved.get(),"dvEdidLiveRead")->valueint==PLZ_EDID_READ);
        assert(plz::prop(saved.get(),"dvEdidLive")->valueint==int(plzdv::SinkStatus::Standard));
        assert(plz::prop(saved.get(),"dvTiledVerified")->valueint==1);
        assert(plz::prop(saved.get(),"dvCompatibilityFlip")->valueint==0);
        assert(plz::prop(saved.get(),"videoOutRetired")->valueint==16);
        assert(plz::prop(saved.get(),"videoOutLate")->valueint==2);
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
        assert(it!=rows.end());
        h.page.pos=int(it-rows.begin());h.input(PadButtons::Cross);
    };
    auto enter=[&](const char* value){
        assert(kb);kb(value,context);kb=nullptr;h.update();
    };
    // Exercise the actual rail, provider references, server DVR defaults and
    // confirmation screens. Both server families must preserve proxy paths.
    for(bool emby:{false,true}){
        std::string name=emby?"Emby":"Jellyfin";
        std::string endpoint=emby?"https://emby.example.org/emby/LiveTv/":"https://jelly.example.org/media/LiveTv/";
        std::string provider=emby?"emby":"jellyfin";
        std::string base="evo://"+provider+"/";
        h.home();click("Live TV");click(name);click("Channels");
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
        click("Record series");reply(defaults);click("Confirm");
        assert(verb=="POST" && url==endpoint+"SeriesTimers" && post==defaults);
        reply("",204);assert(h.page.hint=="Series scheduled");
        for(bool series:{true,false}){
            click(series?"Series recordings":"Scheduled recordings");
            auto route=endpoint+(series?"SeriesTimers":"Timers");
            assert(url==route && verb=="GET");
            reply(R"({"Items":[{"Id":"T91","Name":"Mountain"},{"Id":"../bad","Name":"Hidden"}]})");
            assert(h.page.rows.size()==2);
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
    h.home();click("Connectors");click("Plex");assert(h.page.hint=="Unable to request code");
    click("Request a new code");h.render(nullptr,3840,2160);
    plztv::LinkView link;
    assert(h.linkView(link) && link.service=="Plex" && link.code=="C0DE" && link.seconds>90 && link.seconds<=93);
    assert(presentedCode=="C0DE" && pairingHint.find("plex.tv/link")!=std::string::npos);
    h.input(PadButtons::Triangle);h.render(nullptr,3840,2160);
    assert(presentedCode=="PLAY" && issued==3);
    h.input(PadButtons::Circle);assert(!h.pairing.provider && h.page.title=="Connectors");
    assert(!h.linkView(link));
    click("Plex");h.pairing.expires={};h.pairing.waiting=true;
    assert(h.linkView(link) && link.code.empty());h.update();
    assert(!h.pairing.provider && h.page.hint.find("expired")!=std::string::npos);
    click("Request a new code");h.pairing.next={};h.update();
    assert(polls==1 && h.pairing.code=="PLAY");
    assert(h.linkView(link) && link.notice=="Waiting for approval");
    h.pairing.next={};h.update();
    assert(polls==2 && !h.pairing.provider && h.page.title=="Connectors" && cancelled>=3);
    assert(h.page.rows[0].badge=="Connected");h.home();
    server.qc_start=nullptr;server.qc_poll=nullptr;server.qc_cancel=nullptr;server.is_signed_in=nullptr;
    server.is_configured=[](){return 1;};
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
    dashboardChecks();discoveryChecks();musicChecks();
    h.start();h.update();assert(h.visible && h.page.homeFeed && h.dashboard && !h.dashboard->view.rows.empty());
    h.home();assert(h.page.rows[h.page.pos].label=="Home");
    {
        plz::Hub drawer;drawer.home();drawer.openDrawer();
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
    h.input(PadButtons::Up);assert(h.page.pos==0 && h.page.rows[0].label=="Pleazyng account");
    click("Libraries");h.input(PadButtons::Down);
    auto at=h.page.pos;
    h.input(PadButtons::Square);assert(h.overlay);
    h.input(PadButtons::Down);h.input(PadButtons::Right);
    assert(!h.overlay && h.page.title=="Libraries" && h.page.pos==at);
    h.input(PadButtons::Square);h.input(PadButtons::R1);h.input(PadButtons::Cross);
    assert(!h.overlay && h.page.title=="Settings");
    click("Appearance");click("Poster size");click("Comfortable");
    assert(h.page.title=="Appearance" && h.appearance.density==5);
    click("Reduce motion");click("Reduce transparency");click("Show clock");click("Poster badges");
    {plz::Hub restored;restored.load();auto a=restored.appearance;
        assert(a.density==5 && a.still && a.solid && !a.clock && !a.badges);}
    click("Restore appearance");assert(h.appearance.density==3 && !h.appearance.still);
    h.back();click("Startup section");click("Libraries");
    plz::Hub boot;boot.start();boot.update();
    assert(boot.visible && boot.page.title=="Libraries");
    click("Startup section");click("Home");
    h.home();assert(h.rail());h.input(PadButtons::R1);assert(h.page.rows[h.page.pos].label=="Settings");
    assert(h.page.rows.size()==std::size(pleazyng_tv_tabs));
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
    h.titleScreen(candidate);reply("bad image");click("Save for later");
    assert(h.picks.size()==1 && !h.validPick("evo://plex/video:0:512?key=private","Title"));
    assert(plz::readSmall("pleazyng-library.json",512*1024).find("neverPersist")==std::string::npos);
    {plz::Hub again;again.home();assert(again.picked("evo://plex/video:0:512"));}
    h.back();click("Saved picks");click("Remember me");click("Remove from picks");
    assert(h.picks.empty() && h.page.title=="Saved picks");h.back();
    click("Search");enter("series");assert(h.busy && !h.rail());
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
    h.home();click("Search");enter("series");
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
    h.input(PadButtons::TouchPad);enter("Offline Tale");
    assert(h.page.rows.size()==1 && h.page.rows.front().kind=="Reading");
    click("Offline Tale.txt");assert(h.reading);h.back();
    h.save();assert(plz::readSmall("pleazyng-library.json",512*1024).find("recentQueries")==std::string::npos);
    server.caps=EVO_PROVIDER_CAP_SEARCH;
    h.home();click("Search");enter("series");h.back();searchDone(1,&item,1,0,searchArg);assert(h.rail());
    h.home();click("Pleazyng account");click("Google Play");enter("tester");assert(secret);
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
    click("Change password");assert(secret);
    enter("sample-password-for-test");assert(secret);enter("new-sample-password");assert(secret);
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
    click("Pleazyng account");click("Google Play");enter("tester");enter("sample-password-for-test");
    reply("{\"handle\":\"tester\",\"token\":\""+token+"\"}");reply("{}");
    click("Sign out");assert(h.session.empty());reply("{}");h.back();
    click("Pleazyng account");click("Create account");click("Apple App Store");
    enter("reader");enter("test-new-password");enter("test-new-password");
    assert(url.find("register?store=apple")!=std::string::npos);
    reply("{\"handle\":\"reader\",\"token\":\""+token+"\",\"recoveryCode\":\"plr1-"+token+"\"}");
    assert(h.sensitive);click("Done");assert(!h.sensitive);
    click("Sign out other devices");click("Cancel");assert(!callback);
    click("Delete account");click("Confirm");enter("someone-else");assert(!callback);
    click("Check lifetime access");reply("{}",401);assert(h.session.empty());h.back();
    click("Multiview");assert(h.pin("evo://plex/v:42","Example"));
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
    click("Set server");enter("https://example.org/base/");assert(secret);
    enter("example-secret");assert(header=="X-Api-Key: example-secret");reply("{\"id\":1}");
    click("Search");enter("a & b");assert(url.find("a%20%26%20b")!=std::string::npos);
    reply(R"({"results":[{"id":51,"mediaType":"tv","name":"Sample show"}]})");
    click("Sample show");assert(!callback);click("Cancel");assert(!callback);
    click("Sample show");click("Request all seasons");
    assert(url=="https://example.org/base/api/v1/request" && post==R"({"mediaType":"tv","mediaId":51,"seasons":"all"})");
    reply("{}",201);h.back();click("Trending");h.back();reply("{}");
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
    h.back();click("BookOrbit");enter("https://books.example.org");enter("tester");assert(secret);enter("orbit-pass");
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
    click("OPDS with password");enter("https://catalog.example.org/");enter("test");assert(secret);enter("123");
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
    click("Podcasts");click("Subscribe");enter("https://example.org/feed");
    assert(header.empty() && post.empty());
    reply(R"(<rss><channel><item><title>Test</title><enclosure url="https://example.org/e.mp3"/></item></channel></rss>)");
    click("Save episodes");click("Test");assert(url=="https://example.org/e.mp3" && header.empty());
    reply("mp3");assert(h.page.hint=="Saved in Downloads");h.back();
    click("Automatic downloads");click("Latest 3");
    h.syncTick();assert(!h.busy && url=="https://example.org/feed");
    reply(R"(<rss><channel><item><title>Test</title><enclosure url="https://example.org/e.mp3"/></item>
      <item><title>New</title><enclosure url="https://example.org/new.mp3"/></item></channel></rss>)");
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
        assert(range=="Range: bytes=0-2097151");reply(std::string(2097152,'x'),206);
        assert(range=="Range: bytes=2097152-2097155");reply("last",206);
        assert(h.page.hint=="Saved in Downloads");h.back();
        for(bool emby:{false,true}){
            film->provider=emby?"emby":"jellyfin";film->id="i:episode";film->title=emby?"Drama":"Comedy";
            h.titleScreen(film);click("Download");
            auto endpoint=emby?"https://emby.example.org/emby":"https://jelly.example.org/media";
            assert(url==std::string(endpoint)+(emby?"/Users/user2":"/Users/user1")+"/Items/episode?Fields=MediaSources,Path");
            reply(R"({"Id":"episode","CanDownload":false,"Container":"mkv","Size":1234})");
            assert(!callback && !h.busy);
            click("Download");
            reply(R"({"Id":"episode","Path":"https://invalid.example/evil.mp4","MediaSources":[{"Size":5}]})");
            assert(url==std::string(endpoint)+"/Items/episode/Download" &&
                header==(emby?"X-Emby-Token: test":"Authorization: MediaBrowser test"));
            reply("12345");assert(h.page.hint=="Saved in Downloads");h.back();
        }
        h.collectLocal();int films=0;
        for(auto &c:h.localChoices)if(c.category=="Watch")++films;
        assert(films==3);
        click("Downloads");
        auto prefix=[](auto& r){return r.label.find("Feature - ")==0;};
        auto it=std::find_if(h.page.rows.begin(),h.page.rows.end(),prefix);
        assert(it!=h.page.rows.end());auto name=it->label;
        click(name);std::string file="Downloads/"+name;
        assert(Application::getInstance().played==file && plz::readSmall(file,3000000)==std::string(2097152,'x')+"last");
        h.input(PadButtons::Options);click("Cancel");assert(!plz::readSmall(file,3000000).empty());
        h.input(PadButtons::Options);click("Confirm");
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
    h.home();click("Settings");click("Playback");assert(h.autoFel && h.mosaic.keepPictures);
    click("Multiview recordings");assert(!h.mosaic.keepPictures);
    {plz::Hub restored;restored.load();assert(!restored.mosaic.keepPictures);}
    click("Multiview recordings");assert(h.mosaic.keepPictures);
    click("Dolby Vision Profile 7");
    assert(!felAuto);plz::Hub reload;reload.home();assert(!reload.autoFel);h.back();
    h.home();click("Games");click("Connect to Sunshine");enter("https://host.invalid/?token=x");
    assert(!h.pcMenu && h.sunshine.empty());
    assert(h.pcQuality.height==2160 && h.pcQuality.fps==60 && h.pcQuality.hevc);
    click("Direct stream quality");assert(h.pcQuality.height==1440);
    click("Frame rate");click("Video codec");
    {plz::Hub restored;restored.load();
        assert(restored.pcQuality.height==1440 && restored.pcQuality.fps==120 && !restored.pcQuality.hevc);}
    for(int height:{1080,720,2160}){click("Direct stream quality");assert(h.pcQuality.height==height);}
    click("Frame rate");click("Frame rate");click("Video codec");
    click("Connect to Sunshine");enter("127.0.0.1:1");
    assert(h.pcMenu && h.page.title=="Moonlight" && !h.game.live());
    h.input(PadButtons::Circle);assert(!h.pcMenu && h.page.title=="Game streaming");
    h.home();click("Games");click("Play Moonlight here");enter("https://games.example.net");
    assert(secret);std::string gateway(64,'b');enter(gateway.c_str());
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
}
