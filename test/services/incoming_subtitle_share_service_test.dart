import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/incoming_subtitle_share_service_io.dart';

void main() {
  late Directory tempRoot;
  late Directory pending;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('pleazyng-subtitle-share-test-');
    pending = Directory('${tempRoot.path}${Platform.pathSeparator}pending');
    await pending.create();
  });

  tearDown(() async {
    if (await tempRoot.exists()) await tempRoot.delete(recursive: true);
  });

  test('removes invalid staged files and preserves valid overflow entries', () async {
    final partial = File('${pending.path}${Platform.pathSeparator}one.srt.part');
    final valid = File('${pending.path}${Platform.pathSeparator}a.srt');
    final overflow = File('${pending.path}${Platform.pathSeparator}b.srt');
    final unsupported = File('${pending.path}${Platform.pathSeparator}bad.bin');
    final empty = File('${pending.path}${Platform.pathSeparator}empty.vtt');
    final oversized = File('${pending.path}${Platform.pathSeparator}large.srt');
    final old = File('${pending.path}${Platform.pathSeparator}old.srt');
    final nested = Directory('${pending.path}${Platform.pathSeparator}nested.part');
    await partial.writeAsString('unfinished subtitle');
    await valid.writeAsString('abc');
    await overflow.writeAsString('def');
    await unsupported.writeAsString('ignored');
    await empty.create();
    await oversized.writeAsString('123456789');
    await old.writeAsString('too old');
    await old.setLastModified(DateTime.now().subtract(const Duration(days: 8)));
    await nested.create();

    final restored = await IncomingSubtitleShareService.restoreValidPendingFiles(
      pending,
      maximumFiles: 2,
      maximumSubtitleBytes: 8,
      maximumArchiveBytes: 16,
      maximumPendingBytes: 5,
    );

    expect(await partial.exists(), isFalse);
    expect(await unsupported.exists(), isFalse);
    expect(await empty.exists(), isFalse);
    expect(await oversized.exists(), isFalse);
    expect(await old.exists(), isFalse);
    expect(restored.map((file) => file.path), [valid.path]);
    expect(await overflow.exists(), isTrue);
    expect(await nested.exists(), isTrue);
  });

  test('prunes only old regular files from every subtitle staging root', () async {
    final now = DateTime(2026, 12, 25);
    final imported = Directory(
      '${tempRoot.path}${Platform.pathSeparator}plezyng_incoming_subtitles${Platform.pathSeparator}imported',
    );
    final dropped = Directory('${tempRoot.path}${Platform.pathSeparator}plezyng_subtitle_drop');
    final archiveMembers = Directory(
      '${tempRoot.path}${Platform.pathSeparator}plezyng_subtitle_imports${Platform.pathSeparator}archive',
    );
    await imported.create(recursive: true);
    await dropped.create(recursive: true);
    await archiveMembers.create(recursive: true);
    final staleImported = File('${imported.path}${Platform.pathSeparator}stale.srt');
    final currentImported = File('${imported.path}${Platform.pathSeparator}current.srt');
    final staleDrop = File('${dropped.path}${Platform.pathSeparator}stale.vtt');
    final staleMember = File('${archiveMembers.path}${Platform.pathSeparator}stale.srt');
    final currentMember = File('${archiveMembers.path}${Platform.pathSeparator}current.srt');
    await staleImported.writeAsString('old');
    await currentImported.writeAsString('current');
    await staleDrop.writeAsString('old');
    await staleMember.writeAsString('old');
    await currentMember.writeAsString('current');
    final oldTime = now.subtract(const Duration(days: 8));
    await staleImported.setLastModified(oldTime);
    await staleDrop.setLastModified(oldTime);
    await staleMember.setLastModified(oldTime);

    await IncomingSubtitleShareService.pruneStaleTemporarySubtitleFiles(tempRoot, now: now);

    expect(await staleImported.exists(), isFalse);
    expect(await staleDrop.exists(), isFalse);
    expect(await staleMember.exists(), isFalse);
    expect(await currentImported.exists(), isTrue);
    expect(await currentMember.exists(), isTrue);
  });
}
