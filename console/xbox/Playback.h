// SPDX-License-Identifier: GPL-3.0-or-later
    ToggleSwitch neural;
    StorageFile local{nullptr};
    std::shared_ptr<embedded::Decoder> decoder;
    S lastPath;
    hstring report;
    bool nativeAttempt=false,modeAccepted=false;
    S lastSignal;
    bool nativeTrackReady() {
        try {
            auto item=engine.Source().as<MediaPlaybackItem>();
            auto tracks=item.VideoTracks();
            auto index=tracks.SelectedIndex();
            if(index<0 || uint32_t(index)>=tracks.Size())return false;
            auto selected=tracks.GetAt(index);
            auto type=lower(S(selected.GetEncodingProperties().Subtype()));
            if(type.size()==38&&type.front()==L'{'&&type.back()==L'}')type=type.substr(1,36);
            return decoder && nativeTrack(decoder->profile,type,selected.SupportInfo().DecoderStatus()==
                                              Windows::Media::Core::MediaDecoderStatus::FullySupported);
        }catch(...){return false;}
    }
    bool supportsNativeDisplay() {
        try {
            auto display=HdmiDisplayInformation::GetForCurrentView();
            if(display)for(auto const& mode:display.GetSupportedDisplayModes())
                if(!mode.StereoEnabled() && mode.IsDolbyVisionLowLatencySupported())return true;
        }catch(...){}
        return false;
    }
    void recoverNative() {
        if(!nativeAttempt||!decoder)return;
        if(modeAccepted) {
            auto at=position();
            if(at>0)current.ticks=at;
        }
        timer.Stop();nativeAttempt=modeAccepted=false;
        lastSignal=decoder->toneMap?L"Native Dolby Vision unavailable • mapping to SDR":L"Native Dolby Vision unavailable • retrying internal PQ mapping";
        try {start(embedded::Decoder::create(decoder));}
        catch(...) {recoverDecoder(false);}
    }
    fire_and_forget saveReport(bool timed=false,bool panes=false) {
        auto data=panes?gridReport:timed?timedReport:report;
        if(data.empty())co_return;
        S name=panes?L"last-grid.json":timed?L"last-soak.json":L"last-playback.json";
        auto id=generation;
        try {
            auto folder=ApplicationData::Current().LocalFolder();
            auto file=co_await folder.CreateFileAsync(name,CreationCollisionOption::ReplaceExisting);
            co_await FileIO::WriteTextAsync(file,data);
            if(id==generation)status.Text(L"Saved LocalState / "+name);
        }catch(...) {
            if(id==generation)status.Text(L"Could not save playback report.");
        }
    }
    void releaseDecoder(bool failed=false) {
        endTiming(failed);
        if(decoder) {
            decoder->input.stopped=true;
            if(nativeAttempt) {
                lastPath=modeAccepted?L"Last playback • OS Dolby Vision track and HDMI request accepted. Check the receiver.":
                                      L"Last Dolby Vision attempt ended before playback.";
                nativeAttempt=modeAccepted=false;
                report.clear();decoder.reset();return;
            }
            // While open is running the worker still owns the decoder fields.
            if (!playing) {decoder.reset();return;}
            const auto stats=decoder->pictures.snapshot();
            try {
                JsonObject data;
                data.Insert(L"platform",JsonValue::CreateStringValue(L"xbox"));
                data.Insert(L"session",JsonValue::CreateNumberValue(static_cast<double>(soak.session)));
                auto count=[&](const wchar_t *name,unsigned n){data.Insert(name,JsonValue::CreateNumberValue(n));};
                count(L"schema",1);count(L"width",decoder->width);count(L"height",decoder->height);
                count(L"profile",decoder->profile);count(L"error",failed?1u:0u);
                count(L"fel",stats.enhanced);count(L"rpuOnly",stats.mapped);
                count(L"midpoints",stats.generated);count(L"gpu",stats.onGpu);
                count(L"d3d11va",stats.decodedOnDevice);
                count(L"overBudget",stats.missed);count(L"peakUs",stats.maximumUs);
                auto frames=stats.delivered;
                count(L"sourceFrames",frames);
                count(L"toneMapped",decoder->toneMap?frames:0);
                report=data.Stringify();
            }catch(...) {report.clear();}
            lastPath=(decoder->toneMap?L"Last playback • SDR tone mapping   •   ":L"Last embedded playback   •   ")+std::to_wstring(stats.delivered)+
                L" source frames   •   "+std::to_wstring(stats.missed)+L" over budget   •   "+
                std::to_wstring(stats.maximumUs/1000)+L" ms peak\n"+
                std::to_wstring(stats.enhanced)+L" FEL   •   "+
                std::to_wstring(stats.mapped)+L" RPU only   •   "+
                std::to_wstring(stats.decodedOnDevice)+L" D3D11VA frames   •   "+
                std::to_wstring(stats.onGpu)+L" GPU conversions   •   "+
                std::to_wstring(stats.generated)+L" neural midpoints";
            decoder.reset();
        }
    }
    bool needsMapping{};
    void systemSource() {
        // A Profile 5 image has no independent HDR10 or SDR base.
        if((links.info.profile==5||needsMapping)&&!converted){
            if(links.fallback.empty()){stop(true);return;}
            converted=true;
        }
        if(local)start(Windows::Media::Core::MediaSource::CreateFromStorageFile(local));
        else start(Windows::Media::Core::MediaSource::CreateFromUri(Uri(converted?conversionUrl(links,links.playSessionId,encoderStop):links.original)));
    }
    fire_and_forget stream(bool accelerate=true,bool forceSdr=false) {
        releaseDecoder();
        auto id=++generation;
        bool automaticFel=automatic.IsOn();
        bool sdr=forceSdr||!probe().hdr;
        bool smooth=neural.IsOn();
        auto info=links.info;
        needsMapping=forceSdr||(sdr&&automaticFel&&(info.transfer==Transfer::pq||
            info.profile==7||(info.profile==8&&info.compatibility==1)));
        // Probe unclassified local files and direct URLs as well as server-tagged Profile 7.
        bool candidate=local||current.id.empty()||info.profile==5||info.profile==7||(info.profile==8&&info.compatibility==1)||(!info.profile&&info.hevc);
        if(!converted&&!info.audio&&current.type!=L"tvchannel"&&
           ((automaticFel&&candidate)||smooth)&&
           (local||lower(links.original).find(L".m3u8")==S::npos)) {
            auto d=std::make_shared<embedded::Decoder>();
            decoder=d;
            status.Text(L"Checking enhancement and motion support…");
            auto file=local;
            auto address=links.original;
            auto net=client;
            apartment_context ui;
            bool opened=false;
            try {
                co_await resume_background();
                if(file)d->input.file=file.OpenAsync(FileAccessMode::Read).get();
                else {d->input.client=net;d->input.url=address;}
                d->open(automaticFel,smooth,accelerate,false,sdr);
                opened=!info.profile||d->profile==info.profile;
            } catch (...) {}
            co_await ui;
            if(id!=generation){d->input.stopped=true;if(decoder==d)decoder.reset();co_return;}
            if(d->profile==5)links.info.profile=5;
            needsMapping=needsMapping||d->toneMap;
            if(opened&&(!needsMapping||d->toneMap))try {

                if(d->profile) {
                    links.info.profile=d->profile;links.info.transfer=Transfer::pq;
                    links.info.width=d->width;links.info.height=d->height;
                }
                // Preserve the original bitstream and RPU only for the
                // supported single-layer profiles validated by Decoder::open.
                // Hold the unopened frame queue for recovery. P7 stays on FEL.
                if(accelerate&&!forceSdr&&(d->profile==5||d->profile==8)&&supportsNativeDisplay()) {
                    try {
                        auto original=local?Windows::Media::Core::MediaSource::CreateFromStorageFile(local):
                            Windows::Media::Core::MediaSource::CreateFromUri(Uri(links.original));
                        nativeAttempt=true;modeAccepted=false;
                        start(original);co_return;
                    }catch(...){nativeAttempt=false;}
                }
                start(embedded::Decoder::create(d));co_return;
            }catch(...) {}
            decoder.reset();
        }
        try {systemSource();}catch(...){stop(true);}
    }
    void recoverDecoder(bool trySoftware=true) {
        auto ticks=position();
        if(ticks>0)current.ticks=ticks;
        bool retry=trySoftware&&decoder&&decoder->usedDevice;
        bool sdr=decoder&&decoder->toneMap;
        timer.Stop();releaseDecoder(true);
        if(retry) {
            status.Text(L"Retrying enhancement with software decode…");
            stream(false,sdr);return;
        }
        try {systemSource();}catch(...){stop(true);}
    }
