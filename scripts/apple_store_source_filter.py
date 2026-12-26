#!/usr/bin/env python3
"""Remove excluded Games entry points from a temporary Apple Store source tree."""

from __future__ import annotations

import hashlib
from pathlib import Path


def _replace_once(text: str, old: str, new: str, *, label: str) -> str:
    count = text.count(old)
    if count != 1:
        raise ValueError(f"Apple Store source filter expected one {label}, found {count}")
    return text.replace(old, new, 1)


def apply_apple_store_source_filter(root: Path) -> tuple[dict[Path, bytes], dict[str, object]]:
    """Temporarily strip game routes/adapters from this Apple-only build copy.

    The immutable product source is restored by the calling build pipeline in
    its ``finally`` block. Existing AOT checks remain the final qualification
    gate: if any excluded game code survives this filter, the build still fails.
    """
    changes: dict[str, tuple[tuple[str, str, str], ...]] = {
        "lib/screens/main_screen.dart": (
            ("import 'games/games_screen.dart';\n", "", "main GamesScreen import"),
            (
                "      NavigationTabId.games => appleStoreRestricted ? const SizedBox.shrink() : GamesScreen(key: _screenKeys[tab]),",
                "      NavigationTabId.games => const SizedBox.shrink(),",
                "main Games tab route",
            ),
        ),
        "lib/screens/settings/services_settings_screen.dart": (
            ("import '../games/games_screen.dart';\n", "", "services GamesScreen import"),
            (
                """  Future<void> _openGames(String profileId) async {
    if (appleStoreRestricted) return;
    final active = context.read<ActiveProfileProvider>();
    if (!PlatformDetector.supportsGameLibrary() || active.activeId != profileId) return;
    await SettingsService.instance.write(SettingsService.showGamesTabForProfile(profileId), true);
    if (!mounted || active.activeId != profileId) return;
    setState(() {});
    _open(const GamesScreen());
  }
""",
                """  Future<void> _openGames(String profileId) async {}
""",
                "services Games route",
            ),
        ),
        "lib/services/deep_links/deep_link_launcher.dart": (
            ("import '../../screens/games/games_screen.dart';\n", "", "deep link GamesScreen import"),
            (
                """    case GameLink():
      if (appleStoreRestricted) return;
      await Navigator.of(context, rootNavigator: true).push(
        PageRouteBuilder<void>(
          pageBuilder: (_, animation, secondaryAnimation) => GamesScreen(initialRommLink: link.target),
        ),
      );
""",
                "    case GameLink():\n      return;\n",
                "deep link Games route",
            ),
        ),
        "lib/navigation/profile_session_screen.dart": (
            ("import '../games/game_library_controller.dart';\n", "", "profile GameLibraryController import"),
            ("import '../games/game_models.dart';\n", "", "profile GameLibrary import"),
            (
                """                  provider.bindSteamAdmission((profileId) async {
                    if (appleStoreRestricted || automotiveMediaOnly) return null;
                    if (!context.mounted) return null;
                    final sources = context.read<SourceController>();
                    await sources.ready;
                    if (!context.mounted || sources.profileId != profileId) return null;
                    final generation = sources.generation;
                    final data = await sources.repository.preference(profileId, GameLibraryController.preferenceKey);
                    final credential = GameLibrary.fromJson(data).steamCatalogCredential;
                    if (credential == null || !context.mounted || sources.generation != generation) return null;
                    final clear = await CredentialVault.reveal(credential);
                    return context.mounted && sources.generation == generation && sources.profileId == profileId
                        ? clear
                        : null;
                  });
""",
                "",
                "profile Steam admission closure",
            ),
        ),
        "lib/product/runtime_product_capabilities.dart": (
            ("import '../games/game_models.dart';\n", "", "runtime GameProtocol import"),
            ("import '../games/game_streaming_client.dart';\n", "", "runtime GameStreamingClient import"),
            ("import '../utils/apple_store_profile.dart';\n", "", "Apple Store profile import"),
            (
                """  static Future<void> probeReceivers(ProductEdition edition, {NativeGameStreamingClient? client}) async {
    if (appleStoreRestricted) return;
    final receiver = client ?? NativeGameStreamingClient();
    await Future.wait([
      for (final pair in const [
        (ProductFeature.moonlight, GameProtocol.gameStream),
        (ProductFeature.steamRemotePlay, GameProtocol.steam),
      ])
        if (ProductCapabilities.evaluate(pair.$1, edition).canConfigure)
          _probe(pair.$1, () async => (await receiver.protocolCapabilities(pair.$2)).available),
    ]);
  }
""",
                "  static Future<void> probeReceivers(ProductEdition edition) async {}\n",
                "runtime game receiver probe",
            ),
        ),
        "lib/providers/companion_remote_provider.dart": (
            ("import '../games/steam_internet_host.dart';\n", "", "companion SteamInternetHost import"),
            ("import '../games/steam_internet_tunnel.dart';\n", "", "companion SteamInternetTunnel import"),
            (
                "  SteamInternetHost? _steamInternetHost;\n  final _steamInternetReceivers = <SteamInternetTunnel>{};\n  Future<String?> Function(String profileId)? _steamAdmission;\n",
                "",
                "companion Steam internet fields",
            ),
            (
                """  void bindSteamAdmission(Future<String?> Function(String profileId) read) {
    if (!appleStoreRestricted) _steamAdmission = read;
  }

  Future<SteamInternetTunnel> openSteamInternet(String peerId, {required bool Function() isCurrent}) async {
    if (appleStoreRestricted) throw UnsupportedError('Steam internet is unavailable in Apple Store builds');
    final profile = _cryptoProfileId;
    bool allowed() =>
        !isDisposed &&
        isCurrent() &&
        profile != null &&
        profile == _cryptoProfileId &&
        SettingsService.instance.read(SettingsService.steamInternetForProfile(profile));
    if (!allowed() || steamRelayUri() == null) throw StateError('Steam internet unavailable');
    final code = await RemotePairingStore.remoteCode(profile!, peerId);
    if (!allowed() || code == null) throw const RemotePairingRequired();
    final contexts = await _pairedContexts(code);
    final admission = await _steamAdmission?.call(profile);
    if (!allowed() || admission == null) throw StateError('Link Steam');
    contexts.sort(
      (a, b) => a.id == _lastAuthContextId
          ? -1
          : b.id == _lastAuthContextId
          ? 1
          : 0,
    );
    for (final identity in contexts.take(4)) {
      if (!allowed()) break;
      try {
        final tunnel = await SteamInternetTunnel.connect(identity, host: false, allowed: allowed, admission: admission);
        if (!allowed()) {
          tunnel.close();
          tunnel.path.dispose();
          break;
        }
        _steamInternetReceivers.add(tunnel);
        unawaited(tunnel.done.then((_) => _steamInternetReceivers.remove(tunnel)));
        return tunnel;
      } catch (_) {
        /* best-effort: A different profile identity may own this pairing. */
      }
    }
    throw StateError('Steam internet unavailable');
  }

  void _closeSteamInternet() {
    if (appleStoreRestricted) return;
    _steamInternetHost?.close();
    _steamInternetHost = null;
    for (final tunnel in _steamInternetReceivers) {
      tunnel.close();
    }
    _steamInternetReceivers.clear();
  }
""",
                "",
                "companion Steam internet adapter",
            ),
            (
                "      if (!appleStoreRestricted &&\n          (Platform.isLinux || Platform.isWindows || Platform.isMacOS) &&\n          steamRelayUri() != null) {\n        _steamInternetHost?.close();\n        _steamInternetHost = SteamInternetHost(\n          contexts,\n          () =>\n              !isDisposed &&\n              _cryptoProfileId == profileId &&\n              (_boundActiveProfile == null || _boundActiveProfile!.active?.id == profileId) &&\n              identical(_peerService, peer) &&\n              peer.isServerRunning &&\n              SettingsService.instance.read(SettingsService.steamInternetForProfile(profileId)),\n          () async => _steamAdmission?.call(profileId),\n        );\n      }\n",
                "",
                "companion Steam internet host setup",
            ),
            ("    _steamInternetHost?.close();\n    _steamInternetHost = null;\n", "", "companion Steam internet host close"),
        ),
    }

    # Frozen releases before the TV redesign have neither of these routes.
    # Require both anchors when the new shell is present, even if it is off at runtime.
    if (root / "lib/ng/ng_bootstrap.dart").is_file():
        changes["lib/ng/tv/shell/ng_tv_shell.dart"] = (
            ("import '../games/ng_games_host.dart';\n", "", "TV Games host import"),
            (
                "      NavigationTabId.games => appleStoreRestricted ? const SizedBox.shrink() : NgGamesHost(gamesKey: key),",
                "      NavigationTabId.games => const SizedBox.shrink(),",
                "TV Games tab route",
            ),
        )
        # The configurable sidebar reads and watches Games preferences in
        # two files. Frozen TV releases predate both sets of references.
        shell = "lib/ng/tv/shell/ng_tv_shell.dart"
        destinations = "lib/ng/tv/shell/ng_configured_destinations.dart"
        has_destinations = (root / destinations).is_file()
        has_game_library_reference = "GameLibraryController" in (root / shell).read_text()
        if has_destinations or has_game_library_reference:
            imports = (
                ("import '../../../games/game_library_controller.dart';\n", "", "TV game library import"),
                ("import '../../../games/romm/romm_controller.dart';\n", "", "TV RomM import"),
            )
            changes[shell] += imports + (
                ("          GameLibraryController.preferenceKey,\n", "", "TV game library listener"),
                ("          RommController.preferenceKey,\n", "", "TV RomM listener"),
                ("            remoteConfigured ||\n            _storedDestinations.contains('tab:games'))",
                 "            remoteConfigured)", "TV game connector availability"),
            )
            if has_destinations:
                changes[destinations] = imports + (
                    ("  final games = await read(GameLibraryController.preferenceKey);\n", "", "TV game library read"),
                    ("  final romm = await read(RommController.preferenceKey);\n", "", "TV RomM read"),
                    ("    if (populated(games['hosts']) || games['steamAccountId'] is String || "
                     "populated(romm['connections'])) 'tab:games',\n", "", "TV configured Games destination"),
                )
        changes["lib/ng/tv/settings/pages/ng_set_system.dart"] = (
            ("import '../../games/ng_game_settings_row.dart';\n", "", "TV Games settings import"),
            ("          if (allowGames) const NgGameSettingsRow(),\n", "", "TV Games settings route"),
        )

    originals: dict[Path, bytes] = {}
    receipts: list[dict[str, str]] = []
    filtered_files: dict[Path, bytes] = {}
    for relative, replacements in changes.items():
        path = root / relative
        original = path.read_bytes()
        text = original.decode("utf-8")
        for old, new, label in replacements:
            if label == "profile Steam admission closure":
                # Frozen builds predate the Automotive exclusion. Accept exactly
                # one known closure and reject partial, mixed or duplicate routes.
                legacy = old.replace("appleStoreRestricted || automotiveMediaOnly", "appleStoreRestricted")
                if text.count("provider.bindSteamAdmission(") != 1:
                    raise ValueError("Apple Store source filter expected one profile Steam admission closure")
                if legacy in text:
                    old = legacy
            text = _replace_once(text, old, new, label=label)
        if relative == "lib/providers/companion_remote_provider.dart":
            close_call = "    _closeSteamInternet();\n"
            count = text.count(close_call)
            if count != 2:
                raise ValueError(f"Apple Store source filter expected two Steam internet close calls, found {count}")
            text = text.replace(close_call, "")
        filtered = text.encode("utf-8")
        originals[path] = original
        filtered_files[path] = filtered
        receipts.append({
            "path": relative,
            "source_sha256": hashlib.sha256(original).hexdigest(),
            "filtered_sha256": hashlib.sha256(filtered).hexdigest(),
        })

    try:
        for path, filtered in filtered_files.items():
            path.write_bytes(filtered)
    except BaseException as error:
        # Callers cannot receive the restore map until this function returns.
        # Roll back any earlier writes here so a failed filter never strands a
        # partially restricted source tree for a retry in the same workspace.
        try:
            restore_apple_store_source_filter(originals)
        except BaseException as restore_error:
            error.add_note(f"Apple Store source filter rollback also failed: {restore_error}")
        raise
    return originals, {"schema_version": 1, "profile": "apple-store-restricted", "files": receipts}


def restore_apple_store_source_filter(originals: dict[Path, bytes]) -> None:
    for path, original in originals.items():
        path.write_bytes(original)
