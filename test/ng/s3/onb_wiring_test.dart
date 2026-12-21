import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/navigation/ui_hooks.dart';
import 'package:plezy/ng/tv/kit/ng_kit_theme.dart';
import 'package:plezy/ng/tv/onboarding/ng_onb_hooks.dart';
import 'package:plezy/ng/tv/onboarding/ng_onb_page.dart';
import 'package:plezy/ng/tv/onboarding/ng_onb_routes.dart';
import 'package:plezy/ng/tv/onboarding/ng_plex_link.dart';
import 'package:plezy/ng/tv/onboarding/ng_profiles.dart';
import 'package:plezy/ng/tv/onboarding/ng_srv.dart';
import 'package:plezy/profiles/profile.dart';
import 'package:plezy/screens/auth/plex_pin_auth_flow.dart';
import 'package:plezy/screens/profile/add_local_profile_screen.dart';
import 'package:plezy/screens/settings/add_connection_screen.dart';
import 'package:plezy/widgets/focused_scroll_scaffold.dart';
import 'package:plezy/widgets/profile_switching_overlay.dart';

import '../harness/ng_tv_harness.dart';
import '../kit/kit_board.dart' show loadNgFonts;

Profile _local(String id, String name) => Profile.local(id: id, displayName: name, createdAt: DateTime(2026));

