// SPDX-License-Identifier: GPL-3.0-or-later
// Included in evo::kit, where DrawList, fit(), and the artwork cache live.
extern "C" int pleazyng_drawer(int*,int*,const char**,const char**);
extern "C" bool pleazyng_list_active();
extern "C" int pleazyng_screen_fit(bool*);
extern "C" bool pleazyng_theme_access();
#include "display_draw.hpp"
extern "C" const plztv::Appearance *pleazyng_appearance();
static Palette pleazyngPalette(const Palette& base){
    Palette p=base;
    p.bg_top=p.bg_bottom=Color::rgb(plztv::canvas);
    p.accent=p.text=Color::rgb(plztv::platinum);
    p.accent_soft=p.accent_alt=Color::rgb(plztv::neutralAccent);
    p.text_muted=Color::rgb(plztv::textSecondary);
    p.text_faint=Color::rgb(plztv::textTertiary);
    p.surface=kWhite.with_alpha(.075f);p.surface_sel=kWhite.with_alpha(.13f);
    return p;
}

#include "plex_link_draw.hpp"
extern "C" bool pleazyng_link_view(plztv::LinkView*);
static bool pleazyngLink(DrawList &list,const Context &ctx){
    plztv::LinkView v;
    if(!pleazyng_link_view(&v))return false;
    if(v.selecting || v.plex || v.quick){
        if(v.selecting)pleazyngPlexServers(list,ctx.fonts,v,ctx.time,pleazyng_appearance()->still);
        else if(v.quick)pleazyngQuickConnect(list,ctx.fonts,v);
        else pleazyngPlexLink(list,ctx.fonts,v,ctx.time,pleazyng_appearance()->still);
        if(auto logo=ctx.textures.icon("../icons/icon_pleazyng_compact.png"))
            list.image(logo,{76.8f,43.2f,36.8f,36.8f},::hui::gfx::kFullUv,kWhite);
        return true;
    }
    const auto &f=ctx.fonts;
    const auto &p=ctx.palette;
    const auto accent=Color::rgb(plztv::neutralAccent);
    list.rounded_rect({0,0,1920,1080},0,p.bg_top);
    list.glow({540,-275,840,320},155,500,accent.with_alpha(.18f));
    ui::text(list,f.semibold,"PLEAZYNG",960,123,24,p.text_muted,Align::center);
    ui::text(list,f.display,"Connect "+v.service,960,248,68,kWhite,Align::center);
    ui::text(list,f.regular,fit(f.regular,v.instructions,31,1580),960,327,31,p.text_muted,Align::center);
    if(v.qr){
        const int scale=std::max(1,452/(v.qr->size+8));
        const float width=float(scale*(v.qr->size+8)),x=960-width/2,y=370;
        list.rounded_rect({x,y,width,width},9,kWhite);
        for(auto run:v.qr->runs)
            list.rounded_rect({x+(4+run.x)*scale,y+(4+run.y)*scale,float(run.length*scale),float(scale)},0,Color::rgb(0));
        ui::text(list,f.semibold,v.code,960,910,56,kWhite,Align::center);
        auto time=std::to_string(v.seconds/60)+":"+(v.seconds%60<10?"0":"")+std::to_string(v.seconds%60);
        ui::text(list,f.regular,"Time remaining   "+time+"      Circle   Cancel",960,991,28,p.text_muted,Align::center);
        return true;
    }
    if(v.companion){
        for(int line=0;line<2;++line){
            std::string text;
            for(int group=0;group<4;++group){
                if(group)text+="   ";
                text+=v.code.substr(line*16+group*4,4);
            }
            ui::text(list,f.semibold,text,960,507+line*128,83,kWhite,Align::center);
        }
        ui::text(list,f.regular,v.notice,960,782,28,p.text_muted,Align::center);
        return true;
    }
    if(v.code.empty()){
        ui::text(list,f.semibold,v.notice.empty()?"Contacting "+v.service+"…":v.notice,
                 960,574,36,kWhite,Align::center);
    }else{
        int n=int(v.code.size());
        if(n<=8){
            const float width=n>6?148.f:174.f,step=width+18;
            for(int i=0;i<n;i++){
                float x=960-(n*step-18)/2+i*step;
                Rect box{x,405,width,206};
                list.gradient_rect(box,24,kWhite.with_alpha(.14f),kWhite.with_alpha(.06f));
                list.bordered_rect(box,24,kWhite.with_alpha(0),1.5f,kWhite.with_alpha(.22f));
                ui::text(list,f.display,v.code.substr(i,1),box.cx(),551,115,kWhite,Align::center);
            }
        }else{
            float size=100;
            while(size>32 && f.semibold.font->measure(v.code,size)>1580)size-=2;
            ui::text(list,f.semibold,v.code,960,548,size,kWhite,Align::center);
        }
        std::string time=std::to_string(v.seconds/60)+":"+(v.seconds%60<10?"0":"")+std::to_string(v.seconds%60);
        ui::text(list,f.semibold,"Time remaining   "+time,960,697,26,kWhite,Align::center);
        auto status=v.notice.empty()?std::string("Waiting for approval"):v.notice;
        ui::text(list,f.regular,fit(f.regular,status,24,1500),960,762,24,p.text_muted,Align::center);
    }
    std::string controls="Triangle   New code";
    if(v.password)controls+="         Square   Use password";
    controls+="         Circle   Cancel";
    ui::text(list,f.semibold,controls,960,972,24,p.text_muted,Align::center);
    return true;
}

