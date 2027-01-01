// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "library.hpp"
#include "playback_stats.h"
#include "dv_output.h"
#include "dv_hdmi.hpp"
#include "videoout_report.hpp"
#include "sony_hdmi.hpp"
#include "dv_sony_owner.hpp"
#include "dv_sony_driver.hpp"
#include "pdf.hpp"
#include "tabs.hpp"
#include "localization.hpp"
#include "tv.hpp"
#include "multiview.hpp"
#include "console_video.hpp"
#include "direct.hpp"
#include "game_shelf.h"
#include "resume_ticks.h"
#include "settings_backup.hpp"
#include "subtitle_store.hpp"
#include "playlist_edit.hpp"
#include "plex_address.h"
#include "stream_shortcuts.hpp"
#if __has_include("trakt_client.h")
#include "trakt_client.h"
#else
inline constexpr char plz_trakt_client[]="",plz_mal_client[]="",plz_simkl_client[]="",plz_mdblist_client[]="";
#endif
#include <fcntl.h>
#include <cerrno>
#include <chrono>
#include <ctime>
#include <set>
#include <deque>
#include <random>
#include <openssl/sha.h>
#include <openssl/rand.h>
#include "parental_controls.hpp"
#include "profiles.hpp"
#include "profile_credentials.h"
#include "party_socket.hpp"
#include "recording.hpp"
#include "evo_boot_log.h"
#include "evo_prev_run.h"
#include "evo_data_path.h"
#include "evo_keyboard.h"
#include "evo_net.h"
#include "evo_provider.h"
#include "cJSON.h"
#include "media_capability.h"
#include "private_gateway.hpp"
#include "companion_host.hpp"
#include "cast.hpp"
#include "cast_discovery.hpp"
#include "playback_tools.hpp"
#include "tempo.h"
#include "find_next_state.hpp"
#include "qrcodegen.h"
extern "C" {
#include <libavutil/base64.h>
}
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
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
extern "C" const char* pleazyng_plex_pin_client(void);
extern "C" const char *pleazyng_direct_plex_id(void);
extern "C" int pleazyng_plex_save_address(const char*,const char*,const char*);
extern "C" int pleazyng_plex_discover_auth(char*,size_t,char*,size_t);
extern "C" int pleazyng_plex_album(const char*,char*,size_t,char*,size_t);
extern "C" int pleazyng_plex_download(const char*,const char*);
extern "C" void pleazyng_secret_input(const char*,evo_keyboard_cb,void*,int);
extern "C" int sceSystemServiceLoadExec(const char*, const char**);

extern "C" unsigned pleazyng_neural_count(void);
extern "C" unsigned pleazyng_anvil_count(void);
extern "C" int pleazyng_source_sample(plz_source_stats*,plz_anvil_stats*);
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
    return cJSON_IsObject(item) ? cJSON_GetObjectItemCaseSensitive(item,name) : nullptr;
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
inline string readTail(const string& path,size_t max) {
    Archive::File file(std::fopen(path.c_str(),"rb"),std::fclose);
    if(!file || std::fseek(file.get(),0,SEEK_END))return {};
    long end=std::ftell(file.get());
    if(end<=0)return {};
    long start=end>static_cast<long>(max)?end-static_cast<long>(max):0;
    if(std::fseek(file.get(),start,SEEK_SET))return {};
    string data(static_cast<size_t>(end-start),0);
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
    string rating;
    bool video=false;
    string entry{},logo{};
    int remaining=0,videoHeight=0;
};
using TitlePtr=std::shared_ptr<TitleItem>;
#include "party.hpp"
struct Row {
    string label,detail,badge;Action choose;
    string cover{};
    TitlePtr item=nullptr;
    string kind{};
    int index=-1,year=0;
    bool completed=false;
    const char* icon="../icons/icon_folder.png";
    bool plexArt=false,settingChoice=false;
    int remaining=0;
    bool watched()const{
        if(!item)return completed;
        return !item->live && item->played && !(item->resume>0 && item->resume<item->duration);
    }
};
struct Browse {
    vector<Row> original;
    string kind,source,state,term,query,notice,summary,provider,parent;
    // A library owns the two recommendation shelves and the current tab.
    // Artwork still lives only in the visible gallery window.
    string library,libraryName,listScope,focusEntry;
    std::function<void(int)> receivedPage;
    int tab=1,control=-1,split=-1,settling=-1;
    std::chrono::steady_clock::time_point settleAt;
    vector<Row> ranked;
    // Only opaque catalog identities and positions survive a tab change.
    struct Anchor {string id;int index=0;};
    std::array<Anchor,6> anchors{};
    int sort=0;
    bool errors=false,musicView=false;
    int number=0;
};
enum class Route { Other, Locale, Rail, HomeLayout, LibraryLayout, SavedPicks, RemoteLibraries,
                   Report, Search, Settings, Setup, Requests, Profiles, Libraries, Rules, SearchResults, StartupPicker, LiveSources, LiveGrid, Podcasts };
