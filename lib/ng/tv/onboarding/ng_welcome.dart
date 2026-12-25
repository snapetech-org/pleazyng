import 'package:flutter/material.dart';
import '../../../utils/platform_detector.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_backend.dart';
import '../../../navigation/ui_hooks.dart';
import '../../../widgets/backend_badge.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_rows.dart';
import '../theme/ng_tokens.dart';
import 'ng_onb_page.dart';

/// What a welcome row connects to; it picks the glyph, the second line and the steps on the right.
enum NgConnectKind {
  plex,
  plexAddress,
  mediaBrowser,
  files,
  foundServer,
  music,
  podcasts,
  liveTv,
  games,
  capabilities,
  other,
}

/// One way to connect on the welcome page.
@immutable
class NgWelcomeChoice {
  const NgWelcomeChoice({required this.kind, required this.label, required this.onPressed, this.caption});

  final NgConnectKind kind;
  final String label;
  final String? caption;

  /// Null while busy (the row shows a spinner and stays focusable).
  final VoidCallback? onPressed;
}

/// Turns the auth screen's TV choices into welcome rows: Plex first (the primary choice), found servers, Plex by
/// address, separate Jellyfin and Emby rows, Files; the privacy link becomes [privacy].
({List<NgWelcomeChoice> rows, VoidCallback? privacy}) ngWelcomeChoices(
  BuildContext context,
  List<TvAuthChoice> choices,
) {
  MediaBackend? backend(TvAuthChoice c) => c.badge is BackendBadge ? (c.badge! as BackendBadge).backend : null;
  final s = t.ng.s3.onb;
  NgWelcomeChoice? plex, address, files;
  final found = <NgWelcomeChoice>[];
  final mediaBrowsers = <NgWelcomeChoice>[];
  final others = <NgWelcomeChoice>[];
  VoidCallback? privacy;
  var seenPrimary = false;
  for (final c in choices) {
    final b = backend(c);
    if (c.quiet) {
      privacy = c.onPressed;
    } else if (c.primary) {
      seenPrimary = true;
      plex = NgWelcomeChoice(kind: NgConnectKind.plex, label: s.plex, caption: s.plexCaption, onPressed: c.onPressed);
    } else if (b == MediaBackend.plex && !seenPrimary) {
      found.add(
        NgWelcomeChoice(
          kind: NgConnectKind.foundServer,
          label: c.label,
          caption: s.foundCaption,
          onPressed: c.onPressed,
        ),
      );
    } else if (b == MediaBackend.plex) {
      address = NgWelcomeChoice(
        kind: NgConnectKind.plexAddress,
        label: s.plexAddress,
        caption: s.plexAddressCaption,
        onPressed: c.onPressed,
      );
    } else if (b == MediaBackend.jellyfin || b == MediaBackend.emby) {
      mediaBrowsers.add(
        NgWelcomeChoice(
          kind: NgConnectKind.mediaBrowser,
          label: c.label,
          caption: s.mediaBrowserCaption,
          onPressed: c.onPressed,
        ),
      );
    } else if (c.destination != null && c.destination != TvAuthDestination.files) {
      final kind = switch (c.destination!) {
        TvAuthDestination.music => NgConnectKind.music,
        TvAuthDestination.podcasts => NgConnectKind.podcasts,
        TvAuthDestination.liveTv => NgConnectKind.liveTv,
        TvAuthDestination.games => NgConnectKind.games,
        TvAuthDestination.capabilities => NgConnectKind.capabilities,
        TvAuthDestination.files => NgConnectKind.files,
      };
      others.add(NgWelcomeChoice(kind: kind, label: c.label, onPressed: c.onPressed));
    } else if (b == null && files == null) {
      files = NgWelcomeChoice(
        kind: NgConnectKind.files,
        label: s.files,
        caption: s.filesCaption,
        onPressed: c.onPressed,
      );
    } else {
      others.add(NgWelcomeChoice(kind: NgConnectKind.other, label: c.label, onPressed: c.onPressed));
    }
  }
  return (rows: [?plex, ...found, ?address, ...mediaBrowsers, ?files, ...others], privacy: privacy);
}

/// The welcome page (onb-01): the large mark and name, one line, the ways to connect as two-line rows (x 48 to
/// 504 from y 186, 58 apart), and on the right the steps for the focused row, which follow focus and are never
/// focusable. Focus starts on Plex. [error] stays above the scrolling list.
class NgWelcome extends StatefulWidget {
  const NgWelcome({super.key, required this.choices, this.privacy, this.error, this.version, this.debugFocused});

  final List<NgWelcomeChoice> choices;
  final VoidCallback? privacy;
  final String? error;
  final String? version;

  /// Goldens: the row drawn focused without real focus.
  final int? debugFocused;

  @override
  State<NgWelcome> createState() => _NgWelcomeState();
}

class _NgWelcomeState extends State<NgWelcome> {
  late int _focused = widget.debugFocused ?? 0;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _scrollable(Widget child) => RawScrollbar(
    controller: _scroll,
    thumbVisibility: true,
    thickness: 3,
    radius: const Radius.circular(2),
    thumbColor: NgTokens.of(context).textTertiary,
    child: SingleChildScrollView(controller: _scroll, primary: false, child: child),
  );

