import 'labels.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'network.dart';

/// Read from memory only. Never capture a photo or write key material to disk.
class PrivateScanner extends StatefulWidget {
  const PrivateScanner({super.key});
  @override
  State<PrivateScanner> createState() => _PrivateScannerState();
}

class _PrivateScannerState extends State<PrivateScanner> with WidgetsBindingObserver {
  CameraController? camera;
  bool scanning = false, failed = false;
  final clock = Stopwatch()..start();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(open());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  Future<void> open() async {
    try {
      final devices = await availableCameras();
      if (!mounted) return;
      final device = devices.firstWhere(
        (d) => d.lensDirection == CameraLensDirection.back,
        orElse: () => devices.first,
      );
      final controller = camera = CameraController(
        device,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      if (!mounted) return;
      setState(() {});
      await controller.startImageStream(read);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> read(CameraImage frame) async {
    if (scanning || !mounted || clock.elapsedMilliseconds < 450) return;
    scanning = true;
    try {
      final plane = frame.planes.first;
      final bgra = frame.format.group == ImageFormatGroup.bgra8888;
      final bytes = Uint8List(frame.width * frame.height);
      for (var y = 0; y < frame.height; y++) {
        final row = y * plane.bytesPerRow;
        if (!bgra) {
          bytes.setRange(y * frame.width, (y + 1) * frame.width, plane.bytes, row);
          continue;
        }
        for (var x = 0; x < frame.width; x++) {
          bytes[y * frame.width + x] = plane.bytes[row + 4 * x + 1];
        }
      }
      final data = await engine({
        'op': 'qr',
        'width': frame.width,
        'height': frame.height,
        'image': base64Encode(bytes),
      });
      if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context, data);
    } on FormatException {
      // A frame without a complete code is normal.
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      clock.reset();
      scanning = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(camera?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(privateLabel(context, PrivateLabel.scan))),
    body: Center(
      child: failed
          ? Padding(padding: const EdgeInsets.all(24), child: Text(privateLabel(context, PrivateLabel.camera)))
          : camera?.value.isInitialized == true
          ? CameraPreview(camera!)
          : const CircularProgressIndicator(),
    ),
  );
}
