import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/ng/tv/kit/ng_transient.dart';

import '../harness/ng_tv_harness.dart';

class _BottomControls extends StatefulWidget {
  const _BottomControls();

  @override
  State<_BottomControls> createState() => _BottomControlsState();
}

class _BottomControlsState extends State<_BottomControls> with NgRaisesToasts {
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// The app-wide toast sits at the bottom of a page, and above the controls of a player while one is on screen.
void main() {
  Future<double> gapBelowToast(WidgetTester tester, {required bool player}) async {
    final host = GlobalKey<NgToastHostState>();
    await pumpNgTv(
      tester,
      NgToastHost(
        key: host,
        raisedOverControls: true,
        child: player ? const _BottomControls() : const SizedBox.expand(),
      ),
    );
    host.currentState!.show(const NgToast('Added to Watchlist'));
    await tester.pump();
    final gap = tester.getRect(find.byKey(host)).bottom - tester.getRect(find.byType(NgToastView)).bottom;
    await tester.pump(const Duration(seconds: 7));
    return gap;
  }

  testWidgets('a page without bottom controls shows the toast low', (tester) async {
    expect(NgRaisesToasts.active, isFalse);
    expect(await gapBelowToast(tester, player: false), 39);
  });

  testWidgets('a player lifts it clear of the controls, and gives the place back when it closes', (tester) async {
    expect(await gapBelowToast(tester, player: true), 120);
    expect(NgRaisesToasts.active, isTrue);
    expect(await gapBelowToast(tester, player: false), 39);
    expect(NgRaisesToasts.active, isFalse);
  });

  testWidgets('an already visible app toast moves with a nested route transition', (tester) async {
    final host = GlobalKey<NgToastHostState>();
    final playerRouteCurrent = ValueNotifier(false);
    addTearDown(playerRouteCurrent.dispose);
    await pumpNgTv(
      tester,
      NgToastHost(
        key: host,
        raisedOverControls: true,
        child: ValueListenableBuilder<bool>(
          valueListenable: playerRouteCurrent,
          builder: (context, current, _) => TickerMode(
            enabled: current,
            child: Offstage(offstage: !current, child: const _BottomControls()),
          ),
        ),
      ),
    );
    host.currentState!.show(const NgToast('Added to Watchlist'));
    await tester.pump();
    expect(tester.getRect(find.byKey(host)).bottom - tester.getRect(find.byType(NgToastView)).bottom, 39);

    playerRouteCurrent.value = true;
    await tester.pump();
    await tester.pump();
    expect(tester.getRect(find.byKey(host)).bottom - tester.getRect(find.byType(NgToastView)).bottom, 120);

    playerRouteCurrent.value = false;
    await tester.pump();
    await tester.pump();
    expect(tester.getRect(find.byKey(host)).bottom - tester.getRect(find.byType(NgToastView)).bottom, 39);
  });
}
