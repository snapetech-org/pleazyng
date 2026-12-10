// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "transport.h"

namespace plezy::moonlight::direct {
struct Computer {
  std::string address;
  int port = 47989;
};
struct Game {
  std::string id, title;
};
struct Host {
  std::string id, name;
  bool paired;
};
struct Trust {
  std::string host, id, certificate, privateKey, server;
  ~Trust();
};

std::string pin();
Host inspect(const Computer&, const std::string& privateDirectory);
void pair(const Computer&, const std::string& privateDirectory, const std::string& pin, const std::string& host);
void forget(const std::string& privateDirectory, const std::string& host);
std::vector<Game> games(const Computer&, const std::string& privateDirectory, const std::string& host);
Launch launch(const Computer&, const std::string& privateDirectory, const std::string& host, const std::string& app,
              int width, int height, int fps, int bitrate);
Launch launch(const Computer&, const std::string& privateDirectory, const std::string& host, const std::string& app,
              steam::StreamOptions options, bool hevc, bool playHostAudio = false);
}
