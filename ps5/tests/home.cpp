#include "../home.hpp"
#include <cassert>
#include <vector>
#include <set>
#include <string>

int main() {
    using namespace pleazyng;
    const std::vector<std::string> picker = {"iptv", "xtream", "emby", "jellyfin", "plex", "stremio", "nuvio"};
    static_assert(count == 6);
    std::set<std::string> unique;
    for (int i = 0; i < count - 1; ++i) {
        const auto link = shortcut(i);
        const int row = shortcutIndex(link, picker);
        assert(row >= 0 && picker[row] == sources[i].id);
        assert(unique.insert(link).second);
        const std::string path = "evo://" + picker[row] + "/private?token=secret";
        assert(std::string(origin(path.c_str())) == sources[i].title);
    }
    assert(shortcut(-1).empty() && shortcut(count).empty());
    assert(shortcutIndex(shortcut(count - 1), picker) == -1);
    assert(shortcutIndex("home:unavailable", picker) == -1);
    assert(shortcutIndex("plex", picker) == -1);
    assert(std::string(origin("evo://plex-prv/t")) == "Online media");
    assert(std::string(origin("smb://user:password@server/movie")) == "Network media");
    assert(std::string(origin("/mnt/usb0/example.mp4")) == "Local media");
    assert(std::string(origin(nullptr)) == "Local media");
}
