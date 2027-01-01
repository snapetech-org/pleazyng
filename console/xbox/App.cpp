// SPDX-License-Identifier: GPL-3.0-or-later
// C++/WinRT, programmatic UWP XAML. No desktop window or external player.
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.ApplicationModel.Activation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Data.Json.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.Storage.Pickers.h>
#include <winrt/Windows.Media.Core.h>
#include <winrt/Windows.Graphics.Display.Core.h>
#include <winrt/Windows.System.h>
#include <cmath>
#include <d3d11_1.h>
#include <dxva.h>
#include <mfapi.h>
#include <mfobjects.h>
#include <winrt/Windows.Media.Playback.h>
#include <winrt/Windows.Media.Protection.h>
#include <winrt/Windows.UI.h>
#include <winrt/Windows.UI.Core.h>
#include <winrt/Windows.UI.Xaml.h>
#include <winrt/Windows.UI.Xaml.Controls.h>
#include <winrt/Windows.UI.Xaml.Controls.Primitives.h>
#include <winrt/Windows.UI.Xaml.Input.h>
#include <winrt/Windows.UI.Xaml.Media.h>
#include <winrt/Windows.UI.Xaml.Media.Imaging.h>
#include <winrt/Windows.Web.Http.h>
#include <winrt/Windows.Web.Http.Filters.h>
#include <winrt/Windows.Web.Http.Headers.h>
#include <chrono>
#include <string>
#include <vector>
#include <functional>
#include <algorithm>
#include <cwctype>
#include <memory>
#include <deque>
#include <winrt/Windows.Gaming.Input.h>
#include <xaudio2.h>
#include <charconv>
#include <ctime>
#include "../common/game_shelf.h"
#include "../common/resume_ticks.h"
#include "../direct/client.h"
#include "../common/game_wire.h"
#include "../common/soak.h"
#include "../common/record_hls.h"
#include "../common/record_window.h"
#include <winrt/Windows.Data.Pdf.h>
#include <winrt/Windows.Storage.FileProperties.h>
#include <winrt/Windows.Security.Credentials.h>
#define STBI_NO_STDIO
#define STBI_ONLY_PNG
#define STBI_SUPPORT_ZLIB
#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"
#define PLZ_INFLATE stbi_zlib_decode_noheader_buffer
#include "../common/novel.h"
#include "routes.h"
#include "Feeds.h"
#include "DvrPlan.h"
#include <winrt/Windows.Networking.Sockets.h>
#include "Room.h"
#include "xbox_probe.h"

using namespace winrt;
using namespace Windows::Foundation;
using namespace Windows::Data::Json;
using namespace Windows::Storage;
using namespace Windows::Media::Playback;
using namespace Windows::Media::Protection;
using namespace Windows::UI::Xaml;
using namespace Windows::UI::Xaml::Controls;
using namespace Windows::UI::Core;
using namespace Windows::Web::Http;
using namespace pleazyng;
using namespace Windows::Graphics::Display::Core;
using S = std::wstring;

namespace {
S str(JsonObject const& obj, hstring const& key) {
    if (!obj || !obj.HasKey(key)) return {};
    auto v = obj.Lookup(key);
    if (v.ValueType()==JsonValueType::String) return S(v.GetString());
    if (v.ValueType()==JsonValueType::Number) return std::to_wstring(static_cast<int64_t>(v.GetNumber()));
    return {};
}
int64_t integer(JsonObject const& obj, hstring const& key) {
    return _wtoi64(str(obj,key).c_str());
}
double mediaTime(JsonObject const& obj, hstring const& key) {
    if(!obj || !obj.HasKey(key))return 0;
    auto value=obj.Lookup(key);
    if(value.ValueType()==JsonValueType::Number)return value.GetNumber();
    if(value.ValueType()!=JsonValueType::String)return 0;
    auto digits=value.GetString();
    if(digits.size()>16)return 0;
    double n=0;
    for(auto c:digits) {
        if(c<L'0' || c>L'9')return 0;
        n=n*10+(c-L'0');
    }
    return n;
}
int64_t mediaResume(JsonObject const& row,JsonObject const& state,bool plex=false) {
    return resumeTicks(plex?mediaTime(row,L"viewOffset"):mediaTime(state,L"PlaybackPositionTicks"),
                       mediaTime(row,plex?L"duration":L"RunTimeTicks"),plex);
}
bool flag(JsonObject const& obj, hstring const& key) {
    return obj && (obj.GetNamedBoolean(key,false) || integer(obj,key)==1);
}
JsonArray array(JsonObject const& obj, hstring const& key) {
    return obj ? obj.GetNamedArray(key,JsonArray{}) : JsonArray{};
}
JsonObject first(JsonObject const& obj, hstring const& key) {
    auto a=array(obj,key);
    return a.Size()?a.GetObjectAt(0):JsonObject{nullptr};
}
S encode(S const& s) { return S(Uri::EscapeComponent(s)); }
S lower(S s) {
    std::transform(s.begin(),s.end(),s.begin(),[](wchar_t c){ return std::towlower(c); });
    return s;
}
bool sourceAllows(JsonObject const& source,hstring const& key) {
    if(!source || !source.HasKey(key))return true;
    auto field=source.Lookup(key);
    if(field.ValueType()==JsonValueType::Boolean)return field.GetBoolean();
    if(field.ValueType()==JsonValueType::Null)return true;
    if(field.ValueType()==JsonValueType::Number)return field.GetNumber()==1;
    return field.ValueType()==JsonValueType::String && capabilityEnabled(lower(S(field.GetString())));
}
S address(S const& value) {
    Uri uri(value);
    if ((uri.SchemeName()!=L"https" && uri.SchemeName()!=L"http") || uri.Host().empty() ||
        !uri.UserName().empty() || !uri.Password().empty() || !uri.Fragment().empty())
        throw hresult_invalid_argument();
    return S(uri.AbsoluteUri());
}
// Decoder and display capabilities are independent. This probe reports
// available D3D11VA output formats, never the OS player's chosen decoder.
S surfaceInfo() {
    S result=L"App memory limit   "+std::to_wstring(Windows::System::MemoryManager::AppMemoryUsageLimit()/(1024*1024))+L" MiB";
    com_ptr<ID3D11Device> device;
    if (FAILED(D3D11CreateDevice(nullptr,D3D_DRIVER_TYPE_HARDWARE,nullptr,
        D3D11_CREATE_DEVICE_VIDEO_SUPPORT | D3D11_CREATE_DEVICE_BGRA_SUPPORT,
        nullptr,0,D3D11_SDK_VERSION,device.put(),nullptr,nullptr))) return result;
    auto video=device.try_as<ID3D11VideoDevice>();
    BOOL supported=FALSE;
    if(video && SUCCEEDED(video->CheckVideoDecoderFormat(&D3D11_DECODER_PROFILE_HEVC_VLD_MAIN10,DXGI_FORMAT_P010,&supported)) && supported)
        result+=L"   •   D3D11 HEVC 10-bit surface available";
    return result;
}
Capabilities probe() {
    Capabilities c;
    try {
        ProtectionCapabilities support;
        auto can=[&](S size, S display) {
            S type=L"video/mp4;codecs=\"hvc1,mp4a\";features=\""+size+
                L",decode-bitrate=20000,decode-fps=30,decode-bpc=10"+display+L"\"";
            return support.IsTypeSupported(type,L"com.microsoft.playready.hardware")==ProtectionCapabilityResult::Probably;
        };
        S hd=L"decode-res-x=1920,decode-res-y=1080", uhd=L"decode-res-x=3840,decode-res-y=2160";
        c.main10=can(hd,L"");
        c.uhd=can(uhd,L",display-res-x=3840,display-res-y=2160,display-bpc=8");
        c.hdr=c.uhd ? can(uhd,L",display-res-x=3840,display-res-y=2160,display-bpc=10,hdr=1") :
                      can(hd,L",display-res-x=1920,display-res-y=1080,display-bpc=10,hdr=1");
    } catch (...) {}
    return c;
}
Source inspect(JsonObject const& media, bool plex) {
    Source s;
    auto streams=plex?array(first(media,L"Part"),L"Stream"):array(media,L"MediaStreams");
    auto number=[&](hstring a,hstring b){return streamDimension(integer(media,plex?a:b),0);};
    s.width=number(L"width",L"Width"); s.height=number(L"height",L"Height");
    S containerCodec=lower(str(media,L"videoCodec"));
    JsonObject video{nullptr};
    unsigned best=0;
    for (auto const& item:streams) {
        if(item.ValueType()!=JsonValueType::Object)continue;
        auto candidate=item.GetObject();
        if(plex?integer(candidate,L"streamType")!=1:str(candidate,L"Type")!=L"Video")continue;
        auto marked=[&](hstring const& key) {
            return flag(candidate,key) || lower(str(candidate,key))==L"true";
        };
        unsigned rank=videoPriority(!plex && marked(L"IsExternal"),plex && marked(L"selected"),
                                    marked(plex?L"default":L"IsDefault"));
        if(rank>best){video=candidate;best=rank;}
    }
    S trackCodec=lower(str(video,plex?L"codec":L"Codec"));
    auto codec=sourceCodec(trackCodec,containerCodec);
    s.hevc=requiresHevc(codec);
    s.dolby=dolbyTag(codec);
    if(video) {
        s.width=streamDimension(integer(video,plex?L"width":L"Width"),s.width);
        s.height=streamDimension(integer(video,plex?L"height":L"Height"),s.height);
        s.profile=static_cast<unsigned>(integer(video,plex?L"DOVIProfile":L"DvProfile"));
        s.compatibility=static_cast<unsigned>(integer(video,plex?L"DOVIBLCompatID":L"DvBlSignalCompatibilityId"));
        s.el=plex?flag(video,L"DOVIELPresent"):flag(video,L"ElPresentFlag") || flag(video,L"DvElPresentFlag");
        s.rpu=plex?flag(video,L"DOVIRPUPresent"):
            flag(video,video.HasKey(L"RpuPresentFlag")?L"RpuPresentFlag":L"DvRpuPresentFlag");
        S primary=lower(str(video,L"VideoRangeType"));
        S secondary=lower(str(video,L"VideoRange"));
        S plexType=plex?lower(str(video,L"videoRangeType")):S{};
        S plexRange=plex?lower(str(video,L"videoRange")):S{};
        S range=primary+L" "+secondary+L" "+plexType+L" "+plexRange;
        S curve=lower(str(video,plex?L"colorTrc":L"ColorTransfer"));
        s.dolby=s.dolby || flag(video,L"DOVIPresent") || s.el || s.rpu || s.compatibility ||
            dolbyTag(lower(str(video,plex?L"codecTag":L"CodecTag"))) ||
            dolbyTag(lower(str(video,plex?L"codecTagString":L"CodecTagString"))) ||
            (plex && dolbyTag(lower(str(video,L"codecID")))) ||
            range.find(L"dovi")!=S::npos || range.find(L"dolby")!=S::npos;
        s.transfer=sourceTransfer({primary,secondary,plexType,plexRange,curve},s.dolby || s.profile!=0);
    }
    return s;
}
struct LibraryPage { S id, title, query; unsigned offset{}; bool live{}; };
struct Entry { S id, title, type; int64_t ticks{}; bool folder{}; S extension; double durationMs{}; };
struct Artwork { S path; Image image{nullptr}; };

constexpr int64_t second=10000000;
constexpr unsigned limit=36;
}

