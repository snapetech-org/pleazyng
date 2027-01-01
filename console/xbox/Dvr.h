// SPDX-License-Identifier: GPL-3.0-or-later
// Jellyfin and Emby own the tuner, programme data, schedule and recordings.
// Include inside App. All time strings retain the server's timezone.
    static bool dvrPage(S const& id) {
        return id==L"@dvr"||id==L"@now"||id==L"@guide"||id==L"@sports"||
               id==L"@timers"||id==L"@series"||id==L"@recordings";
    }
    void tvMenu() {
        status.Text(L"TV guide and recordings");
        append(label(L"Your media server manages recordings, even when this app is closed.",18));
        button(L"On now",[this]{browse({L"@now",L"On now"});});
        button(L"Program guide",[this]{browse({L"@guide",L"Program guide"});});
        button(L"Sports",[this]{browse({L"@sports",L"Sports"});});
        button(L"Channels",[this]{browse({L"",L"Live TV",L"",0,true});});
        button(L"Recordings",[this]{browse({L"@recordings",L"Recordings"});});
        button(L"Scheduled recordings",[this]{browse({L"@timers",L"Scheduled recordings"});});
        button(L"Series recordings",[this]{browse({L"@series",L"Series recordings"});});
        tileControls();
    }
    void reloadTv() {
        if(!history.empty())browse(history.back(),false);
    }
    fire_and_forget changeTimer(S plan,S timerId,bool series,uint64_t expected) {
        if(expected!=generation||history.empty()||plex||token.empty())co_return;
        auto id=++generation;
        bool remove=plan.empty();
        try {
            if(remove&&!dvr::validId(timerId))throw hresult_invalid_argument();
            clear(L"Updating the server schedule…");
            S path=series?L"/LiveTv/SeriesTimers":L"/LiveTv/Timers";
            if(remove)path+=L"/"+encode(timerId);
            HttpRequestMessage message(remove?HttpMethod::Delete():HttpMethod::Post(),Uri(origin+path));
            message.Headers().Insert(L"X-Emby-Token",token);
            if(!remove)message.Content(HttpStringContent(plan,Windows::Storage::Streams::UnicodeEncoding::Utf8,L"application/json"));
            auto reply=co_await client.SendRequestAsync(message);
            if(id!=generation)co_return;
            reply.EnsureSuccessStatusCode();
            clear(remove?L"Server accepted cancellation.":L"Server accepted the recording request.");
            button(L"Return to updated schedule",[this,series]{
                history.back()=series?LibraryPage{L"@series",L"Series recordings"}:LibraryPage{L"@timers",L"Scheduled recordings"};
                reloadTv();
            }).Focus(FocusState::Programmatic);
            button(L"Back to list",[this]{reloadTv();});
        }catch(...){
            if(id!=generation)co_return;
            clear(L"Could not confirm the change. Refresh the schedule before retrying.");
            button(L"Refresh",[this]{reloadTv();}).Focus(FocusState::Programmatic);
        }
    }
    fire_and_forget confirmTimer(S title,S program,S channel,S timerId,bool series) {
        if(plex||history.empty()||token.empty())co_return;
        auto id=++generation;
        try {
            bool remove=!timerId.empty();
            clear(L"Checking schedule…");
            button(L"‹  Keep current schedule",[this]{reloadTv();}).Focus(FocusState::Programmatic);
            S body;
            if(!remove) {
                if(!dvr::validId(program)||!dvr::validId(channel))throw hresult_invalid_argument();
                auto plan=co_await request(L"/LiveTv/Timers/Defaults?ProgramId="+encode(program));
                if(id!=generation)co_return;
                if(!dvr::matches(plan,program,channel))throw hresult_invalid_argument();
                body=plan.Stringify();
                append(label(str(plan,L"StartDate")+L"   –   "+str(plan,L"EndDate"),18));
                append(label(L"The server will apply its DVR defaults, including padding and series rules.",18));
            } else if(!dvr::validId(timerId))throw hresult_invalid_argument();
            S action=remove?(series?L"Cancel series recording":L"Cancel recording"):(series?L"Record series":L"Record program");
            status.Text(action+L"   •   "+title+L"?");
            button(action,[this,body,timerId,series,id]{changeTimer(body,timerId,series,id);});
        }catch(...){if(id==generation)status.Text(L"Program unavailable or changed. Refresh the server guide.");}
    }
    void programInfo(JsonObject row) {
        ++generation;
        S title=str(row,L"Name"),channel=str(row,L"ChannelId"),program=str(row,L"Id");
        S station=str(row,L"ChannelName"),timerId=str(row,L"TimerId"),seriesId=str(row,L"SeriesTimerId");
        clear(title);
        button(L"‹  Back to guide",[this]{reloadTv();}).Focus(FocusState::Programmatic);
        append(label(station+L"   •   "+str(row,L"StartDate")+L"   –   "+str(row,L"EndDate"),18));
        if(dvr::validId(channel)) {
            Entry e{channel,station.empty()?title:station,L"tvchannel"};
            button(L"Watch channel now",[this,e]{open(e,false);});
            button(L"Add channel to multiview",[this,e]{open(e,true);});
            button(L"Start multiview",[this]{openGrid();});
            button(L"Channel schedule",[this,channel,station]{browse({L"@guide",station,channel});});
        }
        if(!timerId.empty()||dvr::validId(program))button(timerId.empty()?L"Record program":L"Cancel recording",
            [this,title,channel,program,timerId]{confirmTimer(title,program,channel,timerId,false);});
        if(!seriesId.empty()||flag(row,L"IsSeries")||!str(row,L"SeriesId").empty())
            button(seriesId.empty()?L"Record series":L"Cancel series recording",
                [this,title,channel,program,seriesId]{confirmTimer(title,program,channel,seriesId,true);});
        append(label(str(row,L"Overview"),19));
    }
    fire_and_forget tvList(LibraryPage p,uint64_t id) {
        try {
            bool series=p.id==L"@series",timers=series||p.id==L"@timers",recordings=p.id==L"@recordings";
            S path=series?L"/LiveTv/SeriesTimers":timers?L"/LiveTv/Timers":recordings?L"/LiveTv/Recordings":L"/LiveTv/Programs";
            if(!timers) {
                path+=L"?UserId="+encode(user)+L"&StartIndex="+std::to_wstring(p.offset)+L"&Limit="+std::to_wstring(limit);
                if(!recordings) {
                    path+=p.id==L"@now"?L"&IsAiring=true":L"&HasAired=false";
                    path+=L"&SortBy=StartDate&SortOrder=Ascending";
                    if(p.id==L"@sports")path+=L"&IsSports=true";
                    if(!p.query.empty())path+=L"&ChannelIds="+encode(p.query);
                }
            }
            auto result=co_await request(path);
            if(id!=generation)co_return;
            auto items=array(result,L"Items");
            status.Text(p.title);
            button(L"Refresh",[this]{reloadTv();});
            if(p.offset)button(L"Previous page",[this,p]()mutable{p.offset-=limit;history.back()=p;reloadTv();});
            unsigned first=timers?p.offset:0;
            if(first>=items.Size())append(label(L"No listings on this page."));
            for(unsigned n=first;n<items.Size()&&n-first<limit;++n) {
                auto row=items.GetObjectAt(n);
                S key=str(row,L"Id"),name=str(row,L"Name");
                if(name.empty()||!dvr::validId(key))continue;
                S labelText=name+L"   •   "+str(row,L"ChannelName")+L"   "+str(row,L"StartDate");
                if(timers) {
                    button(labelText+L"   "+str(row,L"Status"),[this,key,name,series]{confirmTimer(name,L"",L"",key,series);});
                } else if(recordings) {
                    Entry e{key,name,L"recording",mediaResume(row,row.GetNamedObject(L"UserData",nullptr))};
                    e.durationMs=mediaTime(row,L"RunTimeTicks")/10000;
                    button(labelText,[this,e]{open(e,picking);});
                } else {
                    if(!str(row,L"TimerId").empty())labelText+=L"   •   Scheduled";
                    button(labelText,[this,row]{programInfo(row);});
                }
            }
            auto total=integer(result,L"TotalRecordCount");
            if(p.offset<1000000 && (timers?items.Size()>first+limit:items.Size()&&(total>0?total>p.offset+items.Size():items.Size()==limit)))
                button(L"Next page",[this,p]()mutable{p.offset+=limit;history.back()=p;reloadTv();});
        }catch(...){if(id==generation)status.Text(L"Check live TV access, tuner configuration and recording permissions.");}
    }
