// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar.h>
#include <flutter_texture_registrar.h>
#include <memory>

namespace plezy::webos {
std::unique_ptr<flutter::Plugin> RegisterSteamReceiver(flutter::BinaryMessenger* messenger, FlutterDesktopTextureRegistrarRef textures);
}
