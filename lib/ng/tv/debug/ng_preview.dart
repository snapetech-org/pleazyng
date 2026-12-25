import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../screens/auth_screen.dart';
import '../onboarding/ng_plex_link.dart';
import '../onboarding/ng_profiles.dart';
import 'ng_music_preview.dart';
import 'ng_player_preview.dart';
import 'ng_prompts_preview.dart';

/// Debug-only build flag for emulator checks: `--dart-define=NG_PREVIEW=signin` opens the sign-in page on top of
/// the shell once it starts, without signing out (Back closes it; nothing is cleared). `NG_PREVIEW=player` opens
/// the TV player controls over a dark frame with a made-up episode (no server, no playback: every button only
/// logs what it would do). `NG_PREVIEW=prompts` opens the Still watching card, the missing-episode dialog and the
/// pre-play track dialog, each from a pill, with made-up data. `NG_PREVIEW=music` opens Music beside the rail with
/// made-up albums (no server, nothing plays). Empty in normal builds.
const String ngPreview = String.fromEnvironment('NG_PREVIEW');

/// Opens the preview named by [ngPreview], if any, over [context]'s root navigator.
///
/// Waits [delay] first: the profile session settles its routes after the shell's first frame.
void openNgPreview(BuildContext context, {Duration delay = const Duration(seconds: 4)}) {
  if (ngPreview.isEmpty) return;
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(Future<void>.delayed(delay, () => _open(navigator)));
}

/// How long a preview file stays valid. A file left behind by an earlier check must never open a screen in a
/// later launch (it flipped a signed-in Home to the sign-in page four seconds after start).
const Duration ngPreviewFileMaxAge = Duration(minutes: 2);

/// The trimmed text of [file], or null when it is missing or older than [maxAge] at [now].
String? readNgPreviewFile(File file, {DateTime? now, Duration maxAge = ngPreviewFileMaxAge}) {
  if (!file.existsSync()) return null;
  final age = (now ?? DateTime.now()).difference(file.lastModifiedSync());
  if (age > maxAge) return null;
  return file.readAsStringSync().trim();
}

void _open(NavigatorState navigator) {
  if (!navigator.mounted) return;
  var which = ngPreview;
  // NG_PREVIEW=file reads the choice from /data/local/tmp/ng_preview, so one build serves every preview.
  if (which == 'file') {
    try {
      which = readNgPreviewFile(File('/data/local/tmp/ng_preview')) ?? '';
    } catch (_) {
      return;
    }
  }
  switch (which) {
    case 'picker' || 'picker-many':
      // Made-up profiles (no real names), focus on a PIN-less one; OK does nothing. picker-many has two rows more.
      final names = [
        'Sample',
        'Guest',
        'Movie night',
        'Kids',
        'Weekend',
        'Study',
        if (which == 'picker-many') ...[
          'Garage',
          'Cabin',
          'Visitors',
          'Teens',
          'Late show',
          'Holiday',
          'Archive',
          'Demo',
        ],
      ];
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => NgProfilePicker(
              serverName: 'Home server',
              initialId: 'p0',
              profiles: [
                for (var i = 0; i < names.length; i++)
                  NgProfileEntry(id: 'p$i', name: names[i], locked: i == 2, subtitle: i == 3 ? 'Kids profile' : null),
              ],
              onPick: (_) {},
              onManage: () {},
              onAdd: () {},
            ),
          ),
        ),
      );
    case 'plexlink':
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => NgPlexLink(code: 'AB12', authUrl: 'plex.tv/link', onNewCode: () {}, onOtherWays: () {}),
          ),
        ),
      );
    case 'signin':
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const AuthScreen())));
    case 'player':
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const NgPlayerPreview())));
    case 'prompts':
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const NgPromptsPreview())));
    case 'music':
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const NgMusicPreview())));
  }
}
