// SPDX-License-Identifier: GPL-3.0-or-later
// Included inside Hub. Local profile selection scopes the console's saved
// picks and watchlist; provider account switching remains in Connectors.
    // Catalog navigation shares a grant until a non-catalog destination
    // is selected. Settings and deletion always require separate approval.
    string catalogGrant;
    bool needsCatalogPin()const{
        const auto* p=profileStore.active();
        return (loaded && !profileStoreReady) || (p && !p->pinHash.empty() && catalogGrant!=p->id);
    }
    void activeProfileAction(Action action){
        if(loaded && !profileStoreReady){page.hint="Profile storage unavailable";return;}
        const auto* p=profileStore.active();
        if(!p || p->pinHash.empty()){action();return;}
        const string id=p->id;
        const auto version=generation;
        requireProfileAction(id,[this,id,version,action=std::move(action)]{
            if(generation==version && profileStore.activeId()==id)action();
        });
    }
    void catalogAction(Action action){
        if(!needsCatalogPin()){action();return;}
        activeProfileAction([this,action=std::move(action)]{
            catalogGrant=profileStore.activeId();action();
        });
    }
    bool askAtStart=false;
    void entryProfiles(){
        overlay=false;history.clear();catalogGrant.clear();
        show("Who is watching?","Choose a profile to open Pleazyng.",false,Route::StartupPicker);
        page.profileGrid=true;
        for(const auto& p:profileStore.profiles()){
            const bool active=p.id==profileStore.activeId();
            add(p.name,active?"Last used on this console":"",p.pinHash.empty()?"":"PIN",
                [this,id=p.id]{activateProfile(id);},{},nullptr,"Profile");
            if(active)page.pos=int(page.rows.size())-1;
        }
    }
    void finishEntry(const string& id){
        if(page.route!=Route::StartupPicker){switchProfile(id);return;}
        if(profileStore.activeId()!=id)switchProfile(id);
        if(profileStore.activeId()!=id){
            auto error=page.hint;entryProfiles();page.hint=error;return;
        }
        selectDestination(tabIndex(startup),true);
    }
    void profileMenu(bool remember=true){
        const auto* active=profileStore.active();
        show("Profiles",active?"Active profile: "+active->name+
             ". Saved picks, Watchlist, subtitle versions and server sign-ins stay with each local profile.":
             "Local profile storage could not be opened.",remember,Route::Profiles);
        if(!profileStoreReady){
            add("Profile storage unavailable","Saved profile data was preserved. Check console storage before retrying.","Error",[]{});
            add("Pleazyng account","Manage sign-in and lifetime access","",[this]{account();});
            return;
        }
        page.profileGrid=true;
        for(const auto& profile:profileStore.profiles()){
            const auto id=profile.id;
            const bool selected=id==profileStore.activeId();
            if(selected)page.pos=int(page.rows.size());
            string connections;
            for(const char* provider:{"plex","jellyfin","emby"})
                if(pleazyng_profile_credentials_has(id.c_str(),provider)>0){
                    if(!connections.empty())connections+=" · ";
                    connections+=provider;
                }
            const string detail=connections.empty()?"No saved media server connections":
                "Saved connections: "+connections;
            add(profile.name,selected?"Active on this console · "+detail:detail,
                selected?"Active":"Switch",[this,id]{activateProfile(id);},{},nullptr,"Profile");
        }
        if(profileStore.profiles().size()<ProfileStore::maxProfiles){
            page.profileAdd=true;
            add("Add profile","Create a local profile with its own saved picks and Watchlist","",
                [this]{addLocalProfile();});
        }
        add("Choose profile at startup","Profiles with a PIN always require it at startup.",askAtStart?"On":"Off",[this]{
            activeProfileAction([this]{
                askAtStart=!askAtStart;
                if(!save()){askAtStart=!askAtStart;page.hint="Unable to save the startup preference.";return;}
                page.rows[page.pos].badge=askAtStart?"On":"Off";
            });
        });
        add("Manage profiles","Rename profiles, set PINs or remove inactive profiles","",
            [this]{manageProfiles();});
        add("Pleazyng account","Manage sign-in and lifetime access","",[this]{account();});
    }

    void activateProfile(const string& id){
        const auto* profile=profileStore.find(id);
        if(!profile){page.hint="That profile is no longer available.";return;}
        if(id==profileStore.activeId() && page.route!=Route::StartupPicker){profileMenu(false);return;}
        if(profile->pinHash.empty()){finishEntry(id);return;}
        clearProfileEntry();
        entryPin.id=id;
        entryPin.version=generation;
    }
    struct EntryPin {
        string id;
        std::array<char,4> digits{};
        unsigned version=0;
        int key=0,filled=0;
        bool wrong=false;
    } entryPin;
    void clearProfileEntry(){
        OPENSSL_cleanse(entryPin.digits.data(),entryPin.digits.size());
        entryPin={};
    }
    bool pickerInput(uint32_t keys){
        using namespace evo::PadButtons;
        if(page.rows.empty() || busy || submit)return true;
        if(!entryPin.id.empty()){
            auto& pin=entryPin;
            const auto* target=profileStore.find(pin.id);
            if(keys&Circle || pin.version!=generation || !target){clearProfileEntry();return true;}
            // The last row has a centre zero and a right-hand delete key.
            int& key=pin.key;
            if((keys&Left) && key%3 && key!=10)--key;
            else if((keys&Right) && key%3<2)++key;
            else if((keys&Up) && key>=3)key-=3;
            else if((keys&Down) && key<9)key=key==6?10:key+3;
            else if((keys&Square) || ((keys&Cross) && key==11)){
                if(pin.filled)pin.digits[--pin.filled]=0;
                pin.wrong=false;
            }else if(keys&Cross){
                pin.wrong=false;
                pin.digits[pin.filled++]=key==10?'0':char('1'+key);
                if(pin.filled==4){
                    string digits(pin.digits.data(),4);
                    OPENSSL_cleanse(pin.digits.data(),4);pin.filled=0;
                    const bool accepted=parental::verifyPin(digits,target->pinHash);
                    OPENSSL_cleanse(digits.data(),digits.size());
                    if(accepted){
                        auto id=pin.id;
                        clearProfileEntry();
                        finishEntry(id);
                    }else{pin.wrong=true;pin.key=0;}
                }
            }
            return true;
        }
        const int count=int(page.rows.size()),size=std::min(count,int(profileStore.profiles().size())+int(page.profileAdd));
        int& pos=page.pos;
        constexpr int cols=plztv::Picker::columns;
        if(keys&Circle){if(page.route!=Route::StartupPicker)back();return true;}
        if(keys&Cross){Action fn=page.rows.at(pos).choose;fn();return true;}
        if(pos<size){
            if((keys&Left) && pos%cols)--pos;
            else if((keys&Right) && pos%cols<cols-1 && pos+1<size)++pos;
            else if((keys&Up) && pos>=cols)pos-=cols;
            else if(keys&Down){
                if((pos/cols+1)*cols<size)pos=std::min(size-1,pos+cols);
                else if(size<count)pos=size;
            }
        }else{
            if(keys&Up)pos=std::max(0,size-1);
            else if(keys&Left)pos=std::max(size,pos-1);
            else if(keys&Right)pos=std::min(count-1,pos+1);
        }
        return true;
    }

    bool persistActiveProfilePreferences(){
        if(!profileStoreReady)return true;
        auto preferences=portableSettings();
        auto* player=Application::getInstance().getSettingsService();
        const bool exported=player && player->exportPortableSettings(preferences.playerSettingsJson);
        if(exported)
            preferences.hasPlayerSettings=true;
        else if(const auto* current=profileStore.active();current && current->preferencesPresent){
            PortableSettings previous;
            if(parsePortableSettings(current->preferencesJson,previous) && previous.hasPlayerSettings){
                preferences.hasPlayerSettings=true;
                preferences.playerSettingsJson=previous.playerSettingsJson;
            }
        }else if(player){
            // Do not mark the active profile migrated until the player layer
            // can export its portable settings. Leaving it unmarked preserves
            // the legacy global player configuration for a later retry.
            return false;
        }
        return profileStore.setPreferences(profileStore.activeId(),preferences);
    }

    void applyNativeProfilePreferences(const PortableSettings& value){
        appLanguage=value.appLanguage;
        catalogList=value.catalogList;
        homeKeys=value.homeKeys;
        foldedTabs=std::set<string>(value.foldedTabs.begin(),value.foldedTabs.end());
        appearance.density=value.libraryDensity;appearance.display=value.display;
        appearance.textSize=value.textSize;
        appearance.solid=value.reduceTransparency;
        appearance.still=value.reduceMotion;
        appearance.strongFocus=value.strongFocus;
        appearance.clock=value.homeClock;
        appearance.clockFormat=static_cast<plztv::ClockFormat>(value.clockFormat);
        appearance.logos=value.titleLogos;
        appearance.quality=value.qualityBadges;
        appearance.counts=value.unwatchedCounts;
        appearance.badges=value.posterBadges;
        padControls=value.streaming;
        correction=value.correction;nightMode=value.nightMode;pleazyng_set_night(nightMode);
        videoPolicy=value.video;
        activeSteps=steps=value.steps;
        subtitleOrder=value.subtitleOrder;pleazyng_subtitle_order(subtitleOrder.c_str());
        pcQuality.mbps=padControls.mbps;
        pcQuality.height=value.directHeight;
        pcQuality.fps=value.directFps;
        pcQuality.hevc=value.directHevc;
        mosaic.keepPictures=value.keepPictures;
        autoFel=value.autoFel;
        pleazyng_fel_set(autoFel);
        tvChannelOrder=value.tvChannelOrder;
        groupByServer=value.groupByServer;
        rotateHome=value.rotateHome;
        startup=value.startup;
        homeOrder=value.homeOrder;
        hiddenBands=std::set<string>(value.hiddenBands.begin(),value.hiddenBands.end());
        dashboard.reset();
        refreshHome=true;
    }

    bool restoreActiveProfilePreferences(bool migrateLegacy){
        const auto* profile=profileStoreReady?profileStore.active():nullptr;
        if(!profile)return true;
        if(migrateLegacy && !profile->preferencesPresent)return persistActiveProfilePreferences();

        PortableSettings next;
        bool useDefaults=!profile->preferencesPresent ||
            !parsePortableSettings(profile->preferencesJson,next);
        if(useDefaults){
            next.homeOrder={"resume","nextup","recent","latest","saved","favorites","libraries","browse"};
            next.startup="discover";
        }
        if(!i18n::supportsLanguage(next.appLanguage.c_str()))next.appLanguage="en";
        auto* player=Application::getInstance().getSettingsService();
        string previousPlayer;
        bool previousPlayerAvailable=player && player->exportPortableSettings(previousPlayer);
        const PortableSettings previousNative=portableSettings();
        bool playerApplied=false;
        auto rollback=[&]{
            if(playerApplied && previousPlayerAvailable)player->importPortableSettings(previousPlayer);
            applyNativeProfilePreferences(previousNative);
        };
        if(player){
            if(next.hasPlayerSettings){
                if(!player->validatePortableSettings(next.playerSettingsJson) ||
                   !player->importPortableSettings(next.playerSettingsJson)){
                    if(previousPlayerAvailable)player->importPortableSettings(previousPlayer);
                    return false;
                }
                playerApplied=true;
            }else{
                if(!player->resetSettings()){
                    if(previousPlayerAvailable)player->importPortableSettings(previousPlayer);
                    return false;
                }
                playerApplied=true;
            }
        }else if(next.hasPlayerSettings){
            return false;
        }
        applyNativeProfilePreferences(next);
        if(useDefaults){
            if(!persistActiveProfilePreferences()){
                rollback();
                return false;
            }
        }
        return true;
    }

    void switchProfile(const string& id){
        const string previousId=profileStore.activeId();
        if(id==previousId){profileMenu(false);return;}
        const auto* requested=profileStore.find(id);
        if(!requested){page.hint="That profile is no longer available.";return;}
        if(!requested->discoveryPresent && !profileStore.setDiscovery(id,"Anything","Any",{})){
            page.hint="Could not initialize Find Next for that profile.";return;
        }
        const auto oldPicks=picks,oldWatchlist=watchlist;
        const auto oldDecisions=decisions;
        const auto oldSkips=skips;
        const auto oldRecentQueries=recentQueries;
        const string oldFamily=family,oldFamiliar=familiar,oldDeckKey=deckKey;
        const int oldDeckPos=deckPos;
        const bool oldDeckDirty=deckDirty;
        if(!save()){page.hint="Could not save the current profile before switching.";return;}
        const bool oldRecentQueriesDirty=recentQueriesDirty;
        flushOffline();offline={};
        if(!profileStore.setActive(id)){
            page.hint="Could not activate that profile.";return;
        }
        if(pleazyng_profile_credentials_set_active_profile(id.c_str())!=0){
            profileStore.setActive(previousId);
            pleazyng_profile_credentials_set_active_profile(previousId.c_str());
            page.hint="Could not activate that profile's server connections.";
            profileMenu(false);return;
        }
        spotifyToken.clear();stopCompanion();castEnd();castBrowser.close();castChoice={};castReturn=0;queueArt={};plztv::musicPanel={};
        evo_provider_mgr_rebind();
        cancelDownloads();
        readPersonalLibrary(nullptr);
        if(!restoreActiveProfilePreferences(false)){
            profileStore.setActive(previousId);
            pleazyng_profile_credentials_set_active_profile(previousId.c_str());
            evo_provider_mgr_rebind();
            readPersonalLibrary(nullptr);
            restoreActiveProfilePreferences(false);
            page.hint="Could not restore that profile's saved settings. The previous profile remains active.";
            profileMenu(false);return;
        }
        const auto* profile=profileStore.active();
        if(!profile){profileStore.setActive(previousId);
            pleazyng_profile_credentials_set_active_profile(previousId.c_str());
            evo_provider_mgr_rebind();
            readPersonalLibrary(nullptr);
            restoreActiveProfilePreferences(false);
            page.hint="That profile is no longer available.";return;}
        picks.clear();watchlist.clear();
        for(const auto& item:profile->picks)
            if(validPick(item.ref,item.title))picks.push_back({item.ref,item.title});
        for(const auto& item:profile->watchlist)
            if(validBookmark({item.ref,item.title}))watchlist.push_back({item.ref,item.title});
        recentQueries=profile->recentQueries;
        recentQueriesDirty=false;
        readDecisions(nullptr,false);
        deckKey.clear();deckPos=0;
        removedBookmark={};watchlistQuery.clear();watchlistSort=0;savedArt.clear();watchlistType=0;deckDirty=true;dashboard.reset();history.clear();
        if(!save()){
            profileStore.setActive(previousId);
            pleazyng_profile_credentials_set_active_profile(previousId.c_str());
            evo_provider_mgr_rebind();
            picks=oldPicks;watchlist=oldWatchlist;
            decisions=oldDecisions;skips=oldSkips;family=oldFamily;familiar=oldFamiliar;
            recentQueries=oldRecentQueries;
            recentQueriesDirty=oldRecentQueriesDirty;
            deckKey=oldDeckKey;deckPos=oldDeckPos;deckDirty=oldDeckDirty;
            readPersonalLibrary(nullptr);
            restoreActiveProfilePreferences(false);
            page.hint="Could not save the new active profile. The previous profile remains active.";
            profileMenu(false);return;
        }
        endProfileSession();
        // Rebuild the launcher, its active profile label and all translated actions.
        home();section=page.pos=tabIndex("profile");
        profileMenu();
    }

    void endProfileSession(){
        ++generation;busy=false;submit=nullptr;submitted.clear();
        parentalLockNow();catalogGrant.clear();cancelPairing();cancelDownloads();
        if(recorder.active())recorder.finish(false);
        party.leave();historyCovers.clear();transferCovers.clear();collectionKey.clear();collectionImage.reset();savedArt.clear();privateRelay={};music={};lastRemoval={};removalOwner.clear();removedBookmark={};
        remoteAuth.clear();remoteBase.clear();remotePages.clear();
        restoreServices();forgetRequests();clearAccount();
        abandonResolution();panes.clear();restorePending=false;
        collapsedServers.clear();editingLibraries.clear();savedGameQuery.clear();savedGameFilter=0;
        pcTarget.clear();pcShortcut={};localChoices.clear();
        history.clear();libraryLinks.clear();shelfLinks.clear();gallery={};dashboard.reset();
    }

    void addLocalProfile(){
        prompt("Profile name",[this](string name){
            std::string id;
            if(!profileStore.create(name,"",&id)){
                page.hint="Could not create that profile. Use a name up to 96 bytes and keep at most 16 profiles.";
                return;
            }
            profileMenu(false);
            page.hint="Profile created. Select it to make it active.";
        });
    }

    void manageProfiles(){
        show("Manage profiles","Profile PINs protect switching and profile changes.");
        for(const auto& profile:profileStore.profiles()){
            const auto id=profile.id;
            add(profile.name,profile.pinHash.empty()?"No profile PIN":"PIN protected",
                id==profileStore.activeId()?"Active":"Manage",[this,id]{profileActions(id);});
        }
        add("Back to profiles","Select the active local profile","",[this]{profileMenu(false);});
    }

    void profileActions(const string& id){
        const auto* profile=profileStore.find(id);
        if(!profile){page.hint="That profile is no longer available.";return;}
        const auto name=profile->name;
        const bool protectedProfile=!profile->pinHash.empty();
        show(name,profile->id==profileStore.activeId()?"Active local profile":"Manage this local profile");
        add("Rename","Change the profile name","",[this,id]{renameProfile(id);});
        add(protectedProfile?"Change profile PIN":"Set profile PIN","Use a four-digit PIN when switching profiles","",
            [this,id]{setProfilePin(id);});
        if(protectedProfile)add("Remove profile PIN","Allow profile switching without a PIN","",
            [this,id]{removeProfilePin(id);});
        if(id!=profileStore.activeId())add("Remove profile","Remove this profile, saved picks, Watchlist, subtitle versions and server sign-ins","",
            [this,id]{removeProfile(id);});
        else add("Remove profile","Switch to another profile before removing this one","Unavailable",[]{});
        add("Manage profiles","Return to the profile list","",[this]{manageProfiles();});
    }

    void requireProfileAction(const string& id,Action action){
        const auto* profile=profileStore.find(id);
        if(!profile){page.hint="That profile is no longer available.";return;}
        if(profile->pinHash.empty()){
            if(action)action();
            return;
        }
        const auto name=profile->name;
        const auto title="PIN for "+name;
        prompt(title.c_str(),[this,id,action=std::move(action)](string pin)mutable{
            const auto* current=profileStore.find(id);
            const bool accepted=current && parental::verifyPin(pin,current->pinHash);
            if(!pin.empty())OPENSSL_cleanse(pin.data(),pin.size());
            if(!accepted){page.hint="Incorrect PIN. Try again.";return;}
            if(action)action();
        },true);
    }

    void renameProfile(const string& id){
        requireProfileAction(id,[this,id]{
            const auto* profile=profileStore.find(id);
            if(!profile)return;
            const auto old=profile->name;
            const auto title="New name for "+old;
            prompt(title.c_str(),[this,id](string name){
                if(!profileStore.rename(id,name)){page.hint="Could not save that profile name.";return;}
                if(id==profileStore.activeId() && !save())page.hint="Profile name saved, but the library file could not be updated.";
                profileActions(id);
            });
        });
    }

    void setProfilePin(const string& id){
        requireProfileAction(id,[this,id]{
            prompt("New four-digit profile PIN",[this,id](string pin){
                const bool valid=pin.size()==4 && std::all_of(pin.begin(),pin.end(),[](unsigned char c){return c>='0'&&c<='9';});
                if(!valid){if(!pin.empty())OPENSSL_cleanse(pin.data(),pin.size());page.hint="Use four digits.";return;}
                prompt("Confirm profile PIN",[this,id,pin=std::move(pin)](string repeat)mutable{
                    if(pin!=repeat){if(!pin.empty())OPENSSL_cleanse(pin.data(),pin.size());
                        if(!repeat.empty())OPENSSL_cleanse(repeat.data(),repeat.size());page.hint="PINs did not match.";return;}
                    const auto hash=parental::hashPin(pin);
                    if(!pin.empty())OPENSSL_cleanse(pin.data(),pin.size());
                    if(!repeat.empty())OPENSSL_cleanse(repeat.data(),repeat.size());
                    if(hash.empty() || !profileStore.setPinHash(id,hash)){page.hint="Could not save the profile PIN.";return;}
                    catalogGrant.clear();profileActions(id);
                },true);
            },true);
        });
    }

    void removeProfilePin(const string& id){
        requireProfileAction(id,[this,id]{
            confirmed("Remove profile PIN","Anyone using this console can switch to this profile.",[this,id]{
                if(!profileStore.setPinHash(id,"")){page.hint="Could not remove the profile PIN.";return;}
                profileActions(id);
            });
        });
    }

    static string subtitleDirectory(const string& id){
        const auto owner=serviceScope(id);
        if(owner.empty())return {};
        string leaf="pleazyng-subtitles-"+owner;
        string path=evo_data_path(leaf.c_str());
        return path.substr(path.rfind('/')+1)==leaf?path:string{};
    }
    void removeProfile(const string& id){
        requireProfileAction(id,[this,id]{
            const auto* profile=profileStore.find(id);
            if(!profile || id==profileStore.activeId()){page.hint="Switch away from this profile before removing it.";return;}
            const auto name=profile->name;
            confirmed("Remove "+name,"Its saved games, picks, Watchlist, subtitle versions and server sign-ins will be deleted.",[this,id]{
                if(!profileStore.remove(id)){page.hint="Could not remove that profile.";return;}
                const bool gameError=std::remove(gameFile(id).c_str())!=0&&errno!=ENOENT;
                const auto eqFile="pleazyng-eq-"+id+".json";
                const bool subtitleError=!plztv::SubtitleStore{subtitleDirectory(id),{}}.purge();
                const bool eqError=std::remove(evo_data_path(eqFile.c_str()))!=0&&errno!=ENOENT;
                const int credentialsRemoved=pleazyng_profile_credentials_purge_profile(id.c_str());
                manageProfiles();
                if(subtitleError)page.hint="Profile removed, but some subtitle versions could not be cleared.";
                if(eqError)page.hint="Profile removed, but the equalizer could not be cleared.";
                if(gameError)page.hint="Profile removed, but the saved game list could not be cleared.";
                if(credentialsRemoved!=0)
                    page.hint="Profile removed, but encrypted server sign-ins could not be cleared from console storage.";
            });
        });
    }
