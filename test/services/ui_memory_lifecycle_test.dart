import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/ui_memory_lifecycle.dart';
import 'package:plezy/widgets/visibility_aware_image.dart';

void main() {
  test('unfocused windows and PiP remain visible; hidden states reclaim UI', () {
    expect(hasVisibleUi(null), isTrue);
    expect(hasVisibleUi(AppLifecycleState.resumed), isTrue);
    expect(hasVisibleUi(AppLifecycleState.inactive), isTrue);
    for (final state in [AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.detached]) {
      expect(hasVisibleUi(state), isFalse);
    }
  });

  testWidgets('hidden teardown disposes image ownership and restores only the image subtree', (tester) async {
    final lifecycle = UiMemoryLifecycle();
    var created = 0, disposed = 0, trims = 0;
    final visibility = <bool>[];
    lifecycle.start(onVisibility: visibility.add, trim: () => trims++);
    addTearDown(lifecycle.stop);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Column(
            children: [
              const TextField(),
              VisibilityAwareImage(
                visibility: lifecycle,
                builder: (_) => _ImageOwner(onCreate: () => created++, onDispose: () => disposed++),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'preserve view state');
    lifecycle.didChangeAppLifecycleState(AppLifecycleState.inactive);
    await tester.pump();
    expect(created, 1);
    expect(disposed, 0);

    lifecycle.didChangeAppLifecycleState(AppLifecycleState.hidden);
    await tester.pump();
    expect(disposed, 1);
    expect(find.byType(_ImageOwner), findsNothing);
    expect(trims, greaterThanOrEqualTo(1));

    // Repeated stopped-state notifications must not repeat teardown.
    lifecycle.didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump();
    expect(disposed, 1);
    lifecycle.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(created, 2);
    expect(find.text('preserve view state'), findsOneWidget);
    expect(visibility, [true, false, true]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('hidden image teardown preserves intrinsic layout and scroll extent', (tester) async {
    final visibility = ValueNotifier(true);
    final scroll = ScrollController();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ListView(
          controller: scroll,
          children: [
            VisibilityAwareImage(
              visibility: visibility,
              builder: (_) => const SizedBox(height: 1000, child: Text('image subtree')),
            ),
            const SizedBox(height: 500),
          ],
        ),
      ),
    );
    scroll.jumpTo(700);
    await tester.pump();
    final extent = scroll.position.maxScrollExtent;
    visibility.value = false;
    await tester.pump();
    expect(find.text('image subtree'), findsNothing);
    expect(scroll.offset, 700);
    expect(scroll.position.maxScrollExtent, extent);
    visibility.value = true;
    await tester.pump();
    expect(scroll.offset, 700);
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
    visibility.dispose();
  });

  testWidgets('a quick resume cannot apply stale post-frame cache trimming', (tester) async {
    final lifecycle = UiMemoryLifecycle();
    var trims = 0;
    lifecycle.start(onVisibility: (_) {}, trim: () => trims++);
    addTearDown(lifecycle.stop);
    lifecycle.didChangeAppLifecycleState(AppLifecycleState.hidden);
    // Test bindings may execute a warm-up frame synchronously. No trimming may
    // happen after the subsequent resume, regardless of that scheduling detail.
    final hiddenTrims = trims;
    expect(hiddenTrims, greaterThanOrEqualTo(1));
    lifecycle.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(trims, hiddenTrims);
    lifecycle.stop();
    await tester.pump();
    expect(lifecycle.value, isTrue);
  });
}

class _ImageOwner extends StatefulWidget {
  const _ImageOwner({required this.onCreate, required this.onDispose});
  final VoidCallback onCreate;
  final VoidCallback onDispose;
  @override
  State<_ImageOwner> createState() => _ImageOwnerState();
}

class _ImageOwnerState extends State<_ImageOwner> {
  @override
  void initState() {
    super.initState();
    widget.onCreate();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox(width: 64, height: 64);
}