static void pleazyngRail(DrawList &list,const Context &ctx,bool hideRest=false){
    using namespace plztv;
    const char *entries[16],*icons[16];
    int current=0,selected=0;
    int n=pleazyng_drawer(&current,&selected,entries,icons);
    if(!n || (hideRest && current<0))return;
    bool open=current>=0;
    static float last=0,phase=0;
    float dt=std::clamp(ctx.time-last,0.f,.1f);last=ctx.time;
    phase=pleazyng_appearance()->still?(open?1.f:0.f):std::clamp(phase+(open?dt:-dt)/railToggle,0.f,1.f);
    float t=1-std::pow(1-phase,3.f);
    const float x=railSheetLeft*t,y=railSheetInset*t;
    const float w=railRestWidth+(railOpenWidth-railRestWidth)*t;
    const float radius=t*railSheetRadius;
    const auto& fonts=ctx.fonts;
    const auto light=Color::rgb(platinum);
    const auto ink=Color::rgb(canvas);
    if(t>0)list.rounded_rect({0,0,1920,1080},0,Color::rgb(0x050608,.58f*t));
    const Rect sheet{x,y,w,1080-2*y};
    if(pleazyng_appearance()->solid)list.rounded_rect(sheet,radius,ink);
    else list.gradient_rect_h(sheet,radius,ink.with_alpha(.90f+.06f*t),ink.with_alpha(.48f+.46f*t));
    list.bordered_rect(sheet,radius,ink.with_alpha(0),1.5f,light.with_alpha(glassBorder*t));
    const float cx=102.f;
    if(auto logo=ctx.textures.icon("../icons/icon_pleazyng_compact.png"))
        list.image(logo,{cx-railMarkSize/2,43,railMarkSize,railMarkSize},::hui::gfx::kFullUv,kWhite);
    if(t>.5f)ui::text(list,fonts.semibold,"Pleazyng",136,71,26,light.with_alpha(t*2-1));
    float pitch=std::min(railRowHeight+12.f,800.f/std::max(1,n-2));
    for(int i=0;i<n;i++){
        bool focused=open && i==current,active=i==selected;
        float cy=i<n-1?145.f+pitch*i:1004.f;
        if(focused||active){
            const float left=cx-railRowHeight*.5f;
            const float width=railRowHeight+(w+x-left-17.f-railRowHeight)*t;
            list.rounded_rect({left,cy-railRowHeight*.5f,width,railRowHeight},12,
                          focused?light:light.with_alpha(.14f));
        }
        Color tint=focused?ink:active?light:Color::rgb(textSecondary);
        if(auto icon=ctx.textures.icon(std::string("../icons/")+icons[i]+".png"))
            list.image(icon,{cx-railIconSize/2,cy-railIconSize/2,railIconSize,railIconSize},
                       ::hui::gfx::kFullUv,tint);
        if(t>.5f)ui::text(list,fonts.semibold,fit(fonts.semibold,entries[i],23,railOpenWidth-105),
                            137,cy+8,23,tint.with_alpha(t*2-1));
    }
}

static void pleazyngBackdrop(DrawList &list,const Context &ctx,uint32_t tex,int aw,int ah,Color glow,float opacity=1){
    const auto bg=Color::rgb(plztv::canvas,opacity);
    list.rounded_rect({0,0,1920,1080},0,bg);
    const float height=plztv::heroArtHeight+108;
    if(!tex || aw<=0 || ah<=0){
        list.glow({830,100,670,height-205},110,265,glow.with_alpha(.22f*opacity));
        if(auto logo=ctx.textures.icon("../icons/icon_pleazyng_compact.png"))
            list.image(logo,{1320,105,288,288},::hui::gfx::kFullUv,kWhite.with_alpha(opacity));
        return;
    }
    // Preserve the aspect ratio. Posters use a contained portrait crop.
    float width=aw<ah?height*aw/ah:std::min(1560.f,height*float(aw)/ah);
    const Rect box{(aw<ah?1680.f:1920.f)-width,0,width,height};
    float uvw=std::min(1.f,width*ah/(height*aw));
    list.image(tex,box,{(1-uvw)*.5f,0,uvw,1},kWhite.with_alpha(opacity));
    list.gradient_rect_h({box.x,0,box.w*.75f,height},0,bg,bg.with_alpha(0));
    list.gradient_rect({0,height*.51f,1920,height*.49f},0,bg.with_alpha(0),bg);
    list.gradient_rect({0,0,1920,138},0,bg.with_alpha(.55f*opacity),bg.with_alpha(0));
}

static void pleazyngWatchedCheck(DrawList &list,float x,float y,float opacity=1){
    // Draw with UI primitives so all font packs have the same check.
    const Color ink=Color::rgb(plztv::canvas);
    list.circle(x,y,18,ink.with_alpha(.58f*opacity));
    list.circle(x,y,16,kWhite.with_alpha(opacity));
    list.line(x-8,y,x-2,y+6,4,ink.with_alpha(opacity));
    list.line(x-2,y+6,x+9,y-6,4,ink.with_alpha(opacity));
}

