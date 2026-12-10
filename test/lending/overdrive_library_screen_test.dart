import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/focus/input_mode_tracker.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/screens/lending/overdrive_library_screen.dart';
import 'package:plezy/screens/lending/overdrive_partner_screen.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/sources/source_controller.dart';
import 'package:plezy/sources/source_database.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:provider/provider.dart';

import '../sources/fixtures/memory_sources.dart';
import '../test_helpers/prefs.dart';

const _library = {'id': 'city-library', 'name': 'City Public Library', 'integration': false, 'brand': 'libby'};
const _book = '49aeab0c-f726-441a-b17e-5595780e3f77';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SourceDatabase database;
  late MemorySources sources;
  late Directory directory;

  setUp(() async {
    resetSharedPreferencesForTest();
    await SettingsService.getInstance();
    LocaleSettings.setLocaleSync(AppLocale.en);
    directory = await Directory.systemTemp.createTemp('pleazyng-overdrive-ui-');
    database = SourceDatabase(NativeDatabase.memory());
    sources = MemorySources(
      SourceRepository(
        database,
        protect: (text) async => base64Encode(utf8.encode(text)),
        reveal: (text) async => utf8.decode(base64Decode(text)),
      ),
      directory,
    );
    // Initialize Drift's native engine before the widget test's fake-async zone.
    await sources.repository.privatePreference('alice', 'overdrive-account-v1');
  });
  tearDown(() async {
    sources.dispose();
    await database.close();
    await directory.delete(recursive: true);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<SourceController>.value(
        value: sources,
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const OverDriveLoansScreen(),
          ),
        ),
      ),
    );
  }

  Future<void> until(WidgetTester tester, Finder finder) async {
    for (var attempt = 0; attempt < 50 && finder.evaluate().isEmpty; attempt++) {
      // Native database work can complete outside fake async even though the
      // HTTP provider is fully mocked. Allow that work to return before pumping.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(
      finder,
      findsWidgets,
      reason: tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).whereType<String>().join(' | '),
    );
    expect(tester.takeException(), isNull);
  }

  testWidgets('normal setup hides raw credentials and exposes a separate explicit partner route at large text', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.pumpAndSettle();
    expect(find.text(t.lending.overdriveSignInHelp), findsOneWidget);
    expect(find.text(t.lending.overdriveRelayRequired), findsOneWidget);
    expect(find.text(t.lending.patronAccessToken), findsNothing);
    expect(find.text(t.lending.reserveId), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.text(t.lending.overdrivePartnerHelp), findsNothing);
    final advanced = find.text(t.lending.overdrivePartnerTools);
    await tester.ensureVisible(advanced);
    await tester.pumpAndSettle();
    await tester.tap(advanced);
    await tester.pumpAndSettle();
    expect(find.text(t.lending.overdrivePartnerHelp), findsOneWidget);
    expect(find.text(t.lending.patronAccessToken), findsNothing);
    final connect = find.widgetWithText(OutlinedButton, t.common.connect);
    await tester.ensureVisible(connect);
    await tester.pumpAndSettle();
    await tester.tap(connect);
    await tester.pumpAndSettle();
    expect(find.byType(OverDrivePartnerScreen), findsOneWidget);
    expect(find.text(t.lending.patronAccessToken), findsOneWidget);
    expect(find.text(t.lending.useIntegrationPatronApi), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('hosted library sign-in reaches searchable catalog without asking for a token or reserve ID', (
    tester,
  ) async {
    await SettingsService.instance.write(SettingsService.userRelayBaseUrl, 'https://relay.example');
    final result = Completer<http.Response>();
    final requests = <http.Request>[];
    final callback = 'https://relay.example/auth/overdrive/callback?state=${'b' * 64}';
    Future<http.Response> respond(http.Request request) async {
      requests.add(request);
      if (request.url.host == 'relay.example') {
        switch (request.url.path) {
          case '/auth/overdrive/libraries':
            return http.Response(
              jsonEncode({
                'libraries': [_library],
              }),
              200,
            );
          case '/auth/overdrive/start':
            expect(jsonDecode(request.body), {'library': 'city-library'});
            return http.Response(
              jsonEncode({
                'session': 'a' * 64,
                'library': _library,
                'expiresIn': 600,
                'url': Uri.https('oauth-patron.overdrive.com', '/device/initiate', {
                  'client_id': 'approved-library-client',
                  'website_id': '100300',
                  'redirect_url': callback,
                  'abandon_url': '$callback&error=access_denied',
                  'error_url': '$callback&error=failed',
                }).toString(),
              }),
              200,
            );
          case '/auth/overdrive/result':
            expect(request.headers['authorization'], 'Bearer ${'a' * 64}');
            return result.future;
        }
      }
      expect(request.headers['authorization'], 'Bearer patron-access');
      if (request.url.host == 'patron.api.overdrive.com' && request.url.path == '/v1/patrons/me') {
        return http.Response(jsonEncode({'collectionToken': 'approved-library-collection'}), 200);
      }
      expect(request.url.host, 'api.overdrive.com');
      expect(request.url.path, '/v1/collections/approved-library-collection/products');
      return http.Response(
        jsonEncode({
          'products': [
            {
              'id': _book,
              'title': 'A book to borrow',
              'primaryCreator': {'name': 'The Author'},
            },
          ],
          'totalItems': 1,
        }),
        200,
      );
    }

    await http.runWithClient(() async {
      await pumpApp(tester);
      await until(tester, find.widgetWithText(FilledButton, t.lending.overdriveSignIn));
      expect(find.text(t.lending.patronAccessToken), findsNothing);
      expect(find.text(t.lending.reserveId), findsNothing);
      expect(find.byType(TextField), findsNothing);
      final signIn = find.widgetWithText(FilledButton, t.lending.overdriveSignIn);
      await tester.ensureVisible(signIn);
      await tester.pumpAndSettle();
      await tester.tap(signIn);
      await until(tester, find.text(t.lending.overdriveOpenSignIn));
      expect(find.text(t.lending.overdriveAuthorize), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      result.complete(
        http.Response(
          jsonEncode({
            'library': _library,
            'accessToken': 'patron-access',
            'refreshToken': 'patron-refresh',
            'expiresIn': 3600,
          }),
          200,
        ),
      );
      await until(tester, find.text('A book to borrow'));
      await tester.pumpAndSettle();
      expect(find.text(t.lending.overdriveCatalog), findsOneWidget);
      expect(find.text(t.lending.overdriveLoans), findsOneWidget);
      expect(find.text(t.lending.overdriveHolds), findsOneWidget);
      expect(find.text(t.lending.search), findsOneWidget);
      expect(find.text(t.lending.patronAccessToken), findsNothing);
      expect(find.text(t.lending.reserveId), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      final borrow = find.widgetWithText(FilledButton, t.lending.overdriveBorrow);
      await tester.ensureVisible(borrow);
      await tester.pumpAndSettle();
      expect(borrow.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(requests.where((request) => request.url.path == '/auth/overdrive/start'), hasLength(1));
      expect(requests.every((request) => !request.followRedirects), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => MockClient(respond));
  });
}
