// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "control.h"
#include "steam_runtime.h"

namespace pleazy::harmony::steam {
namespace gs = plezy::moonlight::direct;
using plezy::steam::Credentials;
using plezy::steam::Host;
using plezy::steam::Runtime;

uint64_t identifier(const std::string& value);
Host target(const gs::Computer&, uint64_t id);
gs::Host inspect(const gs::Computer&, const std::string& dir, const std::string& manualId);
Credentials readTrust(const std::string& dir, uint64_t id);
void pair(Runtime&, const gs::Computer&, const std::string& dir, const std::string& id, const std::string& pin);
void forget(const std::string& dir, uint64_t id);
}
