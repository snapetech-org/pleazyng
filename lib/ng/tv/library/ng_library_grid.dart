import '../../../utils/platform_detector.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../media/media_item.dart';
import '../../../widgets/app_icon.dart';
import '../../core/home/home_row.dart';
import '../../core/titles/title_group.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_target.dart';
import '../../../i18n/strings.g.dart';
import '../home/ng_home_cards.dart';
import '../kit/ng_glyph.dart';
import '../kit/ng_kit_theme.dart';
import 'ng_library_list.dart';
import '../theme/ng_obsidian.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_surfaces.dart';

/// The poster grid of the library and search pages (S2 library.png, S3 sizes): 8 columns of 88 x 132 at a 100 x 186 pitch,
/// one [NgDimRow] per line so the focused poster's row-mates dim. Rows are built lazily; a title whose page has not
/// arrived shows a quiet placeholder that cannot take focus.
class NgTitleGrid extends StatelessWidget {
  const NgTitleGrid({
    super.key,
    required this.count,
    required this.titleAt,
    required this.keyFor,
    required this.onKey,
    required this.controller,
    this.onFocused,
    this.artworkFor,
    this.shareWatched = true,
    this.decorate,
    this.isSelected,
    this.trailing,
    this.topPadding = 0,
    this.columns,
    this.fillRightInset,
    this.scale = 1,
    this.list = false,
    this.failedAt,
    this.onRetry,
  });

  final int count;
  final TitleGroup? Function(int index) titleAt;
  final NgFocusKey Function(int index) keyFor;
  final bool Function(int index, NgCardKey key) onKey;
  final ScrollController controller;
  final ValueChanged<int>? onFocused;

  final Widget? Function(MediaItem item)? artworkFor;
  final bool shareWatched;

  /// Wraps a title's card (Home's context menu on Continue Watching cards).
  final Widget Function(BuildContext context, MediaItem item, Widget card)? decorate;

  /// Selection mode: whether the title at an index is selected (null = not selecting).
  final bool Function(int index)? isSelected;

  /// A tile after the last title (search: "Search everything").
  final Widget? trailing;
  final double topPadding;

  /// A grid without an A-Z strip: the room left over before this right inset is shared out as extra gap between the
  /// columns, so the last column ends on the page margin.
  final double? fillRightInset;

  /// The card size step (his Library density): the posters and the row pitch are the board's times this.
  final double scale;

  /// Whether the title at an index failed to load; its cell becomes a focusable Retry tile ([onRetry] on OK).
  final bool Function(int index)? failedAt;
  final void Function(int index)? onRetry;

  /// The list view: one [NgTitleRow] per line instead of poster columns.
  final bool list;

  /// Columns (the search results use 5); defaults to [columnsFor] the canvas.
  final int? columns;

  /// How many grid columns fit between the content edge (x 104) and the A-Z strip (64 from the right edge): 8 on
  /// the S2 960 canvas, 10 on the 1200 one.
  static int columnsFor(BuildContext context, {double rightInset = 64, double scale = 1}) {
    final tokens = NgTokens.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final room = width - rightInset - tokens.contentLeft - NgObsidian.leadInset - tokens.gridPosterSize.width * scale;
    final columns = (room / columnPitch(tokens, scale: scale)).floor() + 1;
    return columns < 1 ? tokens.gridColumns : columns;
  }

  /// The pitch between columns.
  static double columnPitch(NgTokens tokens, {double scale = 1}) =>
      tokens.gridPosterSize.width * scale + tokens.cardGap;

  /// The poster size at [scale].
  static Size posterSize(NgTokens tokens, double scale) =>
      Size(tokens.gridPosterSize.width * scale, tokens.gridPosterSize.height * scale);

  /// The row pitch at [scale]: the caption line under the poster stays the same height.
  static double rowPitch(NgTokens tokens, double scale, {bool list = false}) =>
      list ? NgTitleRow.pitch : tokens.gridRowPitch + tokens.gridPosterSize.height * (scale - 1);

  /// Where the trailing tile goes: it spans two columns, so it starts a new row when only one is left.
  int _trailingIndex(int columns) => trailingIndexOf(count, columns);

  /// The cell index of the trailing tile for [count] titles in [columns].
  static int trailingIndexOf(int count, int columns) => count % columns == columns - 1 ? count + 1 : count;

