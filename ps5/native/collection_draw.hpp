// SPDX-License-Identifier: GPL-3.0-or-later
// The left column keeps collection actions available while the tracks scroll.
#include <cmath>
#include <array>

static void pleazyngCollection(DrawList& list,const ui::Fonts& f,const plztv::Panel& v,
                               const plztv::Appearance& a,uint32_t cover,uint32_t background,uint32_t speaker,
                               const std::array<uint32_t,4>& actionGlyphs={}){
    const auto white=Color::rgb(plztv::platinum),ink=Color::rgb(plztv::canvas);
    const auto muted=Color::rgb(plztv::textBody),secondary=Color::rgb(plztv::textSecondary);
    auto label=[&](const std::string& value,float x,float y,float size,float width,Color color,
                   bool bold=true,Align align=Align::left,bool heavy=false){
        const auto& face=heavy && f.bold.font?f.bold:bold?f.semibold:f.regular;
        ui::text(list,face,fit(face,value,size,width),x,y,size,color,align,-size*.02f);
    };
    auto tile=[&](Rect r,bool selected){
        list.rounded_rect(r,9.6f,selected?white:white.with_alpha(.087f));
        if(selected && a.strongFocus)
            list.bordered_rect(r.inset(-4),13.6f,ink.with_alpha(0),4,Color::rgb(plztv::neutralAccent));
    };
    list.rounded_rect({0,0,1920,1080},0,ink);
    if(background && !a.solid)list.image(background,{0,0,1920,1080},::hui::gfx::kFullUv,Color::rgb(0xffffff));
    constexpr float x=76.8f,right=1843.2f;
    const float factor=a.textScale(),gutter=16,controlHeight=a.textSize?68:54.4f;
    const float step=controlHeight+12.8f;
    // Long playlists can expose additional provider actions. Keep the
    // focused action on screen at the user's preferred text scale.
    int selected=0;
    for(size_t i=0;i<v.actions.size();++i)if(v.actions[i].selected)selected=int(i);
    const int count=(a.textSize?6:8)*(v.actionGrid?2:1);
    int start=0;
    float edge=a.textSize?254.f:320.f;
    Rect art{x,x,edge,edge};
    auto image=v.albumArt.front();
    if(cover && image && image->width>0 && image->height>0){
        float u=std::min(1.f,float(image->height)/image->width),t=std::min(1.f,float(image->width)/image->height);
        list.image(cover,art,{(1-u)*.5f,(1-t)*.5f,u,t},Color::rgb(0xffffff),22.4f);
    }else{
        list.gradient_rect(art,22.4f,white.with_alpha(.12f),white.with_alpha(.035f));
        if(speaker)list.image(speaker,{art.cx()-45,art.cy()-45,90,90},::hui::gfx::kFullUv,muted);
    }
    label(v.clock,right,66,20.8f,250,white,true,Align::right);
    const float top=art.y+edge+gutter;
    label(v.title,x,top+44,41.6f,405,white,true,Align::left,true);
    auto countText=std::to_string(v.total)+" "+ui::pleazyngLocalizedText(v.total==1?"track":"tracks");
    if(!v.duration.empty())countText+="  ·  "+v.duration;
    auto facts=v.subtitle;
    if(v.albumYear)facts+=(facts.empty()?"":"  ·  ")+std::to_string(v.albumYear);
    auto joined=facts.empty()?countText:facts+"  ·  "+countText;
    auto factLines=f.regular.font->wrap(joined,20.8f,403);
    if(factLines.empty())factLines.push_back(joined);
    if(factLines.size()>2){
        std::string tail=factLines[1];
        for(size_t i=2;i<factLines.size();++i)tail+=" "+factLines[i];
        factLines.resize(2);
        factLines.back()=f.regular.font->fit(tail+"…",20.8f,403);
    }
    float line=top+86;
    for(size_t i=0;i<factLines.size();++i){
        if(i)line+=29*factor;
        label(factLines[i],x,line,20.8f,403,secondary,false);
    }
    if(!v.albumFormat.empty()){line+=29*factor;label(v.albumFormat,x,line,19.2f,403,muted,false);}
    float first=line+30*factor;
    // Keep the last action above the stage edge even with a wrapped
    // artist, codec line and accessibility text sizing.
    int capacity=std::max(1,int((1034-first+12.8f)/step))*(v.actionGrid?2:1);
    int visible=std::min(capacity,count);
    if(v.actionGrid){
        int rows=(int(v.actions.size())+1)/2;
        start=2*std::clamp(selected/2-visible/4,0,std::max(0,rows-visible/2));
    }else start=std::clamp(selected-visible/2,0,std::max(0,int(v.actions.size())-visible));
    auto actionWidth=[](const plztv::Panel::Line& r){
        if(r.iconPath=="@play")return 126.f;
        if(r.iconPath=="@shuffle")return 156.f;
        if(r.iconPath=="@download")return 184.f;
        if(r.iconPath=="@more")return 138.f;
        return 188.f;
    };
    auto actionIcon=[&](const std::string& kind,float px,float py,Color tint){
        if(kind=="@play"){
            const float points[]={px+4,py+2,px+4,py+20,px+19,py+11};
            list.polygon(points,3,tint);
        }else if(kind=="@shuffle"){
            list.line(px+2,py+16,px+17,py+5,2.3f,tint);
            list.line(px+2,py+5,px+17,py+16,2.3f,tint);
            list.line(px+13,py+5,px+18,py+5,2.3f,tint);
            list.line(px+18,py+5,px+18,py+10,2.3f,tint);
            list.line(px+13,py+16,px+18,py+16,2.3f,tint);
            list.line(px+18,py+16,px+18,py+11,2.3f,tint);
        }else if(kind=="@download"){
            list.line(px+11,py+2,px+11,py+14,2.3f,tint);
            list.line(px+6,py+10,px+11,py+15,2.3f,tint);
            list.line(px+11,py+15,px+16,py+10,2.3f,tint);
            list.line(px+3,py+17,px+3,py+20,2.3f,tint);
            list.line(px+3,py+20,px+19,py+20,2.3f,tint);
            list.line(px+19,py+20,px+19,py+17,2.3f,tint);
        }else if(kind=="@more"){
            list.circle(px+4,py+11,1.8f,tint);
            list.circle(px+11,py+11,1.8f,tint);
            list.circle(px+18,py+11,1.8f,tint);
        }
    };
    for(int i=start;i<std::min(start+visible,int(v.actions.size()));i++){
        const auto& r=v.actions[i];
        int columns=v.actionGrid?2:1;
        float width=v.actionGrid?actionWidth(r):388.f;
        int column=(i-start)%columns,row=(i-start)/columns;
        float left=x;
        if(column){
            const int firstInRow=start+row*columns;
            left+=actionWidth(v.actions[firstInRow])+12.f;
        }
        Rect button{left,first+row*step,width,controlHeight};
        tile(button,r.selected);
        float badge=r.badge.empty()?0:std::min(100.f,f.regular.measure(r.badge,19.2f)+14);
        if(v.actionGrid && !r.iconPath.empty()){
            auto tint=r.selected?ink:white;
            size_t glyph=r.iconPath=="@play"?0:r.iconPath=="@shuffle"?1:r.iconPath=="@download"?2:r.iconPath=="@more"?3:actionGlyphs.size();
            if(glyph<actionGlyphs.size() && actionGlyphs[glyph])
                list.image(actionGlyphs[glyph],{button.x+12,button.cy()-13,26,26},::hui::gfx::kFullUv,tint);
            else actionIcon(r.iconPath,button.x+14,button.cy()-11,tint);
            label(r.title,button.x+43,button.cy()+7*factor,20,width-52-badge,tint);
            if(badge)label(r.badge,button.x+width-12,button.cy()+7*factor,19.2f,badge, r.selected?ink:muted,false,Align::right);
        }else if(v.actionGrid && !badge)
            label(r.title,button.cx(),button.cy()+7*factor,20,width-20,r.selected?ink:white,true,Align::center);
        else{
            label(r.title,button.x+19,button.cy()+7*factor,20,width-38-badge,r.selected?ink:white);
            label(r.badge,button.x+width-19,button.cy()+7*factor,19.2f,badge,r.selected?ink:muted,false,Align::right);
        }
    }
    const float left=505.6f,pitch=a.textSize?116:67.2f;
    float rowTop=109.f;
    if(!v.total)label(v.hint,left+24,148,23,1240,muted,false);
    for(size_t i=0;i<v.rows.size();++i){
        const auto& r=v.rows[i];
        float extra=a.textSize || !v.actionGrid || r.description.empty()?0.f:12.8f;
        Rect box{left,rowTop,right-left,pitch-3.2f+extra};
        rowTop+=pitch+extra;
        if(r.selected)tile(box,true);
        auto text=r.selected?ink:white,sub=r.selected?ink:muted;
        auto cy=box.cy();
        bool playing=v.playingTrack==v.first+int(i);
        if(playing){
            auto accent=r.selected?ink:white;
            constexpr float glyph=25.6f/24.f;
            const float gx=left+18.2f,gy=cy-12.8f;
            const float body[]={gx+5*glyph,gy+10*glyph,gx+8*glyph,gy+10*glyph,
                gx+12*glyph,gy+6.5f*glyph,gx+12*glyph,gy+17.5f*glyph,
                gx+8*glyph,gy+14*glyph,gx+5*glyph,gy+14*glyph};
            list.polygon(body,6,accent);
            float previousX=gx+15.5f*glyph,previousY=gy+9.5f*glyph;
            for(int segment=1;segment<=8;++segment){
                float angle=(-1.57079632679f+3.14159265359f*segment/8.f);
                float nextX=gx+(15.5f+3.5f*std::cos(angle))*glyph;
                float nextY=gy+(12.f+3.5f*std::sin(angle))*glyph;
                list.line(previousX,previousY,nextX,nextY,1.45f*glyph,accent);
                previousX=nextX;previousY=nextY;
            }
            label(ui::pleazyngLocalizedText("Playing"),right-98,cy+7*factor,20.8f,153,accent,true,Align::right);
        }else label(std::to_string(v.first+int(i)+1),left+31,cy+8*factor,22.4f,69,sub,true,Align::center);
        label(r.title,left+68,cy+(r.description.empty()?8:-5)*factor,20.8f,box.w-315,text);
        label(r.description,left+68,cy+21*factor,19.2f,box.w-315,sub,false);
        label(r.badge,right-19,cy+7*factor,20.8f,playing?74:205,r.selected?ink:secondary,true,Align::right);
    }
    if(v.total>int(v.rows.size()))label(std::to_string(v.first+1)+" – "+std::to_string(v.first+int(v.rows.size()))+
        " / "+std::to_string(v.total),right,1019,20,410,muted,false,Align::right);
}