// Use the TV app's half-height 2:3 poster and four primary actions.
// Horizontal navigation turns the deck. Vertical navigation changes action.
static void pleazyngDeck(DrawList &list,const Context &ctx,const plztv::Details &d){
    using namespace plztv;
    const auto &p=ctx.palette;
    const auto &f=ctx.fonts;
    constexpr float x=contentLeft,right=1920-contentRightInset;
    Color accent=Color::rgb(d.accent);
    auto tex=d.pixels.empty()?0:ctx.textures.pixels(d.pixels.data(),d.width,d.height,
        reinterpret_cast<std::uint64_t>(d.pixels.data()));
    pleazyngBackdrop(list,ctx,tex,d.width,d.height,accent);
    list.gradient_rect_h({0,0,1530,765},0,p.bg_top.with_alpha(.94f),p.bg_top.with_alpha(0));
    std::string label="Find your next";
    if(d.total)label+="    ·    "+std::to_string(d.index+1)+" of "+std::to_string(d.total);
    const bool checked=showWatchedCheck(pleazyng_appearance()->badges,d.watched,d.progress);
    if(checked)pleazyngWatchedCheck(list,x+18,78);
    ui::text(list,f.semibold,label,x+(checked?46:0),87,25,p.text_muted);
    auto poster=d.poster;
    if(poster && !poster->pixels.empty()){
        auto image=ctx.textures.pixels(poster->pixels.data(),poster->width,poster->height,
                                      reinterpret_cast<std::uint64_t>(poster->pixels.data()));
        if(image){
            Rect box{right-390,236,360,540};
            list.glow(box,20,60,Color::rgb(canvas,.7f));
            draw_art_fit(list,image,poster->width,poster->height,box,20,kWhite,p.surface_sel,p.surface);
        }
    }
    float size=heroTitleSize;
    while(size>44 && f.display.font->measure(d.title,size)>1090)size-=3;
    ui::text(list,f.display,fit(f.display,d.title,size,1090),x-3,277,size,kWhite);
    ui::text(list,f.semibold,fit(f.semibold,d.facts,24,1110),x,337,24,p.text_muted);
    for(int i=0;i<std::min(2,int(d.summary.size()));i++)
        ui::text(list,f.regular,fit(f.regular,d.summary[i],24,1020),x,402.f+34*i,24,kWhite);
    list.rounded_rect({x,488,5,32},2,accent);
    ui::text(list,f.semibold,fit(f.semibold,d.reason,23,1020),x+24,513,23,p.text_muted);
    if(d.progress>0){
        list.rounded_rect({x,556,468,6},3,kWhite.with_alpha(.16f));
        list.rounded_rect({x,556,std::max(6.f,468*d.progress),6},3,kWhite);
    }
    for(int i=0;i<int(d.actions.size());i++){
        bool focused=i==d.focus;
        Rect box{x+(i%4)*300,618.f+(i/4)*94,282,67};
        if(focused)list.glow(box,34,28,accent.with_alpha(.36f));
        list.rounded_rect(box,34,focused?kWhite:kWhite.with_alpha(i>=4?.075f:.12f));
        ui::text(list,f.semibold,fit(f.semibold,d.actions[i],23,258),box.cx(),box.cy()+8,
                 23,focused?p.bg_top:kWhite,Align::center);
    }
    ui::text(list,f.regular,fit(f.regular,d.status,23,1120),x,856,23,p.text_muted);
    std::string hint="Left / Right   Turn deck       Up / Down   Action       Cross   Select       Triangle   History       Circle   ";
    ui::text(list,f.regular,hint+(d.undo?"Undo skip":"Back"),x,1007,21,p.text_faint);
    pleazyngRail(list,ctx);
}

