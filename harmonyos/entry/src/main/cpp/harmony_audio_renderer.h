// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <ohaudio/native_audiorenderer.h>
#include <ohaudio/native_audiostreambuilder.h>

namespace pleazy::harmony {
// Returns a started renderer only when its client PCM format matches the
// negotiated stream. This does not assert the physical endpoint has surround.
// The caller owns Stop/Release. Failed attempts release every native resource.
OH_AudioRenderer* createAudioRenderer(int channels, int rate,
    OH_AudioRenderer_Callbacks callbacks, void* context);
}
