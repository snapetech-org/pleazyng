#include "routes.h"
#include "../common/resume_ticks.h"
#include <cassert>
using namespace pleazyng;
static_assert(compatibleResumeLength(0,60000) && compatibleResumeLength(60000,0));
static_assert(compatibleResumeLength(60000,61000) && !compatibleResumeLength(61001,60000));
static_assert(compatibleResumeLength(2000,2040) && !compatibleResumeLength(2041,2000));
static_assert(resumeTicks(12500,60000,true)==125000000);
static_assert(resumeTicks(36000000000.,72000000000.)==36000000000LL);
static_assert(resumeTicks(125000000,0)==125000000);
static_assert(resumeTicks(60000,60000,true)==0 && resumeTicks(600000001,600000000)==0);
static_assert(resumeTicks(-1,0)==0 && resumeTicks(12.5,60)==0);
static_assert(resumeTicks(1e30,0,true)==0 && resumeTicks(1e15,0)==0);
static_assert(!capabilityEnabled(L"") && capabilityEnabled(L" true ") && capabilityEnabled(L"1"));
static_assert(!capabilityEnabled(L"0") && !capabilityEnabled(L" false ") && !capabilityEnabled(L"trueX"));
static_assert(!pinSource(false,L"item-id"));
static_assert(!pinSource(true,L"  ") && !pinSource(true,L""));
static_assert(pinSource(true,L"source-id"));
static_assert(videoPriority(true,true,true)==0);
static_assert(videoPriority(false,true,false)>videoPriority(false,false,true));
static_assert(videoPriority(false,false,true)>videoPriority(false,false,false));
static_assert(videoPriority(false,false,false)>0);
static_assert(sourceTransfer({L"hdr",L"hdr 10+",L" st2084 "},false)==Transfer::pq);
static_assert(sourceTransfer({L"hdr",L"",L"hlg"},false)==Transfer::hlg);
static_assert(sourceTransfer({L"hdr",L"",L""},false)==Transfer::ambiguous);
static_assert(sourceTransfer({L"hdr",L"",L"bt709"},false)==Transfer::ambiguous);
static_assert(sourceTransfer({L"hdr10",L"hlg",L""},false)==Transfer::ambiguous);
static_assert(sourceTransfer({L"doviwithhlg",L"hdr",L"pq"},true)==Transfer::ambiguous);
static_assert(sourceTransfer({L"doviwithsdr",L"",L"bt.709"},true)==Transfer::sdr);
static_assert(sourceTransfer({L"dovi",L"hdr",L""},true)==Transfer::unknown);
static_assert(sourceCodec(L"  ",L" hvc1 ")==L"hvc1");
static_assert(sourceCodec(L"avc1",L"hevc")==L"avc1");
static_assert(requiresHevc(L"hev1") && !requiresHevc(L"hvc1broken"));
static_assert(streamDimension(-1,2160)==2160 && streamDimension(1080,2160)==1080);
static_assert(streamDimension(0x100000001LL,0)>3840);
constexpr bool routes_work() {
    Source sparse{};
    sparse.width=streamDimension(0,3840);
    sparse.hevc=requiresHevc(sourceCodec(L"",L"hvc1"));
    if(select(sparse,{true,false,true,true,true})!=Path::convert)return false;
    if(select(sparse,{false,true,true,true,false})!=Path::unavailable)return false;
    Capabilities c{true,true,true,true,true};
    Source conflict{};
    conflict.transfer=Transfer::ambiguous;
    if(select(conflict,c)!=Path::convert || select(conflict,{})!=Path::unavailable)return false;
    Source s{3840,2160,7,6,true,true,true,true};
    if (!(select(s,c)==Path::base)) return false;
    c.hdr=false;
    if (select(s,c)!=Path::toneMap) return false;
    c.server=false;
    if (select(s,c)!=Path::toneMap) return false;
    c.automatic=false;
    if (!(select(s,c)==Path::unavailable)) return false;
    c.server=c.hdr=c.automatic=true;
    s.profile=5;
    if (!(select(s,c)==Path::convert)) return false;
    s.el=false;s.compatibility=0;
    if(select(s,c)!=Path::reshape)return false;
    c.hdr=false;
    if(select(s,c)!=Path::toneMap)return false;
    c.hdr=true;s.el=true;
    s.profile=8; s.compatibility=1;
    if (!(select(s,c)==Path::convert)) return false;
    s.el=false;
    if (!(select(s,c)==Path::base)) return false;
    c.hdr=false;
    if (select(s,c)!=Path::toneMap) return false;
    s.transfer=Transfer::sdr;
    if (!(select(s,c)==Path::convert)) return false;
    s.compatibility=2;
    if (!(select(s,c)==Path::base)) return false;
    c.automatic=false;
    if (!(select(s,c)==Path::convert)) return false;
    s={1920,1080};
    if (!(select(s,c)==Path::original)) return false;
    s.rpu=true;
    if(select(s,c)!=Path::convert)return false;
    s.rpu=false;s.el=true;
    if(select(s,c)!=Path::convert)return false;
    s.el=false;s.compatibility=1;
    if(select(s,c)!=Path::convert)return false;
    s.compatibility=0;
    s.hevc=true; s.transfer=Transfer::pq;
    if(select(s,c)!=Path::convert)return false;
    c.automatic=true;
    if(select(s,c)!=Path::toneMap)return false;
    c.main10=false;
    if (!(select(s,c)==Path::convert)) return false;
    s.audio=true;
    if (!(select(s,c)==Path::original)) return false;
    return true;
}
static_assert(routes_work());
static_assert(dolbyTag(L" dvhe.05.06 ") && dolbyTag(L"dvh1") && dolbyTag(L"dav1.10.08"));
static_assert(dolbyTag(L"dvav") && dolbyTag(L"dva1") && dolbyTag(L"dolby vision"));
static_assert(!dolbyTag(L"dvhevc") && !dolbyTag(L"hvc1") && !dolbyTag(L" "));
static_assert(retryPaneDecoder(PanePath::embedded,true,false,0));
static_assert(!retryPaneDecoder(PanePath::embedded,true,true,0));
static_assert(!retryPaneDecoder(PanePath::embedded,false,false,0));
static_assert(!retryPaneDecoder(PanePath::embedded,true,false,1));
static_assert(!retryPaneDecoder(PanePath::original,true,false,0));
static_assert(paneRecovery(PanePath::embedded,false,true)==PanePath::original);
static_assert(paneRecovery(PanePath::embedded,true,true)==PanePath::convert);
static_assert(paneRecovery(PanePath::embedded,true,false)==PanePath::unavailable);
static_assert(paneRecovery(PanePath::original,false,true)==PanePath::convert);
static_assert(paneRecovery(PanePath::convert,false,true)==PanePath::unavailable);
static_assert(nativeTrack(5,L"dvhe",true)&&nativeTrack(8,L"dvh1",true));
static_assert(!nativeTrack(5,L"hevc",true)&&!nativeTrack(8,L"p010",true));
static_assert(!nativeTrack(7,L"dvhe",true)&&!nativeTrack(5,L"dvhe",false));