extern "C" const plztv::Details *pleazyng_details();
static bool pleazyngLogo(DrawList &list,const Context &ctx,const std::shared_ptr<plztv::Poster>& logo,
                         float x,float y,float height,float opacity){
    if(!pleazyng_appearance()->logos || !logo || logo->pixels.empty() || logo->width<1 || logo->height<1)return false;
    auto texture=ctx.textures.pixels(logo->pixels.data(),logo->width,logo->height,
        reinterpret_cast<std::uint64_t>(logo->pixels.data()));
    if(!texture)return false;
    float scale=std::min(950.f/logo->width,height/logo->height);
    list.image(texture,{x,y+(height-logo->height*scale)*.5f,scale*logo->width,scale*logo->height},
               ::hui::gfx::kFullUv,kWhite.with_alpha(opacity));
    return true;
}
static bool pleazyngTitle(DrawList &list,const Context &ctx){
    auto d=pleazyng_details();
    if(!d || d->actions.empty())return false;
    if(d->discovery){pleazyngDeck(list,ctx,*d);return true;}
    const auto &f=ctx.fonts;
    const auto &p=ctx.palette;
    const Color accent=Color::rgb(d->accent);
    const float x=plztv::contentLeft;
    auto tex=d->pixels.empty()?0:ctx.textures.pixels(d->pixels.data(),d->width,d->height,
        reinterpret_cast<std::uint64_t>(d->pixels.data()));
    pleazyngBackdrop(list,ctx,tex,d->width,d->height,accent);
    list.gradient_rect_h({0,0,1350,795},0,p.bg_top.with_alpha(.8f),p.bg_top.with_alpha(0));
    if(plztv::showWatchedCheck(pleazyng_appearance()->badges,d->watched,d->progress))
        pleazyngWatchedCheck(list,x+20,143);
    else list.rounded_rect({x,141,44,5},2.5f,accent);
    ui::text(list,f.semibold,fit(f.semibold,d->status,24,900),x+62,152,24,p.text_muted);
    float size=plztv::heroTitleSize;
    while(size>42 && f.display.font->measure(d->title,size)>1010)size-=3;
    if(!pleazyngLogo(list,ctx,d->logo,x,165,135,1))
        ui::text(list,f.display,fit(f.display,d->title,size,1010),x-3,274,size,kWhite);
    ui::text(list,f.semibold,fit(f.semibold,d->facts,25,1000),x,333,25,p.text_muted);
    for(int i=0;i<std::min(5,int(d->summary.size()));++i)
        ui::text(list,f.regular,fit(f.regular,d->summary[i],25,1010),x,406.f+38*i,25,kWhite.with_alpha(.9f));
    if(d->progress>0){
        list.rounded_rect({x,627,504,7},3.5f,kWhite.with_alpha(.17f));
        list.rounded_rect({x,627,std::max(7.f,504*d->progress),7},3.5f,accent);
        ui::text(list,f.semibold,std::to_string(int(d->progress*100))+"% watched",x+531,639,22,p.text_muted);
    }
    // Keep the selected action and its neighbours visible at both ends.
    int start=std::clamp(d->focus-2,0,std::max(0,int(d->actions.size())-5));
    for(int i=start;i<std::min(start+5,int(d->actions.size()));++i){
        bool focused=i==d->focus;
        Rect button{x+(i-start)*330,728,310,78};
        if(focused)list.glow(button,39,28,accent.with_alpha(.4f));
        list.rounded_rect(button,39,focused?kWhite:kWhite.with_alpha(.10f));
        ui::text(list,f.semibold,fit(f.semibold,d->actions[i],24,280),button.cx(),button.cy()+9,24,
                 focused?p.bg_top:kWhite,Align::center);
    }
    ui::text(list,f.regular,fit(f.regular,d->caption,23,1100),x,872,23,p.text_muted);
    ui::text(list,f.semibold,std::to_string(d->focus+1)+" / "+std::to_string(d->actions.size()),
             x+1540,872,22,p.text_faint);
    ui::text(list,f.regular,"Left / Right   Actions          Cross   Select          Circle   Back",
             x,997,21,p.text_faint);
    pleazyngRail(list,ctx);
    return true;
}

static void pleazyngCard(DrawList &list,const Context &ctx,const plztv::Poster &card,
                         float x,float y,float width,float height,bool focused,Color accent,
                         const plztv::GridLayout *grid=nullptr){
    using namespace plztv;
    const auto &p=ctx.palette;
    const auto &f=ctx.fonts;
    const float lift=card.focus.sample(focused,pleazyng_appearance()->still,CardFocus::Clock::now());
    const float dx=lift*focusGrowth(width),dy=lift*focusGrowth(height);
    Rect r{x-.5f*dx,y-.5f*dy,width+dx,height+dy};
    const float radius=width>height?landscapeRadius:posterRadius;
    if(lift>0)list.glow(r,radius,20,accent.with_alpha(.33f*lift));
    auto tex=card.pixels.empty()?0:ctx.textures.pixels(card.pixels.data(),card.width,card.height,
        reinterpret_cast<std::uint64_t>(card.pixels.data()));
    if(tex){
        draw_art_fit(list,tex,card.width,card.height,r,radius,
                     kWhite.with_alpha(restBrightness+lift*(1.f-restBrightness)),p.surface_sel,p.surface);
    }else{
        list.gradient_rect(r,radius,kWhite.with_alpha(.12f),kWhite.with_alpha(.055f));
        if(auto icon=ctx.textures.icon(std::string("../icons/")+(card.icon.empty()?"icon_list_video":card.icon)+".png"))
            list.image(icon,{r.cx()-25,r.cy()-57,50,50},::hui::gfx::kFullUv,p.text_muted);
        ui::text(list,f.semibold,fit(f.semibold,card.provider,21,width-22),r.cx(),r.cy()+40,
                 21,p.text_muted,Align::center);
    }
    const bool badges=pleazyng_appearance()->badges;
    const bool checked=showWatchedCheck(badges,card.watched,card.progress);
    if(checked)pleazyngWatchedCheck(list,r.x+28,r.y+28);
    const bool count=pleazyng_appearance()->counts && card.remaining>0 && !card.watched;
    if(count || (pleazyng_appearance()->quality && card.videoHeight>0)){
        const auto label=count?(card.remaining>999?"999+":std::to_string(card.remaining)):
            std::string(card.videoHeight>=4320?"8K":card.videoHeight>=2160?"4K":
                        card.videoHeight>=1080?"1080p":card.videoHeight>=720?"720p":"SD");
        const float w=f.semibold.font->measure(label,18)+22;
        list.rounded_rect({r.x+r.w-w-9,r.y+10,w,34},12,Color::rgb(canvas,.9f));
        ui::text(list,f.semibold,label,r.x+r.w-w-9+w/2,r.y+34,18,kWhite,Align::center);
    }
    if(badges && card.favorite){
        const char *flag=checked?"+":"Favorite";
        float w=f.semibold.font->measure(flag,18)+26;
        float left=r.x+(checked?52:10);
        list.rounded_rect({left,r.y+10,w,36},18,Color::rgb(canvas,.86f));
        ui::text(list,f.semibold,flag,left+13,r.y+34,18,kWhite);
    }
    if(card.progress>0){
        const float thickness=(4.f+lift)*1.6f;
        Rect bar{r.x,r.y+r.h-thickness,r.w,thickness};
        list.rounded_rect(bar,0,kWhite.with_alpha(.2f));
        bar.w*=std::min(1.f,card.progress);
        if(lift>0)list.glow(bar,0,12.8f,accent.with_alpha(.7f*lift));
        list.rounded_rect(bar,0,accent);
        if(lift<1)list.rounded_rect(bar,0,Color::rgb(platinum,.25f*(1.f-lift)));
    }
    if(focused){
        list.bordered_rect(r.inset(-1.6f*focusRingGap),radius+2,
                           kWhite.with_alpha(0),focusOutlineWidthPixels(pleazyng_appearance()->strongFocus),
                           kWhite.with_alpha(focusRingAlpha));
    }
    if(grid){
        const float baseline=grid->captionBaseline(y+height,lift);
        ui::text(list,f.semibold,fit(f.semibold,card.title,grid->titleSize,width),x,baseline,
                 grid->titleSize,focused?kWhite:Color::rgb(textBody));
        if(card.year)
            ui::text(list,f.regular,std::to_string(card.year),x,baseline+grid->titleLine,
                     grid->yearSize,Color::rgb(textQuiet));
    }else{
        ui::text(list,f.semibold,fit(f.semibold,card.title,22,width),x,y+height+36,22,focused?kWhite:p.text_muted);
    }
}

