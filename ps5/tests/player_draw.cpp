// SPDX-License-Identifier: GPL-3.0-or-later
#include "draw_fixture.hpp"

int main(int argc,char** argv){
    assert(argc==3 || argc==4);
    using namespace plztv;
    using T=PlaybackTools;
    hui::gfx::Font normal,bold,heavy;
    load(normal,argv[1]);load(bold,argv[2]);
    overlay::Context ctx{};
    ctx.fonts.regular={&normal,1};ctx.fonts.semibold={&bold,2};
    ctx.fonts.display=ctx.fonts.semibold;
    if(argc==4){load(heavy,argv[3]);ctx.fonts.bold={&heavy,3};}
    else ctx.fonts.bold=ctx.fonts.semibold;
    {
        for(bool external:{false,true})for(int n:{21,45,117}){
            LinkView view;view.external=external;
            auto qr=std::make_shared<LinkView::Qr>();
            qr->size=n;qr->runs={{0,0,n},{n-1,n-1,1}};
            view.qr=qr;view.code=external?"music.amazon.co.uk":"123ABC";view.seconds=113;
            hui::gfx::DrawList link;
            overlay::drawLinkQr(link,ctx.fonts,view,hui::gfx::Color::rgb(0xb8c0cc));
            auto& tiles=link.instances();
            assert(tiles.size()>3);
            auto& box=tiles[0].rect;
            auto& last=tiles[2].rect;
            int unit=452/(n+8);
            assert(tiles[0].color_top[0]==1 && tiles[1].color_top[0]==0);
            assert(tiles[1].rect[0]-box[0]==4*unit && box[0]+box[2]-last[0]-last[2]==4*unit);
            for(auto& q:tiles)assert(q.rect[0]>=0 && q.rect[0]+q.rect[2]<=1920 &&
                                      q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
        }
        DisplayOptions d;
        d.inset={30,20,20,20};
        auto fit=d.fit();
        assert(std::abs(fit.scale-.95f)<.001f && std::abs(fit.x-57.6f)<.01f && std::abs(fit.y-27.f)<.01f);
        for(int side=0;side<=4;side++){
            hui::gfx::DrawList frame;
            overlay::drawScreenFit(frame,ctx.fonts,d,side,true);
            for(auto& q:frame.instances())if(q.params[3]==float(hui::gfx::Shape::glyph)){
                assert(q.rect[0]>=0 && q.rect[0]+q.rect[2]<=1920);
                assert(q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
            }
        }
        for(int theme=0;theme<10;theme++){
            d.theme=theme;
            hui::gfx::DrawList frame;
            {
                overlay::DisplayFrame transform(frame,&d,false,true);
                frame.rounded_rect({0,0,1920,1080},0,hui::gfx::Color::rgb(0x08090a));
                frame.image(8,{0,0,400,400},hui::gfx::kFullUv,hui::gfx::Color::rgb(0xffffff));
            }
            auto& bg=frame.instances().at(1);
            assert(std::abs(bg.rect[0]-fit.x)<.01f && std::abs(bg.rect[2]-1824.f)<.01f);
            assert((bg.color_top[0]>.9f)==(theme==1 || theme==8) && (bg.color_top[0]==0)==(theme==3));
            assert(frame.instances().at(2).color_top[0]==1);
            frame.rounded_rect({0,0,1920,1080},0,hui::gfx::Color::rgb(0));
            assert(frame.instances().back().rect[0]==0);
        }
    }
    for(int mode=0;mode<3;mode++){
        Appearance a;a.textSize=mode;a.strongFocus=mode!=0;
        scale=a.textScale();
        Guide grid;grid.stations.resize(16);grid.row=15;grid.col=0;
        grid.stations.back().name=std::string(200,'X');
        auto& show=grid.stations.back().shows.emplace_back();
        show.title=grid.stations.back().name;show.end=Guide::span;
        for(int control=-1;control<10;control++){
            grid.control=control;
            hui::gfx::DrawList layer;
            overlay::drawGuide(layer,ctx.fonts,grid,a,450);
            for(const auto& q:layer.instances())if(q.params[3]==float(hui::gfx::Shape::glyph)){
                assert(q.rect[0]>=0 && q.rect[0]+q.rect[2]<=1920);
                assert(q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
            }
        }
        for(int selected:{0,6,8,16}){
            Panel panel;panel.title="Who’s watching?";panel.clock="8:40 PM";
            for(int i=0;i<17;++i)panel.picker.tiles.push_back({std::string(100,'W'),"Last used",profileColors[i%8],i%2!=0,i==16});
            panel.picker.selected=selected;panel.picker.pad=selected==8;panel.picker.dots=2;panel.picker.key=6;
            panel.query=std::string(70,'W');
            for(int i=0;i<3;++i)panel.actions.push_back({std::string(130,'W'),"","",i==0});
            hui::gfx::DrawList layer;
            overlay::pleazyngPicker(layer,ctx.fonts,panel,a);
            LinkView link;link.password=true;link.quick=true;link.code="482913";link.server=panel.query;
            overlay::pleazyngQuickConnect(layer,ctx.fonts,link);
            link.servers.assign(18,{panel.query,panel.query,false});link.selected=selected;
            link.servers.back().action=true;
            for(bool loading:{false,true}){
                link.finding=loading;overlay::pleazyngPlexServers(layer,ctx.fonts,link,0,true);
            }
            for(const auto& q:layer.instances())if(q.params[3]==float(hui::gfx::Shape::glyph)){
                assert(q.rect[0]>=0 && q.rect[0]+q.rect[2]<=1920);
                assert(q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
            }
        }
        for(int bg=0;bg<4;bg++){
            Panel sample;sample.title="Settings";sample.heading="Subtitle style";
            sample.example={3,bg,bg,bg,2};
            sample.rows.assign(6,{"Subtitle size","","Extra large"});
            hui::gfx::DrawList draw;
            overlay::pleazyngSettings(draw,ctx.fonts,sample,a,[](const std::string&){return 0u;});
            for(const auto& q:draw.instances())if(q.params[3]==float(hui::gfx::Shape::glyph))
                assert(q.rect[0]>=0 && q.rect[0]+q.rect[2]<=1920 && q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
        }
        for(bool category:{true,false}){
            Panel pane;pane.title="Settings";pane.heading="Playback";pane.clock="11:59 PM";
            pane.settings=category;pane.total=80;pane.first=6;
            for(int i=0;i<17;i++)pane.sections.push_back({std::string(180,'W'),{},"Automatic",i==16});
            for(int i=0;i<(mode?8:11);i++)pane.rows.push_back({std::string(200,'W'),std::string(180,'W'),
                std::string(140,'W'),!category && i==1,i%3-1});
            pane.rows[2].stepper=true;
            hui::gfx::DrawList paneList;
            overlay::pleazyngSettings(paneList,ctx.fonts,pane,a,[](const std::string&){return 12u;});
            bool focus=false;
            for(const auto& q:paneList.instances()){
                if(q.params[3]==float(hui::gfx::Shape::glyph)){
                    assert(q.rect[0]>=settingsCategoryLeft && q.rect[0]+q.rect[2]<=1920-settingsRightInset+4);
                    assert(q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
                    if(q.rect[0]<settingsDivider)assert(q.rect[0]+q.rect[2]<=settingsDivider);
                }
                if(std::abs(q.rect[0]-(category?settingsCategoryLeft:settingsPaneLeft))<.1f &&
                   std::abs(q.rect[2]-(category?settingsCategoryWidth:1920-settingsRightInset-settingsPaneLeft))<.1f &&
                   (category?q.rect[1]>850:q.rect[1]>190 && q.rect[1]<240))focus=true;
            }
            assert(focus);
        }
        for(int view=0;view<4;view++){
            Panel panel;panel.title=std::string(140,'W');panel.hint=panel.title;
            panel.downloads=view<2;panel.queue=view==0;panel.actionGrid=view==2;
            panel.percent=41;panel.total=100;panel.clock="11:59 PM";panel.duration="10 min";
            panel.subtitle=panel.title;panel.playingTrack=2;
            panel.albumYear=2026;panel.albumFormat="FLAC 44.1 kHz · 16 bit";
            for(int i=0;i<(panel.downloads?4:7);++i)
                panel.actions.push_back({panel.title,{},panel.title,i==3});
            int count=mode?6:panel.queue?8:panel.downloads || panel.actionGrid?11:12;
            for(int i=0;i<count;i++)panel.rows.push_back({panel.title,panel.title,"3:49",false});
            if(panel.queue){panel.queueNotice=panel.title;panel.rows[1].queued=true;panel.rows[2].failed=true;}
            panel.albumArt[0]=std::make_shared<Poster>();
            panel.albumArt[0]->width=200;panel.albumArt[0]->height=300;panel.albumTexture[0]=78;
            hui::gfx::DrawList frame;
            if(panel.downloads)overlay::pleazyngDownloads(frame,ctx.fonts,panel,a,12,23);
            else overlay::pleazyngCollection(frame,ctx.fonts,panel,a,78,26,13);
            bool progress=false;
            for(const auto& q:frame.instances()){
                if(q.params[3]==float(hui::gfx::Shape::glyph)){
                    assert(q.rect[0]>=0 && q.rect[0]+q.rect[2]<=1920);
                    assert(q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
                }
                if(std::abs(q.rect[2]-224*.41f)<.1f && std::abs(q.rect[3]-6.4f)<.1f)progress=true;
            }
            assert(progress==panel.queue);
        }
        Panel v;v.title="History";v.historyTab=0;v.historyTabs=3;v.total=4096;
        v.clock="11:59 PM";v.historyCount="1500 songs";
        v.actions={{"On this TV",{},{}},{"Everywhere ("+std::string(150,'W')+")",{},{}},
                   {"Most played",{},{}},{"Play all again",{},{}},{"Clear",{},{}},{"More",{},{}}};
        for(int i=0;i<(mode?6:9);++i)
            v.rows.push_back({std::string(185,'W'),std::string(185,'W'),"1500 plays",i==0});
        hui::gfx::DrawList list;
        v.albumArt[0]=std::make_shared<Poster>();
        v.albumArt[0]->width=128;v.albumArt[0]->height=72;v.albumTexture[0]=17;
        overlay::pleazyngHistory(list,ctx.fonts,v,a);
        bool focus=false;
        for(auto& q:list.instances()){
            if(q.params[3]==float(hui::gfx::Shape::glyph)){
                assert(q.rect[0]>=contentLeft-3 && q.rect[0]+q.rect[2]<=1920-contentRightInset+8);
                assert(q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
            }
            if(std::abs(q.rect[0]-contentLeft)<.1f && std::abs(q.rect[1]-195.2f)<.1f &&
               std::abs(q.rect[2]-(1920-contentLeft-contentRightInset))<.1f)focus=true;
        }
        assert(focus);
        Panel output;output.title="Play on";output.hint="Choose where the music plays";
        output.rows={{"This TV","Playing here","tv-current",true},{"Kitchen","Android","speaker"},
            {"Office","Linux","speaker"},{"Cast to a device","","cast"},
            {"Advanced","Manual connection, allow playback on this device","advanced"}};
        while(output.rows.size()<(mode?9u:12u))output.rows.push_back({std::string(200,'W'),std::string(200,'W'),"speaker"});
        output.total=32;
        hui::gfx::DrawList sheet;
        overlay::pleazyngSpeakers(sheet,ctx.fonts,output,a);
        bool selected=false;
        for(auto& q:sheet.instances()){
            if(q.params[3]==float(hui::gfx::Shape::glyph)){
                assert(q.rect[0]>=1072 && q.rect[0]+q.rect[2]<=1920);
                assert(q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
            }
            if(std::abs(q.rect[0]-1094.4f)<.1f && std::abs(q.rect[1]-128.f)<.1f &&
               std::abs(q.rect[2]-803.2f)<.1f && std::abs(q.rect[3]-(mode?93.f:70.4f))<.1f)selected=true;
        }
        assert(selected);
    }
    scale=1;
    auto& t=playbackTools;
    t.opened=true;t.title=std::string(200,'W');
    t.value[T::AutoNext]="On";t.value[T::Sleep]="Active (1h 59m 59s)";
    t.value[T::Subtitle]="+100 ms";t.value[T::Speed]="Normal";
    t.hint=std::string(200,'W');
    t.preview="Une ligne très longue. "+std::string(440,'W');
    auto check=[&]{
        auto win=t.window(scale>1);
        assert(win.end>win.start && win.end<=win.total);
        auto lo=win.rows.begin()+win.start,hi=win.rows.begin()+win.end;
        assert(std::find(lo,hi,t.choice<0?t.selection:t.choice)!=hi);
        hui::gfx::DrawList list;
        overlay::plz_player_draw(list,ctx);
        const auto& all=list.instances();
        assert(all.size()>20);
        assert(all[0].rect[2]==1920 && all[0].rect[3]==1080);
        assert(std::abs(all[0].color_top[3]-sheetDimOpacity)<.001f);
        assert(all[1].rect[0]==1920-playerSheetWidth);
        int focus=0;
        for(auto& q:all){
            for(auto value:q.rect)assert(std::isfinite(value));
            if(q.params[3]==float(hui::gfx::Shape::glyph)){
                if(q.rect[0]<1920-playerSheetWidth || q.rect[0]+q.rect[2]>1920)
                    std::fprintf(stderr,"scale %.1f, row %d, choice %d glyph x %.1f y %.1f w %.1f\n",
                                 scale,t.selection,t.choice,q.rect[0],q.rect[1],q.rect[2]);
                assert(q.rect[0]>=1920-playerSheetWidth && q.rect[0]+q.rect[2]<=1920);
                assert(q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
            }
            if(std::abs(q.rect[2]-(playerSheetWidth-44.8f))<.1f && q.color_top[3]>.95f){
                ++focus;
                assert(q.rect[1]>=90 && q.rect[1]+q.rect[3]<953);
            }
        }
        assert(focus==1);
    };
    for(auto locale:{"en","fr","de"}){
        language=locale;
        for(float size:{1.f,1.2f,1.4f}){
            scale=size;t.choice=-1;
            t.showLyrics=true;t.lyrics=std::make_shared<Lyrics>();
            t.lyrics->parseText("[0:1]<0:1>A <0:2>B\n[0:3]"+std::string(300,'X'));
            t.lyrics->update(1.5);
            for(int i=0;i<2;i++){
                hui::gfx::DrawList sheet;
                overlay::plz_music_draw(sheet,ctx,0,0,0,t.title);
                assert(sheet.instances().size()>18);
                for(const auto& q:sheet.instances()){
                    assert(q.rect[0]>=0 && q.rect[0]+q.rect[2]<=1920);
                    assert(q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
                }
                t.lyrics->move(1);
            }
            t.lyrics.reset();
            auto& m=musicPanel;
            m.signal="FLAC 44.1 kHz";m.active=true;m.title=t.title;m.artist=t.title;m.album=t.title;
            m.total=15;m.index=2;m.first=3;m.selected=4;m.seconds=75;m.duration=235;m.clock="8:41 PM";
            m.rows.fill(t.title);m.details.fill(t.title);m.lengths.fill(210);
            m.artist="Example Artist";m.album="Example Album  ·  2012";
            m.details[0]="Example Artist  ·  Example Album";
            m.cast=true;

            for(auto focus:{MusicPanel::Controls,MusicPanel::Bar,MusicPanel::List,MusicPanel::Upcoming}){
                m.focus=focus;
                hui::gfx::DrawList sheet;
                auto artRow=m.thumbnails[1]=std::make_shared<MusicPanel::Thumbnail>();
                artRow->width=96;artRow->height=77;
                overlay::plz_music_draw(sheet,ctx,12,512,512,t.title,13,{0,17,0,0});
                bool art=false,bar=false,play=false;int thumbnails=0;
                for(const auto& q:sheet.instances()){
                    if(q.rect[0]==112 && q.rect[2]==560 && q.rect[3]==560)art=true;
                    if(q.rect[2]==48 && q.rect[3]==48 && std::abs(q.rect[0]-779.2f)<.01f)++thumbnails;
                    if(std::abs(q.rect[0]-899.2f)<.01f && std::abs(q.rect[2]-76.8f)<.01f)play=true;
                    if(q.rect[0]==760 && q.rect[2]==1056 && std::abs(q.rect[1]+q.rect[3]/2-435.2f)<.01f){
                        assert(std::abs(q.rect[3]-(focus==MusicPanel::Bar?8.f:4.8f))<.01f);
                        bar=true;
                    }
                    if(q.params[3]!=float(hui::gfx::Shape::glyph))continue;
                    assert(q.rect[0]>=0 && q.rect[0]+q.rect[2]<=1920);
                    assert(q.rect[1]>=0 && q.rect[1]+q.rect[3]<=1080);
                }
                assert(art && bar && play && thumbnails==2);
            }
            m.visualizer.open(0);
            for(int i=0;i<Visualizer::Count;i++){
                m.visualizer.scene=i;m.visualizer.menu=i%2;
                m.visualizer.tick(150*(i+1),0x80007000,false,false);
                hui::gfx::DrawList sheet;
                overlay::plz_music_draw(sheet,ctx,12,512,512,t.title);
                assert(sheet.instances().size()>40 && sheet.instances().size()<4500);
                for(const auto& q:sheet.instances())for(auto value:q.rect)assert(std::isfinite(value));
            }
            m={};
            for(int selected=0;selected<=12;selected++){
                Panel welcome;
                welcome.setup=true;welcome.total=12;welcome.policy=selected==12;
                welcome.first=std::max(0,selected-9);
                welcome.query="Privacy policy";welcome.hint=std::string(200,'W');
                welcome.heading="With Plex, what happens next";
                welcome.steps={"Sign in with a code or your phone",std::string(100,'W'),"Choose a library"};
                const char *types[]={"plex","address","server","server","files","music","radio","live","game","private","other","skip"};
                for(int i=welcome.first;i<12;i++){
                    bool caption=i<5 || i>=10;
                    welcome.rows.push_back({"Plex",caption?"Sign in with a code or your phone":"","",i==selected});
                    welcome.rows.back().badge=types[i];
                }
                hui::gfx::DrawList list;
                overlay::pleazyngWelcome(list,ctx.fonts,welcome,false);
                int focused=0,panels=0;
                for(const auto& q:list.instances()){
                    auto& r=q.rect;
                    if(q.params[3]==float(hui::gfx::Shape::glyph))
                        assert(r[0]>=0 && r[0]+r[2]<=1920 && r[1]>=0 && r[1]+r[3]<=1080);
                    if(std::abs(r[0]-870.4f)<.1f && std::abs(r[1]-297.6f)<.1f)++panels;
                    if(std::abs(r[2]-729.6f)<.1f && q.color_top[3]>.95f){
                        ++focused;assert(r[1]>=297 && r[1]+r[3]<1026);
                    }
                }
                assert(panels==1 && focused==!welcome.policy);
            }
            for(auto mode:{LinkView::Mode::Active,LinkView::Mode::Expired,LinkView::Mode::Failed}){
                LinkView link;
                link.plex=true;link.mode=mode;link.seconds=872;link.clock="8:31 PM";
                if(mode==LinkView::Mode::Active){
                    link.code="Q7MW";
                    auto qr=std::make_shared<LinkView::Qr>();
                    qr->size=45;qr->runs={{0,0,45},{44,44,1}};
                    link.qr=qr;
                }else link.notice="Check your network connection.";
                for(bool selected:{true,false}){
                    link.newCode=selected;
                    hui::gfx::DrawList list;
                    overlay::pleazyngPlexLink(list,ctx.fonts,link,0,true);
                    int pins=0,tiles=0,actions=0,modules=0;
                    for(auto& q:list.instances()){
                        auto& r=q.rect;
                        if(q.params[3]==float(hui::gfx::Shape::glyph)){
                            assert(r[0]>=0 && r[0]+r[2]<=1920 && r[1]>=0 && r[1]+r[3]<=1080);
                        }
                        if(std::abs(r[2]-121.6f)<.1f && std::abs(r[1]-364.8f)<.1f)++pins;
                        if(r[0]==864 && r[1]==256 && std::abs(r[2]-403.2f)<.1f)++tiles;
                        if(r[0]>=894 && r[1]>=286 && r[0]+r[2]<=1237 && r[1]+r[3]<=629)++modules;
                        if(std::abs(r[3]-54.4f)<.1f && q.color_top[3]>.95f){
                            ++actions;assert(std::abs(r[0]-(selected?81.6f:mode==LinkView::Mode::Failed?682.f:344.f))<.1f);
                        }
                    }
                    assert(pins==(mode==LinkView::Mode::Failed?0:4));
                    assert(tiles==(mode==LinkView::Mode::Failed?0:1));
                    if(link.qr)assert(modules==2);
                    assert(actions==1);
                }
            }
            for(bool available:{false,true}){
                t.showNext=t.showSpeed=t.showChapters=available;
                for(t.selection=0;t.selection<T::Count;++t.selection)if(t.visible(t.selection))check();
            }
            for(auto row:{T::Speed,T::Review}){
                t.selection=row;t.items=row==T::Speed?PLZ_SPEED_COUNT:int(SubtitleReview::Count);
                for(int i=0;i<t.items;++i)t.choices[i]="Choice "+std::to_string(i);
                for(t.choice=0;t.choice<t.items;++t.choice){t.chosen=(t.choice+1)%t.items;check();}
            }
        }
    }
}
