// SPDX-License-Identifier: GPL-3.0-or-later
// Included by Hub. The input model and renderer share the same page and cursor.
    bool firstRun=false;
    void welcome(){
        show("Welcome to Pleazyng","Your movies, shows and music on the big screen. Connect a library to begin.",true,Route::Setup);
        auto choice=[this](string kind,string title,string description,Action open){
            add(title,description,"",std::move(open));
            page.rows.back().kind=std::move(kind);
        };
        for(string id:{"plex","jellyfin","emby"}){
            auto p=evo_provider_find(id.c_str());
            if(!p || !p->id || id!=p->id || !p->is_configured || !p->name)continue;
            if(id=="plex"){
                choice("plex","Plex","Sign in with a code or your phone’s camera",[this,p]{chooseConnector(p);});
                if(!p->is_signed_in || !p->is_signed_in())
                    choice("address","Plex server by address","For a server you reach without a Plex account",
                           [this,p]{plexAddress(p);});
            }else choice("server",id=="jellyfin"?"Connect to Jellyfin":"Connect to Emby",
                         "Server address, then your name and password",[this,p]{chooseConnector(p);});
        }
        choice("files","Files on this TV or your network","Folders, USB drives and shared folders",[this]{
            shelf("Files",false,true);
            add("Remote libraries","Browse a remote catalog","",[this]{remote();});
        });
        choice("music","Music","",[this]{musicHome();});
        choice("radio","Podcasts","",[this]{podcasts();});
        choice("live","Live TV","",[this]{liveSources();});
        choice("game","Games","",[this]{streaming();});
        choice("private","Private connections","",[this]{privateConnection();});
        choice("other","Other services","Streaming, live TV, books and remote libraries",[this]{connectors();});
        choice("skip","Continue without a server","You can add a connection later in Settings",[this]{
            firstRun=false;save();selectDestination(tabIndex("discover"),true);
        });
        choice("privacy","Privacy policy","",[this]{
            legalDocument("Privacy policy","/app0/assets/licenses/pleazyng/PRIVACY.md");
        });
    }
    void settingsRoot(){
        activeProfileAction([this]{settingsMenu();});
    }
    void playerPreferences(){
        if(auto sm=Application::getInstance().getScreenManager())sm->navigateTo(ScreenId::Settings);
        else page.hint="Player settings are unavailable.";
    }
    // Reuse the same row builders for the unfocused pane and Settings search.
    // Projection never submits a row, pushes navigation or starts a dashboard fetch.
    bool projectingSettings=false;
    vector<plztv::Panel::Line> projectCategory(int pos){
        if(pos<=0 || pos>int(page.categories.size()) || page.route!=Route::Settings)return {};
        Page previous=std::move(page);
        page={};
        projectingSettings=true;
        previous.categories[pos-1]();
        projectingSettings=false;
        vector<plztv::Panel::Line> result;
        for(const auto& r:page.rows){
            result.push_back({r.label,r.detail,r.badge,false});
            result.back().stepper=r.kind=="theme-step" || r.kind=="seek-forward" || r.kind=="seek-back";
        }
        page=std::move(previous);
        return result;
    }
    string categoryTitle(const string& label)const{
        for(auto pair:{std::pair<const char*,const char*>{"Profiles","Profiles and household"},
                       {"Servers","Servers and connections"},{"Services","Services and accounts"},
                       {"Live TV","Live TV and DVR"},{"Language","Language and accessibility"},{"Help","Help and diagnostics"}}){
            if(label==i18n::text(pair.first,appLanguage)){
                auto title=i18n::text(pair.second,appLanguage);
                if(appLanguage=="en" || title!=pair.second)return title;
            }
        }
        return label;
    }
    void findSettings(string term){
        if(page.route!=Route::Settings || term.empty())return;
        auto fold=[](string t){for(char& c:t)if(c>='A' && c<='Z')c+='a'-'A';return t;};
        term=fold(term);
        struct Hit {int section;string title,group;};
        vector<Hit> hits;
        for(int i=1;i<int(page.rows.size());++i){
            auto group=categoryTitle(page.rows[i].label);
            bool match=fold(group).find(term)!=string::npos;
            for(const auto& r:projectCategory(i))
                if(match || fold(r.title).find(term)!=string::npos || fold(r.description).find(term)!=string::npos)
                    hits.push_back({i,r.title,group});
        }
        show("Search","Find a setting");
        for(const auto& hit:hits)add(hit.title,hit.group,"",[this,hit]{
            back();
            if(page.route!=Route::Settings || hit.section>=int(page.rows.size()))return;
            page.pos=hit.section;
            Action build=page.rows[page.pos].choose;
            build();
            if(page.route==Route::Settings)return;
            for(size_t i=0;i<page.rows.size();i++)if(page.rows[i].label==hit.title){page.pos=int(i);return;}
        },{},nullptr,"Setting");
        if(hits.empty())add("No results","Try another search","",[this]{back();});
    }
    string languageName()const{
        for(const auto& locale:i18n::languages)if(appLanguage==locale.code)return locale.name;
        return appLanguage;
    }
    void languageSettings(bool remember=true,int selected=0){
        show("Language and accessibility","Choose a language and adjust legibility",remember,Route::Locale);
        add("App language","Language for menus and controls",languageName(),[this]{languageMenu();});
        add("Text size","Adjust text in menus and the player",plztv::textSizeName(appearance.textSize),[this]{
            show("Text size","Choose the text size used across Pleazyng");
            for(int i=0;i<3;++i)add(plztv::textSizeName(i),"",i==appearance.textSize?"Selected":"",[this,i]{
                appearance.textSize=i;save();back();languageSettings(false,1);
            });
            page.pos=appearance.textSize;
        });
        auto toggle=[this](const char* label,const char* detail,bool& value){
            add(label,detail,value?"On":"Off",[this,flag=&value]{
                *flag=!*flag;save();languageSettings(false,page.pos);
            });
        };
        toggle("Reduce motion","No zooming or sliding. Fades stay.",appearance.still);
        toggle("Reduce transparency","Use solid backgrounds",appearance.solid);
        toggle("Stronger focus outline","Increase the thickness of the focus ring",appearance.strongFocus);
        add("Clock","Choose how the local time is displayed",plztv::clockFormatName(appearance.clockFormat),[this]{
            show("Clock","Choose a time format");
            for(auto format:{plztv::ClockFormat::System,plztv::ClockFormat::TwelveHour,plztv::ClockFormat::TwentyFourHour})
                add(plztv::clockFormatName(format),"",format==appearance.clockFormat?"Selected":"",[this,format]{
                    appearance.clockFormat=format;save();back();languageSettings(false,5);
                });
            page.pos=int(appearance.clockFormat);
        });
        add("Advanced","","",[this]{
            show("Advanced","Language and accessibility");
            add("Show clock","Show the clock on this TV",appearance.clock?"On":"Off",[this]{
                appearance.clock=!appearance.clock;
                if(!save()){appearance.clock=!appearance.clock;page.hint="Unable to save the clock setting.";return;}
                page.rows[page.pos].badge=i18n::text(appearance.clock?"On":"Off",appLanguage);
            });
            add("Accessibility","Text size, motion and focus","",[this]{accessibilityMenu();});
        });
        page.pos=std::clamp(selected,0,int(page.rows.size())-1);
    }
    void settingsMenu(){
        show("Settings","Choose a category",true,Route::Settings);
        add("Search","Find a setting","",[this]{
            prompt("Search settings",[this](string term){findSettings(term);});
        });
        auto category=[this](string title,string detail,string badge,Action build){
            page.categories.push_back(build);
            add(title,detail,badge,std::move(build));
        };
        page.pos=1;
        // Keep this order synchronized with NgSettingsCategory in ng_settings.dart.
        category("Profiles","Switch profiles, manage names and PINs","",[this]{
            show("Profiles and household","",true,Route::Profiles);
            add("Switch profile","","",[this]{profileMenu();});
            add("Add a profile","","",[this]{addLocalProfile();});
            add("Household setup","Add profiles to this console and manage their PINs","",[this]{manageProfiles();});
        });
        category("Servers","Add a connection, manage sources and test connectivity","",[this]{connectors();});
        category("Playback","Dolby Vision, motion smoothing and display output",autoFel?"Automatic":"Manual",[this]{playbackSettings();});
        category("Audio and subtitles","Audio output, tracks, language and subtitle presentation","",[this]{playerOptions(true);});
        category("Home and sidebar","Startup destination, visible rows and library order","",[this]{
            show("Home and sidebar","Personalize your starting screen");
            add("Startup section","Choose where Pleazyng opens",destinations.rows[tabIndex(startup)].label,[this]{startupMenu();});
            add("Sidebar shortcuts","Move destinations under More","",[this]{sidebarMenu();});
            add("Home layout","Show, hide and reorder shelves","",[this]{customizeHome();});
            if(!projectingSettings && !dashboard)beginFeed();
            add("Library layout","Order and hide library shortcuts","",[this]{libraryLayout();});
            add("Group by server","Group the libraries in the navigation menu",groupByServer?"On":"Off",[this]{
                groupByServer=!groupByServer;
                if(!save())groupByServer=!groupByServer;
                page.rows[page.pos].badge=groupByServer?"On":"Off";
            });
        });
        category("Appearance","Posters, clock, accessibility and focus",plztv::textSizeName(appearance.textSize),[this]{appearanceMenu();});
        category("Remote and buttons","Controller navigation and shortcuts","",[this]{
            show("Remote and buttons","DualSense controls");
            add("Change what a button does","","",[this]{homeButtonMenu();});
            add("Put all buttons back","","",[this]{
                homeButtonMenu();
                resetHomeButtons();
            });
        });
        category("Live TV","Manage sources, schedules and recordings","",[this]{liveSettings();});
        category("Downloads","Manage saved copies, rules and active transfers","",[this]{
            show("Downloads","Offline files and subscriptions");
            add("Download queue","Active rules and pending downloads",downloads.active?"Active":"Idle",[this]{downloadQueue();});
            add("Saved downloads","Browse files stored on this console","",[this]{destinations.rows[tabIndex("downloads")].choose();});
            add("Sync playback","Review offline progress and send it to the original account","",[this]{offlineMenu();});
            add("Automatic downloads","Manage subscriptions and run a check","",[this]{downloadRules();});
        });
        category("Services","Accounts, private connections and streaming services","",[this]{
            show("Services","Choose a service");
            add("Trakt","Connect, browse or manage the Trakt watchlist",traktAccess.empty()?"Not connected":"Connected",
                [this]{if(traktAccess.empty())traktConnect();else watchSources();});
            add("Seerr requests","Discover and request movies or series",apiKey.empty()?"Not connected":"Connected",[this]{seerr();});
            shelfRows();
            add("Files and podcasts","Local and network sources","",[this]{connectors();});
            add("Streaming add-ons","Music services, speakers and Cast","",[this]{musicHome();});
            add("Advanced","Accounts, private connections and remote libraries","",[this]{
                show("Services","Advanced");
                add("Pleazyng account","Account and lifetime access","",[this]{account();});
                add("Private connection","Use a saved phone route on this console","",[this]{privateConnection();});
                add("Watch Together","Rooms and relay settings","",[this]{partyMenu();});
                add("Games","Moonlight and Steam Remote Play","",[this]{streaming();});
                add("Remote libraries","Connect a book or audiobook catalog","",[this]{remote();});
            });
        });
        category("Parental controls","Rating limits, unrated content and channel locks",parentalEnabled?"On":"Off",[this]{parentalSettings();});
        category("Language","Display language, text size, motion, focus and clock",languageName(),[this]{languageSettings();});
        category("Notifications","New episodes of shows I follow",episodeAlerts?"On":"Off",[this]{notificationSettings();});
        category("System","Player preferences, backup and reset","",[this]{
            show("System","Manage preferences on this console");
            add("Pleazyng opens on","Choose where Pleazyng opens",destinations.rows[tabIndex(startup)].label,[this]{startupMenu();});
            add("Settings backup","Export or restore portable preferences on USB","",[this]{settingsBackup();});
            add("Poster display","Adjust artwork and poster display","",[this]{appearanceMenu();});
            add("Player settings","Display, audio, controls and subtitles","",[this]{playerPreferences();});
            add("Restore default settings","Reset native and embedded player preferences","",[this]{restoreSettings();});
        });
        category("Help","Guides, activity log and problem reports","",[this]{help();});
        category("About","Application version, diagnostics, privacy and licenses","",[this]{about();});
    }
    void searchEditor(string text={},bool remember=true){
        show("Search","Search connected servers and this console",remember,Route::Search);
        page.queryText=std::move(text);
        for(const auto& q:recentQueries)add(q,"Search again","",[this,q]{submitSearch(q,true);},{},nullptr,"Query");
        add("System keyboard","Enter text in your preferred language","",[this]{systemSearch();});
        if(!recentQueries.empty())add("Recent searches","Manage or clear saved searches","",[this]{historyMenu();});
        add("Connectors","Add a source to search","",[this]{connectors();});
    }
    void submitSearch(string query,bool split){
        if(query.find_first_not_of(" \t\r\n")==string::npos){page.hint="Enter a title to search.";return;}
        const int key=page.key;
        if(page.route==Route::SearchResults && !history.empty() && history.back().route==Route::Search)back();
        page.queryText=query;
        runSearch(std::move(query));
        if(page.route==Route::SearchResults && page.browse){
            page.key=key;page.queryText=page.browse->query;
            page.splitSearch=split;page.keyboard=false;
        }
    }
    void systemSearch(){
        prompt("Search servers, local libraries and recent items",[this](string q){
            submitSearch(std::move(q),false);
        });
    }
    bool sectionInput(uint32_t keys){
        if(page.route==Route::Setup && !overlay && !page.rows.empty()){
            int policy=int(page.rows.size())-1;
            if(page.pos==policy){
                if(keys&(PadButtons::Left|PadButtons::Up)){page.pos=page.listFocus;return true;}
            }else{
                if(keys&PadButtons::Right){page.listFocus=page.pos;page.pos=policy;return true;}
                if((keys&PadButtons::Down) && page.pos==policy-1)page.listFocus=page.pos;
            }
        }
        if(page.listStart>0 && !overlay){
            int n=int(page.rows.size()),split=page.listStart;
            bool horizontal=page.transferList || !page.downloadsDir.empty() || page.historyTab>=0;
            if(page.historyTab>=0 && page.pos==split && (keys&PadButtons::Up)){
                page.listFocus=0;page.pos=page.historyTab;return true;
            }
            if(page.pos>=split)page.listFocus=page.pos-split;
            if(horizontal && page.pos<split){
                if(keys&PadButtons::Left){if(page.pos>0)--page.pos;else openDrawer();return true;}
                if(keys&PadButtons::Right){page.pos=std::min(split-1,page.pos+1);return true;}
                if(keys&PadButtons::Down){if(n>split)page.pos=std::min(n-1,split+page.listFocus);return true;}
                if(keys&PadButtons::Up)return true;
            }else if(!horizontal && !page.trackQueue){
                // Two-column buttons on album, playlist and station pages.
                if(page.pos>=split && (keys&PadButtons::Left)){
                    page.pos=std::min(1,split-1);return true;
                }
                if(page.pos<split){
                    if(keys&PadButtons::Right){
                        if(!(page.pos%2) && page.pos+1<split)++page.pos;
                        else if(n>split)page.pos=std::min(n-1,split+page.listFocus);
                        return true;
                    }
                    if(keys&PadButtons::Left){
                        if(page.pos%2)--page.pos;else openDrawer();
                        return true;
                    }
                    if(keys&PadButtons::Up){if(page.pos>=2)page.pos-=2;return true;}
                    if(keys&PadButtons::Down){
                        if(page.pos+2<split)page.pos+=2;
                        else if(page.pos%2 && page.pos+1<split)++page.pos;
                        return true;
                    }
                }
            }else if(!horizontal){
                if(page.pos>=split && (keys&PadButtons::Left)){page.pos=0;return true;}
                if(page.pos<split && (keys&PadButtons::Right)){
                    if(n>split)page.pos=std::min(n-1,split+page.listFocus);
                    return true;
                }
            }
        }
        using namespace PadButtons;
        if(page.route==Route::Search || page.splitSearch){
            if(keys&Triangle){systemSearch();return true;}
            if(page.splitSearch && !page.keyboard){
                if(keys&(Left|Circle)){page.keyboard=true;return true;}
                if(keys&Options){browseMenu();return true;}
                if(keys&(L2|R2)){cycleKind(keys&L2?-1:1);return true;}
                if((keys&Right) && !page.rows.empty()){
                    page.splitSearch=false;syncGallery();return true;
                }
                const int last=std::max(0,int(page.rows.size())-1);
                if(keys&Up)page.pos=std::max(0,page.pos-1);
                if(keys&Down)page.pos=std::min(last,page.pos+1);
                if(keys&L1)page.pos=std::max(0,page.pos-6);
                if(keys&R1)page.pos=std::min(last,page.pos+6);
                if(keys&Cross){
                    if(!page.rows.empty()){auto fn=page.rows[page.pos].choose;fn();}
                    else if(page.browse->errors)submitSearch(page.browse->query,true);
                    else page.keyboard=true;
                }
                return true;
            }
            if(!page.keyboard){
                if(keys&(Left|Circle)){page.keyboard=true;return true;}
                if((keys&Options) && page.pos<int(recentQueries.size())){
                    removeRecentQuery(size_t(page.pos));searchEditor(page.queryText,false);
                    page.keyboard=false;return true;
                }
                return false;
            }
            if(keys&Circle)return false;
            auto& k=page.key;
            if(keys&Right){if(k%6==5)page.keyboard=false;else ++k;}
            if(keys&Left){if(k%6==0)openDrawer();else --k;}
            if((keys&Up) && k>=6)k-=6;
            if((keys&Down) && k<36)k+=6;
            if(keys&Options){submitSearch(page.queryText,true);return true;}
            if(keys&Cross){
                auto& q=page.queryText;
                if(k<36 && q.size()<260)q+=plztv::keyboardKeys[k];
                else if(k==36 && q.size()<260)q+=' ';
                else if(k==37 && !q.empty()){
                    size_t i=q.size()-1;
                    while(i && (static_cast<unsigned char>(q[i])&0xc0)==0x80)--i;
                    q.resize(i);
                }else if(k==38)q.clear();
                else if(k==39)systemSearch();
                else if(k==40)page.keyboard=false;
                else if(k==41)submitSearch(q,true);
            }
            return true;
        }
        if(page.route==Route::SearchResults && page.browse && (keys&Left) &&
           (!hasGallery() || page.pos%plztv::GridLayout(appearance.scale()).columns==0)){
            page.splitSearch=true;page.keyboard=true;page.queryText=page.browse->query;
            return true;
        }
        if(page.route==Route::Locale && !history.empty() && history.back().route==Route::Settings &&
           (page.pos==1 || page.pos==5) && (keys&(Left|Right))){
            int current=page.pos==1?appearance.textSize:int(appearance.clockFormat);
            if(current==0 && (keys&Left)){back();return true;}
            int next=std::clamp(current+((keys&Right)?1:-1),0,2);
            if(next!=current){
                if(page.pos==1)appearance.textSize=next;
                else appearance.clockFormat=plztv::ClockFormat(next);
                save();languageSettings(false,page.pos);
            }
            return true;
        }
        if(page.playbackPane && size_t(page.pos)<page.rows.size() && (keys&(Left|Right))){
            const auto& kind=page.rows[page.pos].kind;
            if(kind=="seek-forward" || kind=="seek-back"){
                auto updated=steps;
                int& value=kind=="seek-forward"?updated.forward:updated.backward;
                const auto& choices=PlaybackSteps::seconds;
                auto at=std::find(choices.begin(),choices.end(),value);
                if(at==choices.end())return true;
                if(keys&Left){
                    if(at==choices.begin()){back();return true;}
                    --at;
                }else if(++at==choices.end())return true;
                value=*at;
                if(setPlaybackSteps(updated))playbackSettings(false,page.pos);
                return true;
            }
        }
        if(page.settingsChild && (keys&Left)){back();return true;}
        if(!history.empty() && history.back().route==Route::Settings && (keys&Left) &&
           !page.gallery && !page.homeFeed && !page.details){back();return true;}
        if(page.route==Route::Settings || page.route==Route::Profiles ||
           page.route==Route::Libraries){
            if(keys&Left){openDrawer();return true;}
            if((keys&Right) && size_t(page.pos)<page.rows.size()){
                Action fn=page.rows[page.pos].choose;fn();return true;
            }
        }
        return false;
    }

    std::map<string,std::shared_ptr<plztv::Poster>> transferCovers;
    void queueArtwork(plztv::Panel& out){
        decltype(transferCovers) visibleCovers;
        bool launched=false;
        for(size_t i=0;i<out.rows.size() && i<out.albumArt.size();++i){
            const auto& row=page.rows[page.listStart+out.first+i];
            if(row.cover.empty())continue;
            auto& image=visibleCovers[row.cover];
            if(!image){
                auto previous=transferCovers.find(row.cover);
                if(previous!=transferCovers.end())image=previous->second;
                else if(!launched && *pendingPosters<2){
                    image=std::make_shared<plztv::Poster>();
                    launched=artwork(row.cover,image,pendingPosters,row.plexArt,{},12000000,96);
                }
            }
            out.albumArt[i]=image;
        }
        transferCovers.swap(visibleCovers);
    }
    bool panelView(plztv::Panel& out){
        if(!visible || busy || game.live() || pairing.provider || shelfPair.active() || sensitive || !privatePairCode.empty() ||
           page.details || page.homeFeed || hasGallery() || rail() || page.route==Route::Report ||
           (reading && !toolsOpen) || mosaic.active)return false;
        out={};
        out.title=page.title;out.hint=page.hint;
        if(page.profileGrid){
            std::time_t now=std::time(nullptr);std::tm local{};
            if(appearance.clock && localtime_r(&now,&local))out.clock=plztv::formatClock(local,appearance.clockFormat);
            out.title=i18n::text("Who’s watching?",appLanguage);
            auto& picker=out.picker;
            const auto& profiles=profileStore.profiles();
            for(size_t i=0;i<profiles.size() && i<page.rows.size();i++){
                const auto& profile=profiles[i];
                picker.tiles.push_back({profile.name,profile.id==profileStore.activeId()?i18n::text("Last used",appLanguage):"",
                    plztv::Picker::color(profile.id),!profile.pinHash.empty()});
            }
            if(page.profileAdd && picker.tiles.size()<page.rows.size())
                picker.tiles.push_back({page.rows[picker.tiles.size()].label,"",0,false,true});
            if(picker.tiles.empty())return false;
            for(size_t i=picker.tiles.size();i<page.rows.size();i++){
                auto& row=page.rows[i];out.actions.push_back({row.label,row.detail,row.badge,int(i)==page.pos});
            }
            picker.selected=page.pos;picker.pad=!entryPin.id.empty();
            picker.key=entryPin.key;picker.dots=entryPin.filled;picker.wrong=entryPin.wrong;
            if(picker.pad){
                const auto* target=profileStore.find(entryPin.id);
                if(target)out.query=i18n::text("Enter PIN",appLanguage)+" · "+target->name;
            }
            if(page.route==Route::StartupPicker)out.hint.clear();
            return true;
        }
        if(page.outputSheet){
            out.outputSheet=true;out.total=int(page.rows.size());
            int count=appearance.textScale()>1.f?9:12;
            out.first=std::clamp(page.pos-count/2,0,std::max(0,out.total-count));
            for(int i=out.first;i<std::min(out.total,out.first+count);++i){
                auto &r=page.rows[i];
                out.rows.push_back({r.label,r.detail,r.kind,i==page.pos});
            }
            if(!appearance.still && page.sheetOpened!=HomeClock::time_point{}){
                float t=std::clamp(std::chrono::duration<float>(HomeClock::now()-page.sheetOpened).count()*4,0.f,1.f);
                // NgKit.ease is Cubic(0.2, 0, 0, 1). Invert the x-coordinate.
                float low=0,high=1;
                for(int i=0;i<14;i++){
                    float k=(low+high)*.5f;
                    if(.6f*k*(1-k)*(1-k)+k*k*k<t)low=k;else high=k;
                }
                out.sheetProgress=t>=1?1:low*low*(3-2*low);
            }
            return true;
        }
        if(page.route==Route::Setup && page.rows.size()>1){
            out.setup=true;
            out.total=int(page.rows.size())-1;
            out.policy=page.pos==out.total;
            out.key=out.policy?page.listFocus:page.pos;
            out.query=page.rows.back().label;
            std::time_t now=std::time(nullptr);std::tm local{};
            if(appearance.clock && localtime_r(&now,&local))out.clock=plztv::formatClock(local,appearance.clockFormat);
            float available=728;
            for(int i=out.key;i>=0;i--){
                available-=page.rows[i].detail.empty()?67.2f:76.8f;
                if(available<0){out.first=i+1;break;}
            }
            for(int i=out.first;i<out.total;i++){
                const auto &row=page.rows[i];
                out.rows.push_back({row.label,row.detail,row.kind,i==page.pos});
            }
            const auto &kind=page.rows[out.key].kind;
            auto step=[&](string value){out.steps.push_back(i18n::text(value,appLanguage));};
            if(kind=="plex"){
                out.heading="With Plex, what happens next";
                step("Sign in with a code or your phone");
                step("Pick the server to watch from");
                step("Choose a library");
            }else if(kind=="address"){
                out.heading="With a server address, what happens next";
                step("Enter the HTTPS server address");
                step("Add an access token if the server asks");
                step("Choose a library");
            }else if(kind=="server"){
                out.heading="With Jellyfin or Emby, what happens next";
                step("Type the server address");
                step("Sign in with your name and password, or Quick Connect");
                step("Choose a library");
            }else if(kind=="files"){
                out.heading="With files, what happens next";
                step("Choose a folder, USB drive or remote library");
                step("Select a file to open");
            }
            out.heading=i18n::text(out.heading,appLanguage);
            return true;
        }
        if(page.listStart>0 && size_t(page.listStart)<=page.rows.size()){
            out.queue=page.transferList;out.downloads=out.queue || !page.downloadsDir.empty();
            out.total=int(page.rows.size())-page.listStart;
            out.historyTab=page.historyTab;out.historyTabs=page.historyTabs;
            out.historyCount=page.historyCount;
            out.actionGrid=!out.downloads && page.historyTab<0 && !page.trackQueue;
            out.subtitle=page.listSubtitle;out.duration=page.listDuration;
            if(!out.downloads && appearance.clock){
                std::time_t now=std::time(nullptr);std::tm local{};
                if(localtime_r(&now,&local))out.clock=plztv::formatClock(local,appearance.clockFormat);
            }
            int count=appearance.textScale()>1.f?6:page.historyTab>=0?9:out.downloads?(out.queue?8:11):12;
            // A guest-artist caption uses a taller row than a title alone.
            if(out.actionGrid && appearance.textScale()<=1.f && out.total>11)
                count=11;
            out.first=std::clamp(page.pos-page.listStart-count/2,0,std::max(0,out.total-count));
            if(page.historyImages)page.historyImages(out);
            out.albumYear=page.albumYear;out.albumFormat=page.albumFormat;
            if(page.collectionIds && music.bound && music.index<music.queue.size()){
                const auto& current=music.queue[music.index];
                for(int i=out.first;i<std::min(out.total,out.first+count) && size_t(i)<page.collectionIds->size();i++){
                    if(page.trackQueue && size_t(i)!=music.index)continue;
                    const auto& id=page.collectionIds->at(i);
                    if(id.first==current.scope && id.second==current.ref){out.playingTrack=i;break;}
                }
            }
            if(out.queue)out.title=i18n::text("Downloads",appLanguage);
            for(int i=0;i<page.listStart;i++){
                const auto& r=page.rows[i];
                out.actions.push_back({r.label,r.detail,r.badge,i==page.pos,-1,false,false,false,r.icon});
                if(i==page.pos)out.heading=r.detail;
            }
            for(int i=out.first;i<std::min(out.first+count,out.total);++i){
                const auto& r=page.rows[i+page.listStart];
                out.rows.push_back({r.label,r.detail,r.badge,i+page.listStart==page.pos});
                if(out.queue){
                    out.rows.back().failed=r.kind=="Failed";
                    out.rows.back().queued=r.kind=="Pending" || r.kind=="Rule";
                }
                if(out.queue && !i && downloads.active && downloads.waiting && downloader){
                    out.percent=downloader->transferPercent;
                    out.rows.back().description=out.percent<0?downloader->loading:"Saving to Downloads";
                    if(out.percent>=0)out.rows.back().badge=std::to_string(out.percent)+"%";
                }
            }
            if(out.queue){
                queueArtwork(out);
                out.actions.front().title=i18n::text("Queue",appLanguage);
                out.actions.front().badge=std::to_string(out.total);
                if(downloads.active)
                    out.queueNotice=i18n::text(downloads.paused?"Queue paused. Resume to continue.":"This console pauses downloads when it sleeps. Keep it awake while downloading.",appLanguage);
            }
            return true;
        }
        out.search=page.route==Route::Search || page.splitSearch;
        out.keyboard=page.keyboard;out.key=page.key;out.query=page.queryText;
        const Page* categories=page.route==Route::Settings?&page:
            page.editor && history.size()>=3 && history[history.size()-3].route==Route::Settings?&history[history.size()-3]:
            page.settingsChild && history.size()>=2?&history[history.size()-2]:
            (!history.empty() && history.back().route==Route::Settings?&history.back():nullptr);
        out.settings=categories==&page;
        if(categories && !out.search && size_t(categories->pos)<categories->rows.size()){
            out.title=categories->title;
            if(appearance.clock){
                std::time_t now=std::time(nullptr);std::tm local{};
                if(localtime_r(&now,&local))out.clock=plztv::formatClock(local,appearance.clockFormat);
            }
            for(size_t i=0;i<categories->rows.size();i++){
                const auto& r=categories->rows[i];
                string badge=r.badge;
                if(i==3)badge=i18n::text(videoPolicy.home?videoPolicy.limit(false).label:"Original quality",appLanguage);
                if(i==12)badge=languageName();
                if(i==13)badge.clear();
                if(i==11)badge=i18n::text(parentalEnabled?"On":"Off",appLanguage);
                if(i==6)badge=i18n::text(appearance.logos?"Logos on":"Logos off",appLanguage);
                out.sections.push_back({categoryTitle(r.label),r.detail,badge,int(i)==categories->pos});
            }
            out.heading=out.sections[categories->pos].title;
            out.example=page.subtitleSample;out.themeGrid=page.themeGrid;
            out.notificationsUnavailable=categories->pos==13 && !vaultReady();
            out.themeEditor=bool(page.editor);
            if(page.editor)out.colorSlot=i18n::text(plztv::themeLabels[page.editor->slot],appLanguage);
            if(page.settingsChild || page.editor)out.heading+="  ›  "+page.title;
            if(categories->pos==16){
                out.version="PPSA98637";
#ifdef EVO_PLAYER_VERSION
                out.version+=" · "+std::string(EVO_PLAYER_VERSION);
#endif
            }
            int count=appearance.textScale()>1.f?8:11;
            if(out.themeGrid)count=12;
            if(!out.version.empty())--count;
            if(out.settings){
                if(page.previewAt!=page.pos || page.previewGeneration!=generation){
                    page.preview=projectCategory(page.pos);
                    page.previewGeneration=generation;page.previewAt=page.pos;
                }
                out.total=int(page.preview.size());
                out.rows.assign(page.preview.begin(),page.preview.begin()+std::min(out.total,count));
                out.hint=out.sections[page.pos].description;
            }else{
                out.total=int(page.rows.size());
                out.first=std::clamp(page.pos-count/2,0,std::max(0,out.total-count));
                for(int i=out.first;i<std::min(out.first+count,out.total);++i){
                    const auto& r=page.rows[i];
                    out.rows.push_back({r.label,r.detail,r.badge,i==page.pos});
                    out.rows.back().stepper=r.kind=="theme-step" || r.kind=="seek-forward" || r.kind=="seek-back";
                }
            }
            for(auto& row:out.rows){
                if(categories->pos==4 && !page.settingsChild && !out.settings && !out.first && &row==&out.rows.front())
                    row.badge=orderLabel(subtitleOrder);
                if(categories->pos==10 || (categories->pos==15 && row.title!=i18n::text("Test my connection",appLanguage) && row.title!=i18n::text("Reset Pleazyng",appLanguage)) ||
                   (categories->pos==12 && row.title!=i18n::text("Reduce motion",appLanguage)) || categories->pos==14 ||
                   (categories->pos==1 && row.badge.empty() && row.title!=i18n::text("Household setup",appLanguage)))
                    row.description.clear();
                if(categories->pos==10){
                    for(size_t i=0;i<shelves.size();i++)
                        if(row.title==i18n::text(shelfName(Shelf(i)),appLanguage))
                            row.badge=i18n::text(shelves[i].token.empty()?"Not connected":"Connected",appLanguage);
                }
                if(categories->pos==6 && row.title==i18n::text("Screensaver",appLanguage))continue;
                if(!out.settings && page.rows[out.first+size_t(&row-out.rows.data())].settingChoice)continue;
                if(row.badge==i18n::text("On",appLanguage))row.toggle=1;
                if(row.badge==i18n::text("Off",appLanguage))row.toggle=0;
            }
            return true;
        }else if(out.search){
            out.heading=i18n::text("Recent searches",appLanguage);
            if(page.splitSearch){
                out.hint=page.browse->errors?"Some servers could not be reached. Options opens retry and filters.":
                    std::to_string(page.rows.size())+" results   ·   "+page.browse->summary;
                if(!page.keyboard)out.heading=catalogList?"Left   Edit      Right   List      Options   Filter":"Left   Edit      Right   Grid      Options   Filter";
            }
        }else if(size_t(page.pos)<page.rows.size()){
            out.heading=page.rows[page.pos].label;
        }
        out.total=int(page.rows.size());
        const int count=appearance.textScale()>1.f?6:8;
        out.first=std::clamp(page.pos-count/2,0,std::max(0,out.total-count));
        for(int i=out.first;i<std::min(out.total,out.first+count);++i){
            const auto& r=page.rows[i];
            out.rows.push_back({r.label,r.detail,r.badge,i==page.pos && !(out.search && out.keyboard)});
        }
        return true;
    }