#include "guide_draw.hpp"
extern "C" const plztv::Guide *pleazyng_guide();
static bool pleazyngGuide(DrawList& list,const Context& ctx){
    using namespace plztv;
    auto g=pleazyng_guide();
    if(!g || size_t(g->row)>=g->stations.size())return false;
    drawGuide(list,ctx.fonts,*g,*pleazyng_appearance(),std::time(nullptr));
    return true;
}
extern "C" const plztv::Gallery *pleazyng_gallery();
static bool pleazyngGallery(DrawList &list,const Context &ctx){
    using namespace plztv;
    auto g=pleazyng_gallery();
    if(!g || g->cards.empty() || g->slot<0 || g->slot>=int(g->cards.size()))return false;
    const auto &f=ctx.fonts;
    const auto &p=ctx.palette;
    const auto &choice=*g->cards[g->slot];
    const Color accent=Color::rgb(choice.accent);
    constexpr float right=1920-contentRightInset;
    const auto& grid=g->grid;
    const int columns=grid.columns;
    const float width=grid.width,height=grid.height;
    list.rounded_rect({0,0,1920,1080},0,p.bg_top);
    list.glow({1020,-380,700,435},168,400,accent.with_alpha(.23f));
    const bool compactTabs=!g->tabs.empty() && grid.top<166;
    if(!compactTabs)ui::text(list,f.display,fit(f.display,g->title,49,1270),contentLeft-2,
                            g->tabs.empty()?grid.headerBaseline():66,49,kWhite);
    ui::text(list,f.semibold,std::to_string(g->focus+1)+" / "+std::to_string(g->total),
             right,grid.headerBaseline()-2,24,p.text_muted,Align::right);
    std::string caption=choice.title;
    if(!choice.subtitle.empty())caption+="     "+choice.subtitle;
    if(!choice.provider.empty())caption+="     "+choice.provider;
    if(!g->tabs.empty()){
        const float y=compactTabs?grid.headerBaseline()-36:89;
        float x=contentLeft;
        const float room=right-x-(compactTabs?170:0);
        float used=0;
        constexpr float gap=12.8f;
        for(const auto& name:g->tabs)used+=f.semibold.font->measure(name,tabLabelSize)+2*tabPadding+gap;
        const float scale=std::min(1.f,room/used);
        for(int i=0;i<int(g->tabs.size());++i){
            const auto& name=g->tabs[i];
            const bool focus=i==g->control,active=i==g->tab;
            const float width=(f.semibold.font->measure(name,tabLabelSize)+2*tabPadding)*scale;
            if(focus){
                Rect r{x,y,width,tabHeight};
                list.bordered_rect(r,tabFocusRadius,kWhite,focusOutlineWidthPixels(pleazyng_appearance()->strongFocus),
                                   kWhite.with_alpha(focusRingAlpha));
            }else if(active){
                list.rounded_rect({x+tabPadding*scale,y+tabHeight+tabLineGap,tabLineWidth,tabLineHeight},
                                  tabLineHeight/2,Color::rgb(platinum));
            }
            ui::text(list,f.semibold,name,x+.5f*width,y+tabHeight*.5f+tabLabelSize*.34f,tabLabelSize*scale,
                     focus?p.bg_top:active?kWhite:Color::rgb(textTertiary),Align::center);
            x+=width+gap*scale;
        }
        if(g->second>=0){
            if(g->second)ui::text(list,f.semibold,g->recentTitle,contentLeft,grid.top-24,25,kWhite);
            if(g->second<int(g->cards.size()))ui::text(list,f.semibold,g->ratedTitle,contentLeft,
                grid.top+(g->second?grid.pitch:0)-24,25,kWhite);
        }
    }else if(grid.top>=174)
        ui::text(list,f.regular,fit(f.regular,caption,23,right-contentLeft),contentLeft,144,23,p.text_muted);
    if(!g->letters.empty()){
        float y=177;
        for(int i=0;i<int(g->letters.size());i++,y+=26){
            bool focus=g->letter==i;
            if(focus)list.rounded_rect({1840,y-20,38,26},13,kWhite);
            ui::text(list,f.semibold,g->letters.substr(i,1),1859,y,18,focus?p.bg_top:p.text_muted,Align::center);
        }
    }
    for(int i=0;i<int(g->cards.size());i++){
        const auto &card=*g->cards[i];
        bool focused=g->letter<0 && g->control<0 && i==g->slot;
        const bool lower=g->second>0 && i>=g->second;
        float x=grid.x+(width+grid.gap)*(g->second<0?i%columns:lower?i-g->second:i);
        float y=grid.top+grid.pitch*(g->second<0?i/columns:lower?1:0);
        pleazyngCard(list,ctx,card,x,y,width,height,focused,accent,g->album?nullptr:&grid);
    }
    float left=contentLeft;
    if(!g->tabs.empty())
        ui::text(list,f.regular,fit(f.regular,(compactTabs?g->title+"   ·   ":"")+caption,22,right-left),left,951,22,p.text_muted);
    else if(g->kinds.size()>2)for(const auto &kind:g->kinds){
        std::string label=kind.empty()?"All types":kind;
        if(auto n=g->typeTotals.find(kind);n!=g->typeTotals.end())label+="  "+std::to_string(n->second);
        float w=f.semibold.font->measure(label,20)+32;
        if(left+w>right)break;
        bool selected=g->currentKind==kind;
        list.rounded_rect({left,904, w,44},22,selected?kWhite:p.surface_sel);
        ui::text(list,f.semibold,label,left+16,933,20,selected?p.bg_top:p.text_muted);
        left+=w+12;
    }
    const char *help="Cross  Open     Options  Filter & sort     L2 / R2  Type     L1 / R1  Page     Triangle  List     Touchpad  Search     Square  Menu";
    if(!g->letters.empty())help="Cross  Open     R3  A–Z     Options  Filter & sort     L2 / R2  Type     L1 / R1  Page     Triangle  List     Touchpad  Search     Square  Menu";
    if(!g->tabs.empty())help=g->control>=0?
        "Left / Right  Choose tab     Cross  Select     Down  Titles     Touchpad  Search this library     Circle  Sidebar":
        "Cross  Open     Up / Circle  Tabs     Options  Filter & sort     Triangle  List     Touchpad  Search this library";
    if(!g->help.empty())help=g->help.c_str();
    if(g->letter>=0)help="Up / Down   Choose letter          Cross   Jump to title          Circle   Cancel";
    if(g->album)help="Cross  Open     Options  Slideshow     L1 / R1  Page     Triangle  List     Circle  Back";
    ui::text(list,f.regular,fit(f.regular,help,21,right-contentLeft),contentLeft,1010,21,p.text_faint);
    if(g->hint.find("unavailable")!=std::string::npos)
        ui::text(list,f.semibold,fit(f.semibold,g->hint,20,660),right,976,20,p.text_muted,Align::right);
    pleazyngRail(list,ctx);
    return true;
}

