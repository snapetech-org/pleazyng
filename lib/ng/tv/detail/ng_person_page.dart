import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_item.dart';
import '../../core/detail/ng_person_controller.dart';
import '../../core/media/ng_format.dart';
import '../home/ng_captions.dart';
import '../home/ng_home_cards.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_kit_theme.dart';
import '../onboarding/ng_onb_page.dart';
import '../parts/ng_art.dart';
import '../parts/ng_fit_lines.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_surfaces.dart';
import 'ng_detail_actions.dart';
import 'ng_detail_parts.dart';
import 'ng_movie_page.dart';
import '../kit/ng_look_ahead.dart';

/// Strings of this page: ng.s3c.person in the i18n files (English fallbacks).
abstract final class NgPersonStrings {
  static String get actor => t.ng.s3c.person.actor;
  static String get director => t.ng.s3c.person.director;
  static String get onYourServers => t.ng.s3c.person.onYourServers;
  static String get notOnYourServers => t.ng.s3c.person.notOnYourServers;
  static String get badge3d => t.ng.s3c.person.badge3d;
  static String get keyOk => t.ng.s3c.person.keyOk;
  static String get keyUp => t.ng.s3c.person.keyUp;
  static String get keyDown => t.ng.s3c.person.keyDown;
  static String get opensTitle => t.ng.s3c.person.opensTitle;
  static String get filters => t.ng.s3c.person.filters;
  static String get showsThese => t.ng.s3c.person.showsThese;
  static String get goesToTitles => t.ng.s3c.person.goesToTitles;
  static String get titlesFailed => t.ng.s3c.person.titlesFailed;
  static String get tryAgain => t.ng.s3c.person.tryAgain;
  static String onServers(int n) => n == 1 ? t.ng.s3c.person.onServersOne : t.ng.s3c.person.onServersMany(n: n);
  static String chipAll(int n) => t.ng.s3c.person.chipAll(n: n);
  static String chipMovies(int n) => t.ng.s3c.person.chipMovies(n: n);
  static String chipShows(int n) => t.ng.s3c.person.chipShows(n: n);
  static String chipOutside(int n) => t.ng.s3c.person.chipOutside(n: n);
  static String onServer(String server) => t.ng.s3c.person.onServer(server: server);
  static String asRole(String role) => t.ng.s3c.person.asRole(role: role);
  static String noTitles(String name) => t.ng.s3c.person.noTitles(name: name);
}

/// Board positions of the person page (S3 det-03, 960 x 540 dp) from the left and top.
abstract final class NgPersonLayout {
  static const double portraitTop = 40;
  static const double portrait = 112;
  static const double textLeft = NgMovieLayout.left + portrait + 24;

  /// The 46/48 name: its line box starts level with the portrait (baseline at y 80 on the board).
  static const double nameTop = 40;

  /// Room kept clear for the clock on the right of the name.
  static const double nameRight = 120;
  static const double factsTop = 96;
  static const double bioTop = 122;

  /// The first bio line ends at x 760 on the board.
  static const double bioWidth = 580;
  static const double chipsTop = 182;
  static const double chipGap = 8;
  static const double rowTitleTop = 224;

  /// Posters start 6 in, so the focused card (1.06 and its 4 dp ring) lands on the safe line.
  static const double rowLeft = NgMovieLayout.left + 6;
  static const double rowTop = 258;
  static const Size poster = Size(98, 147);
  static const double posterRadius = 10;
  static const double pitch = 110;
  static const double focusGrow = 6;

  /// The pitch already ends in a 12 gap; 42 more lets the last card rest with its ring on the right safe line.
  static const double rowEndPad = 42;
  static const double captionTop = 418;
  static const double hintsTop = 493;
}

/// The NG person page (S3 det-03): a round portrait, the name, one facts line and a two-line biography; filter
/// chips (All, Movies, TV shows, Not on your servers); the chosen titles as one poster row, with the title and
/// the role under the focused poster.
class NgPersonPage extends StatefulWidget {
  const NgPersonPage({super.key, required this.controller, required this.actions, this.onOpenOutside});