struct Page {string title,hint;vector<Row> rows;int pos=0;std::shared_ptr<plztv::Details> details=nullptr;bool gallery=false,homeFeed=false;
    // Only Settings owns these read-only pane builders and the last projection.
    vector<Action> categories{};
    int previewAt=-1;
    unsigned previewGeneration=0;
    vector<plztv::Panel::Line> preview{};
    bool queryHistory=false,partyMenu=false,recordingPage=false;
    std::shared_ptr<plztv::Guide> guide=nullptr;
    int downloadFilter=0,listStart=-1,listFocus=0;
    bool transferList=false,trackQueue=false,profileGrid=false,profileAdd=false;
    string listSubtitle{},listDuration{},albumFormat{};
    int albumYear=0;
    std::shared_ptr<vector<std::pair<string,string>>> collectionIds{};
    int historyTab=-1,historyTabs=0;
    string historyCount{};
    std::function<void(plztv::Panel&)> historyImages{};
    unsigned queueStamp=0;
    string downloadsDir{},albumSource{},albumBase{},audioDirectory{};
    std::shared_ptr<Browse> browse=nullptr;
    Route route=Route::Other;
    int section=-1;
    bool sectionRoot=false,companionMenu=false,outputSheet=false,castPicker=false,castControls=false;
    string queryText{};
    std::chrono::steady_clock::time_point sheetOpened{};
    int key=0;
    bool keyboard=true,splitSearch=false;
    Action options{},find{},hold{};
    string galleryHelp{};
    bool plexServers=false,settingsChild=false,playbackPane=false;
    std::shared_ptr<plztv::ThemeDraft> editor;
    bool fitScreen=false,fitEditing=false,themeGrid=false,saverMenu=false,saverLibraries=false;
    plztv::SubtitleSample subtitleSample{};
    std::shared_ptr<const plztv::LinkView::Qr> destination;
    std::chrono::steady_clock::time_point plexRetry{};
    plztv::LinkView::Mode plexLink=plztv::LinkView::Mode::Active;
};
struct SonyDriverBootstrap {
    const uint32_t firmware=plzdv::SonyDevices::version();
    SonyDriverBootstrap(){
        if(plzdv::SonyDevices::dolbyFirmwareEligible(firmware))
            plzdv::sony::driver::installDriver();
    }
    const char *status()const{return plzdv::SonyDevices::dolbyFirmwareStatus(firmware);}
};
struct Hub {
    SonyDriverBootstrap sonyDriverBootstrap;
    // Network callbacks run on the main thread. A replaced screen owns none of
    // the previous screen's callbacks, including a late sign-in response.
    ~Hub(){clearProfileEntry();pendingPairs.erase(pairTicket);}
    unsigned generation=0;
    bool visible=false, busy=false,loaded=false;
    ProfileStore profileStore{evo_data_path("pleazyng-profiles.json")};
    bool profileStoreReady=false;
    string privatePairCode;
    string promptTitle;
    string appLanguage="en";
    vector<uint32_t> privateQr;
    int privateQrSize=0;
    vector<uint32_t> reportQr;
    int reportQrSize=0;
    Page page;
    vector<Page> history;
    std::function<void(string)> submit;
    string submitted;
    bool sensitive=false;
    string login,session,store="play",server,apiKey;
    bool lifetimeOwned=false;
    bool themeAccess()const{return !session.empty() && lifetimeOwned;}
    void clearAccount(){session.clear();login.clear();lifetimeOwned=false;}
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
#include "parental.hpp"
#include "profile_menu.hpp"
#include "home_controls.hpp"
#include "tv_navigation.hpp"
#include "home_feed.hpp"
#include "find_next.hpp"
#include "connectors.hpp"
    plzdv::SonyControl<> hdmiControl;
    static int64_t hdmiClock(){
        using namespace std::chrono;
        return duration_cast<milliseconds>(steady_clock::now().time_since_epoch()).count();
    }
    bool controlIdle(){
        auto wire=plzdv::wireReport();
        int state=pleazyng_dv_status().state;
        return !plzdv::bridgeReport().active() && !plzdv::sequenceReport().active() &&
               !pleazyng_dv_bars_active() && !wire.waiting() && wire.state!=plzdv::WireState::Submitted &&
               state!=PLZ_DV_ARMED && state!=PLZ_DV_PROCESSING;
    }
    struct DisplayCheck {
        plzdv::sony::Observation start;
        plzdv::BarRoute route;
    };
    std::optional<DisplayCheck> displayCheck;
    void saveDisplayCheck(const plzdv::sony::Observation& sample,const char *status,
                          const plzdv::BarReport *bars=nullptr){
        Json root(cJSON_CreateObject(),cJSON_Delete);
        if(!root){page.hint="Unable to prepare HDMI check";return;}
        const auto controller=plzdv::sony::inspect(sample,plzdv::bridgeReport());
        const auto& mode=sample.link.active;
        const auto& access=hdmiControl.report();
        auto number=[&](const char *key,double value){cJSON_AddNumberToObject(root.get(),key,value);};
        auto flag=[&](const char *key,bool value){cJSON_AddItemToObject(root.get(),key,cJSON_CreateBool(value));};
        number("schema",1);
        cJSON_AddStringToObject(root.get(),"check",status);
        cJSON_AddStringToObject(root.get(),"controller",controller.name());
        number("firmware",access.firmware);
        cJSON_AddStringToObject(root.get(),"dvDriverFirmwareStatus",sonyDriverBootstrap.status());
        number("hdmiError",access.hdmiError);number("iccError",access.iccError);
        number("edidRead",sample.read);number("edidBytes",sample.live.edid.size());
        number("vic",controller.vic);number("refresh",mode.mode.refresh);
        number("dynamicRange",mode.dynamicRange);flag("vrr",mode.flags&1);
        flag("stable",sample.stable);flag("allm",sample.live.allm);
        flag("tvLed",sample.live.allowsController(controller.vic));
        flag("hdmi14b",sample.live.legacy());number("dmVersion",sample.live.dmVersion);
        flag("controllerBound",controller.bound);
        const bool onboard=bars && bars->route==plzdv::BarRoute::Onboard;
        flag("dolbyVsifSubmitted",onboard && bars->revealed);
        flag("hardwareVerified",false);
        if(bars){
            cJSON_AddStringToObject(root.get(),"route",onboard?"onboard":"rehearsal");
            flag("managedQuery",bars->controller.managed);
            number("driverCalls",bars->controller.driverCalls);
            number("driverResult",bars->controller.driverResult);
            number("testVic",bars->vic);
            cJSON_AddStringToObject(root.get(),"result",plzdv::barName(bars->state));
            number("retired",bars->retired);
            number("initialCrc32",bars->crc[0]);number("steadyCrc32",bars->crc[1]);
            number("requests",bars->controller.sent);number("replies",bars->controller.replies);
            flag("revealed",bars->revealed);flag("restored",bars->restored);
            cJSON_AddStringToObject(root.get(),"error",plzdv::icc::reason(bars->controller.error));
        }
        const char *file=onboard?"pleazyng-hdmi-onboard.json":"pleazyng-hdmi-check.json";
        if(saveMeasurements(root.get(),file))page.hint=string(status)+". "+page.hint;
    }
    void checkDisplay(const plzdv::sony::Observation& menu){
        using namespace plzdv;
        if(!controlIdle() || displayCheck){page.hint="Stop the current test first.";return;}
        auto sample=sony::observe();
        const auto state=sony::displayState(sample.live,sample.link.active,sample.stable);
        if(state!=sony::State::Ready){
            const sony::Output why{state,0,0,false};
            saveDisplayCheck(sample,why.name());
            page.hint=string(why.detail())+" "+page.hint;
            return;
        }
        if(!sony::sameDisplay(menu,sample)){saveDisplayCheck(sample,"changed");return;}
        if(!startBars(sample.live,sample.link.active,BarRoute::Rehearsal)){
            saveDisplayCheck(sample,"could-not-start");return;
        }
        barsPending=false;
        displayCheck=DisplayCheck{std::move(sample),BarRoute::Rehearsal};
        page.hint="Checking 4K video for three seconds. Controller simulated. Circle cancels.";
    }
    void finishDisplayCheck(){
        if(!displayCheck || pleazyng_dv_bars_active())return;
        const auto bars=plzdv::barReport();
        const auto sample=plzdv::sony::observe();
        const bool same=plzdv::sony::sameDisplay(displayCheck->start,sample);
        const auto route=displayCheck->route;
        displayCheck.reset();
        if(bars.route!=route){page.hint="HDMI test replaced. No report saved.";return;}
        const bool passed=bars.state==plzdv::BarState::Ended && bars.retired>=2 &&
            bars.vic==plz_output_vic(&sample.link.active) && bars.revealed && bars.restored &&
            bars.controller.sent==5 && bars.controller.replies==5 &&
            bars.controller.error==plzdv::icc::Failure::None;
        const bool onboard=route==plzdv::BarRoute::Onboard;
        const char *status=!same?"changed":bars.state==plzdv::BarState::Cancelled?"cancelled":
            onboard?(passed?"controller accepted, verify capture":"controller test failed"):
                    (passed?"rehearsal passed":"rehearsal failed");
        saveDisplayCheck(sample,status,&bars);
    }
    void hdmiControlMenu(){
        auto previous=plzdv::bridgeReport();
        if(!(previous.onboard && previous.active()))hdmiControl.inspect();
        auto& r=hdmiControl.report();
        const auto sample=plzdv::sony::observe();
        const auto& tv=sample.live;
        const auto& liveMode=sample.link.active;
        auto output=plzdv::sony::inspect(sample,previous);
        bool active=previous.onboard && previous.active();
        show("Onboard HDMI",output.ready() || active?
            "Check access, rehearse, or arm the onboard transmitter.":
            "Check access, rehearse with normal video or test game mode. No Dolby signal is sent.");
        add("Back","Save measurements from Playback diagnostics.","",[this]{back();});
        auto access=[](int error){return error?"Error "+std::to_string(error):string("Opened");};
        add("HDMI driver","/dev/hdmi",access(r.hdmiError),[]{});
        add("HDMI controller","/dev/icc_hdmi",access(r.iccError),[]{});
        char version[16];
        std::snprintf(version,sizeof(version),"%x.%02x",unsigned(r.firmware>>24),unsigned((r.firmware>>16)&255));
        add("System version",!sonyDriverBootstrap.firmware?
            "Firmware unknown at startup. Using compatibility playback.":
            plzdv::SonyDevices::dolbyFirmwareEligible(sonyDriverBootstrap.firmware)?
            "Firmware eligible for testing. Check Onboard Dolby Vision for display readiness.":
            "Using compatibility playback. Dolby Vision testing requires 13.60, 14.00, 14.10, 14.20 or 14.22. Game mode is separate.",
            r.firmware?version:"Unknown",[]{});
        auto rehearse=[this,sample](bool direct){
            auto last=plzdv::bridgeReport();
            if(last.rehearsal && last.active()){plzdv::stopBridge();back();return;}
            const auto now=plzdv::sony::observe();
            bool started=plzdv::sony::sameDisplay(sample,now) && controlIdle() &&
                plzdv::armRehearsal(now.live,now.link.active,direct);
            back();
            page.hint=started?"Play a 4K Dolby Vision movie within 60 seconds. Save measurements after playback.":
                "Stop other tests. Use fixed 4K SDR at 23.976, 24, 29.97, 50 or 59.94 Hz with a Standard Dolby Vision display.";
        };
        bool running=previous.rehearsal && previous.active();
        add("Rehearse onboard Dolby Vision",previous.rehearsal && previous.shown?
            std::to_string(previous.shown)+" normal pictures shown. Controller simulated.":
            "Test up to 2,880 decoded frames with normal video. No Dolby signal leaves the console.",
            running?"Stop":previous.rehearsal?plzdv::bridgeName(previous.state):"Arm",[rehearse]{rehearse(false);});
        if(!running)add("Rehearse with direct buffers",
            "Also pack into a separate 192 or 128 MiB VideoOut allocation if available. The TV keeps showing normal video.",
            "Arm",[rehearse]{rehearse(true);});
        if(tv.legacy())add("HDMI 1.4b","This TV requests the older Dolby Vision packet. Use fixed 4K SDR and full RGB.",
            tv.allowsController(plz_output_vic(&liveMode))?"Timing matched":"Check timing",[]{});
        if(active || output.ready()){
            add("Onboard Dolby Vision",active?"Stop output and restore the display.":
                "Requires exclusive FLAVA3 output. Play a 4K Dolby Vision title within 60 seconds.",
                active?"Stop":"Arm",[this,sample]{
                    auto report=plzdv::bridgeReport();
                    if(report.onboard && report.active()){plzdv::stopBridge();back();return;}
                    const auto now=plzdv::sony::observe();
                    bool armed=controlIdle() && plzdv::sony::sameDisplay(sample,now) &&
                        plzdv::armTransmitter(now.live,now.link.active);
                    back();
                    page.hint=armed?"Play a supported 4K title within 60 seconds.":
                        "Stop other tests. Check the display, 4K SDR timing and controller access.";
                });
        }else add("Onboard Dolby Vision",output.detail(),"Unavailable",[]{});
        auto pattern=[this,sample](plzdv::BarRoute route){
            const auto now=plzdv::sony::observe();
            barsPending=controlIdle() && plzdv::sony::sameDisplay(sample,now) &&
                plzdv::startBars(now.live,now.link.active,route);
            if(!barsPending)page.hint="No test started. Check the 4K SDR mode, Dolby display and controller availability.";
            else if(route==plzdv::BarRoute::Onboard){
                barsPending=false;
                displayCheck=DisplayCheck{now,route};
                page.hint="Running onboard test bars. Circle stops and saves the report.";
            }else page.hint="Checking the simulated controller for three seconds. The menu stays visible.";
        };
        const auto last=plzdv::barReport();
        auto badge=[&](plzdv::BarRoute route){
            return last.route==route?plzdv::barName(last.state):"Start";
        };
        add("Rehearse test bars","Test the controller and 4K carrier without a movie. No Dolby signal is sent.",
            badge(plzdv::BarRoute::Rehearsal),[pattern]{pattern(plzdv::BarRoute::Rehearsal);});
        if(!active && output.ready()){
            add("Onboard test bars","Send a Dolby signal and 4K test pattern for 30 seconds. No movie needed.",
                badge(plzdv::BarRoute::Onboard),[this,pattern]{
                    show("Onboard test bars","Start the HDMI capture first. Circle stops the test.");
                    add("Cancel","Keep the current display.","",[this]{back();});
                    add("Send for 30 seconds","Use the onboard transmitter with exclusive control.","Start",
                        [this,pattern]{back();pattern(plzdv::BarRoute::Onboard);});
                });
        }
        if(previous.rehearsal || previous.onboard){
            auto& stats=previous.controller;
            add("Controller replies",previous.rehearsal?"Simulated HDMI controller":
                stats.managed?"Display driver query":"Onboard HDMI controller",
                std::to_string(stats.replies)+" / "+std::to_string(stats.sent),[]{});
            if(stats.error!=plzdv::icc::Failure::None)
                add("Controller error",plzdv::icc::reason(stats.error),"",[]{});
        }
        add("Check display and save","Check live HDMI and rehearse 4K bars for three seconds. Saves a local report. No Dolby signal is sent.",
            "Start",[this,sample]{checkDisplay(sample);});
        bool ready=sample.stable && controlIdle() && hdmiControl.eligible(tv,liveMode);
        if(!ready){
            add("ALLM control unavailable","Use firmware 13.60 or 14.22, a Standard DV TV with ALLM, and fixed 4K60 SDR. Check driver access and stop other tests.","",[]{});
            return;
        }
        page.hint="Set ALLM and VRR off in system settings first. The test ends with ALLM off. Circle cancels.";
        add("Test game mode for six seconds","Requests ALLM off, on and off again. The TV may switch picture mode.","Start",[this,sample]{
            const auto now=plzdv::sony::observe();
            if(!controlIdle() || !plzdv::sony::sameDisplay(sample,now) ||
               !hdmiControl.start(now.live,now.link.active,hdmiClock())){
                page.hint="HDMI test could not start. Check the display and save measurements.";
                return;
            }
            page.hint="ALLM off. Watch the TV game mode indicator. Circle cancels.";
        });
    }
    void closeControl(){
        hdmiControl.cancel(hdmiClock());
        back();
        page.hint=string(hdmiControl.report().status())+". Save measurements. Only a capture can confirm the packets.";
    }
    unsigned dvProbeRate=0;
    bool barsPending=false;
    void playbackDiagnostics(){
        show("Playback diagnostics","Last measurements on this console. FEL counts reset for each foreground playback.");
        auto refresh=[this]{back();playbackDiagnostics();};
        int range=0,w=0,h=0;
        auto display=pleazyng_last_display(&range,&w,&h);
        string mode=display==1?"HDR10":display==2?"SDR  /  HDR10 unavailable":
                    display==3?"SDR  /  HDR output off":display==4?"SDR":"No video observed";
        add("Player output",mode,"Scanout",refresh);
        string screen=range==1?"SDR":range==2?"HDR":"Unknown";
        if(w>0 && h>0)screen+="  /  "+std::to_string(w)+" x "+std::to_string(h);
        add("Display status",screen,"VideoOut",refresh);
        auto external=plzdv::bridgeReport();
        if(external.profile==7 && external.shown){
            add("Bridge Profile 7",std::to_string(external.felShown)+" of "+
                std::to_string(external.shown)+" unique pictures used FEL reconstruction.",
                external.rehearsal?"Rehearsal":external.active()?"Playing":"Last run",refresh);
        }
        add("Profile 7 frames retired",std::to_string(pleazyng_fel_count(1))+" reconstructed  /  "+
            std::to_string(pleazyng_fel_count(0))+" base layer. App-side VideoOut completions only.","FEL",refresh);
        auto dv=pleazyng_dv_status();
        string result="Use the next eligible Profile 5, 7 or 8 frame. No pixels are saved.";
        if(dv.state==PLZ_DV_ARMED)result="Waiting for a reconstructed Dolby Vision picture";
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
            [this,refresh]{
                int read=0;
                auto link=pleazyng_videoout_link();
                std::optional<unsigned> vic;
                if(!link.active.modeRc)vic=plz_output_vic(&link.active);
                plzdv::requestProbe(liveSink(read),dvProbeRate,vic);
                refresh();
            });
        const auto sampleLink=plzdv::sony::observe();
        const auto& live=sampleLink.live;
        const auto& link=sampleLink.link;
        const auto& active=link.active;
        const int read=sampleLink.read;
        auto output=plzdv::sony::inspect(sampleLink,external);
        add("Dolby Vision HDMI",output.detail(),
            output.ready()?"Ready":output.state==plzdv::sony::State::Submitted?"Submitted":
            output.state==plzdv::sony::State::Armed?"Armed":"Unavailable",refresh);
        plz_anvil_stats sample{};
        const bool measured=pleazyng_anvil_sample(&sample);
        if(measured && sample.frames){
            auto ms=[](int64_t us){return std::to_string(us/1000)+"."+std::to_string((us%1000)/100)+" ms";};
            string model=sample.quality==PLZ_ANVIL_COMPACT_QUALITY?"ANVIL-Compact":
                sample.quality==2 || sample.quality==4?"ANVIL-M":"ANVIL-S";
            if(sample.quality==PLZ_PIXEL_QUALITY)model="Neural Pixel";
            else if(sample.quality==3 || sample.quality==4)model+=" Fast";
            add(model+"  "+std::to_string(sample.width)+" x "+std::to_string(sample.height),
                ms(sample.latest)+" last attempt  /  "+ms(sample.interval)+" source interval",
                sample.latest>sample.interval?"Late":"In budget",refresh);
            if(sample.graph_width && sample.graph_height)
                add("Model input",sample.quality==PLZ_PIXEL_QUALITY?"Source dimensions used for inference":"Padded dimensions used for inference",
                    std::to_string(sample.graph_width)+" x "+std::to_string(sample.graph_height),refresh);
            add(sample.quality==PLZ_PIXEL_QUALITY?"Pixel timing":"ANVIL timing",ms(sample.total/sample.frames)+" average per attempt  /  "+ms(sample.maximum)+" slowest",
                std::to_string(sample.aborted)+" stopped  /  "+std::to_string(sample.late)+" late of "+std::to_string(sample.frames),refresh);
            add(sample.quality==PLZ_PIXEL_QUALITY?"Pixel blends":"ANVIL corrections",std::to_string(sample.frames-sample.aborted)+" applied",
                std::to_string(sample.skipped)+" skipped during recovery",refresh);
        }else if(!measured)add("ANVIL","No model attempts measured this session","",refresh);
        if(measured){
            if(sample.pixel_recovery)
                add("Neural Pixel recovery",std::to_string(sample.pixel_recovery)+" full-resolution blends",
                    std::to_string(sample.pixel_recovery_late)+" late",refresh);
            add(sample.quality==PLZ_PIXEL_QUALITY?"Pixel provider":"ANVIL providers",std::to_string(sample.gpu_applied)+" GPU  /  "+
                std::to_string(sample.cpu_applied)+" CPU corrections",
                std::to_string(sample.unavailable)+" unavailable",refresh);
        }
        bool found=false;
        const auto grid=mosaic.gridStats();
        if(auto overlap=Mosaic::overlap(grid);overlap>0)
            add("Multiview overlap","Time with all four panes submitting pictures",std::to_string(overlap)+" ms",refresh);
        for(int i=0;i<4;i++){
            const auto& s=grid[i];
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
        add("Main HDMI output",plzdv::outputTiming(active),
            active.capsRc?"PQ unknown":(active.capabilities&PLZ_VO_CAPABILITY_BT2020_PQ)?
                "PQ supported":"PQ unavailable",refresh);
        if(link.requested)add("Refresh request",link.configureRc?"VideoOut declined the request":
            link.flips?plzdv::outputTiming(link.settled):"Waiting for the first frame",plzdv::rateStatus(link),refresh);
        if(auto token=pleazyng_dv_observed_token();token && link.probe.token==token){
            add("After compatibility flip",plzdv::outputTiming(link.probe.after),
                plz_same_timing(&link.probe.before,&link.probe.after)?"Stable timing":"Changed or unknown",refresh);
        }
        add("Onboard HDMI","Rehearse Dolby output with normal video or check Sony HDMI controls.",
            external.onboard?plzdv::bridgeName(external.state):
            external.rehearsal?(external.active()?"Rehearsing":plzdv::bridgeName(external.state)):
                hdmiControl.report().status(),[this]{hdmiControlMenu();});
        if(external.rehearsal || external.onboard)external={};
        add("External Dolby Vision",external.active()?
            "Stop the inline controller before leaving the movie. Menus and subtitles are hidden.":
            "Requires an inline HDMI packet inserter and a live RGB capture.",
            external.active()?"Stop":plzdv::bridgeName(external.state),[this,refresh]{
                if(plzdv::bridgeReport().active()){
                    auto run=plzdv::bridgeReport();
                    if(run.rehearsal || run.onboard){page.hint="Stop the onboard test first.";return;}
                    plzdv::stopBridge();refresh();return;
                }
                show("External Dolby Vision","Start the inline controller first. Packed video looks distorted without it. No menus or subtitles during playback.");
                add("Cancel","Keep normal playback.","",[this]{back();});
                auto arm=[this,refresh](bool direct){
                    int status=0;
                    auto sink=liveSink(status);
                    auto active=pleazyng_videoout_link().active;
                    bool ok=direct?plzdv::armDirect(sink,active):plzdv::armBridge(sink,active);
                    back();refresh();
                    if(!ok)page.hint="Stop other tests. Check the live Standard Dolby Vision EDID and fixed 4K SDR at 23.976, 24, 29.97, 50 or 59.94 Hz.";
                    else page.hint="Play within 60 seconds. Stop the controller before closing playback.";
                };
                add("Arm for next movie","Play a 4K Dolby Vision title within 60 seconds. Use fixed 4K SDR and full RGB.","Arm",[arm]{arm(false);});
                add("Try direct video buffers","Experimental. Requests 192 MiB, then 128 MiB. Uses normal copies if declined.","Arm",[arm]{arm(true);});
            });
        auto bars=plzdv::barReport();
        add("4K HDMI test bars","30 seconds of packed RGB for an analyzer or an inline Dolby packet inserter.",
            bars.route==plzdv::BarRoute::External?plzdv::barName(bars.state):"Review",[this,refresh]{
                show("4K HDMI test bars","The picture may look distorted. Circle stops the test. No Dolby packet is sent by the console.");
                add("Cancel","Keep the current display.","",[this]{back();});
                add("Show for 30 seconds","Use fixed 4K SDR and full RGB. Start capture first.","Start",[this,refresh]{
                    int status=0;
                    auto sink=liveSink(status);
                    bool ok=plzdv::startBars(sink,pleazyng_videoout_link().active);
                    barsPending=ok;
                    back();refresh();
                    if(!ok)page.hint="Check the live Standard Dolby Vision EDID and fixed 4K SDR at 23.976, 24, 29.97, 50 or 59.94 Hz. Stop other tests.";
                });
            });
        auto wire=plzdv::wireReport();
        auto run=plzdv::sequenceReport();
        const bool sampling=run.analyzer && run.active();
        add("HDMI analyzer frame",run.analyzer?
            std::to_string(run.count)+" / 24 samples  ·  "+plzdv::sequenceName(run.state):
            wire.waiting()?"Play a matching Dolby Vision clip within 60 seconds.":
            wire.state==plzdv::WireState::Retired?"Save diagnostics to compare the frame with your HDMI capture.":
            "Send one packed picture to an external analyzer. No Dolby vendor packet.",
            wire.waiting() || sampling?"Cancel":run.analyzer?"Review":plzdv::wireName(wire.state),[this,refresh]{
                auto active=plzdv::sequenceReport();
                if(active.active() && active.analyzer){plzdv::stopSequence();refresh();return;}
                auto current=plzdv::wireReport();
                if(current.waiting()){plzdv::cancelWire();refresh();return;}
                if(current.state==plzdv::WireState::Submitted){refresh();return;}
                show("HDMI analyzer frame","Start capture first. Packed pictures can look distorted. The console sends no Dolby vendor packet.");
                add("Cancel","Keep normal playback.","",[this]{back();});
                add("Send one test frame","Use SDR output and a Standard Dolby Vision display. Play a matching clip within 60 seconds.",
                    "Arm",[this,refresh]{
                        int status=0;
                        auto sink=liveSink(status);
                        bool armed=plzdv::armWire(sink,pleazyng_videoout_link().active);
                        back();refresh();
                        if(!armed)page.hint="Stop other tests and check the live display, SDR output and 1080p or 4K timing.";
                    });
                add("Send 24 test frames","For a lossless analyzer. Play a Dolby Vision clip in fixed 4K SDR. Stops after 60 seconds.",
                    "Arm",[this,refresh]{
                        int status=0;
                        auto sink=liveSink(status);
                        bool armed=plzdv::armAnalyzerSequence(sink,pleazyng_videoout_link().active);
                        back();refresh();
                        if(!armed)page.hint="Stop other tests and check for Standard Dolby Vision and fixed 4K SDR at 23.976, 24, 29.97, 50 or 59.94 Hz.";
                    });
            });
        if(run.analyzer)run={};
        string progress=std::to_string(run.count)+" / "+std::to_string(run.samples.size());
        if(run.vic)progress+="  ·  VIC "+std::to_string(run.vic);
        if(run.virtualSink)progress+="  ·  Virtual TV";
        else if(run.count)progress+="  ·  "+std::to_string(run.stableTiming)+" timing matches";
        add("Simulate Dolby Vision HDMI",sampling?"Stop the analyzer sequence before simulating.":run.state==plzdv::SequenceState::Idle?
            "Sample 24 pictures during playback. Uses a virtual TV if needed. May slow playback.":
            progress+"  ·  "+plzdv::sequenceName(run.state),sampling?"Busy":run.active()?"Stop":run.count?"Run again":"Start",
            [this,refresh]{
                auto current=plzdv::sequenceReport();
                if(current.active() && current.analyzer){refresh();return;}
                if(current.active())plzdv::stopSequence();
                else{
                    int status=0;
                    auto connected=liveSink(status);
                    auto output=pleazyng_videoout_link();
                    plzdv::startSequence(connected,dvProbeRate,plz_output_vic(&output.active));
                }
                refresh();
            });
        auto liveModes=carrierModes(live,dv);
        const auto rates=plzdv::probeRates(live);
        auto selected=std::find(rates.begin(),rates.end(),dvProbeRate);
        if(selected==rates.end()){selected=rates.begin();dvProbeRate=0;}
        if(rates.size()>1){
            unsigned next=selected+1==rates.end()?0:*(selected+1);
            add("Carrier test refresh rate","Choose the timing for the next test. The console display mode stays unchanged.",
                dvProbeRate?std::to_string(dvProbeRate)+" Hz":"Auto",
                [this,next,refresh]{dvProbeRate=next;refresh();});
        }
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
        return plzdv::sony::readDisplay(read);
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
        plzdv::writeSequence(root.get(),plzdv::sequenceReport());
        const auto& r=hdmiControl.report();
        if(r.state!=plzdv::ControlState::Unchecked){
            auto *test=cJSON_CreateObject();
            if(!test || !cJSON_AddItemToObject(root.get(),"sonyHdmi",test)){
                cJSON_Delete(test);page.hint="Unable to save the HDMI test";return;
            }
            number(test,"firmware",r.firmware);
            number(test,"hdmiError",r.hdmiError);number(test,"iccError",r.iccError);
            number(test,"iccByte",r.iccByte);number(test,"vic",r.vic);
            number(test,"controlError",r.controlError);number(test,"offError",r.offError);
            number(test,"acknowledged",r.acknowledged);
            cJSON_AddStringToObject(test,"status",r.status());
            cJSON_AddItemToObject(test,"complete",cJSON_CreateBool(r.state==plzdv::ControlState::Complete));
            cJSON_AddItemToObject(test,"dolbyVsifSubmitted",cJSON_CreateFalse());
            cJSON_AddItemToObject(test,"hardwareVerified",cJSON_CreateFalse());
            const char *names[]={"offMs","onMs","restoredMs"};
            for(unsigned i=0;i<r.acknowledged;i++)number(test,names[i],double(r.atMs[i]));
            if(r.endedMs)number(test,"endMs",double(r.endedMs));
        }
        auto external=plzdv::bridgeReport();
        if(external.state!=plzdv::BridgeState::Idle){
            cJSON_AddStringToObject(root.get(),"dvBridgeStatus",
                external.rehearsal && external.state==plzdv::BridgeState::Playing?"Rehearsing":plzdv::bridgeName(external.state));
            number(root.get(),"dvBridgeVic",external.vic);
            number(root.get(),"dvBridgeProfile",external.profile);
            number(root.get(),"dvBridgeSurfaces",external.surfaces);
            number(root.get(),"dvBridgeQueued",external.queued);
            number(root.get(),"dvBridgeShown",external.shown);
            number(root.get(),"dvBridgeFelShown",external.felShown);
            number(root.get(),"dvBridgeHeld",external.held);
            number(root.get(),"dvBridgeSkipped",external.skipped);
            number(root.get(),"dvBridgeMetadataChanges",external.metadataChanges);
            number(root.get(),"dvBridgeMetadataCrc32",external.metadataCrc);
            cJSON_AddStringToObject(root.get(),"dvBridgeMarker",std::to_string(external.marker).c_str());
            if(external.shown)cJSON_AddStringToObject(root.get(),"dvBridgePtsUs",std::to_string(external.pts).c_str());
            cJSON_AddItemToObject(root.get(),"dvBridgeConsoleVsif",cJSON_CreateBool(external.signalAccepted));
            cJSON_AddItemToObject(root.get(),"dvBridgeOnboard",cJSON_CreateBool(external.onboard));
            auto flag=[&](const char *key,bool value){cJSON_AddItemToObject(root.get(),key,cJSON_CreateBool(value));};
            flag("dvBridgeRehearsal",external.rehearsal);
            flag("dvBridgeAutomatic",external.automatic);
            if(external.automatic){
                cJSON_AddStringToObject(root.get(),"dvOfferGeneration",std::to_string(external.generation).c_str());
                number(root.get(),"dvOfferEdidBytes",external.offerEdidBytes);
                cJSON_AddStringToObject(root.get(),"dvFirstAcceptedMarker",std::to_string(external.firstAcceptedMarker).c_str());
                number(root.get(),"dvFirstAcceptedReplies",external.firstReplies);
            }
            if(external.rehearsal || external.onboard){
                const auto& events=external.controller;
                flag("dvIccManaged",events.managed);
                if(events.managed){
                    number(root.get(),"dvIccDriverCalls",events.driverCalls);
                    number(root.get(),"dvIccDriverResult",events.driverResult);
                }
                flag("dvHdmi14b",external.legacy);
                number(root.get(),"dvBridgeDmVersion",external.dmVersion);
                number(root.get(),"dvIccRequests",events.sent);
                number(root.get(),"dvIccReplies",events.replies);
                number(root.get(),"dvIccNotifications",events.notifications);
                number(root.get(),"dvIccStale",events.stale);
                number(root.get(),"dvIccPolled",events.polled);
                number(root.get(),"dvIccLastId",events.lastId);
                number(root.get(),"dvIccRemoteStatus",events.remoteStatus);
                cJSON_AddStringToObject(root.get(),"dvIccError",plzdv::icc::reason(events.error));
            }
            flag("dvBridgeModelEnabled",external.modelEnabled);
            flag("dvBridgeModelRevealed",external.modelRevealed);
            flag("dvBridgeModelRestored",external.modelRestored);
            flag("dvBridgeDirectRequested",external.directRequested);
            flag("dvBridgeDirectOffered",external.directOffered);
            number(root.get(),"dvBridgeDirectRc",external.directRc);
            number(root.get(),"dvBridgeDirectFrames",external.directFrames);
            number(root.get(),"dvBridgeSpanUs",double(external.spanUs));
            number(root.get(),"dvBridgeSourceUs",double(external.sourceUs));
            number(root.get(),"dvBridgeLongestGapUs",double(external.longestGapUs));
            number(root.get(),"dvBridgeOverInterval",external.overBudget);
            number(root.get(),"dvBridgeMissedNextPts",external.missedNextPts);
            number(root.get(),"dvBridgeMaxLateUs",double(external.maxLateUs));
            number(root.get(),"dvBridgeMaxEarlyUs",double(external.maxEarlyUs));
            number(root.get(),"dvBridgeMinIntervalUs",double(external.minIntervalUs));
            number(root.get(),"dvBridgeMaxIntervalUs",double(external.maxIntervalUs));
        }
        auto bars=plzdv::barReport();
        if(bars.state!=plzdv::BarState::Idle){
            cJSON_AddStringToObject(root.get(),"dvBarsStatus",plzdv::barName(bars.state));
            number(root.get(),"dvBarsVic",bars.vic);
            number(root.get(),"dvBarsRetired",bars.retired);
            number(root.get(),"dvBarsInitialCrc32",bars.crc[0]);
            number(root.get(),"dvBarsSteadyCrc32",bars.crc[1]);
            const bool onboard=bars.route==plzdv::BarRoute::Onboard;
            const bool simulated=bars.route==plzdv::BarRoute::Rehearsal;
            cJSON_AddStringToObject(root.get(),"dvBarsRoute",onboard?"onboard":simulated?"rehearsal":"external");
            cJSON_AddItemToObject(root.get(),"dvBarsConsoleVsif",cJSON_CreateBool(onboard && bars.revealed));
            if(onboard || simulated){
                cJSON_AddItemToObject(root.get(),"dvBarsRevealed",cJSON_CreateBool(bars.revealed));
                cJSON_AddItemToObject(root.get(),"dvBarsRestored",cJSON_CreateBool(bars.restored));
                cJSON_AddItemToObject(root.get(),"dvBarsHdmi14b",cJSON_CreateBool(bars.legacy));
                number(root.get(),"dvBarsRequests",bars.controller.sent);
                number(root.get(),"dvBarsReplies",bars.controller.replies);
                cJSON_AddStringToObject(root.get(),"dvBarsError",plzdv::icc::reason(bars.controller.error));
            }
        }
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
        const auto sampleLink=plzdv::sony::observe();
        const auto& live=sampleLink.live;
        number(root.get(),"dvEdidLiveRead",sampleLink.read);
        number(root.get(),"dvEdidLive",int(live.status));
        auto ref=plzdv::probeReference(live);
        const auto& link=sampleLink.link;
        auto output=plzdv::sony::inspect(sampleLink,external);
        cJSON_AddItemToObject(root.get(),"dvControllerBound",cJSON_CreateBool(output.bound));
        number(root.get(),"dvDriverStartupFirmware",sonyDriverBootstrap.firmware);
        cJSON_AddStringToObject(root.get(),"dvDriverFirmwareStatus",sonyDriverBootstrap.status());
        cJSON_AddItemToObject(root.get(),"dvControllerReady",cJSON_CreateBool(output.ready()));
        cJSON_AddStringToObject(root.get(),"dvControllerStatus",output.name());
        number(root.get(),"dvControllerVic",output.vic);
        number(root.get(),"dvControllerEdidBytes",output.edidBytes);
        plzdv::writeLink(root.get(),link,pleazyng_dv_observed_token(),ref?ref->vic:0,plzdv::wireReport());
        if(ref){
            number(root.get(),"dvReferenceVic",ref->vic);
            number(root.get(),"dvReferenceRgbCrc32",ref->rgbCrc);
            // Keep the original int64 timestamp exact even for long sessions.
            auto pts=std::to_string(ref->pts);
            cJSON_AddStringToObject(root.get(),"dvReferencePts",pts.c_str());
        }
        auto exportSignals=[&](const plzdv::Sink& target,const char *key){
            if(dv.state!=PLZ_DV_PACKED || target.status!=plzdv::SinkStatus::Standard)return;
            auto* packets=cJSON_CreateArray();
            if(packets)cJSON_AddItemToObject(root.get(),key,packets);
            if(packets)for(unsigned vic:{16,31,32,33,34,93,94,95,96,97}){
                auto bytes=plzdv::signal(target,vic,dv.width,dv.height);
                if(!bytes || !bytes->intact())continue;
                plzdv::appendSignal(packets,*bytes);
            }
        };
        exportSignals(sink,"dvInfoFrames");
        exportSignals(live,"dvLiveInfoFrames");
        number(root.get(),"playerMode",display);number(root.get(),"videoOutRange",range);
        number(root.get(),"displayWidth",w);number(root.get(),"displayHeight",h);
        number(root.get(),"felReconstructed",pleazyng_fel_count(1));number(root.get(),"felBase",pleazyng_fel_count(0));
        plz_anvil_stats a{};
        auto cadence=[&](cJSON *o,const plz_cadence& c){
            number(o,"cadenceWindows",c.windows);
            number(o,"minMilliFps",c.min_milli_fps);number(o,"maxMilliFps",c.max_milli_fps);
        };
        plz_source_stats src{};
        if(pleazyng_source_sample(&src,&a)){
            auto *o=cJSON_CreateObject();
            if(!o){page.hint="Unable to prepare measurements";return;}
            cJSON_AddItemToObject(root.get(),"source",o);
            number(o,"width",src.width);number(o,"height",src.height);
            number(o,"frames",src.frames);number(o,"fel",src.fel);
            number(o,"midpoints",src.midpoints);number(o,"corrections",src.corrections);
            number(o,"breaks",src.breaks);number(o,"longestGapUs",src.longest);
            number(o,"spanUs",src.last-src.first);
            const uint64_t span=uint64_t(src.last_pts)-uint64_t(src.first_pts);
            cadence(o,src.cadence);
            number(o,"sourceSpanUs",span<(UINT64_C(1)<<53)?span:0);
        }
        if(a.frames || a.unavailable){
            auto *o=cJSON_CreateObject();
            if(!o){page.hint="Unable to prepare measurements";return;}
            cJSON_AddItemToObject(root.get(),a.quality==PLZ_PIXEL_QUALITY?"pixel":"anvil",o);
            number(o,"quality",a.quality);number(o,"width",a.width);number(o,"height",a.height);
            number(o,"graphWidth",a.graph_width);number(o,"graphHeight",a.graph_height);
            number(o,"frames",a.frames);number(o,"aborted",a.aborted);number(o,"skipped",a.skipped);number(o,"late",a.late);number(o,"slowestUs",a.maximum);
            number(o,"gpuApplied",a.gpu_applied);number(o,"cpuApplied",a.cpu_applied);
            number(o,"unavailable",a.unavailable);
            if(a.quality!=PLZ_PIXEL_QUALITY){
                number(o,"pixelRecovery",a.pixel_recovery);
                number(o,"pixelRecoveryLate",a.pixel_recovery_late);
            }
            number(o,"totalUs",a.total);number(o,"budgetUs",a.budget);
        }
        const auto grid=mosaic.gridStats();
        number(root.get(),"gridOverlapMs",Mosaic::overlap(grid));
        for(int i=0;i<4;i++){
            const auto& s=grid[i];
            if(!s.decoded)continue;
            auto *o=cJSON_CreateObject();
            if(!o){page.hint="Unable to prepare measurements";return;}
            cJSON_AddItemToArray(panes,o);
            number(o,"pane",i+1);number(o,"width",s.width);number(o,"height",s.height);
            number(o,"decoded",s.decoded);number(o,"submitted",s.submitted);number(o,"native",s.nativeFrames);
            number(o,"directTextures",s.direct);
            number(o,"uhdSubmitted",s.uhdSubmitted);number(o,"sourceBreaks",s.sourceBreaks);
            number(o,"recovered",s.recovered);number(o,"longestGapMs",s.longestGap);number(o,"spanMs",s.span);number(o,"sourceSpanMs",s.sourceSpan);
            cadence(o,s.cadence);
        }
        saveMeasurements(root.get(),"pleazyng-playback.json");
    }
    bool saveMeasurements(cJSON *root,const char *file){
        string path=evo_data_path(file),tmp=path+".tmp",data=asJson(root);
        auto *out=data.empty()?nullptr:std::fopen(tmp.c_str(),"wb");
        bool ok=out && std::fwrite(data.data(),1,data.size(),out)==data.size();
        if(out)ok=std::fclose(out)==0 && ok;
        if(!ok || std::rename(tmp.c_str(),path.c_str())){
            std::remove(tmp.c_str());page.hint="Could not write playback measurements";return false;
        }
        page.hint="Saved "+path;return true;
    }
    VideoPolicy videoPolicy;
    void videoChoices(){
        for(int row=0;row<3;row++){
            const char* label=row==0?"When I press Play":row==1?"Quality at home":"Quality away from home";
            const int selected=row==0?int(videoPolicy.last):row==1?videoPolicy.home:videoPolicy.away;
            auto name=[row](int value)->const char*{
                if(!row)return value?"Last choice":"Best available";
                return value<0?"Same as default quality":videoPreset(value)->label;
            };
            add(label,"",name(selected),[this,row,label,selected,name]{
                show(label,row?"Original plays the file directly. A lower limit may require server transcoding.":
                               "Choose which version plays when a title has multiple editions.");
                auto option=[this,row,selected,name](int value){
                    if(value==selected)page.pos=int(page.rows.size());
                    add(name(value),"",value==selected?"Selected":"",[this,row,value]{
                        auto prior=videoPolicy;
                        if(row==0)videoPolicy.last=value!=0;
                        else (row==1?videoPolicy.home:videoPolicy.away)=value;
                        if(!persistActiveProfilePreferences()){
                            videoPolicy=prior;page.hint="Could not save playback settings.";return;
                        }
                        back();
                    });
                };
                if(!row){option(0);option(1);return;}
                if(row==2)option(-1);
                for(const auto& preset:videoPresets)option(preset.kbps);
            });
        }
    }
    PlaybackSteps steps;
    bool setPlaybackSteps(const PlaybackSteps& next){
        if(!PlaybackSteps::allowed(next.forward) || !PlaybackSteps::allowed(next.backward) ||
           (next.intro!=-1 && next.intro!=1 && next.intro!=2))return false;
        const auto old=steps;steps=next;
        if(!persistActiveProfilePreferences()){
            steps=old;page.hint="Could not save playback settings.";return false;
        }
        activeSteps=steps;return true;
    }
    void playbackSettings(bool remember=true,int focus=0){
        show("Playback","Changes take effect when opening a video",remember);
        if(projectingSettings || (!history.empty() && history.back().route==Route::Settings)){
            page.playbackPane=true;
            videoChoices();
            auto* service=Application::getInstance().getSettingsService();
            string data;
            Json doc(service && service->exportPortableSettings(data)?
                     cJSON_ParseWithLength(data.data(),data.size()):nullptr,cJSON_Delete);
            auto automatic=toggle("autoPlayNext","Play the next episode by itself");
            int next=doc?playerChoiceIndex(doc.get(),automatic):-1;
            if(next>=0)add(automatic.label,"",next?"On":"Off",[this,automatic,next]{
                if(changePlayerChoice(automatic,!next))playbackSettings(false,page.pos);
            });
            bool intro=steps.segment(true,doc?intField(doc.get(),"skipSegments",1):1)==2;
            add("Skip intros by itself","",intro?"On":"Off",[this,intro]{
                auto updated=steps;updated.intro=intro?1:2;
                if(setPlaybackSteps(updated))playbackSettings(false,page.pos);
            });
            for(bool forward:{true,false}){
                auto seconds=std::abs(steps.delta(forward));
                add(forward?"Skip forward":"Skip back","",std::to_string(seconds)+" s",[this,forward,seconds]{
                    show(forward?"Skip forward":"Skip back","Choose the amount to seek with the D-pad.");
                    for(int n:PlaybackSteps::seconds){
                        if(n==seconds)page.pos=int(page.rows.size());
                        add(std::to_string(n)+" s","",n==seconds?"Selected":"",[this,forward,n]{
                            auto updated=steps;(forward?updated.forward:updated.backward)=n;
                            if(setPlaybackSteps(updated))back();
                        });
                    }
                });
                page.rows.back().kind=forward?"seek-forward":"seek-back";
            }
            add("Video and HDR","","",[this]{playerOptions(true,true,0,SoundGroup::Video);});
            add("Sound output","","",[this]{playerOptions(true,true,0,SoundGroup::Output);});
            add("Advanced","","",[this]{advancedPlayback();});
            page.pos=std::clamp(focus,0,int(page.rows.size())-1);
            return;
        }
        diagnosticRows();
    }
    void advancedPlayback(bool remember=true,int focus=0){
        show("Advanced","Playback and display preferences",remember);
        page.settingsChild=history.size()>=2 && history[history.size()-2].route==Route::Settings;
        diagnosticRows();
        page.pos=std::clamp(focus,0,int(page.rows.size())-1);
    }
    void refreshDiagnostics(){
        if(page.settingsChild)advancedPlayback(false,page.pos);
        else playbackSettings(false);
    }
    void diagnosticRows(){
        add("Playback diagnostics","Display mode, ANVIL timing and Multiview frame counts","",[this]{playbackDiagnostics();});
        add("Dolby Vision","Reconstruct Profile 7 FEL and request onboard Dolby Vision when available",autoFel?"Auto":"Off",[this]{
            autoFel=!autoFel;pleazyng_fel_set(autoFel);save();refreshDiagnostics();
        });
        add("Multiview recordings",mosaic.keepPictures?"Buffer under load to retain frames. Live streams follow broadcast time.":
            "Catch up to the playback clock by skipping late pictures.",mosaic.keepPictures?"Keep frames":"Catch up",[this]{
                mosaic.keepPictures=!mosaic.keepPictures;save();refreshDiagnostics();
            });
        add("Profile 7 frames retired this playback",std::to_string(pleazyng_fel_count(1))+" reconstructed  /  "+
            std::to_string(pleazyng_fel_count(0))+" base layer. App-side VideoOut completions only","Experimental",[]{
        });
        add("Motion smoothing","Neural and ANVIL in player settings   /   "+std::to_string(pleazyng_anvil_count())+" ANVIL frames",
            std::to_string(pleazyng_neural_count())+" generated",[]{
            if(auto sm=Application::getInstance().getScreenManager())sm->navigateTo(ScreenId::Settings);
        });
        add("Playback behavior","Resume, next episode, intros, credits and buffering","",[this]{playerOptions(false);});
    }
    PlzParametric correction{};
    bool saveCorrection(const string& profile,const PlzParametric& next){
        if(!profileStoreReady || profile.empty() || profile!=profileStore.activeId() || !plz_valid_param(&next))return false;
        auto previous=correction;correction=next;
        if(persistActiveProfilePreferences())return true;
        correction=previous;return false;
    }
    PortableSettings portableSettings()const{
        PortableSettings value;
        value.appLanguage=appLanguage;
        value.catalogList=catalogList;
        value.homeKeys=homeKeys;
        value.foldedTabs.assign(foldedTabs.begin(),foldedTabs.end());
        value.libraryDensity=appearance.density;value.display=appearance.display;
        value.textSize=appearance.textSize;
        value.reduceTransparency=appearance.solid;
        value.reduceMotion=appearance.still;
        value.strongFocus=appearance.strongFocus;
        value.homeClock=appearance.clock;
        value.clockFormat=static_cast<int>(appearance.clockFormat);
        value.titleLogos=appearance.logos;
        value.qualityBadges=appearance.quality;
        value.unwatchedCounts=appearance.counts;
        value.posterBadges=appearance.badges;
        value.streaming=padControls;
        value.video=videoPolicy;
        value.steps=steps;
        value.correction=correction;value.nightMode=nightMode;value.subtitleOrder=subtitleOrder;
        value.directHeight=pcQuality.height;
        value.directFps=pcQuality.fps;
        value.directHevc=pcQuality.hevc;
        value.keepPictures=mosaic.keepPictures;
        value.autoFel=autoFel;
        value.tvChannelOrder=tvChannelOrder;
        value.groupByServer=groupByServer;
        value.rotateHome=rotateHome;
        value.startup=startup;
        value.homeOrder=homeOrder;
        value.hiddenBands.assign(hiddenBands.begin(),hiddenBands.end());
        return value;
    }
    bool applyPortableSettings(const PortableSettings& value){
        if(!i18n::supportsLanguage(value.appLanguage.c_str()))return false;
        bool validStartup=false;
        for(const char* option:plztv::startup)if(value.startup==option){validStartup=true;break;}
        if(!validStartup)return false;
        auto* player=value.hasPlayerSettings?Application::getInstance().getSettingsService():nullptr;
        string previousPlayer;
        if(value.hasPlayerSettings &&
           (!player || !player->validatePortableSettings(value.playerSettingsJson) ||
            !player->exportPortableSettings(previousPlayer)))return false;
        PortableSettings previous=portableSettings();
        applyNativeProfilePreferences(value);
        if(value.hasPlayerSettings && !player->importPortableSettings(value.playerSettingsJson)){
            player->importPortableSettings(previousPlayer);
            applyNativeProfilePreferences(previous);
            return false;
        }
        if(save())return true;
        if(value.hasPlayerSettings)player->importPortableSettings(previousPlayer);
        applyNativeProfilePreferences(previous);
        save();
        return false;
    }
    static string settingsBackupPath(int drive){
        return "/mnt/usb"+std::to_string(drive)+"/pleazyng-settings.json";
    }
    static bool settingsBackupUsb(int drive,bool writing){
        string root="/mnt/usb"+std::to_string(drive);
        struct stat st{};
        return !stat(root.c_str(),&st) && S_ISDIR(st.st_mode) &&
               access(root.c_str(),writing?W_OK:R_OK)==0;
    }
    static bool writeSettingsBackupFile(const string& path,const string& data,size_t maximum=16384){
        if(data.empty() || data.size()>maximum)return false;
        string pattern=path+".tmp.XXXXXX";
        vector<char> name(pattern.begin(),pattern.end());name.push_back('\0');
        int fd=mkstemp(name.data());
        if(fd<0)return false;
        bool ok=true;
        size_t offset=0;
        while(offset<data.size()){
            ssize_t n=write(fd,data.data()+offset,data.size()-offset);
            if(n<0 && errno==EINTR)continue;
            if(n<=0){ok=false;break;}
            offset+=static_cast<size_t>(n);
        }
        if(ok && fsync(fd))ok=false;
        if(close(fd))ok=false;
        if(ok && rename(name.data(),path.c_str())==0)return true;
        unlink(name.data());
        return false;
    }
    static bool readSettingsBackupFile(const string& path,string& data,size_t maximum=16384){
        int fd=open(path.c_str(),O_RDONLY|O_NOFOLLOW);
        if(fd<0)return false;
        struct stat st{};
        bool ok=!fstat(fd,&st) && S_ISREG(st.st_mode) && st.st_size>0 && size_t(st.st_size)<=maximum;
        if(ok){
            string next(static_cast<size_t>(st.st_size),'\0');
            size_t offset=0;
            while(offset<next.size()){
                ssize_t n=read(fd,next.data()+offset,next.size()-offset);
                if(n<0 && errno==EINTR)continue;
                if(n<=0){ok=false;break;}
                offset+=static_cast<size_t>(n);
            }
            if(ok)data=std::move(next);
        }
        close(fd);
        return ok;
    }
    void exportSettingsBackup(int drive){
        string path=settingsBackupPath(drive);
        PortableSettings value=portableSettings();
        auto* player=Application::getInstance().getSettingsService();
        if(!player || !player->exportPortableSettings(value.playerSettingsJson)){
            page.hint="Embedded player preferences are unavailable for backup.";return;
        }
        value.hasPlayerSettings=true;
        string data=portableSettingsJson(value);
        if(!settingsBackupUsb(drive,true) || !writeSettingsBackupFile(path,data)){
            page.hint="Could not write the settings backup to USB "+std::to_string(drive)+".";return;
        }
        page.hint="Saved portable settings to "+path;
    }
    void importSettingsBackup(const string& path){
        string data;
        PortableSettings value;
        if(!readSettingsBackupFile(path,data) || !parsePortableSettings(data,value)){
            page.hint="This is not a valid Pleazyng PS5 settings backup.";return;
        }
        if(!applyPortableSettings(value)){
            page.hint="Settings were not saved. Current preferences were restored.";return;
        }
        show("Settings imported","Portable Hub and embedded-player preferences were restored. Sign-ins, parental controls, history and saved media stay on this console.");
        add("Return to Settings","", "",[this]{back();back();});
    }
    void settingsBackup(){
        show("Settings backup","Export or restore portable Hub and embedded-player preferences. Account data and personal media are not included.");
        bool writable=false,available=false;
        for(int i=0;i<4;i++){
            string path=settingsBackupPath(i);
            if(settingsBackupUsb(i,true)){
                writable=true;
                add("Export to USB "+std::to_string(i),"Replace pleazyng-settings.json with portable preferences","Export",
                    [this,i]{exportSettingsBackup(i);});
            }
            struct stat st{};
            if(settingsBackupUsb(i,false) && !lstat(path.c_str(),&st) && S_ISREG(st.st_mode)){
                available=true;
                add("Restore from USB "+std::to_string(i),"Use the saved portable preferences","Import",[this,path]{
                    show("Restore settings","This replaces portable Hub and embedded-player preferences. Sign-ins, parental controls, history and saved media stay on this console.");
                    add("Restore this backup","Press Cross again to confirm","",[this,path]{importSettingsBackup(path);});
                    add("Cancel","Keep current settings","",[this]{back();});
                });
            }
        }
        if(!writable)add("No writable USB drive","Connect a USB drive to export settings.","Unavailable",[]{});
        if(!available)add("No backup found","Look for pleazyng-settings.json at the root of a USB drive.","Unavailable",[]{});
    }
    void languageMenu(bool remember=true){
        show("Language","",remember);
        for(const auto& language:i18n::languages){
            string code=language.code;
            string badge=code==appLanguage?i18n::text("Selected",appLanguage):"";
            if(page.rows.size()<1520)page.rows.push_back({language.name,code,badge,[this,code]{
                appLanguage=code;
                if(!save()){
                    show("Language","Changes are available for this session but could not be saved.",false);
                    return;
                }
                if(!history.empty() && history.back().route==Route::Locale){
                    back();languageSettings(false);
                }else languageMenu(false);
            }});
        }
    }
    bool resetNativeSettings(){
        homeKeys="0123";foldedTabs.clear();
        videoPolicy={};
        activeSteps=steps=PlaybackSteps{};
        subtitleOrder.clear();pleazyng_subtitle_order("");
        nightMode=false;pleazyng_set_night(0);
        appearance={};catalogList=false;pcQuality={};padControls={};correction={};startup="discover";appLanguage="en";
        homeOrder={"resume","nextup","recent","latest","saved","favorites","libraries","browse"};
        hiddenBands.clear();libraryOrder.clear();hiddenLibraries.clear();
        tvChannelOrder=0;groupByServer=true;rotateHome=true;
        mosaic.keepPictures=true;autoFel=true;pleazyng_fel_set(1);
        dashboard.reset();refreshHome=true;
        return save();
    }
    void restoreSettings(){
        show("Restore default settings","Restore display, Home, playback and player settings. Saved media, sign-ins and parental controls stay on this console.");
        add("Restore defaults","Press Cross again to confirm this change","",[this]{
            bool nativeSaved=resetNativeSettings();
            auto* settings=Application::getInstance().getSettingsService();
            bool playerSaved=settings && settings->resetSettings();
            show("Settings reset",nativeSaved && playerSaved?
                 "Default settings have been restored.":
                 "Some defaults are active for this session but could not be saved.");
            add("Hub settings",nativeSaved?"Default layout and playback settings saved":"Storage write failed","",[]{});
            add("Player settings",playerSaved?"Embedded player defaults saved":"Could not save embedded player defaults","",[]{});
            add("Kept on this console","Accounts, provider sign-ins, parental controls, watch history, bookmarks and saved picks","Personal data",[]{});
            add("Return to Settings","", "",[this]{back();back();});
        });
        add("Cancel","Keep the current settings","",[this]{back();});
    }
    void help(){
        show("Help","Controller and playback basics");
        add("Test my connection","Checks how this TV reaches your server","",[this]{
            show("Test my connection","Choose a server to check");
            for(auto* p:connected(false))if(p && p->list_catalog && p->name)
                add(p->name,"Check the first catalog page","",[this,p]{testSourceConnection(p);});
            add("Servers and connections","Connect or manage a server","",[this]{sourceConnections();});
        });
        add("Activity log","Read recent entries on this console","",[this]{activityLog();});
        add("Report a problem","Review a report or open the issue draft on your phone","",[this]{problemReport();});
        add("Save a diagnostic log","Save a redacted report from this session","",[this]{saveProblemReport(0);});
        add("Reset Pleazyng","Restore playback and display settings. Keep sign-ins and saved media.","",[this]{restoreSettings();});
        add("Controls and shortcuts","","",[this]{controlsHelp();});
    }
    void controlsHelp(){
        show("Controls and shortcuts","Controller and playback basics");
        add("Navigation","Use the D-pad to move, Cross to open and Circle to go back.","Controller",[]{});
        add("Row actions","Press Options on a focused item to see its available actions.","Controller",[]{});
        add("Home menu","Press Square from Home to open shelves, layout and settings.","Navigation",[]{});
        add("Search","Search finds server titles and supported files on this console.","Libraries",[]{});
        add("Multiview","Select two to four sources. Triangle changes layout; Square pins audio; R3 mutes.","Playback",[]{});
        add("Playback diagnostics","View decoder, display, FEL, ANVIL and Multiview measurements.","Settings",[this]{playbackDiagnostics();});
    }
    void problemReport(){
        show("Problem report","Open the phone link on the same network while Pleazyng stays running. Review a public issue draft before opening it.",true,Route::Report);
        reportQr.clear();reportQrSize=0;
        int port=evo_log_server_port();
        char ip[32]{};
        evo_keyboard_local_ip(ip,sizeof ip);
        if(port>0 && ip[0]){
            string link="http://"+string(ip)+":"+std::to_string(port)+"/report";
            uint8_t temp[qrcodegen_BUFFER_LEN_FOR_VERSION(5)],qr[qrcodegen_BUFFER_LEN_FOR_VERSION(5)];
            if(qrcodegen_encodeText(link.c_str(),temp,qr,qrcodegen_Ecc_MEDIUM,
                qrcodegen_VERSION_MIN,5,qrcodegen_Mask_AUTO,true)){
                const int modules=qrcodegen_getSize(qr),box=400,scale=box/(modules+8);
                if(scale>=2){
                    reportQrSize=box;reportQr.assign(size_t(box)*box,0xffffffffu);
                    const int start=(box-modules*scale)/2;
                    for(int y=0;y<modules;y++)for(int x=0;x<modules;x++)if(qrcodegen_getModule(qr,x,y))
                        for(int py=0;py<scale;py++)for(int px=0;px<scale;px++)
                            reportQr[size_t(start+y*scale+py)*box+start+x*scale+px]=0xff000000u;
                }
            }
            add("Phone report link",link,"Phone",[]{});
        }else add("Phone report link","Unavailable. Save a local report below.","Offline",[]{});
        add("Report contents","Version, build, platform statistics, settings and credential-redacted logs. Network-share passwords are excluded.","Privacy",[]{});
        add("Save current report","Write this run's report to USB or Pleazyng storage.","Local",[this]{saveProblemReport(0);});
        if(evo_prev_run_state()!=EVO_PREV_RUN_NONE)
            add("Save previous run report","Write the previous session log to USB or Pleazyng storage.","Last run",[this]{saveProblemReport(1);});
        else add("Previous run report","No earlier run log is available.","Unavailable",[]{});
    }
    void saveProblemReport(int lastRun,int(*saveReport)(char*,size_t,int)=evo_report_save_run){
        char path[192]{};
        if(saveReport && saveReport(path,sizeof path,lastRun)){
            show(lastRun?"Previous run report saved":"Problem report saved","Review the local file before sharing it.");
            add("Saved report path",path,"Local",[]{});
            add("Report contents","Credential-redacted logs, settings and diagnostic details are in this file.","Privacy",[]{});
            add("Back to report options","Choose another report or return to Help.","Help",[this]{problemReport();});
        }else{
            show("Report not saved","No file was written. Use the phone report link if it is available.");
            add("Back to report options","Return to the local save and phone-link choices.","Help",[this]{problemReport();});
        }
    }
    void activityLog(){
        show("Activity log","Recent local entries. This page does not send or save a copy.");
        string data=readTail("/mnt/usb0/evo.log",64u*1024);
        if(data.empty())data=readTail(evo_data_path("evo.log"),64u*1024);
        if(data.empty()){
            add("No activity log","The player has not opened a writable log yet.","Local",[]{});
            return;
        }
        vector<string> lines;
        size_t at=0;
        while(at<data.size()){
            size_t end=data.find('\n',at);
            if(end==string::npos)end=data.size();
            string line=data.substr(at,end-at);
            if(!line.empty() && line.back()=='\r')line.pop_back();
            if(!line.empty()){
                evo_log_redact(line.data(),line.size()+1);
                line.resize(std::strlen(line.c_str()));
                lines.push_back(std::move(line));
            }
            at=end+1;
        }
        const size_t first=lines.size()>96?lines.size()-96:0;
        for(size_t i=first;i<lines.size();i++)add(lines[i],"","",[]{});
    }
    void legalDocument(const string& title,const string& path){
        show(title,"Read-only text included with this PS5 package");
        string data=readSmall(path,128u*1024);
        if(data.empty()){
            add("Document unavailable","This file is not present in the installed package.","Package",[]{});
            return;
        }
        size_t at=0;
        while(at<data.size() && page.rows.size()<1500){
            size_t end=data.find('\n',at);
            if(end==string::npos)end=data.size();
            string line=data.substr(at,end-at);
            if(!line.empty() && line.back()=='\r')line.pop_back();
            while(!line.empty() && (line.front()==' ' || line.front()=='\t'))line.erase(line.begin());
            if(!line.empty()){
                while(line.size()>96){
                    size_t split=line.rfind(' ',96);
                    if(split==string::npos || split<48)split=96;
                    add(line.substr(0,split),"","",[]{});
                    line.erase(0,split);
                    while(!line.empty() && line.front()==' ')line.erase(line.begin());
                }
                if(!line.empty())add(std::move(line),"","",[]{});
            }
            at=end+1;
        }
        if(page.rows.empty())add("This document is empty","","",[]{});
    }
    void licenses(){
        static const string root="/app0/assets/licenses/pleazyng";
        show("Open-source licenses","Notices included in this PS5 package");
        DIR* dir=opendir(root.c_str());
        if(!dir){add("License files unavailable","The installed package did not expose its notice folder.","Package",[]{});return;}
        vector<string> names;
        auto collect=[&](const string& folder,const string& prefix){
            DIR* child=opendir(folder.c_str());
            if(!child)return;
            while(auto* entry=readdir(child)){
                string name=entry->d_name;
                if(name=="." || name==".." || name=="PRIVACY.md" || name=="components.json")continue;
                string path=folder+"/"+name;
                struct stat st{};
                if(lstat(path.c_str(),&st)!=0 || !S_ISREG(st.st_mode))continue;
                if(name.find("LICENSE")==string::npos && name.find("NOTICE")==string::npos &&
                   name!="GPL-3.0")continue;
                names.push_back(prefix+name);
            }
            closedir(child);
        };
        collect(root,"");
        while(auto* entry=readdir(dir)){
            string name=entry->d_name;
            if(name=="." || name=="..")continue;
            string path=root+"/"+name;
            struct stat st{};
            if(lstat(path.c_str(),&st)==0 && S_ISDIR(st.st_mode) && name!=".")
                collect(path,name+"/");
        }
        closedir(dir);
        std::sort(names.begin(),names.end());
        if(names.empty()){add("No license files found","","Package",[]{});return;}
        for(const auto& name:names)add(name,"View the packaged license or notice","",[this,name]{
            legalDocument(name,"/app0/assets/licenses/pleazyng/"+name);
        });
    }
    void about(){
        show("About Pleazyng","Native PS5 homebrew client");
        add("Open-source licenses","Read the licenses and notices bundled with this package","",[this]{licenses();});
        add("Privacy policy","Read the policy bundled with this PS5 package","Privacy",[this]{
            legalDocument("Privacy policy","/app0/assets/licenses/pleazyng/PRIVACY.md");
        });
        add("Project notices","See the native client, engine and component credits","Credits",[this]{
            legalDocument("Project notices","/app0/assets/licenses/pleazyng/NOTICE");
        });
        add("Playback diagnostics","Measurements stay on this console until you choose Save measurements.","Privacy",
            [this]{playbackDiagnostics();});
        add("Application ID","PPSA98637","PS5",[]{});
#ifdef EVO_PLAYER_VERSION
        add("Embedded player",EVO_PLAYER_VERSION,"Engine",[]{});
#else
        add("Embedded player","Version supplied by the native PS5 build","Engine",[]{});
#endif
        add("Dolby Vision HDMI","Check driver access in Playback diagnostics. Native Dolby output is unverified.","Diagnostics",[this]{playbackDiagnostics();});
    }
    bool save(){
        if(!persistActiveProfilePreferences()){
            page.hint="Could not save this profile's Home and startup settings.";
            return false;
        }
        if(profileStoreReady && profileStore.active() && !persistRecentQueries()){
            page.hint="Could not save this profile's recent searches.";
            return false;
        }
        Json j(cJSON_CreateObject(),cJSON_Delete);
        cJSON_AddStringToObject(j.get(),"appLanguage",appLanguage.c_str());
        cJSON_AddItemToObject(j.get(),"chooseProfileAtStart",cJSON_CreateBool(askAtStart));
        cJSON_AddItemToObject(j.get(),"catalogList",cJSON_CreateBool(catalogList));
        cJSON_AddNumberToObject(j.get(),"libraryDensity",appearance.density);
        writeDisplayOptions(j.get(),appearance.display);
        cJSON_AddNumberToObject(j.get(),"textSize",appearance.textSize);
        cJSON_AddItemToObject(j.get(),"reduceTransparency",cJSON_CreateBool(appearance.solid));
        cJSON_AddItemToObject(j.get(),"reduceMotion",cJSON_CreateBool(appearance.still));
        cJSON_AddItemToObject(j.get(),"strongFocus",cJSON_CreateBool(appearance.strongFocus));
        cJSON_AddItemToObject(j.get(),"homeClock",cJSON_CreateBool(appearance.clock));
        cJSON_AddNumberToObject(j.get(),"tvChannelOrder",tvChannelOrder);
        cJSON_AddNumberToObject(j.get(),"clockFormat",static_cast<int>(appearance.clockFormat));
        cJSON_AddItemToObject(j.get(),"titleLogos",cJSON_CreateBool(appearance.logos));
        cJSON_AddItemToObject(j.get(),"qualityBadges",cJSON_CreateBool(appearance.quality));
        cJSON_AddItemToObject(j.get(),"unwatchedCounts",cJSON_CreateBool(appearance.counts));
        cJSON_AddItemToObject(j.get(),"posterBadges",cJSON_CreateBool(appearance.badges));
        padControls.writeTo(j.get());
        cJSON_AddNumberToObject(j.get(),"directHeight",pcQuality.height);
        cJSON_AddNumberToObject(j.get(),"directFps",pcQuality.fps);
        cJSON_AddItemToObject(j.get(),"directHevc",cJSON_CreateBool(pcQuality.hevc));
        if(!sunshine.empty())cJSON_AddStringToObject(j.get(),"sunshine",sunshine.c_str());
        // Keep console-wide locks outside the active profile payload.
        Json personal(cJSON_CreateObject(),cJSON_Delete);
        if(!personal)return false;
        writeRules(personal.get());writeHomePrefs(personal.get());
        if(!writeDecisions(j.get())){page.hint="Could not save this profile's Find Next history.";return false;}
        gridWrite(personal.get());writeMarks(personal.get());
        if(!writePicks(j.get())){page.hint="Could not save this profile's saved titles.";return false;}
        auto* urls=cJSON_CreateArray();auto* marks=cJSON_CreateArray();
        cJSON_AddItemToObject(personal.get(),"subscriptions",urls);
        cJSON_AddItemToObject(personal.get(),"progress",marks);
        cJSON_AddItemToObject(j.get(),"keepPictures",cJSON_CreateBool(mosaic.keepPictures));
        cJSON_AddItemToObject(j.get(),"autoFel",cJSON_CreateBool(autoFel));
        cJSON_AddItemToObject(j.get(),"parentalEnabled",cJSON_CreateBool(parentalEnabled));
        cJSON_AddNumberToObject(j.get(),"parentalMaxAge",parentalMaxAge);
        cJSON_AddItemToObject(j.get(),"parentalBlockUnrated",cJSON_CreateBool(parentalBlockUnrated));
        if(!parentalPinHash.empty())cJSON_AddStringToObject(j.get(),"parentalPinHash",parentalPinHash.c_str());
        auto* channelLocks=cJSON_CreateArray();
        cJSON_AddItemToObject(j.get(),"parentalLockedChannels",channelLocks);
        for(const auto& ref:parentalLockedChannels)cJSON_AddItemToArray(channelLocks,cJSON_CreateString(ref.c_str()));
        cJSON_AddStringToObject(j.get(),"server",server.c_str());
        cJSON_AddStringToObject(j.get(),"startup",startup.c_str());
        auto *shows=cJSON_CreateObject();
        cJSON_AddItemToObject(personal.get(),"podcastTitles",shows);
        cJSON_AddStringToObject(personal.get(),"podcastCountry",podcastCountry.c_str());
        for(auto& url:feeds){
            cJSON_AddItemToArray(urls,cJSON_CreateString(url.c_str()));
            if(feedNames.count(url))cJSON_AddStringToObject(shows,url.c_str(),feedNames.at(url).c_str());
        }
        for(auto& v:positions){
            auto* mark=cJSON_CreateObject();
            cJSON_AddStringToObject(mark,"path",v.first.c_str());
            cJSON_AddNumberToObject(mark,"part",v.second.first);
            cJSON_AddNumberToObject(mark,"line",v.second.second);
            cJSON_AddItemToArray(marks,mark);
        }
        auto current=asJson(personal.get());
        if(current.empty() || current.size()>512*1024)return false;
        auto* records=cJSON_CreateObject();
        if(!records || !cJSON_AddItemToObject(j.get(),"profileLibraries",records)){cJSON_Delete(records);return false;}
        const string owner=profileStore.activeId();
        for(const auto& entry:personalLibraries){
            if(entry.first==owner || !profileStore.find(entry.first))continue;
            if(!cJSON_AddStringToObject(records,entry.first.c_str(),entry.second.c_str()))return false;
        }
        if(!cJSON_AddStringToObject(records,owner.c_str(),current.c_str()))return false;
        string path=evo_data_path("pleazyng-library.json"), tmp=path+".tmp", data=asJson(j.get());
        if(data.empty() || data.size()>libraryLimit)return false;
        auto* f=std::fopen(tmp.c_str(),"wb");
        if(!f){page.hint="Unable to save this library";return false;}
        bool ok=std::fwrite(data.data(),1,data.size(),f)==data.size();
        ok=std::fclose(f)==0 && ok;
        if(!ok || std::rename(tmp.c_str(),path.c_str())){
            std::remove(tmp.c_str());page.hint="Changes available for this session only";return false;
        }
        personalLibraries[owner]=std::move(current);
        return true;
    }