extern "C" const plztv::HomeView *pleazyng_dashboard();
static bool pleazyngHome(DrawList &list,const Context &ctx){
    using namespace plztv;
    const auto* home=pleazyng_dashboard();
    if(!home)return false;
    if(auto art=home->saver;art && art->width>0 && art->height>0 && !art->pixels.empty()){
        auto texture=ctx.textures.pixels(art->pixels.data(),art->width,art->height);
        if(texture){
            float ratio=art->width*9.f/(art->height*16.f);
            float u=std::min(1.f,1.f/ratio),v=std::min(1.f,ratio);
            list.image(texture,{0,0,1920,1080},{(1-u)/2,(1-v)/2,u,v},Color::rgb(0xffffff));
            return true;
        }
    }
    if(home->rows.empty())return false;
    const auto &f=ctx.fonts;
    const auto &p=ctx.palette;
    constexpr float x=contentLeft,right=1920-contentRightInset;
    auto spotlight=[&](const Spotlight &item,float opacity){
        if(opacity<=0)return;
        auto *art=item.art.get();
        auto texture=art && !art->pixels.empty()?ctx.textures.pixels(art->pixels.data(),
            art->width,art->height,reinterpret_cast<std::uint64_t>(art->pixels.data())):0;
        auto accent=Color::rgb(art?art->accent:neutralAccent);
        pleazyngBackdrop(list,ctx,texture,art?art->width:0,art?art->height:0,accent,opacity);
        if(pleazyng_appearance()->solid)list.rounded_rect({0,0,1190,heroHeight+25},0,p.bg_top.with_alpha(opacity));
        else list.gradient_rect_h({0,0,1280,heroHeight+25},0,p.bg_top.with_alpha(.64f*opacity),p.bg_top.with_alpha(0));
        if(item.watched && pleazyng_appearance()->badges)pleazyngWatchedCheck(list,x+20,74,opacity);
        else list.rounded_rect({x,72,40,5},2.5f,accent.with_alpha(opacity));
        ui::text(list,f.semibold,fit(f.semibold,item.source,23,860),x+58,82,23,p.text_muted.with_alpha(opacity));
        float size=heroTitleSize;
        while(size>42 && f.display.font->measure(item.title,size)>982)size-=3;
        if(!pleazyngLogo(list,ctx,item.logo,x,92,100,opacity))
            ui::text(list,f.display,fit(f.display,item.title,size,982),x-3,173,size,kWhite.with_alpha(opacity));
        ui::text(list,f.semibold,fit(f.semibold,item.subtitle,23,970),x,222,23,p.text_muted.with_alpha(opacity));
        for(int i=0;i<std::min(2,int(item.summary.size()));i++)
            ui::text(list,f.regular,fit(f.regular,item.summary[i],24,930),x,270.f+34*i,24,kWhite.with_alpha(.92f*opacity));
    };
    const bool changing=home->fade<1 && !home->previous.title.empty();
    if(changing)spotlight(home->previous,1);
    spotlight(home->hero,changing?home->fade:1);
    bool open=home->onHero && !home->hiddenFocus;
    Rect btn{x,heroHeight-buttonHeight-8,156,buttonHeight};
    list.rounded_rect(btn,buttonHeight/2,open?kWhite:kWhite.with_alpha(.13f));
    ui::text(list,f.semibold,"Open",btn.cx(),btn.cy()+8,23,open?p.bg_top:kWhite,Align::center);
    ui::text(list,f.regular,fit(f.regular,home->shortcuts,21,990),x+188,btn.cy()+8,21,p.text_muted);
    if(!home->clock.empty()){
        list.rounded_rect({right-112,42,112,54},27,Color::rgb(canvas,.68f));
        ui::text(list,f.semibold,home->clock,right-56,78,25,kWhite,Align::center);
    }
    if(!home->notice.empty())ui::text(list,f.semibold,fit(f.semibold,home->notice,21,640),
                                      right-135,77,21,kWhite,Align::right);
    float y=heroHeight+79;
    for(const auto &row:home->rows){
        if(row.posters.empty())continue;
        float width=row.landscape?landscapeSizeWidth:posterSizeWidth;
        float height=row.landscape?landscapeSizeHeight:posterSizeHeight;
        ui::text(list,f.semibold,row.name,x,y-26,30,kWhite);
        ui::text(list,f.semibold,std::to_string(row.cursor+1)+" / "+std::to_string(row.count),
                 right,y-26,21,p.text_faint,Align::right);
        for(int i=0;i<int(row.posters.size());i++){
            const auto &c=*row.posters[i];
            bool focus=&row==&home->rows.front() && i+row.first==row.cursor && !home->onHero && !home->hiddenFocus;
            pleazyngCard(list,ctx,c,x+i*(width+cardGap),y,width,height,focus,Color::rgb(c.accent));
        }
        y+=height+114;
    }
    list.gradient_rect({0,1034,1920,46},0,p.bg_top.with_alpha(0),p.bg_top.with_alpha(.9f));
    pleazyngRail(list,ctx);
    return true;
}


