// SPDX-License-Identifier: GPL-3.0-or-later
// The output transform applies to the Hub. Keep video, calibration and
// photographs in their original color space.
struct DisplayFrame {
    DrawList& list;
    int theme;
    plztv::ThemeColors colors;
    size_t first,mesh;
    bool fitted;
    DisplayFrame(DrawList& target,const plztv::DisplayOptions* display,bool preserve,bool unlocked=false):
        list(target),theme(display && !preserve?display->theme:0),
        first(target.instances().size()),mesh(target.mesh_vertices().size()),fitted(false){
        if(!display)return;
        if(theme>=4 && !unlocked)theme=0;
        colors=theme==9?display->custom:plztv::presets[theme];
        auto fit=display->fit();
        if(fit.scale==1)return;
        fitted=true;
        list.rounded_rect({0,0,1920,1080},0,Color::rgb(0));
        ++first;
        list.push_transform(fit.scale,0,0,fit.x,fit.y);
        list.push_clip({0,0,1920,1080});
    }
    void tint(float& r,float& g,float& b)const{
        if(std::max({r,g,b})-std::min({r,g,b})>.14f)return;
        float l=(r+g+b)/3;
        int slot=l<.057f?0:l<.116f?1:l<.32f?2:l<.8f?4:3;
        if(std::abs(r-209/255.f)<.01f && b>.99f)slot=5;
        auto rgb=plztv::themeComposite(colors[slot],colors[0]);
        r=((rgb>>16)&255)/255.f;g=((rgb>>8)&255)/255.f;b=(rgb&255)/255.f;
    }
    ~DisplayFrame(){
        if(fitted){list.pop_clip();list.pop_transform();}
        if(theme==0 || theme==2)return;
        // DrawList owns mutable frame data. Its public readers return const
        // views even on the non-const builder used for this draw pass.
        for(size_t i=first;i<list.instances().size();++i){
            auto& q=const_cast<::hui::gfx::Instance&>(list.instances()[i]);
            if(q.params[3]==float(::hui::gfx::Shape::image) && (q.rect[2]>56 || q.rect[3]>56))continue;
            for(auto c:{q.color_top,q.color_bottom,q.border_color})tint(c[0],c[1],c[2]);
        }
        for(size_t i=mesh;i<list.mesh_vertices().size();++i){
            auto& v=const_cast<::hui::gfx::MeshVertex&>(list.mesh_vertices()[i]);
            tint(v.r,v.g,v.b);
        }
    }
};

static void drawScreenFit(DrawList& list,const ui::Fonts& f,const plztv::DisplayOptions& d,int current,bool editing=false){
    const auto bg=Color::rgb(0x0a0a0a),fg=Color::rgb(plztv::platinum),dim=Color::rgb(plztv::textBody);
    list.rounded_rect({0,0,1920,1080},0,bg);
    float l=d.inset[0]*1.92f,t=d.inset[1]*1.08f,r=1920-d.inset[2]*1.92f,b=1080-d.inset[3]*1.08f;
    list.bordered_rect({l,t,r-l,b-t},0,bg,2.4f,fg);
    auto arrow=[&](float x,float y,float dx,float dy){
        for(float s:{-1.f,1.f})list.line(x,y,x+8*(dx+s*dy),y+8*(dy-s*dx),2.8f,fg);
    };
    arrow((l+r)/2,t+21,0,1);arrow((l+r)/2,b-21,0,-1);
    arrow(l+21,(t+b)/2,1,0);arrow(r-21,(t+b)/2,-1,0);
    list.bordered_rect({608,338,704,404},16,Color::rgb(0x101115),1.6f,Color::rgb(0x323338));
    auto text=[&](const ui::FontRef& font,const char* s,float x,float y,float size,float span,Color color){
        ui::text(list,font,fit(font,ui::pleazyngLocalizedText(s),size,span),x,y,size,color,Align::left);
    };
    text(f.semibold,"Fit the picture to this screen",646,404,30,628,fg);
    auto help=ui::pleazyngLocalizedText("Change each side until its arrow just touches the edge of your screen.");
    auto lines=f.regular.font->wrap(help,22.4f,614);
    for(size_t i=0;i<std::min<size_t>(2,lines.size());++i)
        ui::text(list,f.regular,fit(f.regular,lines[i],22.4f,628),646,450+29*i,22.4f,dim,Align::left);
    static const char* sides[]={"Top","Bottom","Left","Right","Start over"};
    static constexpr int order[]={1,3,0,2};
    for(int i=0;i<5;++i){
        bool on=i==current;
        float x=i==4?1164.f:646.f+(i%2)*324,y=i==4?660.f:516.f+(i/2)*68;
        auto color=on?bg:fg;
        list.rounded_rect({x,y,i==4?128.f:304.f,i==4?48.f:59.2f},9.6f,
            on?fg:i==4?Color::rgb(0x222329):fg.with_alpha(0));
        text(f.semibold,sides[i],x+17,y+(i==4?31:37),i==4?17.6f:19.2f,i==4?100:124,color);
        if(i==4)continue;
        list.rounded_rect({x+144,y+9,142,41},20,color.with_alpha(.07f));
        if(on && editing)list.bordered_rect({x+144,y+9,142,41},20,bg.with_alpha(0),2.4f,color);
        int v=d.inset[order[i]];
        auto percent=std::to_string(v/10)+"."+std::to_string(v%10)+"%";
        ui::text(list,f.semibold,percent,x+215,y+37,19.2f,color,Align::center);
        for(float s:{-1.f,1.f})for(float k:{-1.f,1.f})
            list.line(x+215+s*54,y+30,x+215+s*49,y+30+6*k,1.6f,color);
    }
}
