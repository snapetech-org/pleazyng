// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "tv_theme.hpp"
#include "cJSON.h"
#include <memory>
#include <cstring>
#include <initializer_list>

namespace plz {
inline bool readPalette(const cJSON* palette,plztv::ThemeColors& result){
    if(!cJSON_IsObject(palette))return false;
    plztv::ThemeColors colors{};
    for(size_t i=0;i<colors.size();++i){
        auto value=cJSON_GetObjectItemCaseSensitive(palette,plztv::themeSlots[i]);
        if(!cJSON_IsString(value) || !value->valuestring || !plztv::themeColor(value->valuestring,colors[i]))return false;
    }
    result=colors;return true;
}
// Import only the six palette slots from a declarative ThemePackage. Console
// layout, navigation and type size stay under the user's TV settings.
inline bool importThemeColors(const std::string& raw,plztv::ThemeColors& result){
    if(raw.empty() || raw.size()>128*1024 || raw.find('\0')!=std::string::npos)return false;
    std::unique_ptr<cJSON,decltype(&cJSON_Delete)> json(cJSON_ParseWithLength(raw.data(),raw.size()),cJSON_Delete);
    auto field=[](const cJSON* obj,const char* key){return cJSON_GetObjectItemCaseSensitive(obj,key);};
    auto keys=[](const cJSON* obj,std::initializer_list<const char*> allowed){
        if(!cJSON_IsObject(obj))return false;
        for(auto c=obj->child;c;c=c->next)
            if(!c->string || cJSON_GetObjectItemCaseSensitive(obj,c->string)!=c ||
               std::none_of(allowed.begin(),allowed.end(),[&](const char* k){return !std::strcmp(k,c->string);}))return false;
        return true;
    };
    auto root=json.get();
    if(!keys(root,{"schemaVersion","id","name","palette","geometry","typography","layout"}))return false;
    auto version=field(root,"schemaVersion"),id=field(root,"id"),name=field(root,"name");
    if(!cJSON_IsNumber(version) || version->valuedouble!=1 || !cJSON_IsString(id) || !cJSON_IsString(name))return false;
    std::string key=id->valuestring,label=name->valuestring;
    if(key.empty() || key.size()>64 || key.find_first_of("._-")==0 ||
       key.find_first_not_of("abcdefghijklmnopqrstuvwxyz0123456789._-")!=std::string::npos ||
       label.find_first_not_of(" ")==std::string::npos || label.size()>320 ||
       std::any_of(label.begin(),label.end(),[](unsigned char c){return c<32;}))return false;
    auto geometry=field(root,"geometry"),type=field(root,"typography"),layout=field(root,"layout");
    if(geometry && !keys(geometry,{"radiusXs","radiusSm","radiusMd","radiusLg","space","groupGap"}))return false;
    if(type && !keys(type,{"scale"}))return false;
    if(layout && !keys(layout,{"navigation"}))return false;
    auto within=[&](cJSON* obj,const char* key,double lo,double hi){
        auto n=field(obj,key);
        return !n || (cJSON_IsNumber(n) && n->valuedouble>=lo && n->valuedouble<=hi);
    };
    if(!within(geometry,"radiusXs",0,24) || !within(geometry,"radiusSm",0,40) ||
       !within(geometry,"radiusMd",0,40) || !within(geometry,"radiusLg",0,48) ||
       !within(geometry,"space",8,24) || !within(geometry,"groupGap",0,12) || !within(type,"scale",.9,1.3))return false;
    if(auto nav=field(layout,"navigation")){
        if(!cJSON_IsString(nav))return false;
        std::string mode=nav->valuestring;
        if(mode!="adaptive" && mode!="sidebar" && mode!="bottom")return false;
    }
    return readPalette(field(root,"palette"),result);
}
}