// Draw native navigation inside the same stage as Home, gallery and details.
// Page owns the rows. Only the visible window is copied across the UI boundary.
#include "history_draw.hpp"
#include "settings_draw.hpp"
#include "collection_draw.hpp"
#include "downloads_draw.hpp"
#include "speakers_draw.hpp"
extern "C" bool pleazyng_panel_view(plztv::Panel*);
#include "welcome_draw.hpp"
#include "profile_draw.hpp"
static bool pleazyngPanel(DrawList &list,const Context &ctx){
    plztv::Panel v;
    if(!pleazyng_panel_view(&v))return false;
    if(!v.picker.tiles.empty()){
        pleazyngPicker(list,ctx.fonts,v,*pleazyng_appearance());return true;
    }
    if(!v.sections.empty()){
        pleazyngSettings(list,ctx.fonts,v,*pleazyng_appearance(),[&](const std::string& path){
            return ctx.textures.icon(path.c_str());
        });
        pleazyngRail(list,ctx,true);return true;
    }
    if(v.outputSheet){pleazyngSpeakers(list,ctx.fonts,v,*pleazyng_appearance());return true;}
    if(v.setup){
        pleazyngWelcome(list,ctx.fonts,v,pleazyng_appearance()->strongFocus);
        if(auto logo=ctx.textures.icon("../icons/icon_pleazyng_compact.png"))
            list.image(logo,{76.8f,100.8f,73.6f,73.6f},::hui::gfx::kFullUv,kWhite);
        return true;
    }
    const auto &f=ctx.fonts;
    const auto &p=ctx.palette;
    const auto &a=*pleazyng_appearance();
    const float x=plztv::contentLeft;
    const float left=670,split=x+left+56;
    const Color ink=Color::rgb(plztv::canvas),accent=Color::rgb(plztv::neutralAccent);
    list.rounded_rect({0,0,1920,1080},0,ink);
    if(!a.solid && v.historyTab<0)list.glow({x,-320,left,480},160,580,accent.with_alpha(.14f));
    auto tile=[&](Rect r,bool focus,bool selected=false,float radius=plztv::rowRadius){
        const auto fill=focus?kWhite:(selected?accent.with_alpha(.22f):p.surface);
        list.rounded_rect(r,radius,fill);
        if(focus && a.strongFocus)list.bordered_rect(r.inset(-5),radius+4,ink.with_alpha(0),4,accent);
    };
    auto label=[&](const std::string& value,float px,float py,float size,float width,Color color){
        ui::text(list,f.semibold,fit(f.semibold,value,size,width),px,py,size,color);
    };
    if(v.historyTab>=0 || v.queue){
        for(size_t i=0;i<v.albumArt.size();++i){
            auto& image=v.albumArt[i];
            if(image && !image->pixels.empty())
                v.albumTexture[i]=ctx.textures.pixels(image->pixels.data(),image->width,image->height);
        }
    }
    if(v.historyTab>=0){
        pleazyngHistory(list,f,v,a);
        pleazyngRail(list,ctx);return true;
    }
    if(!v.actions.empty()){
        if(v.downloads){
            pleazyngDownloads(list,f,v,a,ctx.textures.icon("../icons/icon_download.png"),
                              ctx.textures.icon("../icons/icon_folder.png"));
        }else{
            uint32_t cover=0,backdrop=0;
            if(auto image=v.albumArt.front();image && !image->pixels.empty()){
                static plztv::MusicPanel colors;
                cover=ctx.textures.pixels(image->pixels.data(),image->width,image->height,v.coverVersion);
                if(!a.solid){
                    colors.sample(image->pixels.data(),image->width,image->height,unsigned(v.coverVersion));
                    backdrop=ctx.textures.pixels(colors.backdrop.data(),colors.backdropWidth,colors.backdropHeight,v.coverVersion);
                }
            }
            const std::array<uint32_t,4> actionGlyphs={ctx.textures.icon("../icons/icon_ng_play.png"),
                ctx.textures.icon("../icons/icon_ng_shuffle.png"),ctx.textures.icon("../icons/icon_ng_download.png"),
                ctx.textures.icon("../icons/icon_ng_more.png")};
            pleazyngCollection(list,f,v,a,cover,backdrop,ctx.textures.icon("../icons/icon_speaker.png"),actionGlyphs);
        }
        pleazyngRail(list,ctx,true);return true;
    }
    label(v.title,x,106,50,1700,kWhite);
    label(v.hint,x,164,23,1690,p.text_muted);
    if(v.search){
        tile({x,221,left,86},false,true);
        auto q=v.query;
        if(q.size()>36){
            size_t begin=q.size()-36;
            while(begin<q.size() && (static_cast<unsigned char>(q[begin])&0xc0)==0x80)++begin;
            q="…"+q.substr(begin);
        }
        label(q+"|",x+20,274,30,left-40,kWhite);
        const std::string tail[]={"Space","Del","Clear","IME","List","Go"};
        for(int k=0;k<42;++k){
            float px=x+(left+10)/6*(k%6),py=337+82*(k/6);
            bool on=v.keyboard && v.key==k;
            Rect box{px,py,(left+10)/6-10,70};
            tile(box,on,false,plztv::keyRadius);
            const auto key=k<36?std::string(1,plztv::keyboardKeys[k]):tail[k-36];
            ui::text(list,f.semibold,key,box.cx(),py+44,k<36?26:18,on?ink:kWhite,Align::center);
        }
        label(v.keyboard?"Triangle   System keyboard     Options   Search":v.heading,x,974,20,left,p.text_muted);
    }else{
        label(v.heading,x,320,38,left,kWhite);
        if(!v.rows.empty())for(const auto& row:v.rows)if(row.selected){
            label(row.badge,x,383,23,left,accent);
            std::string rest=row.description;
            if(rest.size()>1024){
                size_t end=1024;
                while(end && (static_cast<unsigned char>(rest[end])&0xc0)==0x80)--end;
                rest.resize(end);
            }
            for(int n=0;n<8 && !rest.empty();++n){
                auto end=std::min<size_t>(rest.size(),180);
                while(end<rest.size() && end && (static_cast<unsigned char>(rest[end])&0xc0)==0x80)--end;
                while(end>0 && f.regular.font->measure(rest.substr(0,end),24)>left){
                    --end;
                    while(end && (static_cast<unsigned char>(rest[end])&0xc0)==0x80)--end;
                }
                if(!end)break;
                if(end<rest.size()){
                    auto space=rest.rfind(' ',end);
                    if(space!=std::string::npos && space>end/2)end=space;
                }
                ui::text(list,f.regular,rest.substr(0,end),x,452+45*n,24,p.text_muted);
                rest.erase(0,end);if(!rest.empty() && rest[0]==' ')rest.erase(0,1);
            }
        }
    }
    const float width=1842-split;
    {
        const float pitch=a.textSize?124:96;
        for(size_t i=0;i<v.rows.size();i++){
            const auto& r=v.rows[i];
            const float py=215+i*pitch;
            tile({split,py,width,pitch-9},r.selected,false,plztv::tallRowRadius);
            label(r.title,split+23,py+pitch*.39f,25,r.badge.empty()?width-46:width-269,r.selected?ink:kWhite);
            label(r.badge,split+width-223,py+pitch*.39f,18,197,r.selected?ink:accent);
            label(r.description,split+23,py+pitch*.74f,19,width-46,r.selected?ink:p.text_muted);
        }
        if(v.total)label(std::to_string(v.first+1)+"–"+std::to_string(v.first+v.rows.size())+" / "+std::to_string(v.total),
                          split,1026,20,290,p.text_muted);
        else label(v.hint,split,330,25,width,p.text_muted);
    }
    label("Cross   Select      Circle   Back      Square   Menu",split+308,1026,19,width-308,p.text_muted);
    pleazyngRail(list,ctx);
    return true;
}
