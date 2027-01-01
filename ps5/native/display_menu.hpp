// SPDX-License-Identifier: GPL-3.0-or-later
// Included in Hub. Appearance belongs to the active local profile.
    bool updateDisplay(plztv::DisplayOptions next){
        auto prior=appearance.display;
        appearance.display=std::move(next);
        if(save()){
            if(dashboard){dashboard->ambient={};dashboard->view.saver.reset();}
            return true;
        }
        appearance.display=std::move(prior);
        page.hint="Unable to save appearance.";return false;
    }
    void displayRows(){
        const auto& d=appearance.display;
        add("Display Scale","",std::to_string(d.percent)+"%",[this]{
            show("Display Scale","Change text, controls and poster scale");
            for(auto percent:plztv::DisplayOptions::scales){
                if(appearance.display.percent==percent)page.pos=int(page.rows.size());
                add(std::to_string(percent)+"%","",percent==appearance.display.percent?"Selected":"",[this,percent]{
                    auto next=appearance.display;next.percent=percent;
                    if(updateDisplay(next)){back();appearanceMenu(false,5);}
                });
            }
        });
        add("Theme","",d.themes[d.theme>=4 && !themeAccess()?0:d.theme],[this]{themeMenu();});
        add("Screensaver","",d.saver?"Artwork, after "+std::to_string(d.delay)+" min":"Off",[this]{saverMenu();});
        add("Fit the picture to this screen","","",[this]{
            show("Fit the picture to this screen","Change each side until its arrow just touches the edge of your screen.");
            page.fitScreen=true;
            for(auto side:{"Top","Bottom","Left","Right","Start over"})add(side,"","",[]{});
        });
    }
    void chooseTheme(int i){
        if(i>=4 && !themeAccess()){account();return;}
        if(i==9 && !appearance.display.hasCustom){editTheme(plztv::presets[0]);return;}
        auto next=appearance.display;next.theme=i;
        if(updateDisplay(next)){back();appearanceMenu(false,6);}
    }
    void themeMenu(bool remember=true){
        show("Theme","Choose a theme",remember);page.themeGrid=true;
        page.settingsChild=history.size()>=2 && history[history.size()-2].route==Route::Settings;
        const auto& d=appearance.display;
        page.pos=d.theme>=4 && !themeAccess()?0:d.theme;
        for(int i=0;i<int(d.themes.size());++i){
            auto label=i==9 && !d.hasCustom?"Make your own":d.themes[i];
            add(label,"",i>=4 && !themeAccess()?"Supporter":i==page.pos?"In use":"",[this,i]{chooseTheme(i);});
        }
        add("Make your own","Start with a theme and change its colors","",[this]{
            if(!themeAccess()){account();return;}
            editTheme(appearance.display.hasCustom?appearance.display.custom:plztv::presets[0]);
        });
        add("Bring in a theme file","Import colors from USB","",[this]{
            if(!themeAccess()){account();return;}
            show("Bring in a theme file","Use pleazyng-theme.json in the root of a USB drive. Only colors are imported.");
            for(int i=0;i<4;++i)if(settingsBackupUsb(i,false)){
                add("USB "+std::to_string(i),"pleazyng-theme.json","",[this,i]{
                    string raw;plztv::ThemeColors colors;
                    if(!readSettingsBackupFile("/mnt/usb"+std::to_string(i)+"/pleazyng-theme.json",raw,128*1024) ||
                       !importThemeColors(raw,colors)){
                        page.hint="Choose a valid Pleazyng theme file up to 128 KiB.";return;
                    }
                    back();editTheme(colors);
                });
            }
            add("Cancel","","",[this]{back();});
        });
    }
    void editTheme(plztv::ThemeColors colors){
        if(!themeAccess())return;
        auto draft=std::make_shared<plztv::ThemeDraft>();draft->colors=colors;draft->select(0);
        paintEditor(draft,0,true);
    }
    void paintEditor(std::shared_ptr<plztv::ThemeDraft> draft,int pos,bool remember=false){
        show("Custom theme","Select a color, then change it with Left and Right.",remember);
        page.editor=draft;
        add("Start from","","",[this,draft]{
            show("Start from","Choose the colors to edit");
            for(int i=0;i<9;++i)add(appearance.display.themes[i],"","",[this,draft,i]{
                draft->colors=plztv::presets[i];draft->select(0);back();paintEditor(draft,0);
            });
        });
        for(int i=0;i<6;++i)add(plztv::themeLabels[i],"",plztv::themeHex(draft->colors[i]),[this,draft,i]{
            draft->select(i);paintEditor(draft,7);
        });
        static constexpr const char* labels[]={"Hue","Saturation","Brightness","Opacity"};
        for(int i=0;i<4;++i){
            add(i18n::text(labels[i],appLanguage),"",std::to_string(draft->hsva[i])+(i==0?"°":"%"),
                [this,draft,i]{draft->adjust(i,1);paintEditor(draft,i+7);},{},nullptr,"theme-step");
        }
        add("Enter hex color","Use #RRGGBB or #AARRGGBB",plztv::themeHex(draft->colors[draft->slot]),[this,draft]{
            prompt("Enter hex color",[this,draft](string text){
                if(!plztv::themeColor(text,draft->colors[draft->slot])){
                    page.hint="Use six or eight hexadecimal digits.";return;
                }
                draft->select(draft->slot);paintEditor(draft,11);
            });
        });
        bool ok=plztv::readableTheme(draft->colors);
        add("Save and use",ok?"":"Increase the contrast of text and accent against both backgrounds.","",[this,draft]{
            if(!themeAccess() || !plztv::readableTheme(draft->colors))return;
            auto next=appearance.display;next.theme=9;next.hasCustom=true;next.custom=draft->colors;
            if(updateDisplay(next)){back();themeMenu(false);}
        });
        add("Cancel","","",[this]{back();});
        page.pos=pos;
    }
    bool themeEditorInput(uint32_t keys){
        using namespace PadButtons;
        if(page.pos>=7 && page.pos<=10 && (keys&(Left|Right))){
            auto draft=page.editor;
            draft->adjust(page.pos-7,(keys&Left)?-1:1);paintEditor(draft,page.pos);return true;
        }
        return false;
    }
    bool displayInput(uint32_t keys){
        using namespace PadButtons;
        if(page.themeGrid){
            auto& i=page.pos;
            if(keys&Circle || ((keys&Left) && (i>=10 || i%3==0)))back();
            else if(keys&Right){if(i<9 && i%3<2)++i;}
            else if(keys&Left)--i;
            else if(keys&Up)i=i>=10?i-1:std::max(0,i-3);
            else if(keys&Down)i=i>=9?std::min(11,i+1):std::min(9,i+3);
            else if(keys&Cross){auto choose=page.rows[page.pos].choose;choose();}
            return true;
        }
        if(!page.fitScreen)return false;
        if(keys&Circle){back();return true;}
        if(keys&Up){page.fitEditing=false;page.pos=page.pos==4?3:std::max(0,page.pos-2);}
        else if(keys&Down){page.fitEditing=false;page.pos=std::min(4,page.pos+2);}
        else if(keys&Cross){
            if(page.pos==4){auto next=appearance.display;next.inset={};updateDisplay(next);}
            else page.fitEditing=!page.fitEditing;
        }else if(page.pos<4 && !page.fitEditing && (keys&(Left|Right))){
            page.pos=(page.pos/2)*2+((keys&Right)?1:0);
        }else if(page.pos<4 && (keys&(Left|Right))){
            static constexpr int order[]={1,3,0,2};
            auto next=appearance.display;
            auto& v=next.inset[order[page.pos]];
            v=std::clamp(v+((keys&Right)?2:-2),0,250);
            updateDisplay(std::move(next));
        }
        return true;
    }
    void saverMenu(bool remember=true,int pos=0){
        show("Screensaver","Show artwork when Home is idle",remember);
        page.saverMenu=true;
        page.settingsChild=history.size()>=2 && history[history.size()-2].route==Route::Settings;
        const auto& d=appearance.display;
        add("Show artwork when idle","",d.saver?"On":"Off",[this]{
            auto next=appearance.display;next.saver=!next.saver;
            if(updateDisplay(next))saverMenu(false);
        });
        add("Start after","",std::to_string(d.delay)+" min",[this]{
            show("Start after","Select the idle time");
            for(int minutes:plztv::DisplayOptions::delays){
                if(minutes==appearance.display.delay)page.pos=int(page.rows.size());
                add(std::to_string(minutes)+" min","",minutes==appearance.display.delay?"Selected":"",[this,minutes]{
                    auto next=appearance.display;next.delay=minutes;
                    if(updateDisplay(next)){back();saverMenu(false,1);}
                });
            }
        });
        add("Libraries","",d.libraries.empty()?"All libraries":std::to_string(d.libraries.size())+" selected",[this]{
            if(!dashboard)beginFeed();
            saverSources();
        });
        page.pos=pos;
    }
    void saverSources(bool remember=true,int pos=0){
        show("Screensaver libraries","Choose which libraries provide artwork",remember);
        page.saverLibraries=true;
        const auto& chosen=appearance.display.libraries;
        add("All libraries","",chosen.empty()?"Selected":"",[this]{
            auto next=appearance.display;next.libraries.clear();
            if(updateDisplay(next))saverSources(false);
        });
        layoutSourceCount=dashboard?dashboard->libraries.size():0;
        if(dashboard)for(auto& c:dashboard->libraries){
            if(!ambientSource(c.key) || hiddenLibraries.count(c.key))continue;
            auto id=serviceScope(c.key);
            add(c.row.label,c.row.badge,appearance.display.selected(id)?"On":"Off",[this,id]{
                auto next=appearance.display;
                auto& list=next.libraries;
                auto it=std::find(list.begin(),list.end(),id);
                if(it!=list.end())list.erase(it);
                else if(list.size()<128)list.push_back(id);
                else{page.hint="Select up to 128 libraries.";return;}
                if(updateDisplay(next))saverSources(false,page.pos);
            });
        }
        page.pos=std::clamp(pos,0,int(page.rows.size())-1);
    }
