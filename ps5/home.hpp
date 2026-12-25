// SPDX-License-Identifier: GPL-3.0-or-later
// PS5 controller shortcuts. Treat provider identifiers as opaque, never display
// a saved playback URI, network path, auth token or a playlist query on Home.
#pragma once
#include <cstring>
#include <string>

namespace pleazyng {
struct Source {
    const char* id;
    const char* title;
    const char* detail;
    const char* icon;
};

inline constexpr Source sources[] = {
    {"plex", "PLEX", "Connect or browse", "../icons/brand_plex.png"},
    {"jellyfin", "JELLYFIN", "Connect or browse", "../icons/brand_jellyfin.png"},
    {"emby", "EMBY", "Connect or browse", "../icons/brand_emby.png"},
    {"iptv", "LIVE TV", "M3U playlists", "../icons/icon_tv.png"},
    {"xtream", "XTREAM", "Live TV & VOD", "../icons/icon_tv.png"},
    {"", "ALL SOURCES", "Add or manage", "../icons/icon_emby.png"},
};
inline constexpr int count = sizeof(sources) / sizeof(sources[0]);

inline const char* origin(const char* path) {
    if (!path || !*path) return "Local media";
    if (std::strncmp(path, "evo://", 6) == 0) {
        const char* id = path + 6;
        for (const auto& source : sources) {
            const auto n = std::strlen(source.id);
            if (n && !std::strncmp(id, source.id, n) && id[n] == '/') return source.title;
        }
        if (!std::strncmp(id, "stremio/", 8) || !std::strncmp(id, "addons/", 7)) return "Stremio";
        if (!std::strncmp(id, "nuvio/", 6)) return "Nuvio";
        return "Online media";
    }
    return std::strstr(path, "://") ? "Network media" : "Local media";
}

// The pending route is distinct from resume, where the provider must resolve
// the saved item. Quick links run the picker action including initial setup.
inline std::string shortcut(int index) {
    if (index < 0 || index >= count) return {};
    return std::string("home:") + sources[index].id;
}

template <typename Ids>
int shortcutIndex(const std::string& request, const Ids& ids) {
    if (request.compare(0, 5, "home:") || request.size() == 5) return -1;
    for (size_t i = 0; i < ids.size(); ++i)
        if (ids[i] == request.substr(5)) return static_cast<int>(i);
    return -1;
}
} // namespace pleazyng