  final NgPersonController controller;
  final NgDetailActions actions;

  /// Opens a title that is on none of the servers (det-06).
  final ValueChanged<MediaItem>? onOpenOutside;

  @override
  State<NgPersonPage> createState() => _NgPersonPageState();
}

class _NgPersonPageState extends State<NgPersonPage> {
  final ScrollController _scroll = ScrollController();
  final Map<NgPersonFilter, FocusNode> _chipNodes = {};
  final Map<String, FocusNode> _posterNodes = {};
  String? _focusedKey;
  String? _lastKey;
  bool _rowFocused = false;
  bool _chipsFocused = false;
  int _selected = 0;

  NgPersonController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _selected = _c.selected;
    _c.addListener(_changed);
  }

  @override
  void didUpdateWidget(NgPersonPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_changed);
    widget.controller.addListener(_changed);
    _selected = _c.selected;
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    for (final n in _chipNodes.values) {
      n.dispose();
    }
    for (final n in _posterNodes.values) {
      n.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (_c.selected != _selected) {
      // Another chip: the row starts again from its first title.
      _selected = _c.selected;
      final hadFocus = _rowFocused;
      _focusedKey = null;
      _lastKey = null;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      if (hadFocus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _focusRow();
        });
      }
    }
    setState(() {});
  }

  FocusNode _chipNode(NgPersonFilter f) =>
      _chipNodes.putIfAbsent(f, () => FocusNode(debugLabel: 'ng-person-chip ${f.name}'));

  FocusNode _posterNode(String key) =>
      _posterNodes.putIfAbsent(key, () => FocusNode(debugLabel: 'ng-person-title $key'));

  /// Scrolls so the card at [index] and its ring sit inside the safe area.
  void _reveal(int index) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final atLeft = index * NgPersonLayout.pitch;
    final atRight =
        NgPersonLayout.rowLeft +
        index * NgPersonLayout.pitch +
        NgPersonLayout.poster.width +
        NgPersonLayout.focusGrow -
        (position.viewportDimension - NgMovieLayout.right);
    var target = math.min(math.max(_scroll.offset, atRight), atLeft);
    target = math.min(math.max(target, 0.0), position.maxScrollExtent);
    if ((target - _scroll.offset).abs() < .5) return;
    if (NgKit.debugFreezeMotion) {
      _scroll.jumpTo(target);
    } else {
      unawaited(_scroll.animateTo(target, duration: const Duration(milliseconds: 260), curve: NgKit.ease));
    }
  }

  void _focusPoster(int index) {
    final shown = _c.shown;
    if (index < 0 || index >= shown.length) return;
    _reveal(index);
    _posterNode(shown[index].item.globalKey).requestFocus();
  }

  /// Down from the chips: the title focused last, else the first.
  void _focusRow() {
    final shown = _c.shown;
    if (shown.isEmpty) return;
    final last = shown.indexWhere((x) => x.item.globalKey == _lastKey);
    _focusPoster(math.max(0, last));
  }

  KeyEventResult _onRowKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) {
      _chipNode(_c.filters[_c.selected]).requestFocus();
      return KeyEventResult.handled;
    }
    // Nothing is under the row; no wrap.
    if (key == LogicalKeyboardKey.arrowDown) return KeyEventResult.handled;
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight) {
      final at = _c.shown.indexWhere((x) => x.item.globalKey == _focusedKey);
      if (at >= 0) _focusPoster(at + (key == LogicalKeyboardKey.arrowLeft ? -1 : 1));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _onChipKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) return KeyEventResult.handled;
    if (key == LogicalKeyboardKey.arrowDown) {
      _focusRow();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight) {
      final filters = _c.filters;
      final at = filters.indexWhere((f) => _chipNodes[f]?.hasFocus ?? false);
      final step = key == LogicalKeyboardKey.arrowLeft ? -1 : 1;
      if (at >= 0) {
        for (var i = at + step; i >= 0 && i < filters.length; i += step) {
          if (_c.count(filters[i]) == 0) continue;
          _chipNode(filters[i]).requestFocus();
          break;
        }
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _open(BuildContext context, NgPersonTitle title) {
    if (title.onServer) {
      widget.actions.openItem(context, title.item);
    } else {
      widget.onOpenOutside?.call(title.item);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final tokens = NgTokens.of(context);
        return ColoredBox(
          color: tokens.base,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              ..._header(tokens),
              ..._titles(context, size, tokens),
              const Positioned(right: NgMovieLayout.right, top: 27, child: NgClock()),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _header(NgTokens tokens) {
    final d = _c.data;
    final facts = _facts(d);
    return [
      Positioned(
        key: const ValueKey('portrait'),
        left: NgMovieLayout.left,
        top: NgPersonLayout.portraitTop,
        child: _portrait(d, tokens),
      ),
      Positioned(
        key: const ValueKey('name'),
        left: NgPersonLayout.textLeft,
        top: NgPersonLayout.nameTop,
        right: NgPersonLayout.nameRight,
        child: Text(
          d.name,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: NgKit.text(46, 48, tokens.textPrimary, weight: FontWeight.w700).copyWith(letterSpacing: -0.46),
        ),
      ),
      if (facts.isNotEmpty)
        Positioned(
          key: const ValueKey('facts'),
          left: NgPersonLayout.textLeft,
          top: NgPersonLayout.factsTop,
          right: NgMovieLayout.right,
          child: Align(alignment: Alignment.centerLeft, child: NgFactsLine(facts)),
        ),
      if ((d.bio ?? '').isNotEmpty)
        Positioned(
          key: const ValueKey('bio'),
          left: NgPersonLayout.textLeft,
          top: NgPersonLayout.bioTop,
          width: NgPersonLayout.bioWidth,
          child: NgFitLines(d.bio!, maxLines: 2, style: NgKit.text(14, 20, tokens.textBody)),
        ),
    ];
  }

  /// "Actor · Born 1949, New York · 14 titles on your servers".
  List<String> _facts(NgPersonData d) {
    final onServers = _c.count(NgPersonFilter.all);
    return [
      if (_c.acts) NgPersonStrings.actor,
      if (_c.directs) NgPersonStrings.director,
      ...?d.facts?.split(NgCaptions.separator).map((f) => f.trim()).where((f) => f.isNotEmpty),
      if (onServers > 0) NgPersonStrings.onServers(onServers),
    ];
  }

  Widget _portrait(NgPersonData d, NgTokens tokens) {
    final path = d.thumbPath;
    final serverId = _c.thumbServerId ?? d.titles.where((x) => x.onServer).firstOrNull?.item.serverId;
    return ClipOval(
      child: SizedBox.square(
        dimension: NgPersonLayout.portrait,
        child: NgPersonAvatar(name: d.name, path: path, serverId: serverId, size: NgPersonLayout.portrait),
      ),
    );
  }

  List<Widget> _titles(BuildContext context, Size size, NgTokens tokens) {
    if (_c.data.titles.isEmpty) {
      // Nothing to show yet: no skeleton on this board, Back still works.
      if (!_c.titlesLoaded) return const [];
      return [
        Positioned(
          key: const ValueKey('message'),
          left: NgMovieLayout.left,
          top: NgPersonLayout.rowTitleTop,
          right: NgMovieLayout.right,
          child: Text(
            _c.titlesFailed ? NgPersonStrings.titlesFailed : NgPersonStrings.noTitles(_c.name),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: NgKit.text(14, 20, tokens.textBody),
          ),
        ),
        if (_c.titlesFailed)
          Positioned(
            key: const ValueKey('retry'),
            left: NgMovieLayout.left + 3,
            top: NgPersonLayout.rowTop,
            child: NgPill(
              label: NgPersonStrings.tryAgain,
              autofocus: true,
              onPressed: () => unawaited(_c.reloadTitles()),
            ),
          ),
      ];
    }
    final filters = _c.filters;
    final filter = filters[_c.selected];
    final shown = _c.shown;
    return [
      Positioned(
        key: const ValueKey('chips'),
        left: NgMovieLayout.left,
        top: NgPersonLayout.chipsTop,
        child: _chips(filters, filter),
      ),
      Positioned(
        key: const ValueKey('row-title'),
        left: NgMovieLayout.left,
        top: NgPersonLayout.rowTitleTop,
        child: NgRowTitle(_rowTitle(filter, shown)),
      ),
      Positioned(
        key: const ValueKey('row'),
        left: 0,
        top: NgPersonLayout.rowTop - 12,
        width: size.width,
        height: NgPersonLayout.poster.height + 24,
        child: _row(context, size, shown),
      ),
      _caption(size, tokens, shown),
      if (shown.isNotEmpty)
        Positioned(
          key: const ValueKey('hints'),
          left: NgMovieLayout.left,
          top: NgPersonLayout.hintsTop,
          child: NgKeyHints(
            _chipsFocused
                ? [
                    (NgPersonStrings.keyOk, NgPersonStrings.showsThese),
                    (NgPersonStrings.keyDown, NgPersonStrings.goesToTitles),
                  ]
                : [
                    (NgPersonStrings.keyOk, NgPersonStrings.opensTitle),
                    (NgPersonStrings.keyUp, NgPersonStrings.filters),
                  ],
          ),
        ),
    ];
  }

  /// "On Tower" when every title shown is on one server, else "On your servers".
  String _rowTitle(NgPersonFilter filter, List<NgPersonTitle> shown) {
    if (filter == NgPersonFilter.outside) return NgPersonStrings.notOnYourServers;
    final servers = {
      for (final x in shown) (x.item.serverName ?? '').isEmpty ? (_c.serverName ?? '') : x.item.serverName!,
    };
    final only = servers.length == 1 ? servers.first : '';
    return only.isEmpty ? NgPersonStrings.onYourServers : NgPersonStrings.onServer(only);
  }

  String _chipLabel(NgPersonFilter f) {
    final n = _c.count(f);
    return switch (f) {
      NgPersonFilter.all => NgPersonStrings.chipAll(n),
      NgPersonFilter.movies => NgPersonStrings.chipMovies(n),
      NgPersonFilter.shows => NgPersonStrings.chipShows(n),
      NgPersonFilter.outside => NgPersonStrings.chipOutside(n),
    };
  }

  Widget _chips(List<NgPersonFilter> filters, NgPersonFilter chosen) {
    return Focus(
      skipTraversal: true,
      canRequestFocus: false,
      onFocusChange: (f) => setState(() => _chipsFocused = f),
      onKeyEvent: _onChipKey,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, f) in filters.indexed) ...[
            if (i > 0) const SizedBox(width: NgPersonLayout.chipGap),
            NgChip(
              key: ValueKey('ng-person-chip-${f.name}'),
              label: _chipLabel(f),
              chosen: f == chosen,
              // A chip with nothing under it is skipped by the D-pad.
              enabled: _c.count(f) > 0,
              focusNode: _chipNode(f),
              onPressed: () => _c.select(i),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, Size size, List<NgPersonTitle> shown) {
    return Focus(
      skipTraversal: true,
      canRequestFocus: false,
      onFocusChange: (f) => setState(() {
        _rowFocused = f;
        if (!f) _focusedKey = null;
      }),
      onKeyEvent: _onRowKey,
      child: ListenableBuilder(
        listenable: _scroll,
        builder: (context, _) {
          final offset = _scroll.hasClients ? _scroll.offset : 0.0;
          return NgLookAhead(
            child: ListView.builder(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.only(left: NgPersonLayout.rowLeft, right: NgPersonLayout.rowEndPad, top: 12),
              itemExtent: NgPersonLayout.pitch,
              itemCount: shown.length,
              itemBuilder: (context, i) {
                final title = shown[i];
                final key = title.item.globalKey;
                final x = NgPersonLayout.rowLeft + i * NgPersonLayout.pitch - offset;
                // A card cut by the screen edge (the ninth on the board), or one scrolled out on the left.
                final peek = x + NgPersonLayout.poster.width > size.width + 1 || x < NgPersonLayout.rowLeft - 1;
                return Align(
                  alignment: Alignment.topLeft,
                  child: _PersonPoster(
                    key: ValueKey('ng-person-title-$key'),
                    title: title,
                    focusNode: _posterNode(key),
                    autofocus: i == 0,
                    peek: peek,
                    rowFocused: _rowFocused,
                    onFocused: () => setState(() {
                      _focusedKey = key;
                      _lastKey = key;
                    }),
                    onPressed: () => _open(context, title),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  /// "Avatar · 2009" and "as Dr. Grace Augustine" under the focused poster; they follow it as the row scrolls.
  Widget _caption(Size size, NgTokens tokens, List<NgPersonTitle> shown) {
    return ListenableBuilder(
      listenable: _scroll,
      builder: (context, _) {
        final i = shown.indexWhere((x) => x.item.globalKey == _focusedKey);
        if (i < 0) return const SizedBox.shrink();
        final title = shown[i];
        final offset = _scroll.hasClients ? _scroll.offset : 0.0;
        final x = NgPersonLayout.rowLeft + i * NgPersonLayout.pitch - offset;
        // Up to 280 wide, never past the safe line, never narrower than the poster.
        final room = math.max(NgPersonLayout.poster.width, math.min(280.0, size.width - NgMovieLayout.right - x));
        final name = NgKit.text(13, 18, tokens.textSecondary, weight: FontWeight.w600);
        final role = title.role;
        return Positioned(
          key: const ValueKey('caption'),
          left: x,
          top: NgPersonLayout.captionTop,
          width: room,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text.rich(
                TextSpan(
                  text: title.item.displayTitle,
                  children: [
                    if (title.item.year != null)
                      TextSpan(
                        text: '${NgCaptions.separator}${title.item.year}',
                        style: name.copyWith(color: tokens.textTertiary, fontWeight: FontWeight.w500),
                      ),
                  ],
                ),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: name,
              ),
              if (role != null && role.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  NgPersonStrings.asRole(role),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: NgKit.text(12, 16, tokens.textSecondary, weight: FontWeight.w500),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// A title's poster on the person page: 98 x 147 in the card frame (ring and lift when focused, row-mates and
/// the peeking card dimmed), quality badges stacked bottom-right (1080p is silent). The title and role under the
/// focused poster are the page's own caption row.
class _PersonPoster extends StatefulWidget {
  const _PersonPoster({
    super.key,
    required this.title,
    required this.focusNode,
    required this.autofocus,
    required this.peek,
    required this.rowFocused,
    required this.onFocused,
    required this.onPressed,
  });

  final NgPersonTitle title;
  final FocusNode focusNode;
  final bool autofocus;
  final bool peek;
  final bool rowFocused;
  final VoidCallback onFocused;
  final VoidCallback onPressed;

  @override
  State<_PersonPoster> createState() => _PersonPosterState();
}

class _PersonPosterState extends State<_PersonPoster> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.title.item;
    final badges = NgCaptions.badges(NgTitleFormat.of(item));
    final size = NgPersonLayout.poster;
    final progress = NgCaptions.progress(item);
    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: (f) {
        setState(() => _focused = f);
        if (f) widget.onFocused();
      },
      onKeyEvent: (node, event) => ngHandleCardKey(event, (key) {
        if (key == NgCardKey.select) {
          widget.onPressed();
          return true;
        }
        return false;
      }),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: NgCardFrame(
          size: size,
          radius: NgTokens.of(context).posterRadius,
          focused: _focused,
          dimmed: widget.peek || (widget.rowFocused && !_focused),
          child: Stack(
            fit: StackFit.expand,
            children: [
              NgArt.poster(item, width: size.width, height: size.height, radius: 0),
              if (progress != null)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: NgProgressBar(fraction: progress),
                ),
              if (badges.isNotEmpty)
                Positioned(
                  right: 5,
                  bottom: progress != null ? 18 : 5,
                  child: NgQualityBadges(labels: badges),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
