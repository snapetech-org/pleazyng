// SPDX-License-Identifier: GPL-3.0-or-later
// Included by Hub. Use the embedded player's existing validated schema.
// Read the live document again at apply time so unrelated fields survive.
    struct PlayerChoice {
        string key,label;
        vector<string> options;
        int start=0,step=1;
        bool toggle=false;
    };
    static PlayerChoice toggle(const char* key,const char* label){
        return PlayerChoice{key,label,{"Off","On"},0,1,true};
    }
    static vector<PlayerChoice> playerFields(bool sound){
        const vector<string> languages={"Automatic","Italian","English","Spanish","French","German","Portuguese","Japanese"};
        const vector<string> sizes={"Small","Medium","Large","Extra large"};
        const vector<string> backgrounds={"Box","Shadow","Outline","None"};
        if(!sound)return {
            toggle("resumePlayback","Resume playback"),toggle("autoPlayNext","Play next episode automatically"),
            {"skipSegments","Intros and credits",{"Off","Ask","Automatic"}},
            {"networkBuffer","Network buffer",{"30 seconds","1 minute","2 minutes","5 minutes"}},
            toggle("matchVideoRate","Match video frame rate"),toggle("askStream","Ask which stream to use")
        };
        vector<string> delays;
        for(int ms=-500;ms<=500;ms+=50)delays.push_back(std::to_string(ms)+" ms");
        return {
            {"audioLanguage","Preferred audio",languages},
            {"audioOutputChannels","Audio channels",{"Automatic","Stereo"}},
            toggle("audioPassthrough","Audio passthrough"),toggle("stereoUpmix","Stereo upmix"),
            {"volumeBoost","Volume boost",{"Off","+50%","+100%","+200%","+300%"}},
            {"audioDelayMs","Audio delay",delays,-500,50},
            toggle("autoSubtitles","Automatic subtitles"),
            {"subtitleLanguage","Preferred subtitles",languages},
            {"subtitleFontFace","Subtitle typeface",{"Standard","Light","Rounded","Bold"}},
            {"subtitleSize","Subtitle size",sizes},
            {"subtitleColor","Subtitle color",{"White","Yellow","Cyan","Green"}},
            {"subtitleBackground","Subtitle background",backgrounds},
            {"subtitleLift","Subtitle position",{"Bottom","Raised","Higher"}},
            {"secondarySubtitlePosition","Secondary subtitle position",{"Above primary","Top"}},
            {"secondarySubtitleSize","Secondary subtitle size",sizes},
            {"secondarySubtitleColor","Secondary subtitle color",{"Yellow","Cyan","White"}},
            {"secondarySubtitleBackground","Secondary subtitle background",backgrounds}
        };
    }
    static int playerChoiceIndex(cJSON* root,const PlayerChoice& field){
        auto* value=prop(root,field.key.c_str());
        if(field.toggle)return cJSON_IsBool(value)?(cJSON_IsTrue(value)?1:0):-1;
        if(!cJSON_IsNumber(value) || value->valuedouble!=value->valueint ||
           value->valueint<field.start || value->valueint>field.start+field.step*(int(field.options.size())-1))return -1;
        int offset=value->valueint-field.start;
        return offset%field.step==0?offset/field.step:-1;
    }
    bool changePlayerChoice(const PlayerChoice& field,int index){
        auto* service=Application::getInstance().getSettingsService();
        string previous;
        if(!service || size_t(index)>=field.options.size() || !service->exportPortableSettings(previous))return false;
        Json root(cJSON_ParseWithLength(previous.data(),previous.size()),cJSON_Delete);
        if(!root || playerChoiceIndex(root.get(),field)<0)return false;
        auto* value=prop(root.get(),field.key.c_str());
        if(field.toggle)value->type=index?cJSON_True:cJSON_False;
        value->valueint=field.toggle?index:field.start+field.step*index;
        value->valuedouble=value->valueint;
        auto next=asJson(root.get());
        if(next.empty() || !service->validatePortableSettings(next))return false;
        // An explicit choice for both markers supersedes the intro-only switch.
        const auto saved=steps;
        if(field.key=="skipSegments")steps.intro=-1;
        if(service->importPortableSettings(next) && persistActiveProfilePreferences()){
            activeSteps=steps;return true;
        }
        steps=saved;
        if(!service->importPortableSettings(previous))page.hint="Could not restore player settings. Check storage and reopen Settings.";
        else page.hint="Could not save this change. Previous settings restored.";
        return false;
    }
    string subtitleOrder;
    static string orderLabel(const string& codes){
        string result;
        for(size_t i=0;i+3<=codes.size();i+=3){
            if(i)result+=", ";
            result+=codes.substr(i,3);
        }
        return result;
    }
    bool changeSubtitleOrder(const string& next){
        uint64_t packed;
        if(!plz_pack_languages(next.c_str(),&packed))return false;
        auto previous=subtitleOrder;subtitleOrder=next;
        if(!persistActiveProfilePreferences()){
            subtitleOrder=previous;page.hint="Could not save subtitle languages.";return false;
        }
        pleazyng_subtitle_order(next.c_str());return true;
    }
    void editSubtitleOrder(bool remember=true,int focus=0){
        show("Subtitle languages, in order","Choose the languages to try first",remember);
        for(size_t at=0;at<subtitleOrder.size();at+=3){
            auto code=subtitleOrder.substr(at,3);
            for(auto& entry:plz_languages)if(code==entry.code){
                string title=entry.label;
                add(title,"",std::to_string(1+at/3),[this,at,title]{
                    show(title,"Change subtitle priority");
                    auto change=[this,at](int delta){
                        auto next=subtitleOrder;
                        if(at+3>next.size())return;
                        size_t dest=at;
                        if(!delta)next.erase(at,3);
                        else{
                            if((delta<0 && !at) || (delta>0 && at+3>=next.size()))return;
                            dest=delta>0?at+3:at-3;
                            for(int i=0;i<3;i++)std::swap(next[dest+i],next[at+i]);
                        }
                        if(changeSubtitleOrder(next)){back();editSubtitleOrder(false,int(dest/3));}
                    };
                    if(at)add("Move up","","",[change]{change(-1);});
                    if(at+3<subtitleOrder.size())add("Move down","","",[change]{change(1);});
                    add("Remove","","",[change]{change(0);});
                });
            }
        }
        if(subtitleOrder.size()<PLZ_SUB_LIMIT*3)add("Add language","Try another language when earlier choices are unavailable","",[this]{
            show("Add language","Choose a subtitle language");
            for(auto& entry:plz_languages){
                string code=entry.code;bool present=false;
                for(size_t i=0;i<subtitleOrder.size();i+=3)if(!subtitleOrder.compare(i,3,code))present=true;
                if(!present)add(entry.label,"",code,[this,code]{
                    if(changeSubtitleOrder(subtitleOrder+code)){back();editSubtitleOrder(false,int(subtitleOrder.size()/3)-1);}
                });
            }
        });
        if(!subtitleOrder.empty())add("Use player default","Clear the ordered list","",[this]{
            if(changeSubtitleOrder(""))editSubtitleOrder(false);
        });
        add("Automatic subtitles","Change automatic selection and the default player language","",
            [this]{playerOptions(true,true,0,SoundGroup::Languages);});
        page.pos=std::clamp(focus,0,int(page.rows.size())-1);
    }
    bool nightMode=false;
    enum class SoundGroup { Root, Languages, Style, Music, Advanced, Video, VideoAdvanced, Output, Secondary };
    static vector<PlayerChoice> pictureFields(){
        return {
            {"decoderPreference","Decoder",{"Automatic","Hardware","Software"}},
            {"hdrOutputMode","HDR output",{"Automatic","Off"}},
            {"hdrPeak","HDR peak brightness",{"Off","800 nits","1000 nits","1500 nits","2000 nits","3000 nits"}},
            toggle("matchVideoRate","Match the TV to the film’s frame rate"),
            {"refreshRateMode","Refresh rate",{"Off","Always","During playback"}},
            {"motionSmoothing","Motion smoothing",{"Off","Low","High","Neural","ANVIL-S","ANVIL-M","ANVIL-S Fast","ANVIL-M Fast","Neural Pixel","ANVIL-Compact"}},
            {"upscaler","Upscaler",{"Off","Sharp","AI"}},
            {"aiNetwork","AI network",{"Automatic","Standard","Large","Maximum","Live"}},
            toggle("aiRestore","AI restoration"),
            {"deepBlacks","Deep blacks",{"Off","Low","High"}}
        };
    }
    void playerOptions(bool sound,bool remember=true,int focus=0,SoundGroup group=SoundGroup::Root){
        auto* service=Application::getInstance().getSettingsService();
        string data;
        if(!service || !service->exportPortableSettings(data)){page.hint="Player settings are unavailable.";return;}
        Json doc(cJSON_ParseWithLength(data.data(),data.size()),cJSON_Delete);
        if(!doc){page.hint="Could not load player preferences.";return;}
        const char* title=!sound?"Playback behavior":group==SoundGroup::Root?"Audio and subtitles":
            group==SoundGroup::Languages?"Subtitle languages":group==SoundGroup::Style?"Subtitle style":
            group==SoundGroup::Music?"Music sound":group==SoundGroup::Video?"Video and HDR":
            group==SoundGroup::Output?"Sound output":group==SoundGroup::Secondary?"Secondary subtitles":"Advanced";
        show(title,"Changes apply to this profile when you next start playback.",remember);
        const bool top=sound && group==SoundGroup::Root;
        page.settingsChild=!top && history.size()>=2 && history[history.size()-2].route==Route::Settings;
        if(top){
            add("Subtitle languages, in order","",orderLabel(subtitleOrder),[this]{editSubtitleOrder();});
            add("Subtitle style","","",[this]{playerOptions(true,true,0,SoundGroup::Style);});
        }
        if(group==SoundGroup::Style){
            auto field=[&](const char* key,int max,int fallback=0){
                return std::clamp(intField(doc.get(),key,fallback),0,max);
            };
            page.subtitleSample={field("subtitleSize",3,1),field("subtitleColor",3),field("subtitleFontFace",3),
                                 field("subtitleBackground",3),field("subtitleLift",2)};
        }
        const bool picture=group==SoundGroup::Video || group==SoundGroup::VideoAdvanced;
        auto choices=picture?pictureFields():playerFields(sound);
        if(group==SoundGroup::Style || group==SoundGroup::Output){
            const vector<string> order=group==SoundGroup::Style?
                vector<string>{"subtitleSize","subtitleColor","subtitleFontFace","subtitleBackground","subtitleLift"}:
                vector<string>{"audioPassthrough","stereoUpmix","audioOutputChannels","volumeBoost"};
            std::stable_sort(choices.begin(),choices.end(),[&](const PlayerChoice& a,const PlayerChoice& b){
                return std::find(order.begin(),order.end(),a.key)<std::find(order.begin(),order.end(),b.key);
            });
        }
        for(const auto& field:choices){
            int current=playerChoiceIndex(doc.get(),field);
            if(current<0)continue;
            if(picture){
                bool advanced=field.key=="hdrPeak" || field.key=="refreshRateMode" || field.key=="upscaler" ||
                    field.key=="aiNetwork" || field.key=="aiRestore" || field.key=="deepBlacks";
                if(advanced!=(group==SoundGroup::VideoAdvanced))continue;
                if(field.key=="hdrOutputMode"){
                    add("Dolby Vision","Auto uses Profile 7 enhancement when available",autoFel?"Auto":"Off",[this]{
                        show("Dolby Vision","Reconstruct Profile 7 FEL and request Dolby Vision when supported.");
                        for(bool enabled:{true,false})add(enabled?"Auto":"Off","",autoFel==enabled?"Selected":"",[this,enabled]{
                            const bool previous=autoFel;
                            autoFel=enabled;
                            if(!save()){autoFel=previous;page.hint="Unable to save Dolby Vision preference.";return;}
                            pleazyng_fel_set(autoFel);
                            back();playerOptions(true,false,page.pos,SoundGroup::Video);
                        });
                        page.pos=autoFel?0:1;
                    });
                    page.rows.back().settingChoice=true;
                }
            }
            if(sound && !picture){
                const auto& key=field.key;
                auto target=key=="subtitleLanguage" || key=="autoSubtitles"?SoundGroup::Languages:
                    key.rfind("subtitle",0)==0?SoundGroup::Style:
                    key.rfind("secondarySubtitle",0)==0?SoundGroup::Secondary:
                    key=="volumeBoost" || key=="stereoUpmix"?SoundGroup::Music:
                    key=="audioOutputChannels" || key=="audioPassthrough"?SoundGroup::Root:SoundGroup::Advanced;
                if(group==SoundGroup::Output){
                    if(target!=SoundGroup::Root && target!=SoundGroup::Music)continue;
                }else if(group!=target)continue;
                if(key=="audioPassthrough"){
                    add("Send sound untouched to the receiver","Only when the receiver supports it",current?"On":"Off",
                        [this,field,current,group]{
                            if(!current && nightMode){page.hint="Turn off Night mode first.";return;}
                            if(changePlayerChoice(field,!current))playerOptions(true,false,page.pos,group);
                        });
                    continue;
                }
            }
            if(picture && field.toggle){
                add(field.label,"",field.options[current],[this,field,current,group]{
                    if(changePlayerChoice(field,!current))playerOptions(true,false,page.pos,group);
                });
                continue;
            }
            add(field.key=="audioOutputChannels"?"Sound channels":field.label,
                field.key=="decoderPreference"?"Software is slower but plays odd files":"",field.options[current],[this,field,current,sound,group]{
                const int prior=page.pos;
                show(field.label,"Choose a value. Circle keeps the existing preference.");
                for(size_t i=0;i<field.options.size();++i){
                    add(field.options[i],"",int(i)==current?"Selected":"",[this,field,i,sound,prior,group]{
                        page.hint="Unable to apply this player setting.";
                        if(changePlayerChoice(field,int(i))){back();playerOptions(sound,false,prior,group);}
                    });
                }
                page.pos=current;
            });
            page.rows.back().settingChoice=!field.toggle;
        }
        if(group==SoundGroup::Video)
            add("Advanced","","",[this]{playerOptions(true,true,0,SoundGroup::VideoAdvanced);});
        if(group==SoundGroup::Style)
            add("More options","Secondary subtitle style","",[this]{playerOptions(true,true,0,SoundGroup::Secondary);});
        if(top){
            add("Night mode","Quieter peaks and clearer dialogue",nightMode?"On":"Off",[this]{
                auto* service=Application::getInstance().getSettingsService();
                string bytes;
                if(!service || !service->exportPortableSettings(bytes)){page.hint="Could not read audio settings.";return;}
                Json live(cJSON_ParseWithLength(bytes.data(),bytes.size()),cJSON_Delete);
                if(!live || (!nightMode && cJSON_IsTrue(prop(live.get(),"audioPassthrough")))){
                    page.hint="Turn off audio passthrough first.";return;
                }
                nightMode=!nightMode;
                if(!persistActiveProfilePreferences()){nightMode=!nightMode;page.hint="Could not save Night mode.";return;}
                pleazyng_set_night(nightMode);playerOptions(true,false,page.pos);
            });
            add("Music sound","","",[this]{playerOptions(true,true,0,SoundGroup::Music);});
            add("Advanced","","",[this]{playerOptions(true,true,0,SoundGroup::Advanced);});
        }else if(!sound || group==SoundGroup::Advanced)
            add("Player settings","Open all embedded player preferences","",[this]{playerPreferences();});
        page.pos=std::clamp(focus,0,int(page.rows.size())-1);
    }
