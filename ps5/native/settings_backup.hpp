// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "cJSON.h"
#include "equalizer.h"
#include "subtitle_order.h"
#include "playback_steps.hpp"
#include "video_policy.hpp"
#include "tv_display.hpp"
#include "theme_file.hpp"
#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

namespace plz {
inline const std::vector<std::string>& optionalSidebarTabs(){
    static const std::vector<std::string> ids={
        "music","liveTv","explore","find-next","saved-picks","requests","connectors","games","downloads","multiview"
    };
    return ids;
}
struct StreamControls {
    int mbps=0,deadZone=0;
    bool swap=false,invert=false,touch=true,motion=true;
    bool sticks=false,triggers=false,light=true;
    int rumble=100,sensitivity=100,triggerZone=0;
    // Target per physical button. Multiple sources may share a target.
    static constexpr const char* keys="0123456789AB";
    std::string map=keys;
    void writeTo(cJSON* dest)const{
        auto *o=cJSON_CreateObject();cJSON_AddItemToObject(dest,"streamControls",o);
        cJSON_AddNumberToObject(o,"mbps",mbps);
        cJSON_AddNumberToObject(o,"deadZone",deadZone);
        cJSON_AddStringToObject(o,"buttons",map.c_str());
        cJSON_AddItemToObject(o,"sticks",cJSON_CreateBool(sticks));
        cJSON_AddItemToObject(o,"triggers",cJSON_CreateBool(triggers));
        cJSON_AddItemToObject(o,"light",cJSON_CreateBool(light));
        cJSON_AddNumberToObject(o,"rumble",rumble);
        cJSON_AddNumberToObject(o,"sensitivity",sensitivity);
        cJSON_AddNumberToObject(o,"triggerZone",triggerZone);
        cJSON_AddItemToObject(o,"swap",cJSON_CreateBool(swap));cJSON_AddItemToObject(o,"invert",cJSON_CreateBool(invert));
        cJSON_AddItemToObject(o,"touch",cJSON_CreateBool(touch));cJSON_AddItemToObject(o,"motion",cJSON_CreateBool(motion));
    }
    bool readFrom(const cJSON* parent){
        const auto *o=cJSON_GetObjectItemCaseSensitive(parent,"streamControls");
        if(!o){*this={};return true;}
        if(!cJSON_IsObject(o))return false;
        auto field=[o](const char* name){return cJSON_GetObjectItemCaseSensitive(o,name);};
        auto *rate=field("mbps"),*zone=field("deadZone");
        if(!cJSON_IsNumber(rate) || !cJSON_IsNumber(zone) || rate->valueint!=rate->valuedouble ||
           zone->valueint!=zone->valuedouble || zone->valueint<0 || zone->valueint>30 ||
           (rate->valueint!=0 && (rate->valueint<5 || rate->valueint>150)))return false;
        for(auto k:{"swap","invert","touch","motion"})if(!cJSON_IsBool(field(k)))return false;
        auto optionalNumber=[&](const char* k,int& v,int fallback,int lo,int hi,int step){
            auto *p=field(k);v=fallback;
            if(!p)return true;
            if(!cJSON_IsNumber(p) || p->valueint!=p->valuedouble || p->valueint<lo ||
               p->valueint>hi || p->valueint%step)return false;
            v=p->valueint;return true;
        };
        for(auto k:{"sticks","triggers","light"})if(field(k) && !cJSON_IsBool(field(k)))return false;
        if(!optionalNumber("rumble",rumble,100,0,100,25) ||
           !optionalNumber("sensitivity",sensitivity,100,50,200,25) ||
           !optionalNumber("triggerZone",triggerZone,0,0,30,5))return false;
        sticks=cJSON_IsTrue(field("sticks"));triggers=cJSON_IsTrue(field("triggers"));
        light=!cJSON_IsFalse(field("light"));
        auto *buttons=field("buttons");
        if(buttons && !cJSON_IsString(buttons))return false;
        map=buttons?buttons->valuestring:keys;
        if(map.size()!=12 || map.find_first_not_of("0123456789AB-")!=std::string::npos)return false;
        mbps=rate->valueint;deadZone=zone->valueint;
        swap=cJSON_IsTrue(field("swap"));invert=cJSON_IsTrue(field("invert"));
        touch=cJSON_IsTrue(field("touch"));motion=cJSON_IsTrue(field("motion"));
        return true;
    }
};
// [enabled, gain in 0.1 dB, (type, Hz, 0.1 dB, 0.01 Q)...].
inline bool parseCorrection(const cJSON *settings,PlzParametric& p){
    const auto *a=cJSON_GetObjectItemCaseSensitive(settings,"parametricEq");
    if(!a){p={};return true;}
    if(!cJSON_IsArray(a))return false;
    int size=cJSON_GetArraySize(a);
    if(size<2 || size>2+PLZ_PARAM_MAX*4 || (size-2)%4)return false;
    PlzParametric next{};
    next.count=(size-2)/4;
    auto *cursor=a->child;
    auto take=[&](int& value){
        if(!cJSON_IsNumber(cursor) || cursor->valuedouble!=cursor->valueint)return false;
        value=cursor->valueint;cursor=cursor->next;return true;
    };
    if(!take(next.enabled) || !take(next.db10))return false;
    for(int i=0;i<next.count;i++){
        auto& b=next.bands[i];
        if(!take(b.type) || !take(b.hz) || !take(b.db10) || !take(b.q100))return false;
    }
    if(!plz_valid_param(&next))return false;
    p=next;
    return true;
}
inline bool writeCorrection(cJSON *settings,const PlzParametric& p){
    if(!plz_valid_param(&p))return false;
    auto *a=cJSON_CreateArray();
    if(!a || !cJSON_AddItemToObject(settings,"parametricEq",a)){cJSON_Delete(a);return false;}
    auto put=[&](int v){
        auto *n=cJSON_CreateNumber(v);
        if(n && cJSON_AddItemToArray(a,n))return true;
        cJSON_Delete(n);return false;
    };
    if(!put(p.enabled) || !put(p.db10))return false;
    for(int i=0;i<p.count;i++){
        const auto& b=p.bands[i];
        if(!put(b.type) || !put(b.hz) || !put(b.db10) || !put(b.q100))return false;
    }
    return true;
}
struct PortableSettings {
    PlzParametric correction{};
    VideoPolicy video;
    PlaybackSteps steps;
    bool nightMode=false;
    std::string subtitleOrder;
    StreamControls streaming;
    std::string homeKeys="0123";
    std::vector<std::string> foldedTabs;
    std::string appLanguage="en";
    bool catalogList=false;
    int libraryDensity=3;
    plztv::DisplayOptions display{};
    int textSize=0;
    bool reduceTransparency=false;
    bool reduceMotion=false;
    bool strongFocus=false;
    bool homeClock=true;
    int clockFormat=0;
    bool titleLogos=true;
    bool qualityBadges=true;
    bool unwatchedCounts=true;
    bool posterBadges=true;
    int directHeight=2160;
    int directFps=60;
    bool directHevc=true;
    bool keepPictures=true;
    bool autoFel=true;
    int tvChannelOrder=0;
    bool groupByServer=true;
    bool rotateHome=true;
    std::string startup="discover";
    std::vector<std::string> homeOrder;
    std::vector<std::string> hiddenBands;
    bool hasPlayerSettings=false;
    std::string playerSettingsJson;
};

inline bool portableStringArray(cJSON *object,const char *key,
                                const std::vector<std::string>& allowed,
                                std::vector<std::string>& out,bool unique){
    cJSON *array=cJSON_GetObjectItemCaseSensitive(object,key);
    if(!cJSON_IsArray(array) || cJSON_GetArraySize(array)>32)return false;
    std::vector<std::string> next;
    for(cJSON *item=array->child;item;item=item->next){
        if(!cJSON_IsString(item) || !item->valuestring)return false;
        std::string value=item->valuestring;
        if(value.empty() || std::find(allowed.begin(),allowed.end(),value)==allowed.end() ||
           (unique && std::find(next.begin(),next.end(),value)!=next.end()))return false;
        next.push_back(std::move(value));
    }
    out=std::move(next);
    return true;
}

inline bool readDisplayOptions(cJSON* settings,plztv::DisplayOptions& out){
    auto root=cJSON_GetObjectItemCaseSensitive(settings,"tvDisplay");
    if(!root){out={};return true;}
    if(!cJSON_IsObject(root))return false;
    plztv::DisplayOptions value;
    auto integer=[&](const char* key,int& field,int low,int high){
        auto v=cJSON_GetObjectItemCaseSensitive(root,key);
        if(!cJSON_IsNumber(v) || v->valueint!=v->valuedouble || v->valueint<low || v->valueint>high)return false;
        field=v->valueint;return true;
    };
    auto saver=cJSON_GetObjectItemCaseSensitive(root,"saver");
    auto libraries=cJSON_GetObjectItemCaseSensitive(root,"libraries");
    if(!integer("percent",value.percent,80,120) || value.percent%10 ||
       !integer("theme",value.theme,0,int(value.themes.size())-1) ||
       !integer("delay",value.delay,1,60) ||
       std::find(value.delays.begin(),value.delays.end(),value.delay)==value.delays.end() ||
       !cJSON_IsBool(saver) || !cJSON_IsArray(libraries))return false;
    if(auto palette=cJSON_GetObjectItemCaseSensitive(root,"palette")){
        if(!readPalette(palette,value.custom) || !plztv::readableTheme(value.custom))return false;
        value.hasCustom=true;
    }
    if(value.theme==9 && !value.hasCustom)return false;
    value.saver=cJSON_IsTrue(saver);
    const char* keys[]={"left","top","right","bottom"};
    for(int i=0;i<4;++i)if(!integer(keys[i],value.inset[i],0,250))return false;
    for(auto id=libraries->child;id;id=id->next){
        if(!cJSON_IsString(id) || !id->valuestring || value.libraries.size()>=128)return false;
        std::string key=id->valuestring;
        if(key.size()!=64 || key.find_first_not_of("0123456789abcdef")!=std::string::npos ||
           (!value.libraries.empty() && value.selected(key)))return false;
        value.libraries.push_back(std::move(key));
    }
    out=std::move(value);return true;
}
inline void writeDisplayOptions(cJSON* settings,const plztv::DisplayOptions& v){
    auto root=cJSON_CreateObject();
    cJSON_AddItemToObject(settings,"tvDisplay",root);
    cJSON_AddNumberToObject(root,"percent",v.percent);
    cJSON_AddNumberToObject(root,"theme",v.theme);
    if(v.hasCustom){
        auto palette=cJSON_CreateObject();
        cJSON_AddItemToObject(root,"palette",palette);
        for(size_t i=0;i<v.custom.size();++i)
            cJSON_AddStringToObject(palette,plztv::themeSlots[i],plztv::themeHex(v.custom[i]).c_str());
    }
    cJSON_AddNumberToObject(root,"delay",v.delay);
    cJSON_AddItemToObject(root,"saver",cJSON_CreateBool(v.saver));
    const char* keys[]={"left","top","right","bottom"};
    for(int i=0;i<4;++i)cJSON_AddNumberToObject(root,keys[i],v.inset[i]);
    auto libraries=cJSON_CreateArray();
    cJSON_AddItemToObject(root,"libraries",libraries);
    for(auto& key:v.libraries)cJSON_AddItemToArray(libraries,cJSON_CreateString(key.c_str()));
}

inline bool parsePortableSettings(const std::string& data,PortableSettings& out){
    if(data.empty() || data.size()>16384)return false;
    cJSON *root=cJSON_ParseWithLength(data.data(),data.size());
    if(!root)return false;
    auto cleanup=[&]{cJSON_Delete(root);};
    cJSON *schema=cJSON_GetObjectItemCaseSensitive(root,"schema");
    cJSON *format=cJSON_GetObjectItemCaseSensitive(root,"format");
    cJSON *settings=cJSON_GetObjectItemCaseSensitive(root,"settings");
    if(!cJSON_IsNumber(schema) || schema->valuedouble!=1 || !cJSON_IsString(format) ||
       !format->valuestring || std::strcmp(format->valuestring,"org.snapetech.pleazyng.ps5-settings") ||
       !cJSON_IsObject(settings)){
        cleanup();return false;
    }
    PortableSettings next;
    auto boolean=[&](const char *key,bool& value){
        cJSON *item=cJSON_GetObjectItemCaseSensitive(settings,key);
        if(!cJSON_IsBool(item))return false;
        value=cJSON_IsTrue(item);return true;
    };
    auto integer=[&](const char *key,int& value,int lo,int hi){
        cJSON *item=cJSON_GetObjectItemCaseSensitive(settings,key);
        if(!cJSON_IsNumber(item) || item->valuedouble<lo || item->valuedouble>hi ||
           item->valuedouble!=(double)item->valueint)return false;
        value=item->valueint;return true;
    };
    bool valid=
        boolean("catalogList",next.catalogList) &&
        integer("libraryDensity",next.libraryDensity,1,5) && readDisplayOptions(settings,next.display) &&
        integer("textSize",next.textSize,0,2) &&
        boolean("reduceTransparency",next.reduceTransparency) &&
        boolean("reduceMotion",next.reduceMotion) &&
        boolean("strongFocus",next.strongFocus) &&
        boolean("homeClock",next.homeClock) &&
        integer("clockFormat",next.clockFormat,0,2) &&
        (!cJSON_HasObjectItem(settings,"titleLogos") || boolean("titleLogos",next.titleLogos)) &&
        (!cJSON_HasObjectItem(settings,"qualityBadges") || boolean("qualityBadges",next.qualityBadges)) &&
        (!cJSON_HasObjectItem(settings,"unwatchedCounts") || boolean("unwatchedCounts",next.unwatchedCounts)) &&
        boolean("posterBadges",next.posterBadges) &&
        integer("directHeight",next.directHeight,720,2160) &&
        (next.directHeight==720 || next.directHeight==1080 || next.directHeight==1440 || next.directHeight==2160) &&
        integer("directFps",next.directFps,30,120) &&
        (next.directFps==30 || next.directFps==60 || next.directFps==120) &&
        boolean("directHevc",next.directHevc) && next.streaming.readFrom(settings) && parseCorrection(settings,next.correction) &&
        boolean("keepPictures",next.keepPictures) &&
        boolean("autoFel",next.autoFel) &&
        (!cJSON_HasObjectItem(settings,"tvChannelOrder") || integer("tvChannelOrder",next.tvChannelOrder,0,2)) &&
        boolean("groupByServer",next.groupByServer) &&
        boolean("rotateHome",next.rotateHome);
    if(cJSON_GetObjectItemCaseSensitive(settings,"nightMode"))valid=valid && boolean("nightMode",next.nightMode);
    for(auto item:{std::pair<const char*,int*>{"skipForward",&next.steps.forward},{"skipBack",&next.steps.backward}}){
        if(cJSON_GetObjectItemCaseSensitive(settings,item.first))
            valid=valid && integer(item.first,*item.second,5,120) && PlaybackSteps::allowed(*item.second);
    }
    if(cJSON_GetObjectItemCaseSensitive(settings,"introMode"))
        valid=valid && integer("introMode",next.steps.intro,-1,2) && next.steps.intro!=0;
    if(cJSON_GetObjectItemCaseSensitive(settings,"lastVideoChoice"))
        valid=valid && boolean("lastVideoChoice",next.video.last);
    if(cJSON_GetObjectItemCaseSensitive(settings,"homeVideoKbps"))
        valid=valid && integer("homeVideoKbps",next.video.home,0,20000);
    if(cJSON_GetObjectItemCaseSensitive(settings,"awayVideoKbps"))
        valid=valid && integer("awayVideoKbps",next.video.away,-1,20000);
    valid=valid && next.video.valid();
    if(auto order=cJSON_GetObjectItemCaseSensitive(settings,"subtitleOrder")){
        uint64_t packed=0;
        if(!cJSON_IsString(order) || !plz_pack_languages(order->valuestring,&packed))valid=false;
        else next.subtitleOrder=order->valuestring;
    }
    if(auto keys=cJSON_GetObjectItemCaseSensitive(settings,"homeKeys")){
        if(!cJSON_IsString(keys) || !keys->valuestring || std::strlen(keys->valuestring)!=4)valid=false;
        else{
            next.homeKeys=keys->valuestring;
            std::string copy=next.homeKeys;std::sort(copy.begin(),copy.end());
            if(copy!="0123")valid=false;
        }
    }
    if(cJSON_GetObjectItemCaseSensitive(settings,"foldedTabs"))
        valid=valid && portableStringArray(settings,"foldedTabs",optionalSidebarTabs(),next.foldedTabs,true);
    cJSON *language=cJSON_GetObjectItemCaseSensitive(settings,"appLanguage");
    if(language){
        if(!cJSON_IsString(language) || !language->valuestring ||
           std::strlen(language->valuestring)<2 || std::strlen(language->valuestring)>16)valid=false;
        else next.appLanguage=language->valuestring;
    }
    cJSON *startup=cJSON_GetObjectItemCaseSensitive(settings,"startup");
    static const std::vector<std::string> startupValues={
        "discover","libraries","liveTv","explore","search","games"
    };
    if(!cJSON_IsString(startup) || !startup->valuestring ||
       std::find(startupValues.begin(),startupValues.end(),startup->valuestring)==startupValues.end())valid=false;
    else next.startup=startup->valuestring;
    static const std::vector<std::string> homeSections={
        "resume","nextup","recent","latest","saved","favorites","libraries","browse"
    };
    valid=valid && portableStringArray(settings,"homeOrder",homeSections,next.homeOrder,true) &&
          portableStringArray(settings,"hiddenBands",homeSections,next.hiddenBands,true);
    cJSON *player=cJSON_GetObjectItemCaseSensitive(settings,"player");
    if(player){
        if(!cJSON_IsObject(player))valid=false;
        else{
            char *raw=cJSON_PrintUnformatted(player);
            if(!raw)valid=false;
            else{next.playerSettingsJson=raw;next.hasPlayerSettings=true;std::free(raw);}
        }
    }
    if(valid)for(const auto& item:next.hiddenBands)
        if(std::find(next.homeOrder.begin(),next.homeOrder.end(),item)==next.homeOrder.end())valid=false;
    cleanup();
    if(valid)out=std::move(next);
    return valid;
}

inline std::string portableSettingsJson(const PortableSettings& value){
    cJSON *root=cJSON_CreateObject(),*settings=cJSON_CreateObject();
    if(!root || !settings){cJSON_Delete(root);cJSON_Delete(settings);return {};}
    cJSON_AddNumberToObject(root,"schema",1);
    cJSON_AddStringToObject(root,"format","org.snapetech.pleazyng.ps5-settings");
    cJSON_AddItemToObject(root,"settings",settings);
    cJSON_AddStringToObject(settings,"appLanguage",value.appLanguage.c_str());
    cJSON_AddStringToObject(settings,"homeKeys",value.homeKeys.c_str());
    cJSON *folded=cJSON_CreateArray();
    if(!folded){cJSON_Delete(root);return {};}
    for(const auto& id:value.foldedTabs)cJSON_AddItemToArray(folded,cJSON_CreateString(id.c_str()));
    cJSON_AddItemToObject(settings,"foldedTabs",folded);
    cJSON_AddItemToObject(settings,"catalogList",cJSON_CreateBool(value.catalogList));
    cJSON_AddNumberToObject(settings,"libraryDensity",value.libraryDensity);
    writeDisplayOptions(settings,value.display);
    cJSON_AddNumberToObject(settings,"textSize",value.textSize);
    cJSON_AddItemToObject(settings,"reduceTransparency",cJSON_CreateBool(value.reduceTransparency));
    cJSON_AddItemToObject(settings,"reduceMotion",cJSON_CreateBool(value.reduceMotion));
    cJSON_AddItemToObject(settings,"strongFocus",cJSON_CreateBool(value.strongFocus));
    cJSON_AddItemToObject(settings,"homeClock",cJSON_CreateBool(value.homeClock));
    cJSON_AddNumberToObject(settings,"clockFormat",value.clockFormat);
    cJSON_AddItemToObject(settings,"titleLogos",cJSON_CreateBool(value.titleLogos));
    cJSON_AddItemToObject(settings,"qualityBadges",cJSON_CreateBool(value.qualityBadges));
    cJSON_AddItemToObject(settings,"unwatchedCounts",cJSON_CreateBool(value.unwatchedCounts));
    cJSON_AddItemToObject(settings,"posterBadges",cJSON_CreateBool(value.posterBadges));
    cJSON_AddItemToObject(settings,"nightMode",cJSON_CreateBool(value.nightMode));
    cJSON_AddItemToObject(settings,"lastVideoChoice",cJSON_CreateBool(value.video.last));
    cJSON_AddNumberToObject(settings,"homeVideoKbps",value.video.home);
    cJSON_AddNumberToObject(settings,"awayVideoKbps",value.video.away);
    cJSON_AddNumberToObject(settings,"skipForward",value.steps.forward);
    cJSON_AddNumberToObject(settings,"skipBack",value.steps.backward);
    cJSON_AddNumberToObject(settings,"introMode",value.steps.intro);
    cJSON_AddStringToObject(settings,"subtitleOrder",value.subtitleOrder.c_str());
    if(!writeCorrection(settings,value.correction)){cJSON_Delete(root);return {};}
    value.streaming.writeTo(settings);
    cJSON_AddNumberToObject(settings,"directHeight",value.directHeight);
    cJSON_AddNumberToObject(settings,"directFps",value.directFps);
    cJSON_AddItemToObject(settings,"directHevc",cJSON_CreateBool(value.directHevc));
    cJSON_AddItemToObject(settings,"keepPictures",cJSON_CreateBool(value.keepPictures));
    cJSON_AddItemToObject(settings,"autoFel",cJSON_CreateBool(value.autoFel));
    cJSON_AddNumberToObject(settings,"tvChannelOrder",value.tvChannelOrder);
    cJSON_AddItemToObject(settings,"groupByServer",cJSON_CreateBool(value.groupByServer));
    cJSON_AddItemToObject(settings,"rotateHome",cJSON_CreateBool(value.rotateHome));
    cJSON_AddStringToObject(settings,"startup",value.startup.c_str());
    cJSON *order=cJSON_CreateArray(),*hidden=cJSON_CreateArray();
    if(!order || !hidden){cJSON_Delete(order);cJSON_Delete(hidden);cJSON_Delete(root);return {};}
    for(const auto& item:value.homeOrder)cJSON_AddItemToArray(order,cJSON_CreateString(item.c_str()));
    for(const auto& item:value.hiddenBands)cJSON_AddItemToArray(hidden,cJSON_CreateString(item.c_str()));
    cJSON_AddItemToObject(settings,"homeOrder",order);
    cJSON_AddItemToObject(settings,"hiddenBands",hidden);
    if(value.hasPlayerSettings){
        if(value.playerSettingsJson.empty() || value.playerSettingsJson.size()>8192){
            cJSON_Delete(root);return {};
        }
        cJSON *player=cJSON_ParseWithLength(value.playerSettingsJson.data(),value.playerSettingsJson.size());
        if(!cJSON_IsObject(player)){cJSON_Delete(player);cJSON_Delete(root);return {};}
        cJSON_AddItemToObject(settings,"player",player);
    }
    char *raw=cJSON_PrintUnformatted(root);
    std::string result=raw?raw:"";
    std::free(raw);cJSON_Delete(root);
    return result;
}
} // namespace plz
