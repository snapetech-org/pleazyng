import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/ng/core/memory/ng_memory_store.dart';
import 'package:plezy/ng/tv/focus/ng_focus_scope.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/navigation/ui_hooks.dart';
import 'package:plezy/ng/tv/kit/ng_kit_theme.dart';
import 'package:plezy/ng/tv/kit/ng_text_input.dart';
import 'package:plezy/ng/tv/onboarding/ng_onb_forms.dart';
import 'package:plezy/ng/tv/onboarding/ng_onb_hooks.dart';
import 'package:plezy/ng/tv/onboarding/ng_profiles.dart';
import 'package:plezy/ng/tv/onboarding/ng_welcome.dart';
import 'package:plezy/screens/auth_screen.dart';
import 'package:plezy/screens/profile/pin_entry_dialog.dart';
import 'package:plezy/utils/apple_store_profile.dart';
import 'package:plezy/utils/platform_detector.dart';
import 'package:plezy/widgets/backend_badge.dart';

import '../harness/ng_tv_harness.dart';
import '../kit/kit_board.dart' show loadNgFonts;

Future<void> _tap(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(key);
  await tester.pump();
  await tester.sendKeyUpEvent(key);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 300));
}

Widget _openTvForm(WidgetBuilder formBuilder) => Builder(
  builder: (homeContext) => TextButton(
    key: const ValueKey('open-tv-form'),
    onPressed: () => Navigator.of(homeContext).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NgFocusScope(
          memory: NgRouteMemory(),
          child: Builder(builder: formBuilder),
        ),
      ),
    ),
    child: const Text('Home route'),
  ),
);

