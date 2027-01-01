// SPDX-License-Identifier: GPL-3.0-or-later
// Inside App. Each pane owns its player, input and recovery state.
    struct Tile {
        S title;
        SourceLink src;
        HttpRequestMessage encoderStop{nullptr};
        StorageFile file{nullptr};
        bool live{},needsReshape{},softwareRetry{};
        PanePath path{PanePath::unavailable};
        std::shared_ptr<embedded::Decoder> opening,active;
        JsonObject counters{nullptr};
        int64_t resume{};
        MediaPlayer player{nullptr};
        MediaPlayerElement view{nullptr};
        Button button{nullptr};
    };
    std::vector<Tile> tiles;
    hstring gridReport;
    Grid grid{nullptr};
    bool picking{};
    int zoom{-1}, audible{-1};
    void addTile(S title, SourceLink src,bool live=false,StorageFile file=nullptr) {
        if(tiles.size()>=4){status.Text(L"Four panes selected. Open multiview or clear the selection.");return;}
        auto c=probe();c.automatic=automatic.IsOn();c.server=!src.fallback.empty();
        auto route=select(src.info,c);
        bool convert=route==Path::convert||(!file&&src.original.empty());
        if(route==Path::unavailable || (convert&&!c.server)||src.info.audio) {
            status.Text(L"Select a compatible video source.");return;
        }
        Tile t;t.title=title;t.src=src;t.live=live;t.file=file;
        tiles.push_back(std::move(t));
        status.Text(title+L" added   •   "+std::to_wstring(tiles.size())+L" of 4");

    }
    static bool tileFile(S const& ext) {
        return ext==L".mp4"||ext==L".mkv"||ext==L".mov"||ext==L".webm"||ext==L".m4v"||ext==L".ts";
    }
    void addFileTile(StorageFile file) {
        if(!tileFile(lower(S(file.FileType())))){status.Text(L"Select a video file for multiview.");return;}
        addTile(S(file.DisplayName()),{},false,file);
    }
    void tileControls() {
        button(picking?L"Selecting panes  •  Return to single playback":L"Multiview  •  Select titles for up to four panes",[this]{
            picking=!picking;
            if(history.empty())refreshHome();else browse(history.back(),false);
        });
        button(L"Start multiview",[this]{openGrid();});
        button(L"Undo last pane",[this]{
            if(!tiles.empty())tiles.pop_back();
            status.Text(std::to_wstring(tiles.size())+L" of 4 panes selected.");
        });
        button(L"Clear panes",[this]{tiles.clear();status.Text(L"Selection cleared.");});
    }
    void detachTile(Tile &t) {
        if(t.opening){t.opening->input.stopped=true;t.opening.reset();}
        if(t.active) {
            auto d=std::move(t.active);
            d->input.stopped=true;
            const auto stats=d->pictures.snapshot();
            try {
                JsonObject data;
                auto count=[&](const wchar_t *key,unsigned n){data.Insert(key,JsonValue::CreateNumberValue(n));};
                count(L"width",d->width);count(L"height",d->height);count(L"profile",d->profile);
                count(L"sourceFrames",stats.delivered);count(L"fel",stats.enhanced);
                count(L"rpuOnly",stats.mapped);count(L"midpoints",stats.generated);
                count(L"d3d11va",stats.decodedOnDevice);count(L"gpu",stats.onGpu);
                count(L"overBudget",stats.missed);count(L"peakUs",stats.maximumUs);
                t.counters=data;
            }catch(...) {}
        }
        try {if(t.view)t.view.SetMediaPlayer(nullptr);}catch(...) {}
        try {if(t.player)t.player.Close();}catch(...) {}
        t.player=nullptr;
        finishEncoder(t.encoderStop);
    }
    void closeGrid() {
        ++generation;
        bool failed=false;
        for(auto &t:tiles) {
            failed|=t.path==PanePath::unavailable;
            detachTile(t);
            t.view=nullptr;t.button=nullptr;
        }
        endTiming(failed);
        try {
            JsonArray panes;
            for(auto &t:tiles) {
                JsonObject row;
                auto route=t.path==PanePath::embedded?(t.counters?L"embedded":L"opening"):
                           t.path==PanePath::convert?L"server":t.path==PanePath::original?L"system":L"failed";
                row.Insert(L"softwareRetry",JsonValue::CreateBooleanValue(t.softwareRetry));
                row.Insert(L"route",JsonValue::CreateStringValue(route));
                if(t.counters)row.Insert(L"decoder",t.counters);
                panes.Append(row);
            }
            JsonObject data;
            data.Insert(L"schema",JsonValue::CreateNumberValue(1));
            data.Insert(L"platform",JsonValue::CreateStringValue(L"xbox"));
            data.Insert(L"session",JsonValue::CreateNumberValue(static_cast<double>(soak.session)));
            data.Insert(L"panes",panes);gridReport=data.Stringify();
        }catch(...){gridReport.clear();}
        if(grid) {
            uint32_t i;
            if(root.Children().IndexOf(grid,i))root.Children().RemoveAt(i);
        }
        grid=nullptr;zoom=audible=-1;picking=false;
        scroll.Visibility(Visibility::Visible);page.IsHitTestVisible(true);
        if(!channels.empty())listChannels(0);else if(history.empty())refreshHome();else browse(history.back(),false);
    }
    void layoutTiles(int index,bool expand) {
        if(!grid||index<0||size_t(index)>=tiles.size())return;
        audible=index;
        zoom=expand?(zoom==index?-1:index):-1;
        for(size_t i=0;i<tiles.size();++i) {
            auto &t=tiles[i];auto btn=t.button;
            bool big=int(i)==zoom;
            btn.Visibility(zoom<0||big?Visibility::Visible:Visibility::Collapsed);
            Grid::SetRow(btn,big?0:int(i/2));Grid::SetColumn(btn,big?0:int(i%2));
            Grid::SetColumnSpan(btn,big?2:1);Grid::SetRowSpan(btn,big||tiles.size()==2?2:1);
            if(t.player)t.player.IsMuted(int(i)!=index);
            btn.BorderBrush(Media::SolidColorBrush(int(i)==index?Windows::UI::Color{255,91,223,187}:Windows::UI::Color{255,20,26,34}));
        }
    }
    void retryTile(unsigned index,uint64_t id) {
        auto &t=tiles.at(index);
        try {
            if(t.player&&!t.live)t.resume=std::max(t.resume,t.player.PlaybackSession().Position().count());
        }catch(...) {}
        const auto stats=t.active?t.active->pictures.snapshot():PictureStats{};
        // An opening decoder is inspected only after the worker returns to
        // the UI thread. Never keep a failed hardware queue alive on retry.
        const bool onDevice=t.active?t.active->usedDevice:t.opening&&t.opening->usedDevice;
        bool retry=retryPaneDecoder(t.path,onDevice,t.softwareRetry,stats.missed);
        detachTile(t);
        if(retry) {
            t.softwareRetry=true;
            // Retain the measured interruption even if the replacement
            // decoder resumes before the next timer tick.
            PlzSample interrupted{};
            plz_observe(&soak,&interrupted);
            auto caps=probe();caps.automatic=automatic.IsOn();
            openTile(index,id,caps,neural.IsOn());return;
        }
        t.path=paneRecovery(t.path,t.needsReshape,!t.src.fallback.empty());
        startTile(index,id);
    }
    void startTile(unsigned index,uint64_t id) {
        auto &t=tiles.at(index);
        if(t.path==PanePath::unavailable) {
            try {t.button.Content(label(t.title+L"   •   Playback unavailable",18));}catch(...) {}
            return;
        }
        try {
            t.player=MediaPlayer();
            t.player.AutoPlay(false);
            t.player.IsMuted(int(index)!=audible);
            t.player.CommandManager().IsEnabled(false);
            auto dispatch=root.Dispatcher();
            t.player.MediaFailed([this,dispatch,index,id](MediaPlayer const& sender,auto const&){
                dispatch.RunAsync(CoreDispatcherPriority::Normal,[this,index,id,sender]{
                    if(id!=generation||!grid||index>=tiles.size()||tiles[index].player!=sender)return;
                    retryTile(index,id);
                });
            });
            if(t.path==PanePath::convert)t.player.MediaEnded([this,dispatch,index,id](MediaPlayer const& sender,auto const&){
                dispatch.RunAsync(CoreDispatcherPriority::Normal,[this,index,id,sender]{
                    if(id!=generation||!grid||index>=tiles.size()||tiles[index].player!=sender)return;
                    finishEncoder(tiles[index].encoderStop);
                });
            });
            if(t.resume>0)t.player.MediaOpened([pos=t.resume](MediaPlayer const& sender,auto const&){
                try {
                    auto session=sender.PlaybackSession();
                    if(session.CanSeek())session.Position(TimeSpan{pos});
                }catch(...) {}
            });
            t.view.SetMediaPlayer(t.player);
            auto source=t.active?embedded::Decoder::create(t.active):
                t.file?Windows::Media::Core::MediaSource::CreateFromStorageFile(t.file):
                Windows::Media::Core::MediaSource::CreateFromUri(
                    Uri(t.path==PanePath::convert?conversionUrl(t.src,newPlaySession(),t.encoderStop):t.src.original));
            t.player.Source(MediaPlaybackItem(source));
            t.player.Play();
        }catch(...){retryTile(index,id);}
    }
    fire_and_forget openTile(unsigned index,uint64_t id,Capabilities caps,bool smooth) {
        try {
            auto src=tiles[index].src;
            auto file=tiles[index].file;
            bool accelerate=!tiles[index].softwareRetry;
            caps.server=!src.fallback.empty();
            auto route=select(src.info,caps);
            bool reshape=tiles[index].needsReshape||route==Path::reshape||route==Path::toneMap;
            tiles[index].needsReshape=reshape;
            if(route==Path::unavailable||route==Path::convert||(!file&&src.original.empty())) {
                tiles[index].path=caps.server?PanePath::convert:PanePath::unavailable;
                startTile(index,id);co_return;
            }
            auto path=file?lower(S(file.Name())):lower(S(Uri(src.original).Path()));
            if(tiles[index].live||path.ends_with(L".m3u8")||path.ends_with(L".ts")||path.ends_with(L".mpd")) {
                tiles[index].path=reshape?paneRecovery(PanePath::embedded,true,caps.server):PanePath::original;
                startTile(index,id);co_return;
            }
            auto d=std::make_shared<embedded::Decoder>();
            tiles[index].path=PanePath::embedded;
            tiles[index].opening=d;
            auto net=client;
            apartment_context ui;
            bool ok=false;
            try {
                co_await resume_background();
                if(file)d->input.file=file.OpenAsync(FileAccessMode::Read).get();
                else {d->input.client=net;d->input.url=src.original;}
                d->open(caps.automatic,smooth,accelerate,true,!caps.hdr);
                ok=(route!=Path::toneMap||d->toneMap)&&(!src.info.profile||d->profile==src.info.profile)&&
                    (caps.uhd||(d->width<=1920&&d->height<=1080));
            }catch(...) {}
            co_await ui;
            if(id!=generation||!grid||index>=tiles.size()||tiles[index].opening!=d) {
                d->input.stopped=true;co_return;
            }
            auto &t=tiles[index];
            t.needsReshape=reshape||d->profile==5||d->toneMap;
            if(!ok){retryTile(index,id);co_return;}
            t.active=std::move(t.opening);
            startTile(index,id);
        }catch(...) {
            if(id==generation&&grid&&index<tiles.size())retryTile(index,id);
        }
    }
    void openGrid() {
        if(tiles.size()<2){status.Text(L"Select at least two videos or channels first.");return;}
        auto id=++generation;
        try {
            grid=Grid();
            grid.Background(Media::SolidColorBrush(Windows::UI::Color{255,8,10,14}));
            for(int n=0;n<2;n++) {grid.RowDefinitions().Append(RowDefinition());grid.ColumnDefinitions().Append(ColumnDefinition());}
            RowDefinition footer;footer.Height(GridLength{54,GridUnitType::Pixel});grid.RowDefinitions().Append(footer);
            auto hint=label(L"    D-pad  Select audio        A  Enlarge or restore        B  Close multiview",18);
            Grid::SetRow(hint,2);Grid::SetColumnSpan(hint,2);grid.Children().Append(hint);
            for(unsigned i=0;i<tiles.size();++i) {
                auto &t=tiles[i];t.button=Button();t.view=MediaPlayerElement();t.view.AutoPlay(false);
                t.view.AreTransportControlsEnabled(false);t.view.IsHitTestVisible(false);
                t.button.Padding({0,0,0,0});t.button.BorderThickness({3,3,3,3});
                t.button.HorizontalAlignment(HorizontalAlignment::Stretch);t.button.VerticalAlignment(VerticalAlignment::Stretch);
                t.button.HorizontalContentAlignment(HorizontalAlignment::Stretch);
                t.button.VerticalContentAlignment(VerticalAlignment::Stretch);
                t.button.Content(t.view);grid.Children().Append(t.button);
                t.button.Click([this,i,id](auto const&,auto const&){if(id==generation)layoutTiles(i,true);});
                t.button.GotFocus([this,i,id](auto const&,auto const&){if(id==generation&&audible!=int(i))layoutTiles(i,false);});
            }
            layoutTiles(0,false);
            scroll.Visibility(Visibility::Collapsed);page.IsHitTestVisible(false);
            root.Children().Append(grid);tiles.front().button.Focus(FocusState::Programmatic);
            auto caps=probe();caps.automatic=automatic.IsOn();
            beginTiming();
            for(unsigned i=0;i<tiles.size();++i) {
                tiles[i].softwareRetry=false;tiles[i].needsReshape=false;
                tiles[i].resume=0;tiles[i].counters=nullptr;tiles[i].path=PanePath::unavailable;
                openTile(i,id,caps,neural.IsOn());
            }
        } catch (...) {closeGrid();status.Text(L"Cannot allocate the video panes. Try fewer streams.");}
    }
