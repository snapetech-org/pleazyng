"""Probe the complete pinned bridge against real PCM in an isolated host process.

Called by qualify_whisper_exports.py; this is host qualification, not an Apple
framework build or a promise about another model/toolchain.
"""
from pathlib import Path
import argparse
import ctypes as c
import json
import math
import re
import wave
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--library', type=Path, required=True)
parser.add_argument('--source', type=Path, required=True)
parser.add_argument('--model', type=Path, required=True)
parser.add_argument('--audio', type=Path, required=True)
parser.add_argument('--output', type=Path, required=True)
args = parser.parse_args()
header = (args.source / 'windows/include/flutter_whisper/flutter_whisper_bridge.h').read_text()
scalar = {'uint32_t': c.c_uint32, 'int32_t': c.c_int32, 'int64_t': c.c_int64, 'uint64_t': c.c_uint64, 'uint8_t': c.c_uint8, 'float': c.c_float, 'const char*': c.c_char_p, 'void': None, 'fw_context*': c.c_void_p, 'const fw_context*': c.c_void_p, 'const float*': c.POINTER(c.c_float), 'fw_progress_callback': c.c_void_p}

class Options(c.Structure):
    pass
block = header.split('typedef struct fw_options_v2 {')[1].split('} fw_options_v2;')[0]
Options._fields_ = [(name, scalar[typ.strip()]) for typ, name in re.findall('\\s*([^;]+?)\\s+(\\w+);', block)]
scalar['const fw_options_v2*'] = c.POINTER(Options)
lib = c.CDLL(str(args.library.resolve()))
signatures = {}
for ret, name, arguments in re.findall('FW_EXPORT\\s+([^;]+?)\\s+(fw_\\w+)\\s*\\((.*?)\\);', header, re.S):
    fun = getattr(lib, name)
    fun.restype = scalar[ret.strip()]
    types = []
    for arg in arguments.split(','):
        arg = arg.strip()
        if arg == 'void':
            continue
        typ = arg.rsplit(' ', 1)[0]
        types.append(scalar[typ])
    fun.argtypes = types
    signatures[name] = fun
assert len(signatures) == 31
out = {'api_count': len(signatures), 'version': lib.fw_version().decode(), 'system_info': lib.fw_system_info().decode(), 'device_count': lib.fw_device_count(), 'devices': [], 'cases': []}
for index in [-1, *range(out['device_count']), out['device_count']]:
    row = {'index': index}
    for prop in ['name', 'description', 'type', 'memory_free', 'memory_total']:
        value = getattr(lib, 'fw_device_' + prop)(index)
        row[prop] = value.decode() if isinstance(value, bytes) else value
    out['devices'].append(row)
assert lib.fw_create(None, 0, 0, 0) is None and lib.fw_create(b'', 0, 0, 0) is None
assert lib.fw_create(b'/missing/whisper-model.bin', 0, 0, 0) is None
lib.fw_destroy(None)
lib.fw_cancel(None)
assert lib.fw_transcribe_v2(None, None, 0, None) == -1
assert lib.fw_transcribe(None, None, 0, b'en', 0, 2, 1, 1) == -1
with wave.open(str(args.audio), 'rb') as f:
    assert f.getframerate() == 16000 and f.getnchannels() == 1 and (f.getsampwidth() == 2)
    pcm = f.readframes(80000)
audio = (c.c_float * (len(pcm) // 2))(*(v / 32768 for v in memoryview(pcm).cast('h')))
for mode, flash in [(0, 0), (1, 0), (0, 1)]:
    ctx = lib.fw_create(str(args.model).encode(), 0, flash, 0)
    assert ctx
    opts = Options()
    opts.abi_version = 2
    opts.struct_size = c.sizeof(Options)
    opts.strategy = mode
    opts.threads = 2
    opts.no_context = 1
    opts.token_timestamps = 1
    opts.best_of = 2
    opts.beam_size = 2
    opts.beam_patience = -1
    opts.temperature_increment = 0.2
    opts.entropy_threshold = 2.4
    opts.log_probability_threshold = -1
    opts.no_speech_threshold = 0.6
    opts.language = b'en'
    opts.vad_threshold = 0.5
    opts.vad_min_speech_ms = 250
    opts.vad_min_silence_ms = 100
    opts.vad_max_speech_seconds = 1000
    opts.vad_speech_padding_ms = 30
    opts.vad_samples_overlap = 0.1
    assert lib.fw_transcribe_v2(ctx, None, 0, None) == -6
    assert lib.fw_last_error(ctx) == b'Unsupported transcription options ABI.'
    assert lib.fw_transcribe_v2(ctx, None, 0, c.byref(opts)) == -2
    assert lib.fw_last_error(ctx) == b'Audio samples cannot be empty.'
    result = lib.fw_transcribe_v2(ctx, audio, len(audio), c.byref(opts))
    assert result == 0, (mode, flash, result, lib.fw_last_error(ctx))
    row = {'strategy': mode, 'flash': flash, 'result': result, 'language': lib.fw_result_language(ctx).decode(), 'error': lib.fw_last_error(ctx).decode(), 'segments': [], 'vad': []}
    for i in range(lib.fw_segment_count(ctx)):
        segment = {}
        for prop in ['text', 'start', 'end', 'speaker_turn_next', 'no_speech_probability']:
            value = getattr(lib, 'fw_segment_' + prop)(ctx, i)
            segment[prop] = value.decode() if isinstance(value, bytes) else value
        segment['tokens'] = []
        for j in range(lib.fw_token_count(ctx, i)):
            tok = {}
            for prop in ['id', 'text', 'probability', 'start', 'end']:
                value = getattr(lib, 'fw_token_' + prop)(ctx, i, j)
                tok[prop] = value.decode() if isinstance(value, bytes) else value
            segment['tokens'].append(tok)
        row['segments'].append(segment)
    for i in range(lib.fw_vad_segment_count(ctx)):
        row['vad'].append([lib.fw_vad_segment_start(ctx, i), lib.fw_vad_segment_end(ctx, i)])
    for timing in range(6):
        assert math.isfinite(lib.fw_timing_ms(ctx, timing)) and lib.fw_timing_ms(ctx, timing) >= 0
    assert lib.fw_segment_text(ctx, -1) == b'' and lib.fw_token_id(ctx, -1, -1) == -1
    out['cases'].append(row)
    lib.fw_destroy(ctx)
args.output.write_text(json.dumps(out, sort_keys=True, indent=2) + '\n')
print('passed', args.library.name, len(out['cases']), 'inference scenarios', flush=True)
