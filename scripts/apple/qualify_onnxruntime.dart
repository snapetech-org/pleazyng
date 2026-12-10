// Linux qualification fixture for the pinned Sherpa app profile.
// Run through qualify_onnxruntime.py; this file is not an app asset.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

Future<void> main(List<String> args) async {
  await sherpa.initBindingsAsync(args[0]);
  final modelDirectory = args[1];
  final wave = sherpa.readWave(args[3]);
  final samples = Float32List((wave.samples.length * 16000 / wave.sampleRate).floor());
  for (var i = 0; i < samples.length; i++) {
    final position = i * wave.sampleRate / 16000;
    final low = position.floor();
    final high = math.min(low + 1, wave.samples.length - 1);
    samples[i] = wave.samples[low] + (wave.samples[high] - wave.samples[low]) * (position - low);
  }
  final cases = <String, Float32List>{
    'normal': samples,
    'silence': Float32List(16000),
    'short': Float32List.sublistView(samples, 0, 16000),
    'padded': Float32List.fromList([...Float32List(7919), ...samples, ...Float32List(16001)]),
    'repeated': Float32List.fromList([...samples, ...Float32List(16000), ...samples]),
  };
  for (final length in [4000, 16000, 31517]) {
    final recognizer = sherpa.OfflineRecognizer(
      sherpa.OfflineRecognizerConfig(
        model: sherpa.OfflineModelConfig(
          moonshine: sherpa.OfflineMoonshineModelConfig(
            encoder: '$modelDirectory/encoder_model.ort',
            mergedDecoder: '$modelDirectory/decoder_model_merged.ort',
          ),
          tokens: '$modelDirectory/tokens.txt',
          numThreads: 2,
          provider: 'cpu',
          debug: false,
        ),
      ),
    );
    final stream = recognizer.createStream();
    try {
      stream.acceptWaveform(samples: Float32List.sublistView(samples, 0, length), sampleRate: 16000);
      recognizer.decode(stream);
      stdout.writeln(
        jsonEncode({'case': 'direct', 'samples': length, 'result': recognizer.getResult(stream).toJson()}),
      );
    } finally {
      stream.free();
      recognizer.free();
    }
  }
  for (final entry in cases.entries) {
    for (final chunk in [512, 4096]) {
      final recognizer = sherpa.OfflineRecognizer(
        sherpa.OfflineRecognizerConfig(
          model: sherpa.OfflineModelConfig(
            moonshine: sherpa.OfflineMoonshineModelConfig(
              encoder: '$modelDirectory/encoder_model.ort',
              mergedDecoder: '$modelDirectory/decoder_model_merged.ort',
            ),
            tokens: '$modelDirectory/tokens.txt',
            numThreads: 2,
            provider: 'cpu',
            debug: false,
          ),
        ),
      );
      final vad = sherpa.VoiceActivityDetector(
        config: sherpa.VadModelConfig(
          sileroVad: sherpa.SileroVadModelConfig(
            model: args[2],
            threshold: 0.5,
            minSilenceDuration: 0.4,
            minSpeechDuration: 0.25,
            windowSize: 512,
            maxSpeechDuration: 10,
          ),
          sampleRate: 16000,
          numThreads: 2,
          provider: 'cpu',
          debug: false,
        ),
        bufferSizeInSeconds: 30,
      );
      final results = <Map<String, Object?>>[];
      void drain() {
        while (!vad.isEmpty()) {
          final segment = vad.front();
          final stream = recognizer.createStream();
          try {
            stream.acceptWaveform(samples: segment.samples, sampleRate: 16000);
            recognizer.decode(stream);
            results.add({
              'start': segment.start,
              'samples': segment.samples.length,
              'result': recognizer.getResult(stream).toJson(),
            });
          } finally {
            stream.free();
            stream.free();
            vad.pop();
          }
        }
      }

      try {
        for (var at = 0; at < entry.value.length; at += chunk) {
          vad.acceptWaveform(Float32List.sublistView(entry.value, at, math.min(at + chunk, entry.value.length)));
          drain();
        }
        vad.flush();
        drain();
        if (entry.key == 'silence' && results.isNotEmpty) throw StateError('Silence produced a segment');
        if ((entry.key == 'normal' || entry.key == 'padded' || entry.key == 'repeated') && results.isEmpty) {
          throw StateError('Speech produced no segment');
        }
        stdout.writeln(jsonEncode({'case': entry.key, 'chunk': chunk, 'segments': results}));
      } finally {
        vad.free();
        vad.free();
        recognizer.free();
        recognizer.free();
      }
    }
  }
}
