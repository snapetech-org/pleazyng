// SPDX-License-Identifier: GPL-3.0-or-later
#include "qrcodegen.h"
#include <iomanip>
#include "onboarding_frames.hpp"
// Input data for native draw comparisons. The profile, album and transfer
// examples mirror test/ng/{s3/set_goldens,b11/album,b6/downloads}_test.dart.
// Only the renderers under ps5/native decide positions, typography and colors.
static void panelFrame(const std::string& name,hui::gfx::DrawList& list,const hui::ui::Fonts& fonts,
                       hui::gfx::GlBatch& batch,uint32_t cover,uint32_t backdrop){
    auto image=[&](const std::string& path,plztv::Poster* poster=nullptr){
        // The host sends the deployed icons and original test art. Separate
        // them from the reference images, which only the comparator opens.
        char key[96]{};
        int w,h;
        assert(std::fread(key,1,sizeof(key),stdin)==sizeof(key));
        assert(path==key);
        assert(std::fread(&w,4,1,stdin)==1 && std::fread(&h,4,1,stdin)==1);
        assert(w>0 && h>0 && w<=1024 && h<=1024);
        std::vector<uint8_t> bytes(w*h*4);
        assert(std::fread(bytes.data(),1,bytes.size(),stdin)==bytes.size());
        if(poster){poster->width=w;poster->height=h;}
        return batch.create_texture(w,h,bytes.data());
    };
    plztv::Panel v;
    if(name.rfind("onb-",0)==0){
        onboardingFrame(name,list,fonts,image);
    }else if(name=="set-fit"){
        plztv::DisplayOptions options;
        options.inset={30,20,20,20}; // test/ng/s3/set_b9_test.dart
        overlay::drawScreenFit(list,fonts,options,0);
    }else if(name.rfind("set-",0)==0){
        v.themeGrid=name=="set-theme";v.themeEditor=name=="set-custom";
        if(v.themeEditor)v.colorSlot="Background";
        std::ifstream file(name);
        assert(file>>std::quoted(v.title)>>std::quoted(v.heading)>>std::quoted(v.hint)>>std::quoted(v.version)>>v.settings>>v.first>>v.total);
        assert(file>>v.notificationsUnavailable>>v.example.size>>v.example.color>>v.example.face>>v.example.background>>v.example.lift);
        for(auto rows:{&v.sections,&v.rows}){
            size_t count=0;
            assert(file>>count && count<=64);
            rows->resize(count);
            for(auto& row:*rows)
                assert(file>>std::quoted(row.title)>>std::quoted(row.description)>>std::quoted(row.badge)>>row.selected>>row.toggle>>row.stepper);
        }
        v.clock="9:02 PM";
        overlay::pleazyngSettings(list,fonts,v,{},image);
    }else if(name=="profiles"){
        v.title="Settings";v.settings=true;v.heading="Profiles and household";v.clock="9:02 PM";
        v.sections={{"Search",{},{}},{v.heading,{},{},true},{"Servers and connections",{},{}},
            {"Playback",{},"Automatic"},{"Audio and subtitles",{},{}},{"Home and sidebar",{},{}},
            {"Appearance",{},"Default"},{"Remote and buttons",{},{}},{"Live TV and DVR",{},{}},
            {"Downloads",{},{}},{"Services and accounts",{},{}},{"Parental controls",{},"Off"},
            {"Language",{},"en"},{"Notifications",{},{}},{"System",{},{}},{"Help and diagnostics",{},{}},
            {"About",{},"PS5"}};
        v.rows={{"Switch profile",{},{}},{"Add a profile",{},{}},
                {"Household setup","Manage local identities and PINs",{}}};
        overlay::pleazyngSettings(list,fonts,v,{},image);
    }else if(name=="album"){
        v.actionGrid=true;v.title="Life Is People";v.subtitle="Example Artist";v.duration="40 min";v.clock="8:41 PM";
        v.albumYear=2012;v.albumFormat="FLAC 44.1 kHz · 16 bit";v.playingTrack=6;
        v.actions={{"Play",{},{},true,-1,false,false,false,"@play"},
            {"Shuffle",{},{},false,-1,false,false,false,"@shuffle"},
            {"Download",{},{},false,-1,false,false,false,"@download"},
            {"More",{},{},false,-1,false,false,false,"@more"}};
        v.rows={{"There Is a Valley",{},"3:00"},{"Big Painter",{},"4:17"},{"The Never Ending Happening",{},"5:34"},
            {"This World",{},"3:51"},{"The Healing Day",{},"4:08"},{"City of Dreams",{},"5:25"},
            {"Be at Peace with Yourself",{},"3:42"},{"Empires","Guest Singer","4:59"},{"Cosmic Concerto",{},"5:16"}};
        v.total=int(v.rows.size());
        v.albumArt[0]=std::make_shared<plztv::Poster>();v.albumArt[0]->width=200;v.albumArt[0]->height=300;
        auto speaker=image("../icons/icon_speaker.png");
        std::array<uint32_t,4> actions={image("../icons/icon_ng_play.png"),image("../icons/icon_ng_shuffle.png"),
            image("../icons/icon_ng_download.png"),image("../icons/icon_ng_more.png")};
        overlay::pleazyngCollection(list,fonts,v,{},cover,backdrop,speaker,actions);
    }else{
        assert(name=="downloads");
        v.title="Downloads";v.downloads=v.queue=true;
        v.hint="18.4 GB on this TV · 212 GB free";v.percent=41;
        v.queueNotice="This console pauses downloads when it sleeps. Keep it awake while downloading.";
        v.actions={{"Queue",{},"4"},{"Stop remaining transfers",{},{}},{"Pause queue",{},{}},
                   {"Automatic downloads",{},{}},{"Unfinished downloads",{},{}}};
        v.rows={{"Avatar","4K · 58.1 GB","41%"},{"Ted Lasso · S2 E5 Rainbow","4K · 3.9 GB","Next"},
            {"Ted Lasso · S2 E6 The Signal","4K · 3.6 GB","Waiting"},{"Coraline","1080p · 9.2 GB","Failed"}};
        v.total=int(v.rows.size());
        v.rows[1].queued=v.rows[2].queued=true;v.rows[3].failed=true;
        const char* covers[]={"kit-coco-2017-poster.jpg","ted-s2e4.jpg","ted-s2e4.jpg","kit-coraline-2009-poster.jpg"};
        for(size_t i=0;i<v.rows.size();i++){
            v.albumArt[i]=std::make_shared<plztv::Poster>();
            v.albumTexture[i]=image(covers[i],v.albumArt[i].get());
        }
        overlay::pleazyngDownloads(list,fonts,v,{},0,0);
    }
}
