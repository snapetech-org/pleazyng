// SPDX-License-Identifier: GPL-3.0-or-later
// Host rasterization of the production music draw list using the Flutter
// fixtures in test/ng/b11/{player,speakers_history}_test.dart.
#include "draw_fixture.hpp"
#include "gfx/gl_batch.hpp"
#include "gfx/gl_program.hpp"
#include <EGL/egl.h>
#include "panel_frames.hpp"
#include <cstdarg>
#include <cstdio>
namespace hui::sys {
std::int64_t monotonic_us(){
    return std::chrono::duration_cast<std::chrono::microseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count();
}
void log(const char* format,...){
    va_list args;va_start(args,format);std::vfprintf(stderr,format,args);va_end(args);
    std::fputc('\n',stderr);
}
}
// Program data and clock from test/ng/b7/livetv_test.dart, FakeLive.
static void guideFrame(hui::gfx::DrawList& list,const hui::ui::Fonts& fonts){
    setenv("TZ","UTC",1);tzset();
    std::tm local{};
    local.tm_year=126;local.tm_mon=11;local.tm_mday=11;local.tm_hour=21;local.tm_min=12;
    const auto now=std::mktime(&local);
    plztv::Guide g;
    g.clock=plztv::ClockFormat::TwelveHour;g.name="Jellyfin";
    g.total=86;g.from=now-1200;g.col=0;
    g.stations={{"a","2","KTVU Fox 2",{}},{"b","4","KRON 4",{}},{"c","5","KPIX CBS",{}},
                {"d","7","KGO ABC 7",{}},{"e","9","KQED PBS",{}},{"f","101","News Now",{}}};
    auto program=[&](int row,const char* title,int begin,int end){
        auto& p=g.stations[row].shows.emplace_back();
        p.title=title;p.id=std::to_string(100*row+begin);
        p.start=now+(begin-72)*60;p.end=now+(end-72)*60;
    };
    program(0,"Evening News",0,90);program(0,"The Simpsons",90,180);
    g.stations[0].shows[0].info="Tonight's headlines, weather and the late-breaking stories from around the bay.";
    program(1,"Wheel of Luck",30,90);program(1,"Quiz Night",90,150);program(1,"Late Film: Gravity",150,240);
    g.stations[1].shows[1].timer="timer";
    program(2,"The Daily Show",60,90);program(2,"Below Deck",90,210);
    g.stations[2].shows[0].premiere=true;
    program(3,"Sunday Night Football",0,210);program(4,"Nature: Coasts",0,90);
    program(4,"Great Performances",90,180);program(5,"World News Tonight",0,240);
    overlay::drawGuide(list,fonts,g,plztv::Appearance{},now);
}

