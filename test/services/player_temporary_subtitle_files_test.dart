import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/player_temporary_subtitle_files.dart';

void main() {
  late Directory temporary;
  late Directory imported;
  late Directory dropped;
  late Directory materialized;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('pleazyng-player-subtitle-test-');
    imported = Directory(
      '${temporary.path}${Platform.pathSeparator}plezyng_incoming_subtitles${Platform.pathSeparator}imported',
    );
    dropped = Directory('${temporary.path}${Platform.pathSeparator}plezyng_subtitle_drop');
    materialized = Directory(
      '${temporary.path}${Platform.pathSeparator}plezyng_subtitle_imports${Platform.pathSeparator}archive',
    );
    await imported.create(recursive: true);
    await dropped.create(recursive: true);
    await materialized.create(recursive: true);
  });

  tearDown(() async {
    if (await temporary.exists()) await temporary.delete(recursive: true);
  });

  test('retains selected direct subtitles until player disposal', () async {
    final first = File('${imported.path}${Platform.pathSeparator}first.srt');
    final second = File('${dropped.path}${Platform.pathSeparator}second.vtt');
    await first.writeAsString('one');
    await second.writeAsString('two');
    final owner = PlayerTemporarySubtitleFiles(temporaryDirectory: () async => temporary);

    await owner.retain([first.path]);
    await owner.retain([second.path]);

    expect(await first.exists(), isTrue);
    expect(await second.exists(), isTrue);
    expect(owner.retainedPaths, {first.path, second.path});

    await owner.dispose();

    expect(await first.exists(), isFalse);
    expect(await second.exists(), isFalse);
  });

  test('deletes canceled inputs and archive after selected members are staged', () async {
    final chosen = File('${materialized.path}${Platform.pathSeparator}selected.srt');
    final unselected = File('${materialized.path}${Platform.pathSeparator}unselected.srt');
    final archive = File('${imported.path}${Platform.pathSeparator}shared.zip');
    final canceledDrop = File('${dropped.path}${Platform.pathSeparator}canceled.srt');
    await chosen.writeAsString('selected');
    await unselected.writeAsString('unselected');
    await archive.writeAsString('archive');
    await canceledDrop.writeAsString('canceled');
    final owner = PlayerTemporarySubtitleFiles(temporaryDirectory: () async => temporary);

    // Archive members are already materialized when the source archive is
    // released; only the chosen member is handed to the player.
    await owner.retain([chosen.path]);
    await owner.deleteUnretained([archive.path, unselected.path, canceledDrop.path]);

    expect(await chosen.exists(), isTrue);
    expect(await archive.exists(), isFalse);
    expect(await unselected.exists(), isFalse);
    expect(await canceledDrop.exists(), isFalse);

    await owner.dispose();
    expect(await chosen.exists(), isFalse);
  });

  test('refuses to manage paths outside app-owned subtitle roots', () async {
    final rootName = temporary.path.split(Platform.pathSeparator).last;
    final outside = File('${temporary.parent.path}${Platform.pathSeparator}not-owned-$rootName.srt');
    await outside.writeAsString('keep');
    final owner = PlayerTemporarySubtitleFiles(temporaryDirectory: () async => temporary);

    await owner.retain([outside.path]);
    await owner.deleteUnretained([outside.path]);
    await owner.dispose();

    expect(await outside.exists(), isTrue);
    await outside.delete();
  });
}
