// SPDX-License-Identifier: GPL-3.0-or-later
// The history stack retains the cursor and provider rows, never a full page of
// bitmaps. A late thumbnail response can only fill its original visible card.
#include "display_menu.hpp"
    bool catalogList=false;
    plztv::Appearance appearance;
    void appearanceMenu(bool remember=true,int selected=0){
        show("Appearance","Change the look of Pleazyng on this TV",remember);
        static constexpr const char *sizes[]={"Compact","Fairly compact","Balanced","Fairly comfortable","Comfortable"};
        auto toggle=[this](const char* title,const char* detail,bool& setting){
            auto flag=&setting;
            add(title,detail,setting?"On":"Off",[this,flag]{
                *flag=!*flag;
                if(!save()){*flag=!*flag;page.hint="Unable to save appearance.";return;}
                appearanceMenu(false,page.pos);
            });
        };
        toggle("Title logos","",appearance.logos);
        toggle("Quality badges on posters","",appearance.quality);
        toggle("Show watched indicators","",appearance.badges);
        toggle("Show unwatched count","",appearance.counts);
        add("Poster size","",sizes[appearance.density-1],[this]{
            show("Poster size","Choose a size for this TV");
            for(int n=1;n<=5;n++){
                plztv::Appearance option;option.density=n;
                int columns=plztv::GridLayout(option.scale()).columns;
                add(sizes[n-1],std::to_string(columns)+" titles per row",n==appearance.density?"Selected":"",[this,n]{
                    appearance.density=n;save();back();appearanceMenu(false,page.pos);
                });
            }
            page.pos=appearance.density-1;
        });
        displayRows();
        toggle("Reduce transparency","Use solid navigation and stronger contrast behind text",appearance.solid);
        add("Advanced","","",[this]{accessibilityMenu();});
        toggle("Reduce motion","Skip navigation, poster and spotlight transitions",appearance.still);
        toggle("Show clock","Show the local time on Home",appearance.clock);
        add("Clock format","Follow the system, or choose 12-hour or 24-hour time",
            plztv::clockFormatName(appearance.clockFormat),[this]{
                show("Clock format","Choose how the local time appears on Home");
                for(auto format:{plztv::ClockFormat::System,plztv::ClockFormat::TwelveHour,
                                 plztv::ClockFormat::TwentyFourHour}){
                    add(plztv::clockFormatName(format),"",format==appearance.clockFormat?"Selected":"",
                        [this,format]{appearance.clockFormat=format;save();back();appearanceMenu(false,page.pos);});
                }
                page.pos=static_cast<int>(appearance.clockFormat);
            });
        toggle("List view","Switch between posters and rows. Triangle also switches while browsing.",catalogList);
        add("Accessibility","Text size, motion and focus","",[this]{accessibilityMenu();});
        add("Restore appearance","Restore the default poster size and visual settings","",[this]{
            appearance={};catalogList=false;save();appearanceMenu(false);
        });
        page.pos=std::clamp(selected,0,int(page.rows.size())-1);
    }
    void accessibilityMenu(bool remember=true,int selected=0){
        show("Accessibility","Adjust motion and legibility on this console",remember);
        add("Text size","Choose the text size used across Pleazyng",plztv::textSizeName(appearance.textSize),[this]{
            show("Text size","Choose a size for Pleazyng and player menus");
            for(int n=0;n<3;n++)
                add(plztv::textSizeName(n),n==0?"Use the standard size":"Increase text for easier reading",
                    n==appearance.textSize?"Selected":"",[this,n]{
                        appearance.textSize=n;save();back();accessibilityMenu(false,0);
                    });
            page.pos=appearance.textSize;
        });
        auto toggle=[this](const char* title,const char* detail,bool& setting){
            auto flag=&setting;
            add(title,detail,setting?"On":"Off",[this,flag]{
                *flag=!*flag;save();accessibilityMenu(false,page.pos);
            });
        };
        toggle("Reduce motion","Skip navigation, poster and spotlight transitions",appearance.still);
        toggle("Reduce transparency","Use solid navigation and stronger contrast behind text",appearance.solid);
        toggle("Stronger focus outline","Use a thicker outline around focused posters",appearance.strongFocus);
        page.pos=std::clamp(selected,0,int(page.rows.size())-1);
    }
    static char heading(const string& title){
        auto i=title.find_first_not_of(" \t\r\n");
        if(i==string::npos)return '#';
        char c=title[i];
        if(c>='a' && c<='z')return char(c-'a'+'A');
        return c>='A' && c<='Z'?c:'#';
    }
    bool letterInput(uint32_t keys){
        using namespace PadButtons;
        if(!hasGallery() || overlay || libraryShelves() || !page.albumSource.empty())return false;
        int columns=plztv::GridLayout(appearance.scale()).columns;
        const bool atRightEdge=page.browse && page.browse->query.empty() && (keys&Right) &&
            (page.pos%columns==columns-1 || page.pos==int(page.rows.size())-1);
        if(!(keys&R3) && !atRightEdge && gallery.letter<0)return false;
        syncGallery();
        auto& list=gallery.letters;
        if(list.empty())return false;
        int& index=gallery.letter;
        int n=int(list.size());
        if(index<0){
            if(!(keys&R3) && !atRightEdge)return false;
            auto pos=list.find(heading(page.rows[page.pos].label));
            index=pos==string::npos?0:int(pos);
        }else if(keys&(Circle|Left|R3))index=-1;
        else if(keys&Up)index=(index+n-1)%n;
        else if(keys&Down)index=(index+1)%n;
        else if(keys&Cross){
            page.pos=gallery.jumps[index];index=-1;syncGallery();
        }
        return true;
    }
    plztv::Gallery gallery;
    unsigned galleryGeneration=0;
    std::shared_ptr<int> pendingPosters=std::make_shared<int>(0);

    bool hasGallery()const{
        return visible && page.gallery && !page.splitSearch && !catalogList && !busy && !page.rows.empty() &&
               !reading && !mosaic.active && !game.live();
    }
    void syncGallery(){
        if(!hasGallery()){gallery={};return;}
        plztv::GridLayout grid(appearance.scale(),!page.albumSource.empty());
        if(page.browse && page.browse->musicView){
            grid.height=grid.width;
            grid.top=181;grid.pitch=grid.height+91;
        }
        const bool shelves=libraryShelves();
        if(shelves){
            grid=plztv::GridLayout(.9f);
            grid.top=210;grid.pitch=400;
        }
        const int n=int(page.rows.size()),window=2*grid.columns;
        const int start=(page.pos/window)*window;
        vector<int> indices;
        int second=-1;
        if(shelves){
            auto append=[&](int first,int end){
                if(page.pos>=first && page.pos<end)first+=((page.pos-first)/grid.columns)*grid.columns;
                for(int i=first;i<std::min(end,first+grid.columns);++i)indices.push_back(i);
            };
            append(0,page.browse->split);
            second=int(indices.size());
            append(page.browse->split,n);
        }else for(int i=start;i<std::min(n,start+window);++i)indices.push_back(i);
        if(galleryGeneration!=generation || gallery.indices!=indices || gallery.total!=n || grid.width!=gallery.grid.width){
            gallery={};galleryGeneration=generation;
            gallery.album=!page.albumSource.empty();gallery.grid=grid;
            gallery.indices=std::move(indices);gallery.second=second;
            if(shelves){
                gallery.recentTitle=i18n::text("Recently added",appLanguage);
                gallery.ratedTitle=i18n::text("Top rated",appLanguage);
            }
            if(!shelves && !gallery.album && n>grid.columns){
                std::array<int,27> jump;
                jump.fill(-1);
                for(int i=0;i<n;i++){
                    const auto& row=page.rows[i];
                    if(row.kind=="Next page" || row.kind=="Previous page")continue;
                    char ch=heading(row.label);
                    auto &first=jump[ch=='#'?0:1+ch-'A'];
                    if(first<0)first=i;
                }
                for(int i=0;i<27;i++)if(jump[i]>=0){
                    gallery.jumps[gallery.letters.size()]=jump[i];
                    gallery.letters+=i==0?'#':char('A'+i-1);
                }
            }
            gallery.total=n;gallery.first=gallery.indices.front();gallery.title=page.title;
            if(page.browse){
                if(!page.browse->summary.empty())gallery.title+="   ·   "+page.browse->summary;
                if(!page.browse->library.empty()){
                    for(const auto *name:libraryTabs)gallery.tabs.push_back(i18n::text(name,appLanguage));
                    gallery.tab=page.browse->tab;
                }
                gallery.kinds=browseKinds(*page.browse);
                for(const auto& r:page.browse->original)if(r.kind!="Next page" && r.kind!="Retry"){
                    ++gallery.typeTotals[""];
                    if(!r.kind.empty())++gallery.typeTotals[r.kind];
                }
                gallery.currentKind=page.browse->kind;
            }
            for(int i:gallery.indices){
                auto &row=page.rows[i];
                auto card=std::make_shared<plztv::Poster>();
                card->title=row.label;card->provider=row.badge;card->subtitle=row.detail;
                card->watched=row.watched();
                card->year=row.item?row.item->year:row.year;
                if(card->year<1 || card->year>9999)card->year=0;
                if(gallery.album)card->icon=row.kind=="Albums"?"icon_folder_tree":"icon_list_video";
                gallery.cards.push_back(std::move(card));
            }
        }
        // A watched toggle can change the existing item without replacing its art.
        for(size_t i=0;i<gallery.cards.size();++i){
            if(page.pos==gallery.indices[i])gallery.slot=int(i);
            auto &card=*gallery.cards[i];
            card.remaining=page.rows[gallery.indices[i]].remaining;card.videoHeight=0;
            if(auto v=page.rows[gallery.indices[i]].item){
                card.remaining=v->remaining;card.videoHeight=v->videoHeight;
                card.favorite=v->favorite;card.watched=page.rows[gallery.indices[i]].watched();
                card.progress=v->duration>0 && v->resume>0?std::min(1.f,float(v->resume)/v->duration):-1.f;
            }
        }
        gallery.focus=page.pos;gallery.hint=page.hint;gallery.help=page.galleryHelp;
        gallery.control=page.browse?page.browse->control:-1;
    }
    void updateGallery(){
        syncGallery();
        if(gallery.cards.empty() || overlay || *pendingPosters>=2)return;
        int n=int(gallery.cards.size());
        for(int i=0;i<n;i++){
            int slot=(gallery.slot+i)%n;
            auto &card=gallery.cards[slot];
            if(card->requested)continue;
            card->requested=true;
            auto &row=page.rows[gallery.indices[slot]];
            // One new request per frame. Keep space in the network queue for
            // activation, playback and controller actions.
            if(gallery.album){
                if(row.cover.empty())continue;
                albumPreview(row,card);break;
            }
            if(artwork(row.cover,card,pendingPosters,row.plexArt || (row.item && row.item->provider=="plex")))break;
        }
    }
    bool galleryInput(uint32_t keys){
        using namespace PadButtons;
        if(!page.gallery || reading || mosaic.active)return false;
        if(!page.albumSource.empty() && (keys&Options)){startSlideshow();return true;}
        if(page.browse){
            if(keys&Options){browseMenu();return true;}
            if(keys&TouchPad){search();return true;}
            if(keys&(L2|R2)){cycleKind(keys&L2?-1:1);return true;}
        }
        if(page.rows.empty())return false;
        if(keys&Triangle){catalogList=!catalogList;save();return true;}
        if(!hasGallery())return false;
        int columns=plztv::GridLayout(appearance.scale(),!page.albumSource.empty()).columns;
        int &pos=page.pos,last=int(page.rows.size())-1;
        if(page.browse && page.browse->query.empty() && (keys&Left) && pos%columns==0){
            openDrawer();
            return true;
        }
        if(keys&Left)pos=std::max(0,pos-1);
        if(keys&Right)pos=std::min(last,pos+1);
        if((keys&Up) && pos>=columns)pos-=columns;
        if((keys&Down) && pos/columns<last/columns)pos=std::min(last,pos+columns);
        if(keys&L1)pos=std::max(0,pos-2*columns);
        if(keys&R1)pos=std::min(last,pos+2*columns);
        if(keys&Cross){Action fn=page.rows[pos].choose;fn();}
        return true;
    }