  int _rows(BuildContext context) {
    final columns = list ? 1 : (this.columns ?? columnsFor(context, scale: scale));
    final slots = trailing == null ? count : _trailingIndex(columns) + 2;
    return (slots / columns).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final inset = fillRightInset;
    if (inset == null || list) return _grid(context, NgTokens.of(context).cardGap);
    return LayoutBuilder(
      builder: (context, box) {
        final tokens = NgTokens.of(context);
        final columns = this.columns ?? columnsFor(context, rightInset: inset, scale: scale);
        final room = box.maxWidth - inset - NgObsidian.leadInset - columns * tokens.gridPosterSize.width * scale;
        final gap = columns > 1 ? room / (columns - 1) : tokens.cardGap;
        return _grid(context, gap < tokens.cardGap ? tokens.cardGap : gap);
      },
    );
  }

  Widget _grid(BuildContext context, double gap) {
    final tokens = NgTokens.of(context);
    final columns = list ? 1 : (this.columns ?? columnsFor(context, scale: scale));
    final rows = _rows(context);
    final pitch = rowPitch(tokens, scale, list: list);
    // The focused row rests second from the top whichever row it is, the last included: room under the last row
    // for it to scroll up that far (Nick 12-12).
    return LayoutBuilder(
      builder: (context, box) => ListView.builder(
        controller: controller,
        physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
        clipBehavior: Clip.none,
        padding: EdgeInsets.only(
          top: topPadding,
          bottom: math.max(200, box.maxHeight - topPadding - 2 * pitch + 40),
          left: list ? 0 : NgObsidian.leadInset,
        ),
        itemExtent: pitch,
        itemCount: rows,
        itemBuilder: (context, row) {
          if (list) {
            // Clear of the A-Z strip on the right.
            return Padding(padding: const EdgeInsets.only(right: 72), child: _listCell(context, row));
          }
          return NgDimRow(
            key: ValueKey('ng-grid-row-$row'),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var column = 0; column < columns; column++)
                  if (trailing == null || row * columns + column != _trailingIndex(columns) + 1) ...[
                    if (column > 0) SizedBox(width: gap),
                    _cell(context, tokens, row * columns + column, column, columns),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _retryTile(BuildContext context, NgTokens tokens, int index, Size size) => NgRetryTile(
    key: ValueKey('ng-retry-$index'),
    focusKey: keyFor(index),
    size: size,
    onKey: (key) {
      if (key == NgCardKey.select) {
        onRetry?.call(index);
        return true;
      }
      return onKey(index, key);
    },
    onFocused: () => onFocused?.call(index),
  );

  Widget _listCell(BuildContext context, int index) {
    final tokens = NgTokens.of(context);
    final title = titleAt(index);
    if (title == null && (failedAt?.call(index) ?? false)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: NgRetryTile(
          key: ValueKey('ng-retry-$index'),
          focusKey: keyFor(index),
          size: Size(double.infinity, NgTitleRow.pitch - 8),
          onKey: (key) {
            if (key == NgCardKey.select) {
              onRetry?.call(index);
              return true;
            }
            return onKey(index, key);
          },
          onFocused: () => onFocused?.call(index),
        ),
      );
    }
    if (title == null) {
      return Container(
        height: NgTitleRow.pitch - 12,
        margin: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(color: tokens.placeholder, borderRadius: BorderRadius.circular(tokens.posterRadius)),
      );
    }
    final item = title.cardItem(shared: shareWatched);
    final row = NgTitleRow(
      key: ValueKey('ng-list-${title.key}'),
      title: title,
      focusKey: keyFor(index),
      onKey: (key) => onKey(index, key),
      onFocused: () => onFocused?.call(index),
      artwork: artworkFor?.call(item),
      shareWatched: shareWatched,
      selected: isSelected?.call(index),
    );
    return decorate?.call(context, item, row) ?? row;
  }

  Widget _cell(BuildContext context, NgTokens tokens, int index, int column, int columns) {
    final size = posterSize(tokens, scale);
    if (list) return _listCell(context, index);
    if (trailing != null && index == _trailingIndex(columns)) {
      return SizedBox(
        width: size.width * 2 + tokens.cardGap,
        child: Align(alignment: Alignment.topLeft, child: trailing),
      );
    }
    if (index >= count) return SizedBox(width: size.width);
    final title = titleAt(index);
    if (title == null && (failedAt?.call(index) ?? false)) return _retryTile(context, tokens, index, size);
    if (title == null) {
      return Container(
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(color: tokens.placeholder, borderRadius: BorderRadius.circular(tokens.posterRadius)),
      );
    }
    final item = title.cardItem(shared: shareWatched);
    final selected = isSelected?.call(index);
    final card = NgHomeCard(
      key: ValueKey('ng-grid-${title.key}'),
      item: item,
      shape: HomeCardShape.poster,
      size: size,
      format: title.format,
      progress: shareWatched ? title.progress : null,
      focusKey: keyFor(index),
      alignCaptionEnd: column >= columns - 2,
      captionAlways: true,
      artwork: artworkFor?.call(item),
      onKey: (key) => onKey(index, key),
      onFocused: () => onFocused?.call(index),
    );
    final decorated = decorate?.call(context, item, card) ?? card;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        decorated,
        if (selected != null)
          Positioned(
            right: 6,
            top: 6,
            child: IgnorePointer(child: _NgSelectionMark(selected: selected)),
          ),
      ],
    );
  }
}

class _NgSelectionMark extends StatelessWidget {
  const _NgSelectionMark({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return Container(
      key: ValueKey(selected ? 'ng-selected' : 'ng-unselected'),
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? tokens.accent : const Color(0xB3050608),
        border: Border.all(color: tokens.textPrimary.withValues(alpha: 0.6), width: 1.5),
      ),
      child: selected ? AppIcon(Symbols.check_rounded, size: 14, color: tokens.accentInk) : null,
    );
  }
}

/// The A-Z strip right of the grid (S3: x 896 to 912, centre 904, 15.2 pitch from y 112): letters 11/600, the
/// current one in the primary tone with the accent dot; focused, a small tinted key with the ring.
class NgAlphaStrip extends StatelessWidget {
  const NgAlphaStrip({
    super.key,
    required this.letters,
    required this.current,
    required this.keyFor,
    required this.onKey,
    this.pitch = 20,
  });

  final List<String> letters;
  final String? current;
  final NgFocusKey Function(String letter) keyFor;
  final bool Function(int index, NgCardKey key) onKey;
  final double pitch;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final available = MediaQuery.sizeOf(context).height - 112 - 27 - 12;
    // The whole alphabet shows: letters the library has are keys, the others stay as disabled marks (R3).
    final all = <String>[
      if (letters.contains('#')) '#',
      for (var c = 0x41; c <= 0x5A; c++) String.fromCharCode(c),
      for (final l in letters)
        if (l != '#' && !(l.length == 1 && l.codeUnitAt(0) >= 0x41 && l.codeUnitAt(0) <= 0x5A)) l,
    ];
    final step = all.length * pitch > available && all.isNotEmpty ? available / all.length : pitch;
    // S4: the alphabet sits in a glass capsule (cheap: a tinted fill with the glass edge, no live blur).
    return DecoratedBox(
      key: const ValueKey('ng-alpha-capsule'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: const Color(0x14FFFFFF),
        border: Border.all(color: const Color(0x24FFFFFF)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 7),
        child: SizedBox(
          key: const ValueKey('ng-alpha-strip'),
          width: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final letter in all)
                SizedBox(
                  height: step,
                  child: letters.contains(letter)
                      ? _NgAlphaLetter(
                          letter: letter,
                          current: letter == current,
                          focusKey: keyFor(letter),
                          onKey: (key) => onKey(letters.indexOf(letter), key),
                          tokens: tokens,
                        )
                      : OverflowBox(
                          maxWidth: 22,
                          maxHeight: 20,
                          child: Container(
                            width: 22,
                            height: 18,
                            alignment: Alignment.center,
                            child: Text(letter, style: tokens.alphaLetter(tokens.textTertiary.withValues(alpha: .4))),
                          ),
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NgAlphaLetter extends StatefulWidget {
  const _NgAlphaLetter({
    required this.letter,
    required this.current,
    required this.focusKey,
    required this.onKey,
    required this.tokens,
  });

  final String letter;
  final bool current;
  final NgFocusKey focusKey;
  final bool Function(NgCardKey key) onKey;
  final NgTokens tokens;

  @override
  State<_NgAlphaLetter> createState() => _NgAlphaLetterState();
}

class _NgAlphaLetterState extends State<_NgAlphaLetter> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final color = _focused || widget.current
        ? const Color(0xFF07080B)
        : tokens.textPrimary.withValues(alpha: .62); // inactive letters read at ~62%
    return NgFocusTarget(
      focusKey: widget.focusKey,
      onKeyEvent: (node, event) => ngHandleCardKey(event, widget.onKey),
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: GestureDetector(
        onTap: () => widget.onKey(NgCardKey.select),
        child: OverflowBox(
          maxWidth: 22,
          maxHeight: 20,
          child: Container(
            width: 22,
            height: 18,
            alignment: Alignment.center,
            decoration: _focused || widget.current
                ? BoxDecoration(color: const Color(0xFFF5F7FA), borderRadius: BorderRadius.circular(4))
                : null,
            child: Text(widget.letter, style: tokens.alphaLetter(color)),
          ),
        ),
      ),
    );
  }
}

/// A focusable tile with a label (genres, "Search everything"): the rest fill and an inner line, radius 12;
/// focused, the tint and the outside ring.
class NgLabelTile extends StatefulWidget {
  const NgLabelTile({
    super.key,
    required this.focusKey,
    required this.size,
    required this.onKey,
    required this.child,
    this.onFocused,
  });

  final NgFocusKey focusKey;
  final Size size;
  final bool Function(NgCardKey key) onKey;
  final VoidCallback? onFocused;
  final Widget child;

  @override
  State<NgLabelTile> createState() => _NgLabelTileState();
}

class _NgLabelTileState extends State<NgLabelTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final focus = tokens.focus;
    return NgFocusTarget(
      focusKey: widget.focusKey,
      onKeyEvent: (node, event) => ngHandleCardKey(event, widget.onKey),
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (focused) widget.onFocused?.call();
      },
      child: GestureDetector(
        onTap: () => widget.onKey(NgCardKey.select),
        onLongPress: () => widget.onKey(NgCardKey.menu),
        onSecondaryTap: () => widget.onKey(NgCardKey.menu),
        child: AnimatedScale(
          scale: _focused ? focus.buttonScale : 1,
          duration: tokens.focusMove,
          child: Container(
            width: widget.size.width,
            height: widget.size.height,
            decoration: ShapeDecoration(
              color: _focused ? Color.alphaBlend(focus.fill, tokens.restFill) : tokens.restFill,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(tokens.collectionRadius),
                side: _focused ? focus.outsideRing : BorderSide(color: tokens.innerLine),
              ),
              shadows: _focused ? focus.lift : const [],
            ),
            child: DefaultTextStyle(
              style: tokens.text(14, 18, _focused ? focus.onFill : tokens.textPrimary, weight: FontWeight.w600),
              child: IconTheme(
                data: IconThemeData(color: _focused ? focus.iconOnFill : tokens.textPrimary, size: 18),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A focus target that hands its focused state to [builder] and routes the D-pad through [onKey] (tabs, pills,
/// keyboard keys, recents).
class NgFocusableBuilder extends StatefulWidget {
  const NgFocusableBuilder({
    super.key,
    required this.focusKey,
    required this.onKey,
    required this.builder,
    this.onFocused,
  });

  final NgFocusKey focusKey;
  final bool Function(NgCardKey key) onKey;
  final Widget Function(BuildContext context, bool focused) builder;
  final VoidCallback? onFocused;

  @override
  State<NgFocusableBuilder> createState() => _NgFocusableBuilderState();
}

class _NgFocusableBuilderState extends State<NgFocusableBuilder> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => NgFocusTarget(
    focusKey: widget.focusKey,
    onKeyEvent: (node, event) => ngHandleCardKey(event, widget.onKey),
    onFocusChange: (focused) {
      setState(() => _focused = focused);
      if (focused) widget.onFocused?.call();
    },
    child: GestureDetector(onTap: () => widget.onKey(NgCardKey.select), child: widget.builder(context, _focused)),
  );
}

/// A page that did not load: a quiet tile with the alert mark and "Retry"; OK loads the page again.
class NgRetryTile extends StatefulWidget {
  const NgRetryTile({super.key, required this.focusKey, required this.size, required this.onKey, this.onFocused});

  final NgFocusKey focusKey;
  final Size size;
  final bool Function(NgCardKey key) onKey;
  final VoidCallback? onFocused;

  @override
  State<NgRetryTile> createState() => _NgRetryTileState();
}

class _NgRetryTileState extends State<NgRetryTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return NgFocusTarget(
      focusKey: widget.focusKey,
      onKeyEvent: (node, event) => ngHandleCardKey(event, widget.onKey),
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (focused) widget.onFocused?.call();
      },
      child: GestureDetector(
        onTap: () => widget.onKey(NgCardKey.select),
        child: Container(
          width: widget.size.width.isFinite ? widget.size.width : null,
          height: widget.size.height,
          decoration: BoxDecoration(
            color: tokens.placeholder,
            borderRadius: BorderRadius.circular(tokens.posterRadius),
            border: Border.all(color: _focused ? tokens.accent : const Color(0x00000000), width: 2),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const NgGlyph('alert', size: 18, color: NgKit.error),
                const SizedBox(height: 6),
                Text(t.ng.b11.library.retry, style: NgKit.text(12, 16, tokens.textPrimary, weight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