#include "Embedded.h"
extern "C" {
#define PLZ_GAME_D3D 1
#include "../common/game_avc.h"
}

struct App : ApplicationT<App> {
    Grid root;
    StackPanel page;
    TextBlock status;
    ScrollViewer scroll;
    TextBox server, username, search, url;
    PasswordBox secret;
    ComboBox provider;
    ToggleSwitch automatic;
    MediaPlayerElement screen;
    MediaPlayer engine{nullptr};
    DispatcherTimer timer;
    HttpClient client{nullptr};
    S origin, token, user, agent;
    bool pairing{}, displayBusy{}, changedDisplay{};
    bool plex{}, converted{}, playing{};
    uint64_t generation{};
    Entry current;
    SourceLink links;
    std::vector<LibraryPage> history;
    TextBlock label(S const& value, double size=22) {
        TextBlock t;
        t.Text(value); t.FontSize(size); t.TextWrapping(TextWrapping::Wrap);
        t.Margin({0,4,0,8});
        return t;
    }
    void append(UIElement const& node) { page.Children().Append(node); }
    Button button(S const& title, std::function<void()> run) {
        Button b;
        b.Content(box_value(hstring(title)));
        b.HorizontalAlignment(HorizontalAlignment::Stretch);
        b.HorizontalContentAlignment(HorizontalAlignment::Left);
        b.Padding({16,10,16,10}); b.FontSize(21); b.Margin({0,2,0,2});
        b.Click([this,run](auto const&,auto const&){
            try { run(); } catch (...) { status.Text(L"Unable to open this item."); }
        });
        append(b);
        return b;
    }
    // Two sequential queues per page. Fetch through the same no-redirect
    // connection as the catalog and keep credentials out of image URLs.
    fire_and_forget covers(uint64_t id, std::vector<Artwork> queue) {
        using namespace Windows::Storage::Streams;
        while(!queue.empty() && id==generation) {
            auto art=queue.back();queue.pop_back();
            try {
                HttpRequestMessage req(HttpMethod::Get(),Uri(origin+art.path));
                req.Headers().Insert(plex?L"X-Plex-Token":L"X-Emby-Token",token);
                auto res=co_await client.SendRequestAsync(req,HttpCompletionOption::ResponseHeadersRead);
                if(id!=generation)co_return;
                if(!res.IsSuccessStatusCode())continue;
                auto input=co_await res.Content().ReadAsInputStreamAsync();
                InMemoryRandomAccessStream data;
                while(data.Size()<=2*1024*1024) {
                    auto chunk=co_await input.ReadAsync(Buffer(32768),32768,InputStreamOptions::Partial);
                    if(id!=generation)co_return;
                    if(!chunk.Length())break;
                    co_await data.WriteAsync(chunk);
                }
                if(data.Size()==0 || data.Size()>2*1024*1024)continue;
                data.Seek(0);
                Media::Imaging::BitmapImage bitmap;
                bitmap.DecodePixelWidth(144);
                co_await bitmap.SetSourceAsync(data);
                if(id==generation)art.image.Source(bitmap);
            } catch (...) {} // A missing poster must not hide its title.
        }
    }
    void clear(S const& text) {
        page.Children().Clear();
        status.Text(text);
        scroll.ChangeView(nullptr,box_value(0.0).as<IReference<double>>(),nullptr,true);
    }
    // This diagnostic uses an idle view. Never send PQ frames in an LLDV mode.
    fire_and_forget testDisplay(bool dv) {
        if(displayBusy || playing || grid || game || decoder) co_return;
        auto lifetime=get_strong();
        auto id=generation;
        displayBusy=true;
        bool accepted=false;
        S result=L"No compatible display mode found.";
        HdmiDisplayInformation hdmi{nullptr};
        try {
            hdmi=HdmiDisplayInformation::GetForCurrentView();
            HdmiDisplayMode best{nullptr};
            double score=1e12;
            if(hdmi) {
                auto currentMode=hdmi.GetCurrentDisplayMode();
                for(auto const& m:hdmi.GetSupportedDisplayModes()) {
                    if(m.StereoEnabled() || m.RefreshRate()>60.01 ||
                       !(dv?m.IsDolbyVisionLowLatencySupported():m.IsSmpte2084Supported()))continue;
                    double distance=std::abs(m.RefreshRate()-(currentMode?currentMode.RefreshRate():60.0));
                    if(currentMode && (m.ResolutionWidthInRawPixels()!=currentMode.ResolutionWidthInRawPixels() ||
                        m.ResolutionHeightInRawPixels()!=currentMode.ResolutionHeightInRawPixels()))distance+=1000;
                    if(distance<score){score=distance;best=m;}
                }
            }
            if(best) {
                status.Text(L"Requesting display mode…");
                accepted=co_await hdmi.RequestSetCurrentDisplayModeAsync(best,
                    dv?HdmiDisplayHdrOption::DolbyVisionLowLatency:HdmiDisplayHdrOption::Eotf2084);
                changedDisplay|=accepted;
                result=accepted?L"Mode accepted. Confirm the signal on the display separately.":L"Display mode request declined.";
                if(accepted) {
                    S name=dv?L"Low-latency Dolby Vision":L"HDR10";
                    apartment_context ui;
                    for(int i=8;i>0 && id==generation && Window::Current().Visible();--i) {
                        status.Text(name+L" requested • Check the TV • Restoring in "+std::to_wstring(i)+L" s");
                        co_await resume_after(std::chrono::seconds(1));
                        co_await ui;
                    }
                }
            }
        } catch (...) { result=L"Display test interrupted or unavailable."; }
        if(changedDisplay && hdmi) {
            try {
                co_await hdmi.SetDefaultDisplayModeAsync();
                changedDisplay=false;
            } catch (...) {}
        }
        displayBusy=false;
        if(id==generation)status.Text(changedDisplay?S(L"Could not restore the default mode. Select Back to retry."):result);
        if(id!=generation && changedDisplay)restoreDisplay();
    }
    void playbackInfo() {
        using namespace plz::console;
        clear(L"Playback capabilities");
        button(L"‹  Back",[this]{home();}).Focus(FocusState::Programmatic);
        pairing=true;
        append(label(L"These are runtime queries. The TV still needs to confirm the actual signal.",18));
        append(label(surfaceInfo()));
        if(!lastSignal.empty())append(label(lastSignal,17));
        if(!report.empty()) {
            append(label(lastPath,17));
            button(L"Save last embedded playback report",[this]{saveReport();});
        }
        if(!gridReport.empty())button(L"Save last multiview report",[this]{saveReport(false,true);});
        if(!timedReport.empty()) {
            append(label(L"Longest 4K runs in seconds • FEL "+std::to_wstring(soak.best[PLZ_FEL]/1000)+
                L" • Neural "+std::to_wstring(soak.best[PLZ_NEURAL]/1000)+
                L" • Four decoded streams "+std::to_wstring(soak.best[PLZ_GRID]/1000)+
                L" • Four clocks "+std::to_wstring(soak.best[PLZ_GRID_CLOCK]/1000)+
                L" • DV request "+std::to_wstring(soak.best[PLZ_DV_CLOCK]/1000),17));
            button(L"Save last timed playback report",[this]{saveReport(true);});
        }
        ProtectionCapabilities support;
        for(auto const& q:xboxprobe::probePlan()) {
            auto query=XboxMedia::playreadyFeature(q.codec,q.dims,q.hdr,q.display,q.displayBpc);
            S result=L"Query unavailable";
            try {
                auto value=support.IsTypeSupported(to_hstring(query),L"com.microsoft.playready.hardware");
                result=value==ProtectionCapabilityResult::Probably?L"Available":
                       value==ProtectionCapabilityResult::Maybe?L"Possible":L"Unsupported";
            } catch (...) {}
            append(label(S(to_hstring(codecName(q.codec)))+L"    "+std::to_wstring(q.dims.height)+L"p"+
                std::to_wstring(q.dims.fps)+(q.hdr?L"    HDR10 display    ":L"    decoder    ")+result));
        }
        try {
            auto hdmi=HdmiDisplayInformation::GetForCurrentView();
            if(!hdmi)return;
            auto mode=hdmi.GetCurrentDisplayMode();
            if(mode) append(label(L"Current HDMI mode    "+std::to_wstring(mode.ResolutionWidthInRawPixels())+
                L" × "+std::to_wstring(mode.ResolutionHeightInRawPixels())+L"   "+
                std::to_wstring(int(mode.RefreshRate()+0.5))+L" Hz"));
            bool dv=false,hdr=false;
            for(auto const& m:hdmi.GetSupportedDisplayModes()) {
                dv|=m.IsDolbyVisionLowLatencySupported();
                hdr|=m.IsSmpte2084Supported();
            }
            if(hdr || dv)append(label(L"Mode test only. The screen may go black briefly. Back ends the test.",17));
            if(hdr)button(L"Test HDR10 • 8 seconds",[this]{testDisplay(false);});
            if(dv)button(L"Test low-latency Dolby Vision • 8 seconds",[this]{testDisplay(true);});
            append(label(dv?L"Display advertises low-latency Dolby Vision. Output is unverified.":
                            L"No low-latency Dolby Vision mode reported.",17));
        } catch (...) {append(label(L"HDMI mode information unavailable."));}
    }
    static S newPlaySession() {
        return S(to_hstring(Windows::Foundation::GuidHelper::CreateNewGuid())).substr(1,36);
    }
    HttpRequestMessage encoderStop{nullptr};
    S conversionUrl(SourceLink const& src,S const& session,HttpRequestMessage &pending) {
        auto pair=conversionRequests(src.fallback,plex,agent,session);
        if(pair.stream.empty()||origin.empty()||!pair.stream.starts_with(origin+L"/"))
            throw hresult_invalid_argument();
        pending=serverMessage(pair.stop,pair.remove?HttpMethod::Delete():HttpMethod::Get());
        return pair.stream;
    }
    fire_and_forget releaseEncoder(HttpRequestMessage message) {
        try {co_await client.SendRequestAsync(message);}catch(...) {}
    }
    void finishEncoder(HttpRequestMessage &pending) {
        if(!pending)return;
        auto message=pending;
        pending=nullptr;
        releaseEncoder(message);
    }
    #include "Playback.h"
    #include "Downloads.h"
    #include "Grid.h"
    #include "Soak.h"
    #include "Library.h"
    #include "Game.h"
    #include "Channels.h"
    #include "Record.h"
    #include "Dvr.h"
    #include "Party.h"
    void home() {
        cancelPair();
        restoreDisplay();
        tiles.clear();picking=false;
        refreshHome();
    }
    void refreshHome() {
        channels.clear();pickingDownloads=false;
        ++generation; pairing=false; history.clear(); token.clear(); origin.clear(); user.clear();
        secret.Password(L""); search.Text(L""); url.Text(L"");
        clear(L"Connect a library or open a stream");
        gatewayKey.Password(L"");
        button(L"Game streaming  •  Moonlight and Steam",[this]{games();});
        button(L"On this Xbox  •  Downloads",[this]{downloads();});
        button(L"Saved libraries",[this]{profiles();});
        button(L"Reading room  •  EPUB, CBZ, PDF and text",[this]{readBook();});
        append(provider); append(server); append(username); append(secret);
        button(L"Connect",[this]{connect();});
        button(L"Link Plex with a code",[this]{pair(true);});
        button(L"Jellyfin Quick Connect",[this]{pair(false);});
        append(url);
        button(picking?L"Add URL to multiview":L"Play URL",[this]{
            auto value=address(S(url.Text()));
            if(picking){addTile(L"Direct stream",{value,{},{}});url.Text(L"");}
            else play({L"",L"Direct stream",L""},{value,{},{}});
        });
        button(L"Browse M3U, RSS or Atom",[this]{loadChannels();});
        button(L"Record MPEG-TS or HLS stream",[this]{
            recordOptions(L"Direct stream",address(S(url.Text())));
        });
        button(L"Download URL for offline playback",[this]{
            auto value=address(S(url.Text()));S path=Uri(value).Path().c_str();
            auto dot=path.rfind(L'.');
            confirmCopy({L"",L"Offline media",L"",0,false,dot==S::npos?L"":lower(path.substr(dot))},value);
        });
        button(picking?L"Add local videos to multiview":L"Browse local files",[this]{pick();});
        tileControls();
        append(automatic);append(neural);
        auto c=probe();
        append(label(S(L"System reports   HEVC Main10 ")+(c.main10?L"available":L"unknown")+
            (c.uhd?L"   •   4K":L"   •   4K unconfirmed")+(c.hdr?L"   •   HDR10":L"   •   HDR unconfirmed")+
            L"\nDolby Vision conversion uses Direct3D or CPU when compatible. Check Playback capabilities for Dolby Vision track and display support.",17));
        if(!lastPath.empty())append(label(lastPath,17));
        button(L"Playback capabilities",[this]{playbackInfo();});
        provider.Focus(FocusState::Programmatic);
    }
    void OnLaunched(Windows::ApplicationModel::Activation::LaunchActivatedEventArgs const&) {
        RequiresPointerMode(ApplicationRequiresPointerMode::WhenRequested);
        root.Background(Media::SolidColorBrush(Windows::UI::Color{255,15,18,24}));
        root.RequestedTheme(ElementTheme::Dark);
        StackPanel shell;
        shell.Margin({70,38,70,36});
        auto name=label(L"Pleazyng",36);
        name.Foreground(Media::SolidColorBrush(Windows::UI::Color{255,91,223,187}));
        shell.Children().Append(name);
        shell.Children().Append(status); status.FontSize(21); status.TextWrapping(TextWrapping::Wrap);
        scroll.Content(page);
        scroll.VerticalScrollMode(ScrollMode::Enabled);
        scroll.VerticalScrollBarVisibility(ScrollBarVisibility::Auto);
        shell.Children().Append(scroll);
        root.Children().Append(shell);
        root.Children().Append(screen);
        roomLabel=label(L"",18);roomLabel.IsHitTestVisible(false);
        roomLabel.Visibility(Visibility::Collapsed);
        roomLabel.Margin({64,32,64,0});
        roomLabel.HorizontalAlignment(HorizontalAlignment::Left);
        roomLabel.VerticalAlignment(VerticalAlignment::Top);
        roomLabel.Foreground(Media::SolidColorBrush(Windows::UI::Color{255,119,245,213}));
        root.Children().Append(roomLabel);
        heartbeat.Interval(std::chrono::milliseconds(250));
        heartbeat.Tick([this](auto const&,auto const&){tickRoom();});
        screen.Visibility(Visibility::Collapsed);
        screen.AreTransportControlsEnabled(true);
        screen.AutoPlay(false);
        screen.TransportControls().IsFullWindowButtonVisible(false);
        root.SizeChanged([this](auto const&, SizeChangedEventArgs const& e){
            scroll.Height(std::max(200.,double(e.NewSize().Height)-204));
        });
        for (auto title:{L"Jellyfin",L"Emby",L"Plex"}) provider.Items().Append(box_value(hstring(title)));
        provider.SelectedIndex(0);
        provider.SelectionChanged([this](auto const&,auto const&){
            username.Visibility(provider.SelectedIndex()==2?Visibility::Collapsed:Visibility::Visible);
            secret.Password(L""); username.Text(L"");
        });
        server.PlaceholderText(L"Server URL including https://");
        username.PlaceholderText(L"Username • leave blank to use an access token");
        secret.PlaceholderText(L"Password or access token");
        url.PlaceholderText(L"Video, audio, HLS, M3U or podcast URL");
        search.PlaceholderText(L"Search this library");
        automatic.Header(box_value(L"Dolby Vision compatibility"));
        automatic.OnContent(box_value(L"Automatic")); automatic.OffContent(box_value(L"Off"));
        av_log_set_level(AV_LOG_QUIET);
        auto prefs=ApplicationData::Current().LocalSettings().Values();
        if(!prefs.HasKey(L"clientId"))
            prefs.Insert(L"clientId",box_value(to_hstring(Windows::Foundation::GuidHelper::CreateNewGuid())));
        agent=L"Pleazyng-"+S(unbox_value<hstring>(prefs.Lookup(L"clientId"))).substr(1,36);
        neural.Header(box_value(L"Motion smoothing"));
        neural.OnContent(box_value(L"Neural • SDR up to 4K, subject to frame time"));neural.OffContent(box_value(L"Off"));
        neural.IsOn(prefs.HasKey(L"neural")&&unbox_value_or<bool>(prefs.Lookup(L"neural"),false));
        neural.Toggled([this,prefs](auto const&,auto const&){prefs.Insert(L"neural",box_value(neural.IsOn()));});
        automatic.IsOn(!prefs.HasKey(L"dvAuto") || unbox_value_or<bool>(prefs.Lookup(L"dvAuto"),true));
        automatic.Toggled([this,prefs](auto const&,auto const&){prefs.Insert(L"dvAuto",box_value(automatic.IsOn()));});
        auto filter=Filters::HttpBaseProtocolFilter();
        filter.AllowAutoRedirect(false); filter.UseProxy(false);
        filter.CacheControl().ReadBehavior(Filters::HttpCacheReadBehavior::MostRecent);
        filter.CacheControl().WriteBehavior(Filters::HttpCacheWriteBehavior::NoCache);
        filter.AutomaticDecompression(true); filter.CookieUsageBehavior(Filters::HttpCookieUsageBehavior::NoCookies);
        client=HttpClient(filter);
        client.DefaultRequestHeaders().UserAgent().ParseAdd(L"Pleazyng/1.0");
        SystemNavigationManager::GetForCurrentView().BackRequested([this](auto const&,BackRequestedEventArgs const& args){
            if(game){args.Handled(true);return;}
            if (decoder || grid || book || playing || pairing || !history.empty() || !origin.empty()) {args.Handled(true); back();}
        });
        sampleTimer.Interval(std::chrono::seconds(1));
        sampleTimer.Tick([this](auto const&,auto const&){samplePlayback();});
        timer.Interval(std::chrono::seconds(12));
        timer.Tick([this](auto const&,auto const&){progress(L"Progress");});
        auto w=Window::Current();
        w.VisibilityChanged([this](auto const&,auto const& args){
            if(!args.Visible()&&game)endGame(L"Game closed when the app left the foreground.");
        });
        w.Content(root); w.Activate();
        home();
    }
    void back() {
        if(copying){cancelCopy();return;}
        if(grid){closeGrid();return;}
        if(choosingRoom&&!playing) {
            ++generation;leaveRoom();releaseDecoder();choosingRoom=false;
            if(history.empty())home();else browse(history.back(),false);
            return;
        }
        if(decoder&&!playing){++generation;releaseDecoder();local=nullptr;status.Text(L"Opening cancelled.");return;}
        if(book){closeBook();return;}
        if (playing) { stop(false); return; }
        if(!channels.empty()||pickingDownloads){pickingDownloads=false;refreshHome();return;}
        if (history.size()<2) { home(); return; }
        history.pop_back(); browse(history.back(),false);
    }
    HttpRequestMessage serverMessage(S const& path,HttpMethod const& method) {
        HttpRequestMessage msg(method,Uri(origin+path));
        auto h=msg.Headers();
        h.TryAppendWithoutValidation(L"Accept",L"application/json");
        if (plex) {
            h.Insert(L"X-Plex-Client-Identifier",agent);
            h.Insert(L"X-Plex-Product",L"Pleazyng");
            h.Insert(L"X-Plex-Token",token);
        } else {
            h.TryAppendWithoutValidation(L"X-Emby-Authorization",L"MediaBrowser Client=\"Pleazyng\", Device=\"Xbox\", DeviceId=\""+agent+L"\", Version=\"1.0\"");
            if(!token.empty()) h.Insert(L"X-Emby-Token",token);
        }
        return msg;
    }
    IAsyncOperation<JsonObject> request(S path, S body=L"") {
        auto msg=serverMessage(path,body.empty()?HttpMethod::Get():HttpMethod::Post());
        if (!body.empty()) msg.Content(HttpStringContent(body,Windows::Storage::Streams::UnicodeEncoding::Utf8,L"application/json"));
        auto response=co_await client.SendRequestAsync(msg);
        response.EnsureSuccessStatusCode();
        auto data=co_await response.Content().ReadAsStringAsync();
        if (data.empty()) co_return JsonObject{};
        co_return JsonObject::Parse(data);
    }
    IAsyncOperation<hstring> plexAccount(S path, S key=L"", bool create=false) {
        HttpRequestMessage req(create?HttpMethod::Post():HttpMethod::Get(),Uri(L"https://plex.tv/api/v2/"+path));
        auto h=req.Headers();
        h.TryAppendWithoutValidation(L"Accept",L"application/json");
        h.Insert(L"X-Plex-Client-Identifier",agent); h.Insert(L"X-Plex-Product",L"Pleazyng");
        h.Insert(L"X-Plex-Platform",L"Xbox"); h.Insert(L"X-Plex-Device",L"Xbox Series");
        if(!key.empty()) h.Insert(L"X-Plex-Token",key);
        if(create) req.Content(HttpStringContent(L"strong=false",Windows::Storage::Streams::UnicodeEncoding::Utf8,
                                               L"application/x-www-form-urlencoded"));
        auto r=co_await client.SendRequestAsync(req);
        r.EnsureSuccessStatusCode();
        co_return co_await r.Content().ReadAsStringAsync();
    }
    void chooseServer(JsonArray const& servers) {
        clear(L"Select your Plex server");
        button(L"Cancel",[this]{home();}).Focus(FocusState::Programmatic);
        unsigned count=0;
        for(auto const& value:servers) {
            auto resource=value.GetObject();
            S key=str(resource,L"accessToken");
            if(key.empty() || str(resource,L"provides").find(L"server")==S::npos)continue;
            for(auto const& endpoint:array(resource,L"connections")) {
                auto connection=endpoint.GetObject();
                auto link=str(connection,L"uri");
                if(!link.starts_with(L"https://"))continue;
                auto uri=Uri(link);
                // Only send this server's token to its own TLS-protected Plex
                // endpoint. Never forward a plex.tv PIN token to a typed URL.
                if(!S(uri.Host()).ends_with(L".plex.direct") || !uri.Query().empty())continue;
                S host=address(link);
                while(host.back()==L'/')host.pop_back();
                button(str(resource,L"name")+(flag(connection,L"local")?L"   •   Local":L"   •   Remote"),
                    [this,key,host]{pairing=false;origin=host;token=key;history.clear();browse({L"",L"Libraries"});});
                ++count;
            }
        }
        if(!count)append(label(L"No secure Plex connections found. Use the server URL and a server token."));
    }
    fire_and_forget pair(bool usePlex) {
        auto id=++generation;
        try {
            pairing=true; plex=usePlex;
            origin.clear();token.clear();user.clear();secret.Password(L"");
            if(!plex) {
                origin=address(S(server.Text()));
                if(origin.find(L'?')!=S::npos)throw hresult_invalid_argument();
                while(origin.back()==L'/')origin.pop_back();
            }
            clear(L"Requesting a sign-in code…");
            button(L"Cancel",[this]{home();}).Focus(FocusState::Programmatic);
            JsonObject pin{nullptr};
            if(plex) pin=JsonObject::Parse(co_await plexAccount(L"pins",L"",true));
            else pin=co_await request(L"/QuickConnect/Initiate",L"{}");
            if(id!=generation) co_return;
            S code=str(pin,plex?L"code":L"Code");
            S handle=str(pin,plex?L"id":L"Secret");
            if(code.empty() || code.size()>12 || handle.empty())throw hresult_invalid_argument();
            status.Text(plex?L"Enter this code at plex.tv/link":L"Enter this code in Jellyfin → Quick Connect");
            append(label(code,56));
            for(unsigned poll=0;poll<90;++poll){
                apartment_context ui;
                co_await resume_after(std::chrono::seconds(2));
                co_await ui;
                if(id!=generation)co_return;
                if(usePlex) {
                    auto state=JsonObject::Parse(co_await plexAccount(L"pins/"+encode(handle)+L"?code="+encode(code)));
                    if(id!=generation)co_return;
                    auto account=str(state,L"authToken");
                    if(account.empty())continue;
                    auto data=co_await plexAccount(L"resources?includeHttps=1&includeRelay=1",account);
                    if(id!=generation)co_return;
                    chooseServer(JsonArray::Parse(data));co_return;
                }
                auto state=co_await request(L"/QuickConnect/Connect?Secret="+encode(handle));
                if(id!=generation)co_return;
                if(!flag(state,L"Authenticated"))continue;
                JsonObject body;body.SetNamedValue(L"Secret",JsonValue::CreateStringValue(handle));
                auto auth=co_await request(L"/Users/AuthenticateWithQuickConnect",S(body.Stringify()));
                if(id!=generation)co_return;
                token=str(auth,L"AccessToken");user=str(auth.GetNamedObject(L"User"),L"Id");
                if(token.empty()||user.empty())throw hresult_invalid_argument();
                pairing=false;history.clear();browse({L"",L"Libraries"});co_return;
            }
            if(id==generation){home();status.Text(L"Code expired. Request a new code.");}
        } catch(...) {
            if(id==generation){home();status.Text(L"Unable to link this server. Check the address or sign in manually.");}
        }
    }
    fire_and_forget connect() {
        auto id=++generation;
        try {
            origin=address(S(server.Text()));
            if (origin.find(L'?')!=S::npos) throw hresult_invalid_argument();
            while (origin.back()==L'/') origin.pop_back();
            plex=provider.SelectedIndex()==2;
            token.clear(); user.clear();
            S pass(secret.Password()); secret.Password(L"");
            status.Text(L"Connecting…");
            if (!plex && !username.Text().empty()) {
                JsonObject login;
                login.SetNamedValue(L"Username",JsonValue::CreateStringValue(username.Text()));
                login.SetNamedValue(L"Pw",JsonValue::CreateStringValue(pass));
                auto auth=co_await request(L"/Users/AuthenticateByName",S(login.Stringify()));
                if(id!=generation) co_return;
                token=str(auth,L"AccessToken"); user=str(auth.GetNamedObject(L"User"),L"Id");
            } else {
                if (pass.empty() || pass.find_first_of(L"\r\n")!=S::npos) throw hresult_invalid_argument();
                token=pass;
                if(!plex) {
                    auto me=co_await request(L"/Users/Me");
                    if(id!=generation) co_return;
                    user=str(me,L"Id");
                }
            }
            if (token.empty() || (!plex && user.empty())) throw hresult_invalid_argument();
            history.clear(); browse({L"",L"Libraries"});
        } catch (...) {
            if(id==generation) { home(); status.Text(L"Connection failed. Check the server, credentials and certificate."); }
        }
    }
    fire_and_forget browse(LibraryPage p, bool push=true) {
        auto id=++generation;
        try {
            pairing=false;
            if (push) history.push_back(p);
            clear(L"Loading…");
            auto backButton=button(history.size()>1?L"‹  Back":L"Sign out",[this]{back();});
            backButton.Focus(FocusState::Programmatic);
            if(!plex&&dvrPage(p.id)) {
                if(p.id==L"@dvr")tvMenu();
                else tvList(p,id);
                co_return;
            }
            S path;
            bool resume=p.id==L"@resume", favorites=p.id==L"@favorites";
            bool top=p.id.empty() && !p.live && p.query.empty();
            if (plex) {
                if(top) path=L"/library/sections";
                else if(resume) path=L"/library/onDeck";
                else if(!p.query.empty()) path=L"/search?query="+encode(p.query);
                else if(p.id.starts_with(L"section:")) path=L"/library/sections/"+encode(p.id.substr(8))+L"/all";
                else path=L"/library/metadata/"+encode(p.id)+L"/children";
                path+=(path.find(L'?')==S::npos?L"?X-Plex-Container-Start=":L"&X-Plex-Container-Start=")+std::to_wstring(p.offset)+L"&X-Plex-Container-Size=36";
            } else {
                path=p.live?L"/LiveTv/Channels?UserId="+encode(user):L"/Users/"+encode(user)+(top?L"/Views?":L"/Items?EnableUserData=true&Fields=MediaSources,Overview,Path,CanDownload&SortBy=SortName");
                if (resume) path=L"/Users/"+encode(user)+L"/Items/Resume?MediaTypes=Video&Fields=MediaSources&EnableUserData=true";
                else if (favorites) path+=L"&Recursive=true&Filters=IsFavorite";
                else if (!p.id.empty()) path+=L"&ParentId="+encode(p.id);
                if (!p.query.empty()) path+=L"&Recursive=true&SearchTerm="+encode(p.query);
                path+=L"&StartIndex="+std::to_wstring(p.offset)+L"&Limit=36";
            }
            auto result=co_await request(path);
            if(id!=generation) co_return;
            auto container=plex?result.GetNamedObject(L"MediaContainer"):result;
            auto items=array(container,plex?(top?L"Directory":L"Metadata"):L"Items");
            status.Text(p.title);
            if (top) {
                button(L"Continue watching",[this]{browse({L"@resume",L"Continue watching"});});
                button(L"Save this connection",[this]{saveProfile();});
                append(search);
                button(L"Search",[this]{if(!search.Text().empty())browse({L"",L"Search results",S(search.Text())});});
                if (!plex) button(L"Favorites",[this]{browse({L"@favorites",L"Favorites"});});
                if (!plex) button(L"Guide and DVR",[this]{browse({L"@dvr",L"Guide and DVR"});});
                if (!plex) button(L"Live TV",[this]{browse({L"",L"Live TV",L"",0,true});});
            }
            tileControls();
            if(!picking&&!top)append(label(L"Use the controller menu on a title to change watched status, manage favorites or start Watch Together.",16));
            if (p.offset) button(L"Previous page",[this,p]() mutable {p.offset-=limit;history.back()=p;browse(p,false);});
            std::vector<Artwork> artwork[2];
            unsigned shown=0;
            for(auto const& item:items) {
                if(shown++>=limit) break;
                auto row=item.GetObject();
                Entry e;
                e.id=str(row,plex?(top?L"key":L"ratingKey"):L"Id");
                e.title=str(row,plex?L"title":L"Name");
                e.type=lower(str(row,plex?L"type":L"Type"));
                if(e.id.empty()) continue;
                e.folder=top || (plex?(e.type==L"show" || e.type==L"season" || e.type==L"artist" || e.type==L"album" || e.type==L"collection"):flag(row,L"IsFolder"));
                if(top && plex) e.id=L"section:"+e.id;
                auto state=row.GetNamedObject(L"UserData",nullptr);
                e.ticks=mediaResume(row,state,plex);
                e.durationMs=plex?mediaTime(row,L"duration"):mediaTime(row,L"RunTimeTicks")/10000;
                bool watched=plex?integer(row,L"viewCount")>0:flag(state,L"Played");
                S parent=str(row,plex?L"grandparentTitle":L"SeriesName");
                if(!parent.empty() && e.type==L"episode")e.title=parent+L"   /   "+e.title;
                auto fileName=str(row,L"Path");
                auto dot=fileName.rfind(L'.');
                if(dot!=S::npos)e.extension=lower(fileName.substr(dot));
                if(e.extension.empty())e.extension=L"."+lower(str(row,L"Container"));
                auto action=button(e.title,[this,e]{
                    if(e.folder) browse({e.id,e.title});
                    else if(!plex&&e.type==L"book")readBook(e);
                    else open(e,picking);
                });
                StackPanel tile;
                tile.Orientation(Orientation::Horizontal);
                S thumb=str(row,L"thumb");
                if(!plex || thumb.starts_with(L"/library/metadata/")) {
                    S path=plex?L"/photo/:/transcode?width=144&height=216&minSize=1&url="+encode(thumb)
                               :L"/Items/"+encode(e.id)+L"/Images/Primary?maxWidth=144&maxHeight=216&quality=86";
                    Image poster;
                    poster.Width(68);poster.Height(96);poster.Stretch(Media::Stretch::UniformToFill);
                    poster.Margin({0,0,16,0});
                    tile.Children().Append(poster);
                    artwork[shown%2].insert(artwork[shown%2].begin(),Artwork{path,poster});
                }
                StackPanel description;
                description.VerticalAlignment(VerticalAlignment::Center);
                auto title=label(e.title,23);
                title.MaxLines(2); title.MaxWidth(std::max(300.,root.ActualWidth()-350));
                title.TextTrimming(TextTrimming::CharacterEllipsis);
                description.Children().Append(title);
                S meta=e.type;
                auto year=integer(row,plex?L"year":L"ProductionYear");
                if(year>0)meta+=L"   •   "+std::to_wstring(year);
                if(e.ticks>0)meta+=L"   •   Resume at "+std::to_wstring(e.ticks/second/60)+L" min";
                else if(watched)meta+=L"   •   Watched";
                else if(e.folder)meta+=L"   •   Browse";
                auto subtitle=label(meta,17);
                subtitle.Foreground(Media::SolidColorBrush(Windows::UI::Color{255,143,227,207}));
                description.Children().Append(subtitle);
                tile.Children().Append(description);
                action.Content(tile);
                if(!picking&&!e.folder&&e.type!=L"tvchannel"&&e.type!=L"book") {
                    MenuFlyout menu;
                    auto command=[this,e,menu](hstring name,bool favorite,bool value){
                        MenuFlyoutItem option;option.Text(name);
                        option.Click([this,e,favorite,value](auto const&,auto const&){updateLibrary(e,favorite,value);});
                        menu.Items().Append(option);
                    };
                    command(watched?L"Mark unwatched":L"Mark watched",false,!watched);
                    if(!plex) {
                        auto saved=flag(state,L"IsFavorite");
                        command(saved?L"Remove from favorites":L"Add to favorites",true,!saved);
                    }
                    if(e.type==L"movie"||e.type==L"episode"||e.type==L"video") {
                        MenuFlyoutItem watch;
                        watch.Text(L"Watch Together");
                        watch.Click([this,e](auto const&,auto const&){roomSetup(e);});
                        menu.Items().Append(watch);
                    }
                    action.ContextFlyout(menu);
                }
                if(!plex&&!picking&&!e.folder&&e.type!=L"tvchannel"&&flag(row,L"CanDownload")&&offlineType(e.extension))
                    button(L"Download   •   "+e.title,[this,e]{confirmCopy(e);});
            }
            for(auto& lane:artwork)covers(id,std::move(lane));
            if(!items.Size()) append(label(L"No titles found."));
            if(items.Size()>=limit && (p.query.empty() || !plex)) button(L"Next page",[this,p]() mutable {p.offset+=limit;history.back()=p;browse(p,false);});
        } catch (...) { if(id==generation) status.Text(L"Library unavailable. Go back and check your connection."); }
    }
    fire_and_forget updateLibrary(Entry entry,bool favorite,bool enable) {
        if(!entry.id.size()||history.empty()||(plex&&favorite))co_return;
        auto id=++generation;
        try {
            S path;
            if(plex)path=S(enable?L"/:/scrobble":L"/:/unscrobble")+L"?identifier=com.plexapp.plugins.library&key="+encode(entry.id);
            else path=L"/Users/"+encode(user)+(favorite?L"/FavoriteItems/":L"/PlayedItems/")+encode(entry.id);
            HttpRequestMessage msg(plex?HttpMethod::Get():enable?HttpMethod::Post():HttpMethod::Delete(),Uri(origin+path));
            msg.Headers().Insert(plex?L"X-Plex-Token":L"X-Emby-Token",token);
            if(plex)msg.Headers().Insert(L"X-Plex-Client-Identifier",agent);
            auto reply=co_await client.SendRequestAsync(msg);
            reply.EnsureSuccessStatusCode();
            if(id==generation&&!history.empty())browse(history.back(),false);
        }catch(...){if(id==generation)status.Text(L"The server could not save that change.");}
    }
    fire_and_forget open(Entry e,bool add) {
        auto id=++generation;
        try {
            status.Text(L"Checking playback options…");
            SourceLink src;
            src.playSessionId=newPlaySession();
            if (plex) {
                auto r=co_await request(L"/library/metadata/"+encode(e.id));
                if(id!=generation) co_return;
                auto metadata=first(r.GetNamedObject(L"MediaContainer"),L"Metadata");
                auto media=first(metadata,L"Media");
                auto part=first(media,L"Part");
                S path=str(part,L"key");
                if (!path.starts_with(L"/library/parts/") || path.find_first_of(L"?#\\")!=S::npos)
                    throw hresult_invalid_argument();
                src.original=origin+path+L"?X-Plex-Token="+encode(token);
                src.info=inspect(media,true);
                if(!compatibleResumeLength(e.durationMs,mediaTime(media,L"duration")))e.ticks=0;
                if(e.type!=L"track") src.fallback=origin+L"/video/:/transcode/universal/start.m3u8?path="+
                    encode(L"/library/metadata/"+e.id)+L"&mediaIndex=0&partIndex=0&protocol=hls&directPlay=0&directStream=0&videoResolution=1920x1080&maxVideoBitrate=14000&videoQuality=100"+
                    L"&X-Plex-Client-Identifier="+agent+L"&X-Plex-Platform=Xbox&X-Plex-Product=Pleazyng&X-Plex-Token="+encode(token);
            } else {
                auto r=co_await request(L"/Users/"+encode(user)+L"/Items/"+encode(e.id)+L"?Fields=MediaSources,MediaStreams");
                if(id!=generation) co_return;
                auto media=first(r,L"MediaSources");
                src.info=inspect(media?media:r,false);
                const double length=mediaTime(media,L"RunTimeTicks");
                if(!compatibleResumeLength(e.durationMs,(length>0?length:mediaTime(r,L"RunTimeTicks"))/10000))e.ticks=0;
                S base=origin+(e.type==L"audio"?L"/Audio/":L"/Videos/")+encode(e.id);
                S params=L"api_key="+encode(token)+L"&DeviceId="+agent;
                S mediaId=str(media,L"Id");
                if(pinSource(static_cast<bool>(media),mediaId)) {
                    src.mediaSourceId=mediaId;
                    params+=L"&MediaSourceId="+encode(src.mediaSourceId);
                }
                auto details=media?media:r;
                if(e.type==L"audio" || (e.type!=L"tvchannel" && sourceAllows(details,L"SupportsDirectPlay")))
                    src.original=base+L"/stream?static=true&"+params+L"&PlaySessionId="+src.playSessionId;
                if(e.type!=L"audio" && sourceAllows(details,L"SupportsTranscoding")) src.fallback=base+L"/master.m3u8?VideoCodec=h264&AudioCodec=aac&MaxWidth=1920&MaxHeight=1080&MaxStreamingBitrate=14000000&MaxAudioChannels=2&AllowVideoStreamCopy=false&SegmentContainer=ts&"+params;
            }
            src.info.audio=e.type==L"track" || e.type==L"audio";
            if(add)addTile(e.title,src,e.type==L"tvchannel");else play(e,src);
        } catch (...) {if(id==generation)status.Text(L"No playable source. Check the server and access permissions.");}
    }
    fire_and_forget pick() {
        auto id=++generation;
        try {
            Pickers::FileOpenPicker picker;
            for(auto ext:{L".mkv",L".mp4",L".mov",L".webm",L".m4v",L".ts",L".mp3",L".flac",L".wav",L".m4a"})
                if(!picking||tileFile(ext))picker.FileTypeFilter().Append(ext);
            if(picking) {
                auto files=co_await picker.PickMultipleFilesAsync();
                if(id==generation&&files)for(auto const& file:files) {
                    if(tiles.size()>=4){status.Text(L"Four panes selected. Additional files were skipped.");break;}
                    addFileTile(file);
                }
                co_return;
            }
            auto file=co_await picker.PickSingleFileAsync();
            if(!file || id!=generation) co_return;
            current={L"",S(file.DisplayName()),L""}; links={}; converted=false;
            local=file;stream();
        } catch (...) {if(id==generation)status.Text(L"Local files unavailable. Connect a library or enter a stream URL.");}
    }
    void play(Entry e, SourceLink src) {
        auto c=probe();
        c.automatic=automatic.IsOn();
        const auto route=src.route(c);
        if(route==Path::unavailable) {
            status.Text(L"This title needs server conversion."); return;
        }
        local=nullptr;current=e;links=std::move(src);converted=route==Path::convert;
        stream();
    }
    // Serialize HDMI requests. A late mode change must restore the desktop
    // before a new session can take ownership. Never request DV on a PQ path.
    fire_and_forget restoreDisplay() {
        if(displayBusy || !changedDisplay) co_return;
        displayBusy=true;
        try {
            auto hdmi=HdmiDisplayInformation::GetForCurrentView();
            if(hdmi) {
                co_await hdmi.SetDefaultDisplayModeAsync();
                changedDisplay=false;
            }
        } catch (...) {}
        displayBusy=false;
    }
    fire_and_forget beginPlayback(uint64_t id) {
        try {
            while(displayBusy) {
                apartment_context ui;
                co_await resume_after(std::chrono::milliseconds(25));
                co_await ui;
                if(id!=generation)co_return;
            }
            if(id!=generation || !engine)co_return;
            if(nativeAttempt&&!nativeTrackReady()){recoverNative();co_return;}
            bool useDolby=nativeAttempt;
            displayBusy=true;
            auto info=links.info;
            bool pq=!converted && !(decoder&&decoder->toneMap&&!useDolby) && (info.transfer==Transfer::pq || info.profile==7 ||
                                   (info.profile==8 && info.compatibility==1));
            bool uhd=!converted && (info.width>1920 || info.height>1080 ||
                                    engine.PlaybackSession().NaturalVideoWidth()>1920);
            bool matched=false;
            try {
                auto hdmi=HdmiDisplayInformation::GetForCurrentView();
                if(hdmi && (useDolby || pq || uhd)) {
                    HdmiDisplayMode best{nullptr};
                    HdmiDisplayMode fallback{nullptr};
                    double distance=100,highest=0;
                    const double fps=decoder && decoder->period>0?
                        (decoder->motion&&!useDolby?20000000.0:10000000.0)/decoder->period:0;
                    for(auto const& mode:hdmi.GetSupportedDisplayModes()) {
                        if(mode.StereoEnabled() || mode.RefreshRate()>60.01 ||
                           mode.ResolutionWidthInRawPixels()!=(uhd?3840u:1920u) ||
                           mode.ResolutionHeightInRawPixels()!=(uhd?2160u:1080u) ||
                           (useDolby?!mode.IsDolbyVisionLowLatencySupported():pq?!mode.IsSmpte2084Supported():!mode.IsSdrLuminanceSupported()))continue;
                        if(mode.RefreshRate()>highest){highest=mode.RefreshRate();fallback=mode;}
                        double delta=displayCost(mode.RefreshRate(),fps);
                        if(delta<distance){distance=delta;best=mode;}
                    }
                    if(best) {
                        const auto option=useDolby?HdmiDisplayHdrOption::DolbyVisionLowLatency:
                            pq?HdmiDisplayHdrOption::Eotf2084:HdmiDisplayHdrOption::EotfSdr;
                        try {matched=co_await hdmi.RequestSetCurrentDisplayModeAsync(best,option);}
                        catch(...) {matched=false;}
                        if(!matched && id==generation && engine && fallback && highest>best.RefreshRate())
                            matched=co_await hdmi.RequestSetCurrentDisplayModeAsync(fallback,option);
                        changedDisplay=matched || changedDisplay;
                    }
                }
                if(hdmi && !matched && changedDisplay) {
                    co_await hdmi.SetDefaultDisplayModeAsync();
                    changedDisplay=false;
                }
            } catch (...) {} // A rejected mode leaves Media Foundation's conversion in place.
            displayBusy=false;
            if(id!=generation || !engine){restoreDisplay();co_return;}
            if(useDolby) {
                if(!matched || !nativeTrackReady()){recoverNative();co_return;}
                modeAccepted=true;
                lastSignal=L"OS Dolby Vision track • low-latency HDMI request accepted. Verify the TV signal.";
                screen.Visibility(Visibility::Visible);
                screen.Focus(FocusState::Programmatic);
            }
            // MediaStreamSource fixes its output type before MediaOpened.
            // Reopen once as BT.709 NV12 when the advertised PQ mode fails.
            if(pq && !matched && !useDolby && automatic.IsOn() && !needsMapping &&
                ((decoder && decoder->profile) || (info.hevc && !info.profile && !info.dolby))) {
                timer.Stop();
                stream(!decoder||decoder->usedDevice,true);co_return;
            }
            auto playback=engine.PlaybackSession();
            if(current.ticks>0 && playback.CanSeek() && current.ticks<playback.NaturalDuration().count())
                playback.Position(TimeSpan{current.ticks});
            if(party)connectRoom(party);else engine.Play();
            if(id==generation && engine){progress(L"Start");timer.Start();beginTiming();}
        }catch(...){displayBusy=false;if(id==generation)stop(true);}
    }
    void start(Windows::Media::Core::MediaSource const& source) {
        auto id=++generation;
        if(engine) {engine.Pause();screen.SetMediaPlayer(nullptr);engine.Close();}
        engine=MediaPlayer();
        auto dispatch=root.Dispatcher();
        status.Text(nativeAttempt?L"Checking Dolby Vision decoder and display…":decoder?(decoder->toneMap?L"Embedded SDR tone mapping • BT.709":decoder->profile?L"Dolby Vision conversion • Embedded P010":L"Neural motion • SDR"):converted?L"Server conversion":L"System player");
        engine.MediaOpened([this,id,dispatch](auto const&,auto const&){
            dispatch.RunAsync(CoreDispatcherPriority::Normal,[this,id]{
                if(id!=generation || !engine) return;
                beginPlayback(id);
            });
        });
        engine.MediaFailed([this,id,dispatch](auto const&,auto const&){
            dispatch.RunAsync(CoreDispatcherPriority::Normal,[this,id]{
                if(id!=generation) return;
                if(nativeAttempt){recoverNative();return;}
                if(decoder){recoverDecoder();return;}
                if(!converted && !links.fallback.empty()) {
                    auto ticks=position();
                    if(ticks>0) current.ticks=ticks;
                    converted=true; timer.Stop(); stream();
                } else stop(true);
            });
        });
        engine.MediaEnded([this,id,dispatch](auto const&,auto const&){
            dispatch.RunAsync(CoreDispatcherPriority::Normal,[this,id]{if(id==generation) stop(false);});
        });
        engine.AutoPlay(false);
        if(party)party->prepared=false;
        playing=true;
        screen.SetMediaPlayer(engine);
        screen.Visibility(nativeAttempt?Visibility::Collapsed:Visibility::Visible);
        page.IsHitTestVisible(false); scroll.Visibility(Visibility::Collapsed);
        screen.Focus(FocusState::Programmatic);
        engine.Source(MediaPlaybackItem(source));
    }
    int64_t position() {
        try {if(engine) return engine.PlaybackSession().Position().count();} catch (...) {}
        return 0;
    }
    fire_and_forget progress(S event) {
        if(current.id.empty() || !engine || !playing) co_return;
        try {
            auto sessionInfo=engine.PlaybackSession();
            auto ticks=position();
            bool paused=sessionInfo.PlaybackState()==MediaPlaybackState::Paused;
            if(plex) {
                S state=event==L"Stopped"?L"stopped":paused?L"paused":L"playing";
                co_await request(L"/:/timeline?ratingKey="+encode(current.id)+L"&key="+encode(L"/library/metadata/"+current.id)+
                    L"&state="+state+L"&time="+std::to_wstring(ticks/10000)+L"&duration="+std::to_wstring(sessionInfo.NaturalDuration().count()/10000));
            } else {
                JsonObject payload;
                payload.SetNamedValue(L"ItemId",JsonValue::CreateStringValue(current.id));
                payload.SetNamedValue(L"PositionTicks",JsonValue::CreateNumberValue(double(ticks)));
                payload.SetNamedValue(L"PlaySessionId",JsonValue::CreateStringValue(links.playSessionId));
                if(!links.mediaSourceId.empty())
                    payload.SetNamedValue(L"MediaSourceId",JsonValue::CreateStringValue(links.mediaSourceId));
                payload.SetNamedValue(L"IsPaused",JsonValue::CreateBooleanValue(paused));
                payload.SetNamedValue(L"PlayMethod",JsonValue::CreateStringValue(converted?L"Transcode":L"DirectPlay"));
                S path=L"/Sessions/Playing";
                if(event!=L"Start") path+=L"/"+event;
                co_await request(path,S(payload.Stringify()));
            }
        } catch (...) {} // A lost progress report must not stop playback.
    }
    void stop(bool failed) {
        leaveRoom();
        ++generation; timer.Stop();
        if(!failed)progress(L"Stopped");
        releaseDecoder(failed);local=nullptr;playing=false;
        restoreDisplay();
        screen.Visibility(Visibility::Collapsed);
        page.IsHitTestVisible(true); scroll.Visibility(Visibility::Visible);
        try { screen.SetMediaPlayer(nullptr); if(engine)engine.Close(); } catch (...) {}
        engine=nullptr; links={};
        finishEncoder(encoderStop);
        if(choosingRoom){
            choosingRoom=false;
            if(history.empty())home();else browse(history.back(),false);
        }
        status.Text(failed?L"Playback failed. Check available codecs and server transcoding.":L"Playback finished.");
        if (page.Children().Size()) {
            auto first=page.Children().GetAt(0).try_as<Control>();
            if(first)first.Focus(FocusState::Programmatic);
        }
    }
};

int __stdcall wWinMain(void*, void*, wchar_t*, int) {
    init_apartment(apartment_type::single_threaded);
    Application::Start([](auto&&) { make<App>(); });
    return 0;
}
