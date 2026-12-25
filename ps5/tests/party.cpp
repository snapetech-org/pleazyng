// SPDX-License-Identifier: GPL-3.0-or-later
// Included by the controller test with the actual player TLS implementation.
static void partyClient(std::string url){
    using namespace plz;
    assert(Party::code(" aBc–234 ")=="ABC234" && Party::code("0AZIOL").empty());
    assert(Party::region("ABC234")=="eu" && Party::region("PXY456")=="asia" && Party::region("222222")=="na");
    assert(!Party::validText("bad\nname",32) && !Party::validText("bad\u202ename",32));
    assert(!Party::envelope(std::string(100,'{')) && !Party::envelope("{}{}"));
    Party::Relay check;
    assert(!check.configure("http://relay") && !check.configure("https://a:p@relay") && !check.configure("https://relay/?key=x"));
    struct Player {
        struct Source {std::string provider="jellyfin",item_id="i:private";} source;
        bool active=false,paused=false;
        double position=0;
        int seeks=0;
        bool isActive(){return active;}
        bool isLiveSource(){return false;}
        bool isScrubbing(){return false;}
        bool isPaused(){return paused;}
        void setPaused(bool value){paused=value;}
        double getPositionSeconds(){return position;}
        double getDurationSeconds(){return 1800;}
        void seekTo(double target){position=target;seeks++;}
        Source& getSource(){return source;}
    } p;
    Hub h;h.home();
    evo_provider_item_t special{};
    std::strcpy(special.title,"(E03) Opening night");
    std::strcpy(special.plz_series,"City Limits");
    special.plz_season1=1;special.plz_episode1=4;special.duration_sec=1800;
    auto episode=h.toTitle(special,"plex","Library");
    auto data=Party::descriptor(*episode);
    assert(str(data.get(),"kind")=="episode" && str(data.get(),"title")=="Opening night" &&
           Party::number(data.get(),"season")==0 && Party::number(data.get(),"episode")==3 &&
           str(prop(data.get(),"series"),"title")=="City Limits");
    episode->series="https://private.example/";
    data=Party::descriptor(*episode);
    assert(str(data.get(),"kind")=="video" && !prop(data.get(),"series"));
    auto click=[&](std::string label){
        auto &rows=h.page.rows;
        auto it=std::find_if(rows.begin(),rows.end(),[&](auto &r){return r.label==label;});
        assert(it!=rows.end());h.page.pos=int(it-rows.begin());h.input(evo::PadButtons::Cross);
    };
    auto enter=[&](const char *value){assert(kb);kb(value,context);kb=nullptr;h.update();};
    auto &s=h.party;
    auto until=[&](auto condition){
        for(int i=0;i<1400 && !condition();++i){
            h.partyTick(&p,false);h.update();std::this_thread::sleep_for(std::chrono::milliseconds(6));
        }
        if(!condition())std::fprintf(stderr,"Room fixture timed out at rev %lld (%s)\n",(long long)s.room.rev,s.notice.c_str());
        assert(condition());
    };
    click("Libraries");click("Watch Together");click("Relay");click("Self-hosted relay");enter(url.c_str());
    click("Create room");enter("Host");
    until([&]{return s.state==Party::Online;});
    assert(s.room.host && s.room.code=="ABC234" && s.latency>=0);
    click("Lock room");until([&]{return s.room.locked;});
    auto title=std::make_shared<TitleItem>();
    title->provider="jellyfin";title->id="i:private";title->title="Movie";title->duration=1800;
    title->movie=true;title->year=2024;
    h.titleScreen(title);click("Share with room");
    until([&]{return s.selected && s.room.epoch==1;});
    assert(evo::ProviderHostScreen::promoted=="evo://jellyfin/i:private");
    p.active=true;
    until([&]{return s.bound && p.paused;});
    assert(h.partyInput(&p,-1));
    until([&]{return !p.paused;});
    assert(h.partyInput(&p,73.0));
    until([&]{return p.position>=73.0 && s.room.rev==5;});
    assert(p.seeks==1 && h.partyInput(&p,-1));
    until([&]{return p.paused && s.room.rev==6;});
    until([&]{return s.state==Party::Retry;});
    until([&]{return s.state==Party::Online && s.room.rev==7;});
    assert(s.bound && !s.room.host && !s.permitted() && h.partyInput(&p,400));
    p.source.item_id="i:unrelated";p.paused=false;
    h.partyTick(&p,false);assert(!p.paused && !s.bound && !h.partyInput(&p,-1));
    h.back();h.update();click("Leave room");s.socket.shutdown();assert(s.token.empty());
    click("Join room");enter("abc-234");enter("Guest");
    until([&]{return s.state==Party::Online;});
    assert(!s.selected && s.room.media=="Movie");
    assert(s.room.year==2024 && s.description()=="Movie (2024)");
    auto remake=std::make_shared<TitleItem>(*title);remake->year=1997;
    h.titleScreen(remake);click("Use this copy");
    assert(h.page.title=="Different title" && !s.selected);click("Cancel");h.back();
    h.titleScreen(title);click("Use this copy");
    p.source.item_id="i:private";p.position=0;
    until([&]{return s.bound && p.paused;});
    assert(s.room.rev==8 && p.position==73.0);
    h.save();auto library=readSmall("pleazyng-library.json",524288);
    assert(library.find("ABC234")==string::npos && library.find(s.token)==string::npos && library.find("localhost")==string::npos);
    h.back();h.update();click("Leave room");s.socket.shutdown();
    std::puts("Watch Together room, player, guest, resume and isolation passed");
}