    static constexpr size_t libraryLimit=16u<<20;
    std::map<string,string> personalLibraries;
    void restorePersonalLibrary(cJSON* root){
        feeds.clear();feedNames.clear();podcastCountry="US";positions.clear();bookmarks.clear();downloads={};savedGrid={};
        readHomePrefs(root);
        gridRead(prop(root,"multiview"));readMarks(root);
        auto* urls=prop(root,"subscriptions");auto* marks=prop(root,"progress");
        for(auto* u=urls?urls->child:nullptr;u && feeds.size()<64;u=u->next)
            if(cJSON_IsString(u) && u->valuestring && web(u->valuestring) &&
               !std::strncmp(u->valuestring,"https://",8) && !std::strpbrk(u->valuestring,"?#"))feeds.emplace_back(u->valuestring);
        auto country=str(root,"podcastCountry");
        if(country.size()==2 && country.find_first_not_of("ABCDEFGHIJKLMNOPQRSTUVWXYZ")==string::npos)podcastCountry=country;
        for(const auto& url:feeds){
            auto name=str(prop(root,"podcastTitles"),url.c_str());
            if(!name.empty() && name.size()<=300)feedNames[url]=name;
        }
        readRules(root);
        for(auto* m=marks?marks->child:nullptr;m && positions.size()<256;m=m->next){
            auto *p=prop(m,"part"),*l=prop(m,"line");string path=str(m,"path");
            if(p && l && !path.empty())positions[path]={std::clamp(p->valueint,0,9999),std::clamp(l->valueint,0,60000)};
        }
    }
    void readPersonalLibrary(cJSON* global){
        auto* records=prop(global,"profileLibraries");
        if(cJSON_IsObject(records)){
            for(auto* row=records->child;row;row=row->next){
                if(row->string && cJSON_IsString(row) && row->valuestring &&
                   profileStore.find(row->string) && std::strlen(row->valuestring)<=512*1024)
                    personalLibraries.emplace(row->string,row->valuestring);
            }
        }else if(global){
            // The first active user owns the old, single-library file.
            // The next successful save writes only keyed records.
            restorePersonalLibrary(global);
            return;
        }
        auto it=personalLibraries.find(profileStore.activeId());
        Json state(it==personalLibraries.end()?nullptr:cJSON_ParseWithLength(it->second.data(),it->second.size()),cJSON_Delete);
        restorePersonalLibrary(state.get());
    }

