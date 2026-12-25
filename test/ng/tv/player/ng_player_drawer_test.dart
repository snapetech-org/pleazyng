import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/ng/tv/player/ng_player_drawer.dart';

import '../../harness/ng_tv_harness.dart';

void main() {
  testWidgets('stock tiles in the player drawer paint focus on a Material inside the drawer panel', (tester) async {
    late BuildContext ctx;
    await pumpNgTv(
      tester,
      Builder(
        builder: (context) {
          ctx = context;
          return const SizedBox();
        },
      ),
    );
    unawaited(
      showNgPlayerDrawer(
        ctx,
        builder: (_) => const ListTile(key: ValueKey('tile'), title: Text('Row')),
      ),
    );
    await tester.pumpAndSettle();

    // The tile's ink goes on its nearest Material. That Material must sit inside the drawer's panel colour, or
    // the focus fill is drawn underneath it and no row ever looks focused.
    final tile = find.byKey(const ValueKey('tile'));
    final nearest = tester.widget<Material>(find.ancestor(of: tile, matching: find.byType(Material)).first);
    expect(nearest.type, MaterialType.transparency);
    final panel = find.ancestor(of: tile, matching: find.byType(DecoratedBox));
    expect(
      find.descendant(of: panel.first, matching: find.byWidget(nearest)),
      findsOneWidget,
      reason: 'the Material is above the panel colour',
    );
  });
}