void main() {
  setUpAll(loadNgFonts);
  setUp(() => NgKit.debugFreezeMotion = true);
  tearDown(() => NgKit.debugFreezeMotion = false);

  testWidgets('TV sign-in exposes independent sources, capabilities and privacy in the real auth flow', (tester) async {
    UiHooks.tvAuthFrame = buildS3TvAuthFrame;
    UiHooks.tvAuthChoices = buildS3TvAuthChoices;
    addTearDown(UiHooks.reset);
    await pumpNgTv(tester, TranslationProvider(child: const AuthScreen(initializeServices: false)));
    await tester.pumpAndSettle();
    for (final label in [
      t.downloads.music,
      t.podcasts.title,
      t.navigation.liveTv,
      t.productCapabilities.title,
      t.ng.s3.onb.privacy,
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    final welcome = tester.widget<NgWelcome>(find.byType(NgWelcome));
    expect(welcome.privacy, isNotNull);
    expect(welcome.choices.first.onPressed, isNull, reason: 'Plex is still initializing');
    for (final row in welcome.choices.skip(1)) {
      expect(row.onPressed, isNotNull, reason: row.label);
    }
    final games = !appleStoreRestricted && PlatformDetector.supportsGameLibrary();
    expect(find.text(t.games.title), games ? findsOneWidget : findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a remote reaches the last independent source even in a scrolling list', (tester) async {
    final pressed = <String>[];
    final choices = [
      for (var n = 0; n < 5; n++)
        TvAuthChoice(
          label: 'Server $n',
          badge: const BackendBadge(backend: MediaBackend.plex),
          onPressed: () {},
        ),
      TvAuthChoice(label: 'Plex', primary: true, onPressed: () => pressed.add('plex')),
      for (final destination in TvAuthDestination.values)
        TvAuthChoice(label: destination.name, destination: destination, onPressed: () => pressed.add(destination.name)),
    ];
    const error = 'Server unavailable';
    await pumpNgTv(tester, Builder(builder: (context) => buildS3TvAuthChoices(context, choices, error)));
    expect(find.text(error).hitTestable(), findsOneWidget);
    for (var n = 0; n < 5; n++) {
      await _tap(tester, LogicalKeyboardKey.arrowDown);
    }
    for (final destination in TvAuthDestination.values) {
      await _tap(tester, LogicalKeyboardKey.arrowDown);
      await _tap(tester, LogicalKeyboardKey.select);
      expect(pressed.last, destination.name);
    }
    expect(find.text(TvAuthDestination.capabilities.name).hitTestable(), findsOneWidget);
  });

  testWidgets('the welcome page maps the auth choices and opens Jellyfin and Emby directly', (tester) async {
    final pressed = <String>[];
    TvAuthChoice choice(String label, {MediaBackend? backend, bool primary = false, bool quiet = false}) =>
        TvAuthChoice(
          label: label,
          onPressed: () => pressed.add(label),
          badge: backend == null ? null : BackendBadge(backend: backend),
          primary: primary,
          quiet: quiet,
        );
    final choices = [
      choice('Sign in with Plex', backend: MediaBackend.plex, primary: true),
      choice('Jellyfin', backend: MediaBackend.jellyfin),
      choice('Emby', backend: MediaBackend.emby),
      choice('Direct Plex', backend: MediaBackend.plex),
      choice('Use files'),
      choice('Privacy policy', quiet: true),
    ];
    await pumpNgTv(tester, Builder(builder: (context) => buildS3TvAuthChoices(context, choices, null)));
    expect(tester.takeException(), isNull);
    for (final label in ['Plex', 'Plex server by address', 'Jellyfin', 'Emby', 'Files on this TV or your network']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('With Plex, what happens next'), findsOneWidget);

    await _tap(tester, LogicalKeyboardKey.select);
    expect(pressed, ['Sign in with Plex'], reason: 'focus starts on Plex');

    await _tap(tester, LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.text('With a server address, what happens next'), findsOneWidget, reason: 'the steps follow focus');
    await _tap(tester, LogicalKeyboardKey.arrowDown);
    await _tap(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(pressed, ['Sign in with Plex', 'Jellyfin']);
    await _tap(tester, LogicalKeyboardKey.arrowDown);
    await _tap(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(pressed, ['Sign in with Plex', 'Jellyfin', 'Emby']);
  });

  testWidgets('the frame shows the signing-in page for the progress body', (tester) async {
    await pumpNgTv(tester, Builder(builder: (context) => buildS3TvAuthFrame(context, const Text('legacy'))));
    expect(find.text('legacy'), findsNothing);
    expect(find.byType(NgSigningIn), findsOneWidget);
  });

  testWidgets('the Plex link starts on Other ways to connect; Back is Other ways too', (tester) async {
    var cancels = 0, retries = 0;
    await pumpNgTv(
      tester,
      Builder(
        builder: (context) => buildS3PlexPinWait(
          context,
          PlexPinWaitRequest(
            code: 'AB12',
            authUrl: 'https://plex.tv/link',
            onRetry: () => retries++,
            onCancel: () => cancels++,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('A'), findsOneWidget);
    await _tap(tester, LogicalKeyboardKey.select);
    expect(cancels, 1);
    expect(retries, 0);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(cancels, 2);
  });

  testWidgets('the PIN starts on 5 and checks on the fourth digit', (tester) async {
    final tried = <String>[];
    bool? done;
    await pumpNgTv(
      tester,
      NgPinPanel(
        profile: const NgProfileEntry(id: 'sam', name: 'Sam', locked: true),
        check: (pin) async {
          tried.add(pin);
          return pin == '5555' ? const NgPinResult.ok() : const NgPinResult.wrong('2 tries left');
        },
        onDone: (ok) => done = ok,
      ),
    );
    for (var i = 0; i < 4; i++) {
      await _tap(tester, LogicalKeyboardKey.select);
    }
    expect(tried, ['5555'], reason: 'the ring starts on 5');
    expect(done, isTrue);
  });

  testWidgets('the Jellyfin form closes its keyboard before Back leaves the route', (tester) async {
    var backs = 0;
    await pumpNgTv(
      tester,
      _openTvForm(
        (formContext) => NgMediaBrowserForm(
          title: 'Connect Jellyfin or Emby',
          onConnect: (a, u, p) async => null,
          onBack: () {
            backs++;
            Navigator.of(formContext).pop();
          },
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open-tv-form')));
    await tester.pumpAndSettle();
    expect(find.byType(NgFormKeyboard), findsNothing);
    await _tap(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byType(NgFormKeyboard), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(NgFormKeyboard), findsNothing);
    expect(backs, 0);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(backs, 1);
    expect(find.text('Home route'), findsOneWidget);
    expect(find.text('Connect Jellyfin or Emby'), findsNothing);
  });

  testWidgets('Plex by address Back leaves its route after the page intercepts it', (tester) async {
    var backs = 0;
    await pumpNgTv(
      tester,
      _openTvForm(
        (formContext) => NgPlexByAddress(
          found: const [],
          onConnect: (address, token) async => null,
          onBack: () {
            backs++;
            Navigator.of(formContext).pop();
          },
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open-tv-form')));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(backs, 1);
    expect(find.text('Home route'), findsOneWidget);
    expect(find.text(t.ng.s3.onb.plexAddress), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the profile picker starts on the profile used last', (tester) async {
    NgProfileEntry? picked;
    await pumpNgTv(
      tester,
      NgProfilePicker(
        profiles: const [
          NgProfileEntry(id: 'a', name: 'Alex'),
          NgProfileEntry(id: 'b', name: 'Sam'),
          NgProfileEntry(id: 'c', name: 'Kids'),
        ],
        initialId: 'b',
        onPick: (p) => picked = p,
      ),
    );
    await _tap(tester, LogicalKeyboardKey.select);
    expect(picked?.name, 'Sam');
  });

  testWidgets('the PIN seam shows the PIN panel and hands back the digits', (tester) async {
    UiHooks.pinEntry = buildS3PinEntry;
    addTearDown(() => UiHooks.pinEntry = null);
    late BuildContext context;
    await pumpNgTv(
      tester,
      Builder(
        builder: (c) => SizedBox.expand(child: Text('home', key: ValueKey(context = c))),
      ),
    );
    String? pin = 'unset';
    final pending = showPinEntryDialog(context, 'Sam', errorMessage: 'Incorrect PIN').then((v) => pin = v);
    await tester.pumpAndSettle();
    expect(find.byType(NgPinPanel), findsOneWidget);
    expect(find.text('Incorrect PIN'), findsOneWidget, reason: 'the caller message replaces the wrong line');
    for (var i = 0; i < 4; i++) {
      await _tap(tester, LogicalKeyboardKey.select);
    }
    await tester.pumpAndSettle();
    await pending;
    expect(pin, '1111', reason: 'after a wrong PIN the ring starts on 1');
    expect(find.byType(NgPinPanel), findsNothing);
  });
}