static_assert(displayCost(23.976,24000.0/1001)<displayCost(24,24000.0/1001));
static_assert(displayCost(24,24)<displayCost(60,24));
static_assert(displayCost(48,48)<displayCost(60,48));
static_assert(displayCost(50,25)<displayCost(60,25));
static_assert(displayCost(60,30)<displayCost(30,30));
static_assert(displayCost(60,0)<displayCost(50,0));
static_assert(displayCost(120,24)>displayCost(60,24));
constexpr bool motion_recovery() {
    MotionBudget budget;
    budget.note(true,true,24);
    budget.note(true,false,24);
    budget.note(true,true,24);
    if(!budget.allow())return false;
    budget.note(true,true,24);
    for(int i=0;i<24;i++)if(budget.allow())return false;
    return budget.allow();
}
static_assert(motion_recovery());

constexpr bool independentSessions() {
    SourceLink active{L"direct",L"hls",{},L"first",L"A"};
    SourceLink other=active;
    other.playSessionId=L"second";
    other.mediaSourceId=L"B";
    other.original.clear();
    if(other.route({})!=Path::convert)return false;
    other.fallback.clear();
    if(other.route({})!=Path::unavailable)return false;
    return active.route({})==Path::original && active.playSessionId==L"first" && active.mediaSourceId==L"A";
}
static_assert(independentSessions());

constexpr bool encoderIsolation() {
    const std::wstring base=L"https://host/master.m3u8?api_key=secret&DeviceId=dev";
    const auto first=conversionRequests(base,false,L"dev",L"aa-1");
    const auto reopened=conversionRequests(base,false,L"dev",L"bb-2");
    const auto plex=conversionRequests(L"https://host/start.m3u8?path=x",true,L"dev",L"cc-3");
    return first.remove && first.stream==base+L"&PlaySessionId=aa-1" &&
        first.stop==L"/Videos/ActiveEncodings?deviceId=dev&playSessionId=aa-1" &&
        reopened.stream==base+L"&PlaySessionId=bb-2" && reopened.stop!=first.stop &&
        !plex.remove && plex.stream.ends_with(L"&session=cc-3") &&
        plex.stop==L"/video/:/transcode/universal/stop?session=cc-3" &&
        conversionRequests({},true,L"dev",L"aa").stop.empty() &&
        conversionRequests(base,false,L"dev",L"").stop.empty() &&
        conversionRequests(base,false,L"dev",L"aa&b").stream.empty();
}
static_assert(encoderIsolation());