    void load() {
        if(loaded)return;
        loaded=true;
        profileStoreReady=profileStore.load();
        recentQueries=profileStoreReady && profileStore.active()?profileStore.active()->recentQueries:vector<string>{};
        recentQueriesDirty=false;
        pleazyng_profile_credentials_set_active_profile(
            profileStoreReady && profileStore.active()?profileStore.activeId().c_str():nullptr);
        evo_provider_mgr_rebind();
        restoreServices();
        auto data=readSmall(evo_data_path("pleazyng-library.json"),libraryLimit);
        if(data.empty()){
            firstRun=profileStoreReady && profileStore.profiles().size()==1;
            readDecisions(nullptr,true);
            restoreActiveProfilePreferences(true);
            return;
        }
        Json j(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
        askAtStart=cJSON_IsTrue(prop(j.get(),"chooseProfileAtStart"));
        string savedLanguage=str(j.get(),"appLanguage");
        if(i18n::supportsLanguage(savedLanguage.c_str()))appLanguage=std::move(savedLanguage);
        mosaic.keepPictures=!cJSON_IsFalse(prop(j.get(),"keepPictures"));
        autoFel=!cJSON_IsFalse(prop(j.get(),"autoFel"));
        pleazyng_fel_set(autoFel);
        parentalEnabled=cJSON_IsTrue(prop(j.get(),"parentalEnabled"));
        parentalBlockUnrated=!cJSON_IsFalse(prop(j.get(),"parentalBlockUnrated"));
        auto* maxAge=prop(j.get(),"parentalMaxAge");
        if(cJSON_IsNumber(maxAge) && (maxAge->valueint==0 || maxAge->valueint==7 || maxAge->valueint==13 ||
                                      maxAge->valueint==16 || maxAge->valueint==18))
            parentalMaxAge=maxAge->valueint;
        parentalPinHash=str(j.get(),"parentalPinHash");
        if(parentalPinHash.size()>256)parentalPinHash.clear();
        parentalLockedChannels.clear();
        auto* channelLocks=prop(j.get(),"parentalLockedChannels");
        if(cJSON_IsArray(channelLocks) && cJSON_GetArraySize(channelLocks)<=512){
            for(auto* item=channelLocks->child;item;item=item->next){
                if(cJSON_IsString(item) && item->valuestring){
                    string ref=item->valuestring;
                    if(parentalValidChannelRef(ref))parentalLockedChannels.insert(std::move(ref));
                }
            }
        }
        readDecisions(j.get(),true);
        catalogList=cJSON_IsTrue(prop(j.get(),"catalogList"));
        if(!readDisplayOptions(j.get(),appearance.display))appearance.display={};
        auto* density=prop(j.get(),"libraryDensity");
        if(cJSON_IsNumber(density) && density->valueint>=1 && density->valueint<=5)
            appearance.density=density->valueint;
        auto* textSize=prop(j.get(),"textSize");
        if(cJSON_IsNumber(textSize) && textSize->valueint>=0 && textSize->valueint<=2)
            appearance.textSize=textSize->valueint;
        appearance.solid=cJSON_IsTrue(prop(j.get(),"reduceTransparency"));
        appearance.still=cJSON_IsTrue(prop(j.get(),"reduceMotion"));
        appearance.strongFocus=cJSON_IsTrue(prop(j.get(),"strongFocus"));
        appearance.clock=!cJSON_IsFalse(prop(j.get(),"homeClock"));
        auto* clockFormat=prop(j.get(),"clockFormat");
        if(cJSON_IsNumber(clockFormat) && clockFormat->valueint>=0 && clockFormat->valueint<=2)
            appearance.clockFormat=static_cast<plztv::ClockFormat>(clockFormat->valueint);
        appearance.logos=!cJSON_IsFalse(prop(j.get(),"titleLogos"));
        appearance.quality=!cJSON_IsFalse(prop(j.get(),"qualityBadges"));
        appearance.counts=!cJSON_IsFalse(prop(j.get(),"unwatchedCounts"));
        tvChannelOrder=intField(j.get(),"tvChannelOrder",0);
        if(tvChannelOrder<0 || tvChannelOrder>2)tvChannelOrder=0;
        appearance.badges=!cJSON_IsFalse(prop(j.get(),"posterBadges"));
        pcQuality={};
        auto* size=prop(j.get(),"directHeight");
        auto* rate=prop(j.get(),"directFps");
        if(cJSON_IsNumber(size))pcQuality.height=size->valueint;
        else if(auto* legacy=prop(j.get(),"directFullHd"))pcQuality.height=cJSON_IsTrue(legacy)?1080:720;
        if(cJSON_IsNumber(rate))pcQuality.fps=rate->valueint;
        pcQuality.hevc=!cJSON_IsFalse(prop(j.get(),"directHevc"));
        if(!pcQuality.valid())pcQuality={};
        if(!padControls.readFrom(j.get()))padControls={};
        pcQuality.mbps=padControls.mbps;
        string host,address=str(j.get(),"sunshine");int port=0;
        if(pcAddress(address,host,port))sunshine=address;
        readPicks(j.get());
        auto preferred=str(j.get(),"startup");
        for(string id:plztv::startup)if(preferred==id)startup=id;
        auto saved=str(j.get(),"server");
        if(web(saved) && saved.rfind("https://",0)==0 && saved.find_first_of("?#")==string::npos)server=saved;
        readPersonalLibrary(j.get());
        restoreActiveProfilePreferences(true);
    }
    void show(string title,string hint,bool remember=true,Route route=Route::Other){
        if(projectingSettings){
            page={i18n::text(title,appLanguage),i18n::text(hint,appLanguage),{},0};
            page.route=route;
            return;
        }
        clearProfileEntry();
        crossPending=false;
        const bool sameRoot=!remember && page.sectionRoot && page.section==section;
        if(page.homeFeed && dashboard){wakeAmbient();dropHomeArt();}
        if(remember && (!page.rows.empty() || page.browse)){
            if(history.size()>=40)history.erase(history.begin()+1);
            history.push_back(std::move(page));
        }
        title=i18n::text(title,appLanguage);hint=i18n::text(hint,appLanguage);
        page={title,hint,{},0};page.route=route;page.section=section;page.sectionRoot=sameRoot;++generation;busy=false;
    }
    void add(string label,string detail,string badge,Action choose,string cover={},TitlePtr item=nullptr,string kind={},int year=0,bool completed=false) {
        // Icons belong to actions, never to translated labels or provider titles.
        const char* icon=label=="Games"?"../icons/icon_gamepad.png":
            label=="Play"?"@play":
            label=="Shuffle"?"@shuffle":
            label=="Download"?"@download":
            label=="More"?"@more":
            label=="Downloads"?"../icons/icon_download.png":
            label=="Pleazyng account"?"../icons/icon_link.png":
            label=="Player settings"?"../icons/icon_settings.png":
            label=="Multiview"?"../icons/icon_rows_2.png":
            label=="Remote libraries"?"../icons/icon_globe.png":
            label=="Search"?"../icons/icon_keyboard.png":"../icons/icon_folder.png";
        const bool literal=item || !kind.empty() || !cover.empty();
        if(!literal)label=i18n::text(label,appLanguage);
        detail=i18n::text(detail,appLanguage);badge=i18n::text(badge,appLanguage);
        if(page.rows.size()<(page.trackQueue?4102u:1520u))page.rows.push_back({std::move(label),std::move(detail),std::move(badge),std::move(choose),std::move(cover),std::move(item),std::move(kind),-1,year,completed,icon});
    }
    void back(){
        if(!entryPin.id.empty()){clearProfileEntry();return;}
        if(page.route==Route::StartupPicker)return;
        shelfPair={};
        runningSelection.reset();
        hdmiControl.cancel(hdmiClock());
        cancelPairing();
        if(game.live()){endGame("Game closed");abandonResolution();return;}
        if(pcMenu){computer.stop();pcMenu=false;}
        if(page.route==Route::RemoteLibraries){remoteAuth.clear();remoteBase.clear();}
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
        if(history.empty()){
            if(page.route==Route::Rail){activateTab(tabIndex("discover"));return;}
            if(!destinations.rows.empty()){page=destinations;page.pos=section=tabIndex("discover");catalogGrant.clear();return;}
            dashboard.reset();visible=false;page={};return;
        }
        bool refreshSaver=page.saverLibraries,refreshDisplay=page.saverMenu;
        page=std::move(history.back());history.pop_back();
        if(refreshSaver && page.saverMenu)saverMenu(false,page.pos);
        if(refreshDisplay && page.title==i18n::text("Appearance",appLanguage))appearanceMenu(false,page.pos);
        if(page.homeFeed && dashboard)dashboard->lastInput=HomeClock::now();
        if(page.themeGrid){
            int pos=page.pos;themeMenu(false);page.pos=pos;
        }
        if(page.playbackPane)playbackSettings(false,page.pos);
        if(page.section>=0)section=page.section;
        if(page.route==Route::Rail || page.homeFeed || page.route==Route::Search)catalogGrant.clear();
        if(page.browse && !page.browse->state.empty())applyBrowse();
        if(inDeck()){deckDirty=true;updateDeck();}
        if(page.homeFeed && dashboard){dashboard->dirty=true;section=tabIndex("discover");updateHome();}
    }
    void leave(){
        wakeAmbient();
        clearProfileEntry();page.plexRetry={};crossPending=false;cancelPairing();parentalLockNow();catalogGrant.clear();
        shelfPair={};
        if(!privatePairCode.empty())cancelPrivatePairing();
        closeTools();
        if(mosaic.reading)mosaic.close();
        if(game.live() || mosaic.active || reading || sensitive || pcMenu)back();
        abandonResolution();
        ++generation;busy=false;submit=nullptr;submitted.clear();
    }
    void prompt(const char* title,std::function<void(string)> fn,bool secret=false,int limit=256){
        submit=std::move(fn);
        promptTitle=title?title:"";
        auto capture=[](const char* val,void* user){
            auto h=static_cast<Hub*>(user);
            if(h->visible && h->submit && val)h->submitted=val;
        };
        if(secret)pleazyng_secret_input(promptTitle.c_str(),capture,this,limit);
        else evo_keyboard_open(promptTitle.c_str(),"",510,capture,this);
    }
    void update(){
        flushMusicScrobbles();
        settleLibraryTab();
        traktTick();shelfTick();
        if(visible && !busy && !overlay && page.transferList && page.queueStamp!=downloads.serial){
            int index=page.pos;
            string label=size_t(index)<page.rows.size()?page.rows[index].label:"";
            downloadQueue(false);
            auto same=std::find_if(page.rows.begin(),page.rows.end(),[&](auto& row){return row.label==label;});
            page.pos=same!=page.rows.end()?int(same-page.rows.begin()):std::clamp(index,0,int(page.rows.size())-1);
        }
        pumpSelection();
        finishDisplayCheck();
        if(hdmiControl.running()){
            auto now=hdmiClock();
            if(!visible){hdmiControl.cancel(now);return;}
            if(hdmiControl.due(now)){
                auto sample=plzdv::sony::observe();
                if(!sample.stable)sample.live={};
                hdmiControl.tick(hdmiClock(),sample.live,sample.link.active);
                if(!hdmiControl.running())closeControl();
                else page.hint=string(hdmiControl.report().status())+". Circle cancels.";
            }
            return;
        }
        if(page.recordingPage && recordingWasActive && !submit){
            if(recorder.active() && recorder.waiting()==recordingWasWaiting)page.hint=recorder.status();
            else recordingMenu(false);
        }
        pollPairing();
        if(party.dirty && page.partyMenu && !submit && !evo_keyboard_is_open())partyMenu(false);
        pollPrivatePairing();
        if(refreshHome){
            refreshHome=false;
            if(page.homeFeed && visible)openHome(false);
        }
        if(startPending){
            startPending=false;
            if(profileStoreReady && profileStore.active() && (askAtStart || !profileStore.active()->pinHash.empty())){
                entryProfiles();return;
            }
            if(firstRun && startup=="discover" && connected(false).empty() && connected(true).empty()){
                welcome();return;
            }
            activateTab(tabIndex(startup));return;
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
        if(!visibleDownload(url)){page.hint="Switch to the profile that downloaded this file.";return;}
        if(url.size()>=sizeof(recent_files[0].path)){page.hint="This playback address is too long";return;}
        if(start<0 && url.rfind(downloadsRoot()+"/",0)==0){
            auto copy=loadOffline(url);
            if(copy.duration>0)start=copy.position<copy.duration?copy.position/1000.:0.;
        }
        auto launch=[url,name,start]{
            Application::getInstance().startPlaybackAsync(url.c_str(),
                start>=0?start:recent_lookup(url.c_str()),name.c_str());
        };
        parentalAuthorize(videoFile(extension(url)) || videoFile(extension(name)),"",std::move(launch));
    }
    void openSource(const char* id) {
        if(auto sm=Application::getInstance().getScreenManager()){
            ProviderHostScreen::setPendingProvider(string("home:")+id);
            sm->navigateTo(ScreenId::EmbyBrowse);
        }
    }
    using Result=std::function<void(const string&)>;
    using ErrorBody=std::function<void(int,const string&)>;
    struct Request { Hub* owner; unsigned generation; Result done; bool account;size_t limit;bool ranged;std::function<void(int)> failure;Result stale;ErrorBody errorBody; };
    void fetch(string url,string body,string credential,Result done,bool privateCall=true,size_t limit=4u<<20,string extraHeader="",bool patch=false,bool video=false){
        request(patch?"PATCH":body.empty()?"GET":"POST",url,body,credential,std::move(done),privateCall,limit,extraHeader,video);
    }
    void request(const char* method,const string& url,const string& body,const string& credential,Result done,
                 bool privateCall=true,size_t limit=4u<<20,const string& extraHeader="",bool video=false,const vector<string>& otherHeaders={},std::function<void(int)> failure=nullptr,Result stale=nullptr,ErrorBody errorBody=nullptr){
        if(busy || !web(url) || (privateCall && url.compare(0,8,"https://")) ||
           credential.find_first_of("\r\n")!=string::npos){page.hint="Check the server address and credentials";return;}
        const char* headers[10]={"X-Pleazyng-Private: 1",credential.c_str(),nullptr};
        int count=privateCall?(credential.empty()?1:2):0;
        if(!extraHeader.empty())headers[count++]=extraHeader.c_str();
        if(video)headers[count++]="X-Pleazyng-Codec: h264";
        for(const auto& h:otherHeaders){
            if(count>=9 || h.empty() || h.find_first_of("\r\n")!=string::npos){page.hint="Invalid request header";return;}
            headers[count++]=h.c_str();
        }
        auto req=new Request{this,generation,std::move(done),credential.find("Authorization: Bearer ")==0 && url.find("https://billing.pleazyng.app/account/v1/")==0,limit,extraHeader.rfind("Range: bytes=",0)==0,std::move(failure),std::move(stale),std::move(errorBody)};
        busy=true;
        int status=evo_net_request_async(method,url.c_str(),body.empty()?nullptr:body.c_str(),
            headers,count,
            [](int ok,int code,const char* bytes,size_t size,void* data){
                std::unique_ptr<Request> r(static_cast<Request*>(data));
                auto h=r->owner;
                if(!h->visible || r->generation!=h->generation){
                    // Only token renewal has a settlement callback. No page
                    // changes or deferred user commands after navigation.
                    if(r->stale && ok && code>=200 && code<300 && bytes && size<=r->limit)
                        r->stale(string(bytes,size));
                    return;
                }
                h->busy=false;h->loading="Connecting";
                if(h->transferAllowed && !h->transferAllowed())return;
                if(r->account && code==401){
                    h->clearAccount();h->account(false);
                    h->page.hint="Session expired. Please sign in again.";return;
                }
                if(r->ranged && code>=200 && code<300 && code!=206){
                    h->page.hint="The server ignored the requested byte range";return;
                }
                if(!ok || code<200 || code>=300 || size>r->limit || (!bytes && size)){
                    if(r->errorBody){
                        r->errorBody(code,bytes && size<=r->limit?string(bytes,size):string{});
                        return;
                    }
                    if(r->failure){r->failure(code);return;}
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
#include "selection.hpp"
#include "browse.hpp"
#include "gallery.hpp"
#include "game.hpp"
#include "direct_menu.hpp"
#include "offline.hpp"
#include "remote.hpp"
#include "download.hpp"
#include "auto_download.hpp"
#include "party_menu.hpp"
#include "companion_menu.hpp"
#include "music.hpp"
#include "music_connect.hpp"
#include "music_group.hpp"
#include "live.hpp"
#include "photos.hpp"
#include "reader.hpp"
    void refresh(){
        fetch(endpoint("state"),"","Authorization: Bearer "+session,[this](const string& s){
            Json reply(cJSON_ParseWithLength(s.data(),s.size()),cJSON_Delete);
            auto flag=prop(reply.get(),"owned");
            lifetimeOwned=cJSON_IsTrue(flag);
            page.hint=login+(cJSON_IsTrue(flag)?" / Lifetime access":cJSON_IsFalse(flag)?" / No lifetime purchase found":" / Status unavailable");
        });
    }
#include "tv_requests.hpp"
#include "request_inbox.hpp"
#include "service_lists.hpp"
#include "service_sessions.hpp"
#include "tracker_shelves.hpp"
#include "video_tracking.hpp"
#include "server_playlists.hpp"
#include "plex_sharing.hpp"
#include "music_history.hpp"
#include "history_peer.hpp"
#include "cast_music.hpp"
#include "music_stations.hpp"
#include "subscriptions.hpp"
    void seerr(bool remember=true){
        if(needsCatalogPin()){catalogAction([this,remember]{seerr(remember);});return;}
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
        add("Requests","Your movies, shows, ebooks and audiobooks","",[this]{requestHistory();});
        add("Disconnect","Forget the API key","",[this]{forgetRequests();seerr(false);});
    }
    void key(){
        prompt("Seerr API key",[this](string token){
            if(token.find_first_of("\r\n \t")!=string::npos){page.hint="Check your API key";return;}
            fetch(server+"/api/v1/auth/me","","X-Api-Key: "+token,[this,token](const string& s){
                Json reply(cJSON_ParseWithLength(s.data(),s.size()),cJSON_Delete);
                int id=intField(reply.get(),"id");
                if(id<=0){page.hint="Could not verify Seerr user";return;}
                forgetRequests();requestUser=id;
                auto mask=prop(reply.get(),"permissions");
                requestPermissions=cJSON_IsNumber(mask) && mask->valuedouble>=0 && mask->valuedouble<=9007199254740991.0?
                    static_cast<uint64_t>(mask->valuedouble):0;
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
                int status=intField(prop(row,"mediaInfo"),"status");
                string badge=status==4?"Partially available":status==5?"Available":
                    status==2 || status==3?"Requested":type=="tv"?"TV":"Film";
                add(title,str(row,"overview"),badge,[this,title,type,key]{requestOptions(title,type,key);},{},nullptr,"Request");
            }
            if(pages && pages->valueint>number)add("Next page","","",[this,term,number]{discover(term,number+1);});
        });
    }
#include "podcasts.hpp"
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
    void folder(string path,bool audio,bool downloads=false,bool remember=true,bool allFiles=false,int filter=0){
        const bool mixed=downloads || allFiles;
        DIR* dir=opendir(path.c_str());
        if(!dir){page.hint="Storage unavailable";return;}
        vector<string> folders,files;
        std::map<string,int64_t> downloadSizes;
        int64_t totalBytes=0;
        while(auto ent=readdir(dir)){
            string name=ent->d_name,full=path+"/"+name;
            if(name.empty() || name[0]=='.' || full.size()>1023)continue;
            struct stat st{};
            if(lstat(full.c_str(),&st))continue;
            if(S_ISDIR(st.st_mode))folders.push_back(name);
            auto ext=extension(name);
            if(S_ISREG(st.st_mode) && (((mixed || audio) && audible(ext)) ||
               ((mixed || !audio) && readable(ext)) || (mixed && videoFile(ext)))){
                files.push_back(name);
                if(downloads){
                    downloadSizes[name]=st.st_size;
                    if(st.st_size>0 && totalBytes<=INT64_MAX-st.st_size)totalBytes+=st.st_size;
                }
            }
            if(folders.size()+files.size()>=1500)break;
        }
        closedir(dir);
        std::sort(folders.begin(),folders.end(),natural);
        std::sort(files.begin(),files.end(),natural);
        show(downloads && path==downloadsRoot()?"Downloads":path.substr(path.rfind('/')+1),downloads?"Cross opens a file. Options removes a saved copy.":allFiles?"Cross opens a video, audio file or publication.":audio?"Music, audiobooks and local episodes":"EPUB, PDF, comics and plain text",remember);
        auto bytes=[](int64_t size){
            char text[64];
            if(size>=1000000000)std::snprintf(text,sizeof text,"%.1f GB",size/1e9);
            else if(size>=1000000)std::snprintf(text,sizeof text,"%.1f MB",size/1e6);
            else if(size>=1000)std::snprintf(text,sizeof text,"%lld KB",static_cast<long long>(size/1000));
            else std::snprintf(text,sizeof text,"%lld B",static_cast<long long>(size));
            return string(text);
        };
        if(downloads){
            page.downloadsDir=path;
            if(totalBytes>0)page.hint=bytes(totalBytes)+"  ·  "+page.hint;
            page.downloadFilter=filter;
            static const char* names[]={"All files","Videos","Audio","Reading","In progress"};
            add("Filter downloads","Filter the files in this folder",names[filter],[this,path,filter]{
                show("Filter downloads","Subfolders stay visible.");
                for(int i=0;i<5;++i)add(names[i],"",i==filter?"Selected":"",[this,i,path]{
                    back();folder(path,false,true,false,false,i);
                });
                page.pos=filter;
            });
            if(path==downloadsRoot())
                add("Download queue","Review active subscriptions and pending transfers",this->downloads.active?"Active":"Idle",
                    [this]{downloadQueue();});
        }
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
        if(downloads && path==downloadsRoot())
            add("Sync playback","Review offline progress and send it to the original account","",[this]{offlineMenu();});
        if(downloads && path==downloadsRoot())
            add("Automatic downloads","Manage rules and check for new episodes","",[this]{downloadRules();});
        if(downloads && !page.rows.empty())page.listStart=int(page.rows.size());
        for(auto& name:folders)add(name,"Folder","",[this,path,name,audio,downloads,allFiles]{folder(path+"/"+name,audio,downloads,true,allFiles);});
        for(auto& name:files){
            string full=path+"/"+name;
            bool playable=audible(extension(name)) || videoFile(extension(name));
            bool resume=playable?recent_lookup(full.c_str())>0:positions.count(full)>0;
            if(downloads){
                const auto ext=extension(name);
                if((filter==1 && !videoFile(ext)) || (filter==2 && !audible(ext)) ||
                   (filter==3 && !readable(ext)) || (filter==4 && (!resume || knownFinished(full))))continue;
            }
            add(name,resume?"Continue":"Open",downloads?bytes(downloadSizes[name]):extension(name),[this,full,name,playable]{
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
                    if(!visibleDownload(s))continue;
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
        featuredGames();
        directChoices();
        gameChoices();
        add("Moonlight","Pair with a Sunshine host","ProsperoLight",[this]{startClient("/app0/moonlight.bin");});
        add("Steam Remote Play","Pair with Steam on your PC","Steam Link",[this]{startClient("/app0/steam.bin");});
    }
    void startClient(const char* path){
        show("Switch to game streaming","Reopen Pleazyng to return to your media.");
        add("Cancel","Keep browsing","",[this]{back();});
        add("Start streaming client","Sign out locally and close the media player","Start",[this,path]{
            clearAccount();sonic={};keepSonic=false;forgetTracking();shelves={};forgetRequests();savedArt.clear();login.clear();panes.clear();paneTitles.clear();paneStarts.clear();
            int code=sceSystemServiceLoadExec(path,nullptr);
            home();
            page.hint="Console returned from the streaming client ("+std::to_string(code)+")";
        });
    }
#include "tv_player_settings.hpp"
#include "tv_sections.hpp"
    void home(){
        cancelPairing();catalogGrant.clear();
        libraryLinks.clear();dashboard.reset();refreshHome=false;sensitive=overlay=startPending=false;load();visible=true;history.clear();section=tabIndex("discover");
        show("PLEAZYNG","Browse your library. Square reopens this menu from Home.",false,Route::Rail);
        // Use the TV rail order. Each generated route has exactly one row.
        for(string id:pleazyng_tv_tabs){
            if(id=="discover")add("Home","Continue watching, favorites and sources","icon_home",[this]{openHome();});
            if(id=="libraries")add("Libraries","Browse media and reading sources","icon_folder_tree",[this]{
                show("Libraries","Choose a library",true,Route::Libraries);
                if(dashboard)for(const auto& card:dashboard->libraries){
                    if(!hiddenLibraries.count(card.key))page.rows.push_back(card.row);
                }
                for(auto* p:connected(false)){
                    const string name=p->name?p->name:p->id,id=p->id;
                    add(name,"Browse all libraries","Connected",[this,name,id]{singleCatalog(name,id,"","",0);});
                }
                add("Media servers","Plex, Jellyfin, Emby and other sources","",[this]{connectors();});
                castResumeAction();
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
            if(id=="search")add("Search","Search libraries and local files.","icon_keyboard",[this]{search();});
            if(id=="downloads")add("Downloads","Movies, episodes, books and audio saved on this console","icon_download",[this]{
                string root=downloadsRoot();mkdir(root.c_str(),0700);folder(root,false,true);
            });
            if(id=="games")add("Games","Moonlight and Steam Remote Play","icon_gamepad",[this]{streaming();});
            if(id=="profile")add("Profiles",profileStore.active()?"Active: "+profileStore.active()->name:"Manage local profiles",
                                  "icon_favorites",[this]{profileMenu();});
            if(id=="music")add("Music","Albums, playlists, servers and the play queue","icon_speaker",[this]{musicHome();});
            if(id=="find-next")add("Find your next","Choose something to watch","icon_sparkles",[this]{findNext();});
            if(id=="watchlist")add("Watchlist","Movies and shows saved on this console","icon_favorites",[this]{showWatchlist();});
            if(id=="saved-picks")add("Saved picks","Your list on this console","icon_favorites",[this]{savedPicks();});
            if(id=="connectors")add("Connectors","Connect or switch sources","icon_cable",[this]{connectors();});
            if(id=="multiview")add("Multiview","Watch up to four sources","icon_rows_2",[this]{paneMenu();});
            if(id=="settings")add("Settings","Playback, display, audio and account","icon_settings",[this]{settingsRoot();});
        }
        page.pos=section;destinations=page;
    }
    bool crossPending=false;
    unsigned crossVersion=0;
    int crossPos=0;
    int64_t crossSince=0;
    // A tap and a hold are mutually exclusive. The keyboard, games, pairing,
    // reader and Multiview continue to own their button edges directly.
    bool controller(uint32_t pressed,uint32_t held,uint32_t released,int64_t now){
        using namespace PadButtons;
        if(pressed && wakeAmbient()){crossPending=false;return true;}
        pressed=mapHomeButtons(pressed);
        if(crossPending && (generation!=crossVersion || page.pos!=crossPos ||
           overlay || busy || (pressed&~Cross) || game.live() || evo_keyboard_is_open()))crossPending=false;
        if(crossPending){
            if(now-crossSince>=500 && ((held|released)&Cross)){
                crossPending=false;
                if(page.hold){auto action=page.hold;action();return true;}
                if(page.homeFeed || !page.downloadsDir.empty())return input(Options);
                if(size_t(page.pos)<page.rows.size()){
                    auto row=page.rows[page.pos];
                    if(row.item){
                        show(row.label,row.detail);
                        add("Details",row.item->name,"",row.choose);
                        watchlistAction(row.item);pickAction(row.item);
                        if(canDownload(*row.item))add("Download","Save on this console","",[this,item=row.item]{downloadTitle(item);});
                        return true;
                    }
                }
                return input(Cross);
            }
            if(released&Cross){crossPending=false;return input(Cross);}
            return true;
        }
        if(pressed==Cross && (held&Cross) && !overlay && !busy && !sensitive && !reading &&
           !mosaic.active && !game.live() && !pairing.provider && !rail() && !evo_keyboard_is_open() &&
           !(page.browse && page.browse->control>=0) &&
           (page.hold || page.homeFeed || (!page.downloadsDir.empty() && size_t(page.pos)<page.rows.size() && page.rows[page.pos].kind=="Download") ||
            (!page.splitSearch && page.gallery && size_t(page.pos)<page.rows.size() && page.rows[page.pos].item))){
            crossPending=true;crossSince=now;crossPos=page.pos;crossVersion=generation;return true;
        }
        return input(pressed);
    }
    bool input(uint32_t keys){
        if(keys && wakeAmbient())return true;
        if(!overlay && (page.fitScreen || page.themeGrid))return displayInput(keys);
        if(!overlay && page.editor && themeEditorInput(keys))return true;
        if(shelfPair.active()){
            if(keys&PadButtons::Circle)back();
            return true;
        }
        if(companionShowing()){
            if(keys&(PadButtons::Circle|PadButtons::Cross))hideCompanion();
            return true;
        }
        finishDisplayCheck();
        if(hdmiControl.running()){
            if(keys&PadButtons::Circle)closeControl();
            return true;
        }
        if(pleazyng_dv_bars_active()){
            if(keys&PadButtons::Circle)plzdv::cancelBars();
            return true;
        }
        if(game.live())return true;
        if(!privatePairCode.empty()){
            if(keys&PadButtons::Circle)cancelPrivatePairing();
            return true;
        }
        if(evo_keyboard_is_open())return true;
        if(page.profileGrid && !overlay && !reading && !mosaic.active)return pickerInput(keys);
        if(page.plexServers && !overlay && !reading && !mosaic.active){
            if((keys&PadButtons::Circle) || (busy && (keys&PadButtons::Cross)))back();
            else if(!busy && !page.rows.empty()){
                if(keys&PadButtons::Up)page.pos=std::max(0,page.pos-1);
                else if(keys&PadButtons::Down)page.pos=std::min(int(page.rows.size())-1,page.pos+1);
                else if(keys&PadButtons::Cross){auto fn=page.rows[page.pos].choose;fn();}
            }
            return true;
        }
        if(auto p=pairing.provider){
            if(keys&PadButtons::Circle)back();
            else if(!busy && (keys&PadButtons::Triangle))startPairing(p,false);
            else if(!busy && (keys&PadButtons::Square) && p->sign_in)passwordLogin(p,false);
            else if(!busy && string(p->id)=="jellyfin"){
                if(keys&PadButtons::Left)pairing.newCode=!p->sign_in;
                else if(keys&PadButtons::Right)pairing.newCode=true;
                else if(keys&PadButtons::Cross){
                    if(pairing.newCode || !p->sign_in)startPairing(p,false);
                    else passwordLogin(p,false);
                }
            }else if(!busy && string(p->id)=="plex"){
                if(keys&PadButtons::Left)pairing.newCode=true;
                else if(keys&PadButtons::Right)pairing.newCode=false;
                else if(keys&PadButtons::Cross){
                    if(pairing.newCode)startPairing(p,false);
                    else back();
                }
            }
            return true;
        }
        if(page.plexLink!=plztv::LinkView::Mode::Active && !busy){
            if(keys)page.plexRetry={};
            if(keys&PadButtons::Circle)back();
            else if(keys&(PadButtons::Left|PadButtons::Up))page.pos=std::max(0,page.pos-1);
            else if(keys&(PadButtons::Right|PadButtons::Down))page.pos=std::min(page.pos+1,int(page.rows.size())-1);
            else if(keys&(PadButtons::Cross|PadButtons::Triangle)){
                auto fn=page.rows[keys&PadButtons::Triangle?0:page.pos].choose;fn();
            }
            return true;
        }
        if(toolsOpen && !busy && (keys&PadButtons::Options)){closeTools();return true;}
        if(!overlay && !reading && !busy && !mosaic.active){
            if((keys&PadButtons::Options) && page.options){auto action=page.options;action();return true;}
            if((keys&PadButtons::TouchPad) && page.find){auto action=page.find;action();return true;}
            if(libraryInput(keys))return true;
        }
        if(letterInput(keys) || railInput(keys) || deckInput(keys))return true;
        if(!reading && !mosaic.active && !busy && page.guide && guideInput(keys))return true;
        if(!reading && !mosaic.active && !busy && sectionInput(keys))return true;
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
            removeRecentQuery(size_t(page.pos));
            historyMenu(false);
            return true;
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
            if(keys&PadButtons::Up)page.pos=std::max(0,page.pos-1);
            if(keys&PadButtons::Down)page.pos=std::min(count-1,page.pos+1);
            if(keys&PadButtons::Left)page.pos=std::max(0,page.pos-(page.details?1:EVO_RMLUI_LIST_ROWS));
            if(keys&PadButtons::Right)page.pos=std::min(count-1,page.pos+(page.details?1:EVO_RMLUI_LIST_ROWS));
            if(keys&PadButtons::Cross){Action fn=page.rows[page.pos].choose;fn();}
        }
        return true;
    }
    void render(uint32_t* fb,int w,int h){
        if(barsPending && !pleazyng_dv_bars_active()){
            barsPending=false;
            auto result=plzdv::barReport();
            bool simulated=result.route==plzdv::BarRoute::Rehearsal;
            const char *label=simulated?"Rehearse test bars":
                result.route==plzdv::BarRoute::Onboard?"Onboard test bars":"4K HDMI test bars";
            for(auto& row:page.rows)if(row.label==label)row.badge=plzdv::barName(result.state);
            page.hint=string(plzdv::barName(result.state))+". "+std::to_string(result.retired)+
                (simulated?" normal flips. Controller simulated.":" test flips. Check the captured signal separately.");
        }
        string where=std::to_string(part+1)+" / "+std::to_string(parts.size());
        if(game.live() && !busy && (game.large || mosaic.active)){
            evo_rmlui_image_params_t p{};
            string title=game.large?"Touchpad + Options  Close":
                "Hold Touchpad    Triangle  Fullscreen    L1 / R1  Pane    Left  Mix    L2 / R2  Volume  "+
                std::to_string(mosaic.gain[mosaic.focus])+"%";
            if(!game.large && mosaic.editing)title="Hold Touchpad    D-pad  Move    L1 / R1  Resize    Cross  Done";
            else if(!game.large && mosaic.floating)title="Hold Touchpad    L3  Move / resize    Triangle  Fullscreen    L1 / R1  Pane";
            if(game.suspended)title=string("Input suspended    Touchpad + ")+(game.alongside?"R3":"L3")+
                "  Resume    Touchpad + Options  Close";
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
            row.icon_path=appearance.badges && src.watched()?"../icons/icon_pleazyng_watched.png":
                       src.icon;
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
        else if(page.route==Route::Report)drawQr(reportQr,reportQrSize,fb,w,h);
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
        drawQr(privateQr,privateQrSize,fb,width,height);
    }

    void drawQr(const vector<uint32_t>& pixels,int size,uint32_t* fb,int width,int height){
        if(!fb || size<=0 || pixels.size()!=size_t(size)*size || width<size || height<size)return;
        const int left=width-size-72, top=(height-size)/2;
        if(left<0 || top<0)return;
        for(int y=0;y<size;y++)
            std::copy_n(pixels.data()+size_t(y)*size,size,fb+size_t(top+y)*width+left);
    }
};
inline Hub& hub(){static Hub instance;return instance;}
}

extern "C" int pleazyng_private_gateway_route(const char* url,char* mapped,size_t mappedSize,
                                                char* token,size_t tokenSize,char* ca,size_t caSize){
    return plz::privateGateway().route(url,mapped,mappedSize,token,tokenSize,ca,caSize);
}