int main(int argc,char** argv){
    assert(argc>=4 && argc<=6);
    std::string last=argv[argc-1];
    bool lyricInput=last.size()>=4 && last.substr(last.size()-4)==".lrc";
    std::string mode=argc>=5 && !lyricInput?argv[4]:argc==6?argv[4]:"";
    bool onboarding=mode.rfind("onb-",0)==0;
    bool settings=mode.rfind("set-",0)==0;
    bool panel=onboarding || settings || mode=="album" || mode=="profiles" || mode=="downloads";
    bool fullHD=mode=="profiles" || onboarding || settings;
    const int w=fullHD?1920:2400,h=fullHD?1080:1350;
    auto display=eglGetDisplay(EGL_DEFAULT_DISPLAY);
    assert(eglInitialize(display,nullptr,nullptr) && eglBindAPI(EGL_OPENGL_API));
    EGLint configAttrs[]={EGL_SURFACE_TYPE,EGL_PBUFFER_BIT,EGL_RENDERABLE_TYPE,EGL_OPENGL_BIT,
        EGL_RED_SIZE,8,EGL_GREEN_SIZE,8,EGL_BLUE_SIZE,8,EGL_NONE};
    EGLConfig config;EGLint count;
    assert(eglChooseConfig(display,configAttrs,&config,1,&count) && count);
    EGLint attrs[]={EGL_WIDTH,w,EGL_HEIGHT,h,EGL_NONE};
    auto surface=eglCreatePbufferSurface(display,config,attrs);
    auto gl=eglCreateContext(display,config,EGL_NO_CONTEXT,nullptr);
    assert(surface && gl && eglMakeCurrent(display,surface,surface,gl));
    using namespace hui::gfx;
    set_glsl_prefix("#version 450 core\n");
    GlBatch batch;
    assert(batch.init());
    Font normal,bold,heavy;
    load(normal,argv[1]);load(bold,argv[2]);load(heavy,argv[3]);
    overlay::Context ctx{};
    ctx.fonts.regular={&normal,batch.create_font_texture(normal)};
    ctx.fonts.semibold={&bold,batch.create_font_texture(bold)};
    ctx.fonts.bold={&heavy,batch.create_font_texture(heavy)};
    ctx.fonts.display=ctx.fonts.semibold;
    std::vector<uint32_t> pixels(200*300);
    assert(fread(pixels.data(),4,pixels.size(),stdin)==pixels.size());
    std::array<uint32_t,9> musicGlyphs{};
    if(mode.empty() || lyricInput){
        const char* paths[]={"../icons/icon_ng_shuffle.png","../icons/icon_ng_prev.png",
            "../icons/icon_ng_pause.png","../icons/icon_ng_play.png","../icons/icon_ng_next.png",
            "../icons/icon_ng_repeat.png","../icons/icon_ng_lyrics.png","../icons/icon_ng_queue.png",
            "../icons/icon_ng_more.png"};
        for(size_t i=0;i<musicGlyphs.size();i++){
            char key[96]{};int width,height;
            assert(fread(key,1,sizeof(key),stdin)==sizeof(key) && std::string(key)==paths[i]);
            assert(fread(&width,4,1,stdin)==1 && fread(&height,4,1,stdin)==1);
            assert(width>0 && height>0 && width<=1024 && height<=1024);
            std::vector<uint8_t> bytes(width*height*4);
            assert(fread(bytes.data(),1,bytes.size(),stdin)==bytes.size());
            musicGlyphs[i]=batch.create_texture(width,height,bytes.data());
        }
    }
    auto& m=plztv::musicPanel;
    m.sample(pixels.data(),200,300,1);
    auto cover=batch.create_texture(200,300,reinterpret_cast<uint8_t*>(pixels.data()));
    auto bg=batch.create_texture(m.backdropWidth,m.backdropHeight,reinterpret_cast<uint8_t*>(m.backdrop.data()));
    m.active=true;m.clock="8:41 PM";m.title="Be at Peace with Yourself";
    m.artist="Example Artist";m.album="Life Is People  ·  2012";
    m.signal="FLAC 44.1 kHz · 16 bit  ·  Living room";
    m.source="Sunday morning";m.total=9;m.index=3;m.first=4;m.seconds=74;m.duration=178;
    m.rows={"Vertigo","I Saw the Light","Honey, Honey","Astral Levitation"};
    m.details.fill("Example Artist  ·  Life Is People");m.lengths={311,207,284,189};
    DrawList list;
    if(panel)panelFrame(mode,list,ctx.fonts,batch,cover,bg);
    else if(mode=="guide")guideFrame(list,ctx.fonts);
    else if(mode=="speakers"){
        plztv::Panel output;
        output.title="Play on";output.hint="Choose where the music plays";
        output.rows={{"This TV","Playing here","tv-current",true},{"Kitchen display","Android","speaker"},
            {"Office desktop","Linux","speaker"},{"Cast to a device","","cast"},
            {"Advanced","Manual connection, allow playback on this device","advanced"}};
        output.total=int(output.rows.size());
        overlay::pleazyngSpeakers(list,ctx.fonts,output,plztv::Appearance{});
    }else if(mode=="history"){
        plztv::Panel v;
        v.title="History";v.clock="9:00 PM";v.historyCount="5 songs";v.historyTab=0;v.historyTabs=3;
        v.actions={{"On this TV",{},{}},{"Everywhere (Tower)",{},{}},{"Most played",{},{}},
                   {"Play all again",{},{}},{"Clear",{},{}},{"More",{},{}}};
        v.rows={{"Sky Songs","Example Artist · today, 9:12 AM","14 plays",true},
                {"Paper Moon","Second Artist · today, 8:00 AM","9 plays"},
                {"Hollow Meadows","Third Artist · yesterday","6 plays"},
                {"Life Is People","Fourth Artist · Monday","3 plays"},
                {"Ghost Hours","Fifth Artist · Sat, Nov 28","2 plays"}};
        v.total=int(v.rows.size());
        list.rounded_rect({0,0,1920,1080},0,Color::rgb(plztv::canvas));
        overlay::pleazyngHistory(list,ctx.fonts,v,plztv::Appearance{});
    }else{
        if(lyricInput){
            std::ifstream input(argv[argc-1]);
            std::string lrc((std::istreambuf_iterator<char>(input)),{});
            auto& lyrics=plztv::playbackTools.lyrics;
            lyrics=std::make_shared<plztv::Lyrics>();lyrics->parseText(lrc);
            lyrics->update(m.seconds);assert(lyrics->active==3);
            m.focus=plztv::MusicPanel::Lines;
        }
        overlay::plz_music_draw(list,ctx,cover,200,300,m.title,bg,{},musicGlyphs);
    }
    batch.draw(list,fit_viewport(w,h),w,h);
    pixels.resize(w*h);
    glReadPixels(0,0,w,h,GL_RGBA,GL_UNSIGNED_BYTE,pixels.data());
    assert(glGetError()==GL_NO_ERROR);
    for(int y=h-1;y>=0;--y)assert(fwrite(pixels.data()+y*w,4,w,stdout)==w);
    batch.release();
    eglMakeCurrent(display,EGL_NO_SURFACE,EGL_NO_SURFACE,EGL_NO_CONTEXT);
    eglDestroyContext(display,gl);eglDestroySurface(display,surface);eglTerminate(display);
}
