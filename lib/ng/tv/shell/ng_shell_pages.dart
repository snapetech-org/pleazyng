import 'package:flutter/widgets.dart';

/// The shell's content: the tab pages, and Music over them once it has been opened. One of the two is in front;
/// the other keeps its state out of sight, out of focus and with its animations stopped.
///
/// The tab pages hold the same place in the tree before and after Music first mounts. Wrapping them only then
/// moved them (they are keyed) under a new [ExcludeFocus] with their focused item still focused, and the remote
/// stayed on the hidden page: nothing on Music answered until it was chosen a second time.
class NgShellPages extends StatelessWidget {
  const NgShellPages({super.key, required this.pages, required this.music, required this.musicShown});

  final Widget pages;

  /// The Music page, or null until it is first opened.
  final Widget? music;

  /// Whether Music is the page in front.
  final bool musicShown;

  @override
  Widget build(BuildContext context) {
    final music = this.music;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: musicShown,
          child: Offstage(
            offstage: musicShown,
            child: TickerMode(enabled: !musicShown, child: pages),
          ),
        ),
        if (music != null)
          ExcludeFocus(
            excluding: !musicShown,
            child: Offstage(
              offstage: !musicShown,
              child: TickerMode(enabled: musicShown, child: music),
            ),
          ),
      ],
    );
  }
}
