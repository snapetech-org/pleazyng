import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/media_controls_artwork.dart';

Future<Uint8List> png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xff224466), ui.BlendMode.src);
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(width, height);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('wide and tall covers fit both axes and retain aspect ratio', () async {
    for (final dimensions in [(2048, 32, 512, 8), (32, 2048, 8, 512), (128, 64, 128, 64)]) {
      final result = await MediaControlsArtwork.thumbnail(await png(dimensions.$1, dimensions.$2));
      expect(result, isNotNull);
      final buffer = await ui.ImmutableBuffer.fromUint8List(result!);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          expect((descriptor.width, descriptor.height), (dimensions.$3, dimensions.$4));
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
    }
  });

  test('empty malformed and oversized encoded covers fail without a thumbnail', () async {
    for (final bytes in [
      Uint8List(0),
      Uint8List.fromList([1, 2, 3]),
      Uint8List(MediaControlsArtwork.maxEncodedBytes + 1),
    ]) {
      expect(await MediaControlsArtwork.thumbnail(bytes), isNull);
    }
  });
}
