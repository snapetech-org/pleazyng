import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/focus/focusable_button.dart';
import 'package:plezy/focus/input_mode_tracker.dart';
import 'package:plezy/games/game_artwork.dart';
import 'package:plezy/games/game_models.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/ng/tv/focus/ng_focus_scope.dart';
import 'package:plezy/ng/core/memory/ng_memory_store.dart';
import 'package:plezy/ng/tv/shell/ng_rail_entries.dart';
import 'package:plezy/ng/tv/shell/ng_shell_frame.dart';
import 'package:plezy/screens/games/game_library_view.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/utils/platform_detector.dart';
import 'package:plezy/widgets/overlay_sheet.dart';

import '../test_helpers/prefs.dart';

class _Artwork extends GameArtworkLoader {
  @override
  Future<Uint8List?> loadSteam(int appId) async => null;
}

/// The Games header on the TV layout: two named buttons instead of five bare icons, nothing lost.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final host = GameHost(id: '101', name: 'Steambox', address: '192.168.1.10', protocol: GameProtocol.steam);
  final library = GameLibrary(
    hosts: [host],
    steamCatalog: [SteamCatalogGame(appId: 620, name: 'Portal 2')],
    steamAccountId: '76561198000000000',
    steamCatalogAvailable: true,
    games: [StreamGame(hostKey: host.key, id: '620', name: 'Portal 2')],
  );
  final log = <String>[];
  late _Artwork artwork;
  late FocusNode first;

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    log.clear();
    artwork = _Artwork();
    first = FocusNode();
  });
  tearDown(() {
    artwork.dispose();
    first.dispose();
    TvDetectionService.debugSetAppleTVOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
  });

  Widget view() => GameLibraryView(
    library: library,
    canStream: true,
    artwork: artwork,
    firstFocus: first,
    onConnections: () => log.add('connections'),
    onSettings: () => log.add('settings'),
    onHelp: () => log.add('help'),
    onMoonlightWeb: () => log.add('moonlight'),
    onSteamWeb: () => log.add('steam'),
    onLink: () {},
    onRefresh: () {},
    onPlay: (_) {},
    onDetails: (_) {},
    onFavorite: (_) {},
    onMiniPlayer: (_) {},
  );

  Future<void> mount(WidgetTester tester, {required bool tv, bool shell = false}) async {
    TvDetectionService.debugSetAppleTVOverride(tv);
    PlatformDetector.debugSetIsDesktopOSOverride(!tv);
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: !shell),
            child: child!,
          ),
          home: Scaffold(
            body: OverlaySheetHost(
              canPop: false,
              onBack: () {},
              child: shell
                  ? NgFocusScope(
                      memory: NgRouteMemory(),
                      child: NgShellFrame(
                        entries: const [
                          NgRailEntry(id: 'tab:discover', action: NgRailAction.tab, label: 'Home'),
                          NgRailEntry(id: 'tab:games', action: NgRailAction.tab, label: 'Games'),
                        ],
                        currentEntryId: 'tab:games',
                        homeEntryId: 'tab:discover',
                        content: view(),
                        onChoose: (_) {},
                        onGoHome: () {},
                        onBackAtHome: () {},
                        onContentNeedsFocus: () => log.add('needs-focus'),
                        profileMenuTitle: 'Profile',
                        profileMenu: () => const [],
                      ),
                    )
                  : view(),
            ),
          ),
        ),
      ),
    );
    InputModeTracker.reportNonPointerInput();
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.ancestor(of: find.text(label), matching: find.byType(FocusableButton));

  bool focusIn(WidgetTester tester, String label) {
    final at = FocusManager.instance.primaryFocus?.context;
    if (at == null) return false;
    final target = tester.element(button(label));
    var inside = at == target;
    at.visitAncestorElements((e) {
      if (e == target) inside = true;
      return !inside;
    });
    return inside;
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  /// Walks Up from the page to the header, then Right to Options.
  Future<void> goToOptions(WidgetTester tester) async {
    first.requestFocus();
    await tester.pumpAndSettle();
    for (var i = 0; i < 8 && !focusIn(tester, t.games.connections) && !focusIn(tester, t.common.options); i++) {
      await press(tester, LogicalKeyboardKey.arrowUp);
    }
    if (!focusIn(tester, t.common.options)) await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focusIn(tester, t.common.options), isTrue, reason: 'reached Options with the D-pad');
  }

  testWidgets('pointer layouts keep the five header icons', (tester) async {
    await mount(tester, tv: false);
    for (final tip in [
      t.games.moonlightWeb,
      t.games.steamWebPlayer,
      t.games.connections,
      t.games.streamSettings,
      t.games.help,
    ]) {
      expect(find.byTooltip(tip), findsOneWidget, reason: tip);
    }
    expect(find.text(t.common.options), findsNothing);
  });

  testWidgets('TV: Game connections and Options by name; Options lists the rest and runs it', (tester) async {
    await mount(tester, tv: true);
    expect(find.byTooltip(t.games.help), findsNothing);
    expect(button(t.games.connections), findsOneWidget);
    expect(button(t.common.options), findsOneWidget);

    await goToOptions(tester);
    await press(tester, LogicalKeyboardKey.select);
    for (final label in [t.games.moonlightWeb, t.games.steamWebPlayer, t.games.streamSettings, t.games.help]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.text(t.games.streamSettings));
    await tester.pumpAndSettle();
    expect(log, ['settings']);
  });

  testWidgets('TV: closing Options without a choice gives the highlight back to it', (tester) async {
    await mount(tester, tv: true);
    await goToOptions(tester);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.text(t.games.help), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text(t.games.help), findsNothing);
    expect(focusIn(tester, t.common.options), isTrue, reason: 'not lost, and not on another control');
    // And the page still answers the D-pad from there.
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusIn(tester, t.games.connections), isTrue);
    expect(log, isEmpty);
  });

  testWidgets('TV, inside the shell: the Back key closes Options and the highlight is back on it', (tester) async {
    await mount(tester, tv: true, shell: true);
    await goToOptions(tester);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.text(t.games.help), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text(t.games.help), findsNothing);
    expect(focusIn(tester, t.common.options), isTrue, reason: 'not lost, and not on another control');
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusIn(tester, t.games.connections), isTrue);
  });
}
