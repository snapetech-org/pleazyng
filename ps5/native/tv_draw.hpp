// SPDX-License-Identifier: GPL-3.0-or-later
// Included in evo::kit, where DrawList, fit(), and the artwork cache live.
extern "C" int pleazyng_drawer(int*,int*,const char**,const char**);
extern "C" bool pleazyng_list_active();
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

extern "C" bool pleazyng_link_view(plztv::LinkView*);
static bool pleazyngLink(DrawList &list,const Context &ctx){
    plztv::LinkView v;
    if(!pleazyng_link_view(&v))return false;
    const auto &f=ctx.fonts;
    const auto &p=ctx.palette;
    const auto accent=Color::rgb(plztv::neutralAccent);
    list.rounded_rect({0,0,1920,1080},0,p.bg_top);
    list.glow({540,-275,840,320},155,500,accent.with_alpha(.18f));
    ui::text(list,f.semibold,"PLEAZYNG",960,123,24,p.text_muted,Align::center);
    ui::text(list,f.display,"Connect "+v.service,960,248,68,kWhite,Align::center);
    ui::text(list,f.regular,fit(f.regular,v.instructions,31,1580),960,327,31,p.text_muted,Align::center);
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

static void pleazyngRail(DrawList &list,const Context &ctx){
    using namespace plztv;
    const char *entries[16],*icons[16];
    int current=0,selected=0;
    int n=pleazyng_drawer(&current,&selected,entries,icons);
    if(!n)return;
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
    if(auto logo=ctx.textures.icon("../icons/icon_logo.png"))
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
        if(auto logo=ctx.textures.icon("../icons/icon_logo.png"))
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
    ui::text(list,f.semibold,label,x,87,25,p.text_muted);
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
    list.rounded_rect({x,141,44,5},2.5f,accent);
    ui::text(list,f.semibold,fit(f.semibold,d->status,24,900),x+62,152,24,p.text_muted);
    float size=plztv::heroTitleSize;
    while(size>42 && f.display.font->measure(d->title,size)>1010)size-=3;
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
    if(lift>0)list.glow(r,landscapeRadius,20,accent.with_alpha(.33f*lift));
    auto tex=card.pixels.empty()?0:ctx.textures.pixels(card.pixels.data(),card.width,card.height,
        reinterpret_cast<std::uint64_t>(card.pixels.data()));
    if(tex){
        draw_art_fit(list,tex,card.width,card.height,r,landscapeRadius,
                     kWhite.with_alpha(restBrightness+lift*(1.f-restBrightness)),p.surface_sel,p.surface);
    }else{
        list.gradient_rect(r,landscapeRadius,kWhite.with_alpha(.12f),kWhite.with_alpha(.055f));
        if(auto icon=ctx.textures.icon(std::string("../icons/")+(card.icon.empty()?"icon_list_video":card.icon)+".png"))
            list.image(icon,{r.cx()-25,r.cy()-57,50,50},::hui::gfx::kFullUv,p.text_muted);
        ui::text(list,f.semibold,fit(f.semibold,card.provider,21,width-22),r.cx(),r.cy()+40,
                 21,p.text_muted,Align::center);
    }
    if(pleazyng_appearance()->badges && (card.favorite || card.watched)){
        const char *flag=card.watched?(card.favorite?"Watched   +":"Watched"):"Favorite";
        float w=f.semibold.font->measure(flag,18)+26;
        list.rounded_rect({r.x+10,r.y+10,w,36},18,Color::rgb(canvas,.86f));
        ui::text(list,f.semibold,flag,r.x+23,r.y+34,18,kWhite);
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
    if(focused)list.bordered_rect(r.inset(-1.6f*focusRingGap),landscapeRadius+2,
                   kWhite.with_alpha(0),1.6f*focusRingWidth,kWhite.with_alpha(focusRingAlpha));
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

extern "C" const plztv::Gallery *pleazyng_gallery();
static bool pleazyngGallery(DrawList &list,const Context &ctx){
    using namespace plztv;
    auto g=pleazyng_gallery();
    if(!g || g->cards.empty() || g->focus<g->first || g->focus>=g->first+int(g->cards.size()))return false;
    const auto &f=ctx.fonts;
    const auto &p=ctx.palette;
    const auto &choice=*g->cards[g->focus-g->first];
    const Color accent=Color::rgb(choice.accent);
    constexpr float right=1920-contentRightInset;
    const auto& grid=g->grid;
    const int columns=grid.columns;
    const float width=grid.width,height=grid.height;
    list.rounded_rect({0,0,1920,1080},0,p.bg_top);
    list.glow({1020,-380,700,435},168,400,accent.with_alpha(.23f));
    ui::text(list,f.display,fit(f.display,g->title,49,1270),contentLeft-2,grid.headerBaseline(),49,kWhite);
    ui::text(list,f.semibold,std::to_string(g->focus+1)+" / "+std::to_string(g->total),
             right,grid.headerBaseline()-2,24,p.text_muted,Align::right);
    std::string caption=choice.title;
    if(!choice.subtitle.empty())caption+="     "+choice.subtitle;
    if(!choice.provider.empty())caption+="     "+choice.provider;
    if(grid.top>=174)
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
        bool focused=g->letter<0 && g->first+i==g->focus;
        float x=grid.x+(width+grid.gap)*(i%columns);
        float y=grid.top+grid.pitch*(i/columns);
        pleazyngCard(list,ctx,card,x,y,width,height,focused,accent,g->album?nullptr:&grid);
    }
    float left=contentLeft;
    if(g->kinds.size()>2)for(const auto &kind:g->kinds){
        std::string label=kind.empty()?"All types":kind;
        float w=f.semibold.font->measure(label,20)+32;
        if(left+w>right)break;
        bool selected=g->currentKind==kind;
        list.rounded_rect({left,904, w,44},22,selected?kWhite:p.surface_sel);
        ui::text(list,f.semibold,label,left+16,933,20,selected?p.bg_top:p.text_muted);
        left+=w+12;
    }
    const char *help="Cross  Open     Options  Filter & sort     L2 / R2  Type     L1 / R1  Page     Triangle  List     Touchpad  Search     Square  Menu";
    if(!g->letters.empty())help="Cross  Open     R3  A–Z     Options  Filter & sort     L2 / R2  Type     L1 / R1  Page     Triangle  List     Touchpad  Search     Square  Menu";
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
    if(!home || home->rows.empty())return false;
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
        list.rounded_rect({x,72,40,5},2.5f,accent.with_alpha(opacity));
        ui::text(list,f.semibold,fit(f.semibold,item.source,23,860),x+58,82,23,p.text_muted.with_alpha(opacity));
        float size=heroTitleSize;
        while(size>42 && f.display.font->measure(item.title,size)>982)size-=3;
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
    ui::text(list,f.regular,"Triangle   Search       Options   Home",x+188,btn.cy()+8,21,p.text_muted);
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
