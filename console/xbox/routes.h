// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <cstdint>
#include <initializer_list>
#include <string_view>
#include <string>

namespace pleazyng {
// Keep source order on ties. An external track cannot describe the bytes
// in the static media URL, even if the server marks it as the default.
constexpr unsigned videoPriority(bool external, bool selected, bool isDefault) {
    return external ? 0 : selected ? 3 : isDefault ? 2 : 1;
}

// A root item can supply stream metadata without naming a MediaSource.
// Keep the item ID in the path and only pin an actual source in the query.
constexpr bool pinSource(bool hasSource,std::wstring_view id) {
    return hasSource && id.find_first_not_of(L" \t\r\n")!=id.npos;
}

// Explicit string flags arrive as lowercase text. A missing
// declaration preserves the existing server recovery route.
constexpr bool capabilityEnabled(std::wstring_view value) {
    auto first=value.find_first_not_of(L" \t\r\n");
    if(first==value.npos)return false;
    value=value.substr(first,value.find_last_not_of(L" \t\r\n")-first+1);
    return value==L"true" || value==L"1";
}

// Sparse stream metadata must not erase the source's decoder requirements.
constexpr unsigned streamDimension(std::int64_t value,unsigned fallback) {
    if(value<=0)return fallback;
    return value>0xffffffffLL ? 0xffffffffU : static_cast<unsigned>(value);
}

constexpr std::wstring_view sourceCodec(std::wstring_view track,std::wstring_view container) {
    for(auto name:{track,container}) {
        auto first=name.find_first_not_of(L" \t\r\n");
        if(first!=name.npos)return name.substr(first,name.find_last_not_of(L" \t\r\n")-first+1);
    }
    return {};
}

constexpr bool requiresHevc(std::wstring_view codec) {
    return codec==L"hevc" || codec==L"h265" || codec==L"hvc1" || codec==L"hev1" ||
           codec==L"dvhe" || codec==L"dvh1";
}

// Prefer a whole number of refreshes per output picture. Preserve the
// highest compatible mode when the stream rate is unknown or cannot fit.
constexpr double displayCost(double hz,double fps) {
    if(!(hz>0 && hz<=60.01))return 1000;
    if(fps>=19 && fps<=61) {
        for(int repeat=1;repeat<=3;repeat++) {
            double delta=hz-repeat*fps;
            if(delta<0)delta=-delta;
            if(delta<0.005)return delta+(3-repeat)*0.0001;
        }
    }
    return 80-hz;
}

// On sustained pressure let the decoder run without interpolation for
// one second before retrying. Keep counting late frames during backoff.
struct MotionBudget {
    unsigned misses{},remaining{};
    constexpr bool allow() {
        if(!remaining)return true;
        --remaining;return false;
    }
    constexpr void note(bool attempted,bool late,unsigned fps) {
        if(!attempted)return;
        if(!late)misses=0;
        else if(++misses>=2){remaining=fps;misses=0;}
    }
};

// Lowercase server codec strings can carry profile and level suffixes.
// Presence alone permits recovery, never native output negotiation.
constexpr bool dolbyTag(std::wstring_view tag) {
    auto first=tag.find_first_not_of(L" \t\r\n");
    if(first==tag.npos)return false;
    tag=tag.substr(first,tag.find_last_not_of(L" \t\r\n")-first+1);
    if(tag==L"dovi" || tag==L"dolbyvision" || tag==L"dolby vision" ||
       tag==L"dolby-vision" || tag==L"dolby_vision")return true;
    if(tag.size()>4 && tag[4]!=L'.' && tag[4]!=L'/')return false;
    auto code=tag.substr(0,4);
    return code==L"dvhe" || code==L"dvh1" || code==L"dvav" || code==L"dva1" || code==L"dav1";
}

// Lowercase subtype of the selected, fully supported compressed video
// track. HEVC and P010 alone must never select a Dolby Vision HDMI mode.
constexpr bool nativeTrack(unsigned profile,std::wstring_view subtype,bool complete) {
    if(!complete || (profile!=5 && profile!=8))return false;
    return subtype==L"dvhe"||subtype==L"dvh1"||subtype==L"dolbyvision"||
           subtype==L"65687664-0000-0010-8000-00aa00389b71"||
           subtype==L"31687664-0000-0010-8000-00aa00389b71";
}
enum class Path { original, base, reshape, toneMap, convert, unavailable };
enum class PanePath { embedded, original, convert, unavailable };
// A device can disappear after startup. Retry only that pane once.
constexpr bool retryPaneDecoder(PanePath path,bool onDevice,bool retried,unsigned misses) {
    return path==PanePath::embedded && onDevice && !retried && !misses;
}
// A failed P5 reshape can never fall through to the original IPT signal.
constexpr PanePath paneRecovery(PanePath attempted, bool needsReshape, bool server) {
    if(attempted==PanePath::embedded && !needsReshape)return PanePath::original;
    if(server&&(attempted==PanePath::embedded||attempted==PanePath::original))return PanePath::convert;
    return PanePath::unavailable;
}
enum class Transfer { unknown, sdr, pq, hlg, ambiguous };

// Combine lowercased server labels independently. A generic HDR label
// alone identifies neither PQ nor HLG. Dolby bases have their own IDs.
constexpr Transfer sourceTransfer(std::initializer_list<std::wstring_view> tags, bool dolby) {
    Transfer result=Transfer::unknown;
    bool hdr=false;
    for(auto tag : tags) {
        auto first=tag.find_first_not_of(L" \t\r\n");
        if(first==tag.npos)continue;
        tag=tag.substr(first,tag.find_last_not_of(L" \t\r\n")-first+1);
        Transfer next;
        if(tag==L"hdr"){hdr=true;continue;}
        if(tag==L"smpte2084" || tag==L"smpte-st-2084" || tag==L"st2084" || tag==L"pq" ||
           tag.find(L"hdr10")!=tag.npos || tag.find(L"hdr 10")!=tag.npos)next=Transfer::pq;
        else if(tag==L"arib-std-b67" || tag.find(L"hlg")!=tag.npos)next=Transfer::hlg;
        else if(tag==L"bt709" || tag==L"bt.709" || tag==L"smpte170m" ||
                tag==L"sdr" || tag==L"doviwithsdr")next=Transfer::sdr;
        else continue;
        if(result!=Transfer::unknown && next!=result)return Transfer::ambiguous;
        result=next;
    }
    if(hdr && (result==Transfer::sdr || (!dolby && result==Transfer::unknown)))return Transfer::ambiguous;
    return result;
}
struct Source {
    unsigned width{}, height{}, profile{}, compatibility{};
    bool hevc{}, dolby{}, el{}, rpu{}, audio{};
    Transfer transfer{};
};
struct Capabilities {
    bool main10{}, uhd{}, hdr{}, automatic{true}, server{};
};

constexpr Path select(Source s, Capabilities c) {
    if (s.audio) return Path::original;
    const Path recover = c.server ? Path::convert : Path::unavailable;
    if (s.transfer == Transfer::ambiguous) return recover;
    if (s.width > 3840 || s.height > 2160 ||
        ((s.width > 1920 || s.height > 1080) && !c.uhd) ||
        (s.hevc && !c.main10)) return recover;
    if (s.profile || s.dolby || s.rpu || s.el || s.compatibility) {
        // The OS player never exposes a decoded enhancement plane. Only
        // negotiate bases identified by the container or server metadata.
        if (!c.automatic || !s.hevc || !s.rpu) return recover;
        if (s.profile==5 && !s.el && !s.compatibility &&
            (s.transfer==Transfer::unknown||s.transfer==Transfer::pq)) return c.hdr ? Path::reshape : Path::toneMap;
        Transfer base = Transfer::unknown;
        if (s.profile == 7 && s.el && s.compatibility == 6) base = Transfer::pq;
        if (s.profile == 8 && !s.el) {
            if (s.compatibility == 1) base = Transfer::pq;
            if (s.compatibility == 2) base = Transfer::sdr;
            if (s.compatibility == 4) base = Transfer::hlg;
        }
        if (base == Transfer::unknown || (s.transfer != Transfer::unknown && s.transfer != base))
            return recover;
        if (base == Transfer::hlg) return recover;
        if (base == Transfer::pq && !c.hdr) return Path::toneMap;
        return Path::base;
    }
    if (s.transfer == Transfer::hlg) return recover;
    if (s.transfer == Transfer::pq && !c.hdr)
        return s.hevc && c.automatic ? Path::toneMap : recover;
    return Path::original;
}

// Build both requests from the same locally generated ID. A saved pane
// retains only the fallback template, never a previous encoder's ID.
struct ConversionRequests {
    std::wstring stream, stop;
    bool remove{};
};

constexpr ConversionRequests conversionRequests(std::wstring const &fallback,bool plex,
                                                std::wstring const &device,std::wstring const &session) {
    if(fallback.empty()||device.empty()||session.empty()||
       session.find_first_not_of(L"0123456789abcdefABCDEF-")!=session.npos)return {};
    if(plex)return {fallback+L"&session="+session,L"/video/:/transcode/universal/stop?session="+session,false};
    return {fallback+L"&PlaySessionId="+session,L"/Videos/ActiveEncodings?deviceId="+device+L"&playSessionId="+session,true};
}

// The URLs and their reporting identity move together. Resolving another
// title or adding a grid pane cannot replace the foreground session.
struct SourceLink {
    std::wstring original, fallback;
    Source info;
    std::wstring playSessionId{}, mediaSourceId{};

    constexpr Path route(Capabilities caps) const {
        caps.server=!fallback.empty();
        auto selected=select(info,caps);
        if(selected==Path::unavailable)return selected;
        if(original.empty())return caps.server?Path::convert:Path::unavailable;
        return selected;
    }
};
}
