// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
// Shared native font and draw-list harness for structural and raster tests.
#include "ui/fonts.hpp"
#include "pleazyng/playback_tools.hpp"
#include "pleazyng/tv.hpp"
#include <cassert>
#include <fstream>
#include <iterator>

static float scale=1.f;
static const char* language="en";
extern "C" float pleazyng_text_scale(){return scale;}
extern "C" const char *pleazyng_app_language(){return language;}

namespace overlay {
using namespace hui::gfx;
namespace ui=hui::ui;
struct Context {ui::Fonts fonts;};
static std::string fit(const ui::FontRef& f,const std::string& value,float size,float width){
    return f.fit(value,size,width);
}
#include "pleazyng/player_draw.hpp"
#include "pleazyng/plex_link_draw.hpp"
#include "pleazyng/link_qr_draw.hpp"
#include "pleazyng/welcome_draw.hpp"
#include "pleazyng/profile_draw.hpp"
#include "pleazyng/history_draw.hpp"
#include "pleazyng/display_draw.hpp"
#include "pleazyng/settings_draw.hpp"
#include "pleazyng/collection_draw.hpp"
#include "pleazyng/downloads_draw.hpp"
#include "pleazyng/guide_draw.hpp"
}

static void load(hui::gfx::Font& font,const char *path){
    std::ifstream file(path,std::ios::binary);
    std::string bytes((std::istreambuf_iterator<char>(file)),{});
    assert(font.load(bytes));
}