  static String _glyph(NgConnectKind k) => switch (k) {
    NgConnectKind.plex => 'film',
    NgConnectKind.plexAddress => 'link',
    NgConnectKind.mediaBrowser => 'server',
    NgConnectKind.files => 'folder',
    NgConnectKind.foundServer => 'server',
    NgConnectKind.music => 'music',
    NgConnectKind.podcasts => 'radio',
    NgConnectKind.liveTv => 'live',
    NgConnectKind.games => 'game',
    NgConnectKind.capabilities => 'info',
    NgConnectKind.other => 'plus',
  };

  (String, List<String>)? _steps(NgConnectKind k) {
    final s = t.ng.s3.onb;
    return switch (k) {
      NgConnectKind.plex => (s.stepsPlex, [s.stepPlex1, s.stepPlex2, s.stepWho]),
      NgConnectKind.plexAddress => (s.stepsAddress, [s.stepAddress1, s.stepAddress2, s.stepWho]),
      NgConnectKind.mediaBrowser => (s.stepsMediaBrowser, [s.stepMedia1, s.stepMedia2, s.stepWho]),
      NgConnectKind.files => (s.stepsFiles, [s.stepFiles1, s.stepFiles2]),
      NgConnectKind.foundServer => (s.stepsFound, [s.stepFound1, s.stepWho]),
      NgConnectKind.music ||
      NgConnectKind.podcasts ||
      NgConnectKind.liveTv ||
      NgConnectKind.games ||
      NgConnectKind.capabilities => null,
      NgConnectKind.other => (s.stepsOther, const []),
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final s = t.ng.s3.onb;
    final rows = widget.choices;
    final focused = rows.isEmpty ? null : rows[_focused.clamp(0, rows.length - 1)];
    final steps = focused == null ? null : _steps(focused.kind);
    final listTop = 186.0;
    final desktop = PlatformDetector.isDesktopOS();
    final fits = rows.length <= (desktop ? 4 : 5);
    Widget choices(Widget child) {
      if (desktop) child = NgRowBoost(child: NgRowCards(child: child));
      return fits ? child : _scrollable(child);
    }

    return NgOnbPage(
      name: 'onb-welcome',
      brand: false,
      hints: [(t.ng.s3.kit.keyBack, s.backLeaves)],
      trailing: widget.version,
      children: [
        Positioned(left: 48, top: 62, child: const NgBigBrand()),
        Positioned(
          left: 48,
          top: 126,
          right: 48,
          child: widget.error == null
              ? Text(
                  s.welcomeLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: NgKit.text(16, 22, tokens.textSecondary),
                )
              : Semantics(
                  liveRegion: true,
                  child: Text(
                    widget.error!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: NgKit.text(14, 20, NgKit.error, weight: FontWeight.w500),
                  ),
                ),
        ),
        Positioned(
          left: 48,
          top: listTop,
          width: fits ? 456 : 468,
          bottom: fits ? null : 54,
          child: choices(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < rows.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
                    child: widget.debugFocused != null
                        ? NgRowView(
                            label: rows[i].label,
                            caption: rows[i].caption,
                            icon: _glyph(rows[i].kind),
                            state: i == widget.debugFocused ? NgPartState.focus : NgPartState.rest,
                            end: NgRowEnd.chevron(),
                            width: 456,
                          )
                        : NgRow(
                            label: rows[i].label,
                            caption: rows[i].caption,
                            icon: _glyph(rows[i].kind),
                            autofocus: i == 0,
                            width: 456,
                            end: rows[i].onPressed == null ? NgRowEnd.spinner() : NgRowEnd.chevron(),
                            onPressed: rows[i].onPressed ?? () {},
                            onFocusChange: (f) {
                              if (f && _focused != i) setState(() => _focused = i);
                            },
                          ),
                  ),
              ],
            ),
          ),
        ),
        if (widget.privacy != null)
          Positioned(
            right: widget.version == null ? 48 : 150,
            bottom: 26,
            child: widget.debugFocused != null
                ? NgPillView(label: s.privacy, icon: 'shield', small: true)
                : NgPill(
                    label: s.privacy,
                    icon: 'shield',
                    small: true,
                    growFromRight: true,
                    onPressed: widget.privacy!,
                  ),
          ),
        if (steps != null)
          Positioned(
            left: 544,
            top: listTop,
            width: 368,
            child: DecoratedBox(
              decoration: BoxDecoration(color: tokens.innerLine, borderRadius: BorderRadius.circular(14)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  child: Column(
                    key: ValueKey(focused!.kind),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(steps.$1, style: NgKit.text(12, 16, tokens.textTertiary, weight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      for (var i = 0; i < steps.$2.length; i++)
                        SizedBox(
                          height: 34,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 14,
                                child: Text(
                                  '${i + 1}',
                                  style: NgKit.text(
                                    14,
                                    20,
                                    tokens.textTertiary,
                                    weight: FontWeight.w700,
                                    tabular: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  steps.$2[i],
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: NgKit.text(14, 20, tokens.textBody),
                                ),
                              ),
                            ],
                          ),
                        ),
                      SizedBox(height: 110 - steps.$2.length * 34.0),
                      Text(s.privacyLine, style: NgKit.text(12, 16, tokens.textTertiary, weight: FontWeight.w500)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
