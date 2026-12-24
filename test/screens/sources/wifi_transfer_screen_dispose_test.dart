import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/screens/sources/wifi_transfer_screen.dart';
import 'package:plezy/sources/source_controller.dart';
import 'package:plezy/sources/source_database.dart';
import 'package:provider/provider.dart';

import '../../sources/fixtures/memory_sources.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late SourceDatabase database;
  late MemorySources sources;

  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    directory = await Directory.systemTemp.createTemp('pleazyng-wifi-dispose-');
    database = SourceDatabase(NativeDatabase.memory());
    sources = MemorySources(SourceRepository(database), directory);
  });

  tearDown(() async {
    sources.dispose();
    await database.close();
    await directory.delete(recursive: true);
  });

  testWidgets('disposing before a transfer starts does not setState during cleanup', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<SourceController>.value(
        value: sources,
        child: const MaterialApp(home: WifiTransferScreen()),
      ),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
