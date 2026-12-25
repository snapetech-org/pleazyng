import 'package:flutter/material.dart';

import '../../../screens/games/games_screen.dart';
import '../onboarding/ng_onb_page.dart';
import '../theme/ng_classic_theme.dart';
import '../theme/ng_tokens.dart';

/// Native S5 Obsidian Cinema host for GamesScreen inside NgTvShell:
/// applies the S5 obsidian canvas, the top-right NgClock (the page's own buttons
/// end left of it) and the S5 platinum Material theme while keeping 100% of
/// Steam, RomM, and Moonlight game streaming logic intact. The shell already
/// places its pages right of the rail.
class NgGamesHost extends StatelessWidget {
  const NgGamesHost({super.key, this.gamesKey});

  final Key? gamesKey;

  static const double _clockRight = 36;

  /// The widest time ("12:59 PM") and a gap before it.
  static const double _clockRoom = 92;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final classic = ngClassicTheme(context);

    return ColoredBox(
      color: tokens.base,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Theme(
            data: classic.copyWith(
              scaffoldBackgroundColor: tokens.base,
              canvasColor: tokens.base,
              appBarTheme: classic.appBarTheme.copyWith(
                backgroundColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                actionsPadding: const EdgeInsets.only(right: _clockRight + _clockRoom),
              ),
            ),
            child: GamesScreen(key: gamesKey),
          ),
          const Positioned(top: 24, right: _clockRight, child: NgClock()),
        ],
      ),
    );
  }
}
