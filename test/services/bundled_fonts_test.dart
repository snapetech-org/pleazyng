import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:plezy/services/bundled_fonts.dart';
import 'package:plezy/utils/packed_asset.dart';

import '../test_helpers/io_fakes.dart';

class _CountingBundle extends CachingAssetBundle {
  final calls = <String, int>{};
  final started = Completer<void>();
  Completer<void>? gate;
  bool failNext = false;

  @override
  Future<ByteData> load(String key) async {
    calls.update(key, (count) => count + 1, ifAbsent: () => 1);
    if (!started.isCompleted) started.complete();
    await gate?.future;
    if (failNext) {
      failNext = false;
      throw StateError('Temporary asset failure');
    }
    final original = await rootBundle.load(key);
    // The loader must respect ByteData offsets, including from custom bundles.
    final bytes = Uint8List(original.lengthInBytes + 13);
    bytes.setRange(
      7,
      7 + original.lengthInBytes,
      original.buffer.asUint8List(original.offsetInBytes, original.lengthInBytes),
    );
    return ByteData.sublistView(bytes, 7, 7 + original.lengthInBytes);
  }
}

class _UnavailableCache extends FakePathProvider {
  _UnavailableCache(super.root);

  @override
  Future<String?> getTemporaryPath() async => throw const FileSystemException('No cache directory');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;
  late PathProviderPlatform previousProvider;
  late _CountingBundle bundle;
  final companion = BundledFonts.assets.last;

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('pleazyng-packed-fonts-');
    previousProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = FakePathProvider(temporary);
    bundle = _CountingBundle();
    BundledFonts.resetForTesting(bundle: bundle);
  });

  tearDown(() {
    BundledFonts.resetForTesting();
    PathProviderPlatform.instance = previousProvider;
    temporary.deleteSync(recursive: true);
  });

  File cached(PackedAsset font) => File(p.join(temporary.path, 'temp', 'subtitle_fonts', BundledFonts.fileName(font)));
  Uint8List source(PackedAsset font) => File(font.asset.substring(0, font.asset.length - 3)).readAsBytesSync();
  Uint8List dataBytes(ByteData data) => data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

  test('all bundled fonts decode exactly and are atomically cached as TTF files', () async {
    for (final font in BundledFonts.assets) {
      final decoded = dataBytes(await BundledFonts.load(font));
      expect(decoded, orderedEquals(source(font)));
      expect(cached(font).readAsBytesSync(), orderedEquals(decoded));
      expect(bundle.calls[font.asset], 1);
    }
    expect(Directory(p.join(temporary.path, 'temp')).listSync().map((entry) => p.basename(entry.path)), [
      'subtitle_fonts',
    ]);
  });

  test('concurrent byte and native-file consumers share one asset read and decode', () async {
    bundle.gate = Completer<void>();
    final one = BundledFonts.load(companion);
    final two = BundledFonts.load(companion);
    final native = BundledFonts.file(companion);
    await bundle.started.future;
    expect(bundle.calls[companion.asset], 1);
    bundle.gate!.complete();
    final first = await one;
    final second = await two;
    expect(dataBytes(first), orderedEquals(dataBytes(second)));
    expect((await native).path, cached(companion).path);
    expect(bundle.calls[companion.asset], 1);
  });

  test('a verified cache is reused without reading the packed asset', () async {
    final file = cached(companion);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(source(companion));
    expect(dataBytes(await BundledFonts.load(companion)), orderedEquals(source(companion)));
    expect(bundle.calls, isEmpty);
  });

  test('same-length corruption is replaced, rather than accepted as an old cache', () async {
    final file = cached(companion);
    file.parent.createSync(recursive: true);
    final corrupt = source(companion)..[100] ^= 1;
    file.writeAsBytesSync(corrupt);
    expect(dataBytes(await BundledFonts.load(companion)), orderedEquals(source(companion)));
    expect(file.readAsBytesSync(), orderedEquals(source(companion)));
    expect(bundle.calls[companion.asset], 1);
  });

  test('truncated cache files are rebuilt', () async {
    final file = cached(companion);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync([0, 1, 2]);
    expect((await BundledFonts.file(companion)).readAsBytesSync(), orderedEquals(source(companion)));
  });

  test('a cache purged between uses is rebuilt in the same process', () async {
    await BundledFonts.load(companion);
    cached(companion).deleteSync();
    expect((await BundledFonts.file(companion)).readAsBytesSync(), orderedEquals(source(companion)));
    expect(bundle.calls[companion.asset], 2);
  });

  test('an asset read failure is retryable', () async {
    bundle.failNext = true;
    await expectLater(BundledFonts.load(companion), throwsStateError);
    expect(dataBytes(await BundledFonts.load(companion)), orderedEquals(source(companion)));
    expect(bundle.calls[companion.asset], 2);
  });

  test('EPUB, PDF and UI bytes remain available when the cache cannot be located', () async {
    PathProviderPlatform.instance = _UnavailableCache(temporary);
    expect(dataBytes(await BundledFonts.load(companion)), orderedEquals(source(companion)));
    await expectLater(BundledFonts.file(companion), throwsA(isA<FileSystemException>()));
  });

  test('a failed cache write does not discard verified in-memory bytes', () async {
    final blocked = File(p.join(temporary.path, 'temp', 'subtitle_fonts'));
    blocked.parent.createSync(recursive: true);
    blocked.writeAsStringSync('Cannot create a directory here');
    expect(dataBytes(await BundledFonts.load(companion)), orderedEquals(source(companion)));
    await expectLater(BundledFonts.file(companion), throwsA(isA<FileSystemException>()));
  });

  test('unknown asset descriptors are rejected', () async {
    final unknown = PackedAsset(
      asset: '../not-a-font.xz',
      length: 1,
      sha256Digest: '',
      packedLength: 1,
      packedSha256Digest: '',
    );
    await expectLater(BundledFonts.load(unknown), throwsArgumentError);
    expect(bundle.calls, isEmpty);
  });

  test('registered UI fonts render the same multilingual pixels as the source fonts', () async {
    await BundledFonts.registerUiFallbacks();
    for (var i = 0; i < BundledFonts.assets.length; i++) {
      await (FontLoader(
        'SourceFont$i',
      )..addFont(Future.value(ByteData.sublistView(source(BundledFonts.assets[i]))))).load();
    }

    Future<Uint8List> render(List<String> families) async {
      final painter = TextPainter(
        text: TextSpan(
          text: 'Hello Жизнь 日本語 العربية हिन्दी 한국어',
          style: TextStyle(
            fontFamily: families.first,
            fontFamilyFallback: families.skip(1).toList(),
            fontSize: 24,
            color: const ui.Color(0xFF000000),
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout(maxWidth: 850);
      final recorder = ui.PictureRecorder();
      painter.paint(ui.Canvas(recorder), const ui.Offset(5, 5));
      final picture = recorder.endRecording();
      final image = await picture.toImage(860, 100);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      painter.dispose();
      image.dispose();
      picture.dispose();
      return dataBytes(bytes!);
    }

    final packedPixels = await render(BundledFonts.families);
    final sourcePixels = await render(['SourceFont0', 'SourceFont1']);
    expect(packedPixels.any((value) => value != 0), isTrue);
    expect(packedPixels, orderedEquals(sourcePixels));
    final calls = Map.of(bundle.calls);
    await BundledFonts.registerUiFallbacks();
    expect(bundle.calls, calls, reason: 'Font registration should be idempotent');
  });

  test('decoded fonts remain usable for a multilingual PDF with Hangul fallback', () async {
    final regular = pw.Font.ttf(await BundledFonts.load(BundledFonts.assets.first));
    final hangul = pw.Font.ttf(await BundledFonts.load(companion));
    final document = pw.Document();
    document.addPage(
      pw.Page(
        theme: pw.ThemeData.withFont(base: regular, fontFallback: [hangul]),
        build: (_) => pw.Text('Pleazyng 日本語 Жизнь 한국어'),
      ),
    );
    final bytes = await document.save();
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });
}