void main() {
  setUpAll(loadNgFonts);
  setUp(() {
    NgKit.debugFreezeMotion = true;
    UiHooks.tvScreens = ngTvScreens;
    UiHooks.plexPinWait = buildS3PlexPinWait;
  });
  tearDown(() {
    NgKit.debugFreezeMotion = false;
    UiHooks.reset();
  });

  testWidgets('Add a connection shows the S3 page, not the legacy list', (tester) async {
    await pumpNgTv(tester, const AddConnectionScreen());
    expect(find.byType(NgAddConnection), findsOneWidget);
    for (final product in ['Jellyfin', 'Emby']) {
      expect(find.text(t.auth.connectToMediaBrowser(product: product)), findsOneWidget);
    }
    expect(find.byType(FocusedScrollScaffold), findsNothing);
  });

  testWidgets('New profile uses the screen name field and hides picture and Kids', (tester) async {
    await pumpNgTv(tester, const AddLocalProfileScreen());
    expect(find.byType(NgNewProfile), findsOneWidget);
    expect(find.text(t.ng.s3.srv.picture), findsNothing);
    expect(find.text(t.ng.s3.srv.kidsProfile), findsNothing);
    expect(find.text(t.ng.s3.srv.pinOff), findsOneWidget);
  });

  testWidgets('the Plex flow shows the link page while its service starts (no legacy buttons)', (tester) async {
    await pumpNgTv(tester, PlexPinAuthFlow(onTokenReceived: (_) async {}, initializeService: false));
    expect(find.byType(NgPlexLink), findsOneWidget);
    expect(find.text(t.ng.s3.onb.gettingCode), findsOneWidget);
  });

  testWidgets('the link page counts down to the code expiry', (tester) async {
    NgClock.debugNow = () => DateTime(2026, 12, 10, 20);
    addTearDown(() => NgClock.debugNow = null);
    await pumpNgTv(
      tester,
      Builder(
        builder: (context) => buildS3PlexPinWait(
          context,
          PlexPinWaitRequest(
            code: 'K7QX',
            authUrl: 'https://plex.tv/link',
            onRetry: () {},
            onCancel: () {},
            expiresAt: DateTime(2026, 12, 10, 20, 4, 30),
          ),
        ),
      ),
    );
    expect(find.text(t.ng.s3.onb.waitingRunsOut(time: '4:30')), findsOneWidget);
  });

  testWidgets('the switching overlay is the S3 page', (tester) async {
    await pumpNgTv(tester, const Stack(children: [SizedBox.expand(), ProfileSwitchingOverlay()]));
    expect(find.byType(NgOnbPage), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('picking a profile switches and names it while switching', (tester) async {
    final profiles = [_local('a', 'Alex'), _local('b', 'Sam')];
    Profile? picked;
    var switching = false;
    late StateSetter set;
    await pumpNgTv(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          set = setState;
          return ngTvScreens.profilePicker!(
            context,
            TvProfilePickerRequest(
              profiles: profiles,
              activeId: 'a',
              loading: false,
              switching: switching,
              requireSelection: false,
              avatarUrlFor: (_) => null,
              onPick: (p) => picked = p,
              onAdd: () {},
              onManage: (_) {},
              onShowLink: (_) {},
              onDelete: (_) {},
              onSignOut: (_) {},
            ),
          )!;
        },
      ),
    );
    expect(find.byType(NgProfilePicker), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(picked?.id, 'b');
    set(() => switching = true);
    await tester.pumpAndSettle();
    expect(find.byType(NgSwitchingProfile), findsOneWidget);
    expect(find.text(t.ng.s3.onb.switchingTo(name: 'Sam')), findsOneWidget);
  });

  testWidgets('borrowing ticks one connection and Save borrows it', (tester) async {
    String? borrowed;
    await pumpNgTv(
      tester,
      Builder(
        builder: (context) => ngTvScreens.borrowConnection!(
          context,
          TvBorrowConnectionRequest(
            profileName: 'Kids',
            loading: false,
            failed: false,
            busy: false,
            onRetry: () {},
            candidates: [
              for (final (owner, label) in [('Alex', 'Tower'), ('Sam', 'Den server')])
                TvBorrowCandidate(
                  ownerName: owner,
                  ownerId: owner,
                  label: label,
                  backend: MediaBackend.plex,
                  onBorrow: () => borrowed = label,
                ),
            ],
          ),
        )!,
      ),
    );
    expect(find.byType(NgBorrowConnection), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.select);
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    await pressKey(tester, LogicalKeyboardKey.select);
    await tester.tap(find.text(t.ng.s3.kit.save));
    await tester.pumpAndSettle();
    expect(borrowed, 'Den server');
  });

  testWidgets('borrowing with nothing to lend says so', (tester) async {
    await pumpNgTv(
      tester,
      Builder(
        builder: (context) => ngTvScreens.borrowConnection!(
          context,
          TvBorrowConnectionRequest(
            profileName: 'Kids',
            loading: false,
            failed: false,
            busy: false,
            onRetry: () {},
            candidates: const [],
          ),
        )!,
      ),
    );
    expect(find.text(t.profiles.borrowEmpty), findsOneWidget);
  });

  testWidgets('the access gate offers unlock and restore, unlock dimmed without a price', (tester) async {
    var restored = false;
    await pumpNgTv(
      tester,
      Builder(
        builder: (context) => ngTvScreens.accessGate!(
          context,
          TvAccessGateRequest(
            loading: false,
            trialEnded: true,
            description: 'Your trial has ended.',
            onRestore: () => restored = true,
          ),
        )!,
      ),
    );
    expect(find.text(t.ng.s3.onb.unlockForGood), findsOneWidget);
    expect(find.text(t.appAccess.loadingPrice), findsOneWidget);
    await tester.tap(find.text(t.ng.s3.onb.restorePurchase));
    await tester.pumpAndSettle();
    expect(restored, isTrue);
  });

  testWidgets('starting shows the status until a server is named', (tester) async {
    await pumpNgTv(
      tester,
      Builder(
        builder: (context) =>
            ngTvScreens.starting!(context, const TvStartingRequest(status: 'Loading your profiles', servers: []))!,
      ),
    );
    expect(find.text('Loading your profiles'), findsOneWidget);
  });

  testWidgets('a list page shows information rows and action rows', (tester) async {
    var opened = false;
    await pumpNgTv(
      tester,
      Builder(
        builder: (context) => ngTvScreens.listPage!(
          context,
          TvListPageRequest(
            name: 'household-setup',
            title: 'Household setup',
            sections: [
              const TvListSection(
                rows: [TvListRow(icon: 'check', label: 'Alex', caption: '1 / 1')],
              ),
              TvListSection(
                rows: [TvListRow(icon: 'link', label: 'Add a connection', onPressed: () => opened = true)],
              ),
            ],
          ),
        )!,
      ),
    );
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(opened, isTrue, reason: 'focus starts on the first action row, past the information row');
  });
}
