// SPDX-License-Identifier: GPL-3.0-or-later
// Geometry from lib/ng/tv/music/ng_player_page.dart, on the 1920 canvas.
#include "visualizer_draw.hpp"
#include "speakers_draw.hpp"
static void plz_music_draw(DrawList& list,const Context& ctx,uint32_t cover,int width,int height,
                           const std::string& fallback,uint32_t backdrop=0,const std::array<uint32_t,4>& covers={},
                           const std::array<uint32_t,9>& glyphs={}){
    using namespace plztv;
    using M=MusicPanel;
    const auto& f=ctx.fonts;
    const auto& m=musicPanel;
    if(m.visualizer.visible){
        plz_visualizer_draw(list,ctx,m,cover,m.title.empty()?fallback:m.title);
        return;
    }
    const auto& lyrics=playbackTools.lyrics;
    const auto fg=Color::rgb(platinum),bg=Color::rgb(canvas),body=Color::rgb(textBody);
    const auto secondary=Color::rgb(textSecondary),muted=Color::rgb(textTertiary);
    constexpr float textWidth=1920-musicTextLeft-musicTextRight;
    const bool large=ui::pleazyngTextScale()>1;
    auto label=[&](const std::string& s,float x,float y,float size,float max,Color c,bool bold=true,Align align=Align::left){
        auto& face=bold?f.semibold:f.regular;
        ui::text(list,face,fit(face,s,size,max),x,y,size,c,align,-size*.02f);
    };
    auto heavyLabel=[&](const std::string& s,float x,float y,float size,float max,Color c){
        const auto& face=ctx.fonts.bold;
        ui::text(list,face,fit(face,s,size,max),x,y,size,c,Align::left,-size*.02f);
    };
    auto text=[](const char* key){return ui::pleazyngLocalizedText(key);};
    // Keep the clock width fixed as narrow and wide digits change.
    auto clockLabel=[&](const std::string& value,float x,float baseline,float size,Color color,bool right){
        float step=f.semibold.measure("0",size);
        auto advance=[&](char ch){return ch>='0' && ch<='9'?step:f.semibold.measure(std::string(1,ch),size);};
        if(right)for(char ch:value)x-=advance(ch);
        for(char ch:value){
            float width=advance(ch);
            ui::text(list,f.semibold,std::string(1,ch),x+width*.5f,baseline,size,color,Align::center);
            x+=width;
        }
    };
    auto duration=[](double seconds){
        if(!(seconds>=0 && seconds<=31536000))return std::string("--:--");
        int s=int(seconds);
        auto two=[](int n){return (n<10?"0":"")+std::to_string(n);};
        return (s>=3600?std::to_string(s/3600)+":"+two(s/60%60):std::to_string(s/60))+":"+two(s%60);
    };
    list.rounded_rect({0,0,1920,1080},0,bg);
    if(!lyrics && backdrop){
        list.image(backdrop,{0,0,1920,1080},::hui::gfx::kFullUv,Color::rgb(0xffffff));
    }
    label(m.clock,1843,66,21,173,fg,true,Align::right);
    if(!lyrics){
        std::string heading=text("Now Playing");
        label(heading,musicArtLeft,59,18,570,secondary,false);
        if(!m.signal.empty()){
            float start=musicArtLeft+std::min(570.f,f.regular.measure(heading,18))+16;
            float width=std::min(660.f,f.semibold.measure(m.signal,13.12f)+22.4f);
            list.bordered_rect({start,38.4f,width,28.8f},4.8f,fg.with_alpha(0),1.6f,fg.with_alpha(.14f));
            label(m.signal,start+11.2f,59,13.12f,width-22.4f,secondary);
        }
    }
    const Rect art=lyrics?Rect{musicLeft,112,musicCover,musicCover}:Rect{musicArtLeft,musicArtTop,musicArt,musicArt};
    if(!lyrics)list.shadow({art.x,art.y+22.4f,art.w,art.h},12.8f,64,Color::rgb(0,.4f));
    if(cover && width>0 && height>0){
        const float u=std::min(1.f,float(height)/width),v=std::min(1.f,float(width)/height);
        list.image(cover,art,{(1-u)*.5f,(1-v)*.5f,u,v},Color::rgb(0xffffff),lyrics?22.4f:12.8f);
    }else{
        list.gradient_rect(art,13,fg.with_alpha(.12f),fg.with_alpha(.035f));
        for(int i=-2;i<=2;i++){
            float h=art.w*(i==0?.23f:std::abs(i)==1?.14f:.08f);
            list.rounded_rect({art.cx()+i*art.w*.044f-5,art.cy()-h*.5f,10,h},5,muted);
        }
    }
    const auto& title=m.title.empty()?fallback:m.title;
    if(lyrics){
        label(title,musicLeft,589,large?28:35.2f,480,fg);
        auto detail=m.artist+(m.artist.empty() || m.album.empty()?"":"  ·  ")+m.album;
        label(detail.empty()?m.metadata:detail,musicLeft,627,20.8f,485,body,false);
    }else{
        heavyLabel(title,musicTextLeft,320,large?42:51.2f,textWidth,fg);
        label(m.artist.empty() && m.album.empty()?m.metadata:m.artist,musicTextLeft,360,25.6f,textWidth,secondary);
        label(m.album,musicTextLeft,m.artist.empty()?354.8f:390.4f,20,textWidth,muted,false);
    }
    float x=lyrics?musicLeft:musicTextLeft,w=lyrics?musicCover:textWidth;
    const float centre=(lyrics?412.f:267.f)*1.6f+8;
    const float heightPx=m.focus==M::Bar?8.f:4.8f;
    const float y=centre-heightPx*.5f;
    float fraction=m.duration>0 && std::isfinite(m.seconds)?float(std::clamp(m.seconds/m.duration,0.,1.)):0;
    list.rounded_rect({x,y,w,heightPx},4.8f,fg.with_alpha(.18f));
    if(fraction>0)list.rounded_rect({x,y,w*fraction,heightPx},4.8f,fg);
    if(!lyrics)list.circle(x+std::clamp(w*fraction,7.2f,w-7.2f),centre,7.2f,fg);
    clockLabel(duration(m.seconds),x,centre+37,19.2f,fg,false);
    if(m.duration>0)clockLabel("-"+duration(std::abs(m.duration-m.seconds)),x+w,centre+37,19.2f,fg,true);
    auto button=[&](Rect r,int kind,bool focused,bool enabled,bool on,const char* name=nullptr){
        auto c=focused?bg:enabled?fg:muted.with_alpha(.45f);
        auto fill=focused?fg:fg.with_alpha(on && kind>=0?.24f:.08f);
        if(focused)list.shadow({r.x,r.y+8,r.w,r.h},10,24,Color::rgb(0,.32f));
        list.bordered_rect(r,10,fill,1.5f,fg.with_alpha(focused?1:.1f));
        const float cx=r.cx(),cy=r.cy();
        if(name){
            const uint32_t texture=kind==M::Words?glyphs[6]:kind==M::Queue?glyphs[7]:glyphs[8];
            if(texture)list.image(texture,{r.x+24,cy-12,24,24},::hui::gfx::kFullUv,c);
            if(kind==M::More){
                if(!texture)for(int i=0;i<3;i++)list.circle(r.x+32+i*7,cy,2.1f,c);
            }else if(kind==M::Queue || kind==M::Words){
                if(!texture){
                    for(int i=0;i<4;++i){
                        float y=cy-6+4*i;
                        list.line(r.x+28,y,r.x+28+(i==3?9:i==1?12:16),y,2,c);
                    }
                    if(kind==M::Queue){
                        float a=r.x+40;
                        float points[]={a,cy+1,a+6,cy+5,a,cy+9};list.polygon(points,3,c);
                    }
                }
            }
            if(kind<0)label(text(name),cx,cy+7,18,r.w-18,c,true,Align::center);
            else label(text(name),r.x+59,cy+7,19,r.w-66,c);
            return;
        }
        uint32_t texture=0;
        if(kind==M::Shuffle)texture=glyphs[0];
        else if(kind==M::Previous)texture=glyphs[1];
        else if(kind==M::Play)texture=glyphs[m.paused?3:2];
        else if(kind==M::Next)texture=glyphs[4];
        else if(kind==M::Repeat)texture=glyphs[5];
        if(texture){
            list.image(texture,{cx-12,cy-12,24,24},::hui::gfx::kFullUv,c);
            return;
        }
        auto line=[&](float a,float b,float d,float e){list.line(cx+a,cy+b,cx+d,cy+e,2.6f,c);};
        if(kind==M::Play && !m.paused){
            for(int i:{-1,1})list.rounded_rect({cx+i*4.8f-2,cy-9.6f,4,19.2f},2,c);
        }else if(kind==M::Shuffle){
            line(-10,-6,-6,-6);line(-6,-6,6,6);line(6,6,11,6);
            line(-10,6,-6,6);line(-6,6,6,-6);line(6,-6,11,-6);
            for(int i:{-6,6}){line(8,i-3,11,i);line(8,i+3,11,i);}
        }else if(kind==M::Repeat){
            if(m.repeat==1)label("1",cx,cy+6,16,r.w-8,c,true,Align::center);
            for(int i:{1,-1}){
                line(-10*i,-2*i,-10*i,-8*i);line(-10*i,-8*i,9*i,-8*i);
                line(5*i,-12*i,9*i,-8*i);line(5*i,-4*i,9*i,-8*i);
            }
        }else{
            float d=kind==M::Previous?-1:1;
            float points[]={cx-7*d,cy-9,cx+6*d,cy,cx-7*d,cy+9};
            list.polygon(points,3,c);
            if(kind!=M::Play)line(8*d,-9,8*d,9);
        }
    };
    if(lyrics){
        for(int i=M::Previous;i<=M::Next;++i){
            Rect r=i==M::Play?Rect{159,729,92,92}:Rect{i==M::Previous?76.8f:269.f,743,64,64};
            button(r,i,m.focus==M::Transport && m.button==i,true,false);
        }
        const auto& s=*lyrics;
        const bool timed=!s.timeline.empty();
        if(timed)button({1496,38,235,55},-1,m.focus==M::Follow,true,s.follow,
                         s.follow?"✓  Follow the song":"Follow the song");
        int count=int(s.lines.size()),radius=large?2:3;
        int first=std::max(0,s.focus-radius),last=std::min(count,s.focus+radius+1);
        float step=large?92.f:67.2f;
        for(int i=first;i<last;++i){
            auto& row=s.lines[i];
            bool active=i==s.active,focus=m.focus==M::Lines && i==s.focus;
            float baseline=506+(i-s.focus)*step+(i<s.focus?-8.4f:i>s.focus?1.2f:0.f);
            float size=active?44.8f:35.2f;
            auto c=active || focus?fg:fg.with_alpha(timed?.45f:.8f);
            auto words=fit(f.semibold,row.text,size,1170);
            ui::text(list,f.semibold,words,627,baseline,size,c,Align::left,-size*.02f);
            if(active && !row.words.empty() && words==row.text){
                size_t end=0;
                for(auto span:row.words)if(span.start<=s.position)end=span.end;
                if(end)list.rounded_rect({627,baseline+13,f.semibold.measure(row.text.substr(0,end),size,-size*.02f),3},1.5f,fg);
            }
        }
        if(!s.status.empty())label(s.status,627,count?918:506,26,1120,secondary);
        if(!playbackTools.hint.empty())label(playbackTools.hint,627,968,22,1100,secondary);
        if(timed && m.focus!=M::Lines)
            label("L1 / R1   Timing       Square   Reset       Triangle   Follow",627,1012,20,1160,secondary,false);
    }else{
        x=musicTextLeft;
        for(int i=0;i<M::Count;++i){
            float bw=i==M::Words?144.8f:i==M::Queue?151.2f:i==M::More?138.4f:
                     i==M::Play?76.8f:i==M::Next || i==M::Previous?65.6f:musicCtl;
            if(i==M::Words){
                list.rounded_rect({x+19.2f,musicRowTop+9.6f,1.6f,35.2f},0,fg.with_alpha(.12f));x+=40;
            }
            button({x,musicRowTop,bw,musicCtl},i,m.focus==M::Controls && m.button==i,m.ready(i),
                   i==M::Shuffle?m.shuffled:i==M::Repeat && m.repeat,
                   i==M::Words?"Lyrics":i==M::Queue?"Queue":i==M::More?"More":nullptr);
            x+=bw+(i==M::Repeat?0.f:9.6f);
        }
        bool expanded=m.focus==M::List;
        std::string heading=text(expanded?"Play queue":"Up next");
        if(!expanded && !m.source.empty()){
            heading=text("Up next · from ${title}");
            auto marker=heading.find("${title}");
            if(marker!=std::string::npos)heading.replace(marker,8,m.source);
        }
        label(heading,musicTextLeft,611,15.2f,textWidth,muted);
        if(m.first>=m.total)label(text("End of queue"),musicTextLeft,674,20.8f,textWidth,secondary,false);
        for(int i=m.first;i<std::min(m.total,m.first+4);i++){
            float top=627.2f+(i-m.first)*72;
            bool focus=(expanded || m.focus==M::Upcoming) && m.selected==i;
            list.bordered_rect({musicTextLeft,top,textWidth,64},10,focus?fg:fg.with_alpha(.035f),1.5f,fg.with_alpha(.08f));
            int row=i-m.first;
            // Only reuse the cover when both the artist and album match.
            auto album=m.album.substr(0,m.album.rfind("  ·  "));
            auto& image=m.thumbnails[row];
            if(covers[row] && image && image->width>0 && image->height>0){
                float u=std::min(1.f,float(image->height)/image->width),v=std::min(1.f,float(image->width)/image->height);
                list.image(covers[row],{musicTextLeft+19.2f,top+8,48,48},{(1-u)*.5f,(1-v)*.5f,u,v},Color::rgb(0xffffff),6.4f);
            }else if(cover && width>0 && height>0 && !album.empty() && !m.artist.empty() &&
               m.details[row]==m.artist+"  ·  "+album){
                const float u=std::min(1.f,float(height)/width),v=std::min(1.f,float(width)/height);
                list.image(cover,{musicTextLeft+19.2f,top+8,48,48},{(1-u)*.5f,(1-v)*.5f,u,v},Color::rgb(0xffffff),6.4f);
            }else label(std::to_string(i+1),774,top+40,18,60,focus?bg:muted);
            bool detail=!large && !m.details[row].empty();
            label(m.rows[row],843,top+(detail?27:40),20,810,focus?bg:fg);
            if(detail)label(m.details[row],843,top+53,19.2f,810,focus?bg:secondary,false);
            if(m.lengths[row])clockLabel(duration(m.lengths[row]),1796.8f,top+40,20.8f,focus?bg:secondary,true);
        }
        if(expanded)label("L1 / R1   Move       Square   Remove       Cross   Play       Circle   Back",760,959,19,1060,secondary,false);
    }
    if(m.outputs.visible){pleazyngSpeakers(list,f,m.outputs,m.outputs,true);return;}
    if(m.cast && m.focus==M::Controls)label("Square   Cast via phone",musicTextLeft,1010,20,460,secondary);
    if(!m.notice.empty())label(m.notice,112,1010,20,600,secondary);
    else if(!m.group.empty() && m.focus==M::Controls)label(m.group,112,1010,20,600,secondary);
}
