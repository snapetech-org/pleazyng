import 'dart:typed_data';
import 'dart:ui' as ui;

/// Desktop media controls consume encoded images. Decode at the notification
/// size before handing pixels to a shell or SMTC, including local-file covers
/// whose original dimensions are unrelated to their small system presentation.
abstract final class MediaControlsArtwork {
  static const maxEncodedBytes = 8 * 1024 * 1024;
  static const maxDimension = 512;

  static Future<Uint8List?> thumbnail(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > maxEncodedBytes) return null;
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          if (descriptor.width <= 0 || descriptor.height <= 0) return null;
          final longest = descriptor.width > descriptor.height ? descriptor.width : descriptor.height;
          final scale = (maxDimension / longest).clamp(0.0, 1.0);
          final width = (descriptor.width * scale).round().clamp(1, maxDimension);
          final height = (descriptor.height * scale).round().clamp(1, maxDimension);
          final codec = await descriptor.instantiateCodec(targetWidth: width, targetHeight: height);
          try {
            final frame = await codec.getNextFrame();
            try {
              final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
              return data?.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
            } finally {
              frame.image.dispose();
            }
          } finally {
            codec.dispose();
          }
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
    } catch (_) {
      return null; // Optional art must not block metadata or transport controls.
    }
  }
}
