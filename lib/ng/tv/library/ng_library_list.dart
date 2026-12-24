import 'package:flutter/material.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../core/media/ng_duration.dart';
import '../kit/ng_glyph.dart';
import '../theme/ng_tokens.dart';
import '../../core/titles/title_group.dart';
import '../../core/home/home_row.dart' show HomeCardShape;
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_target.dart';
import '../home/ng_captions.dart';
import '../home/ng_home_cards.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_rows.dart';

/// One title of the library's list view: the NG row with a small poster, the title with its year, and a caption of
/// the quality and the watched state. Same keys and focus contract as a grid card ([NgHomeCard]).
class NgTitleRow extends StatefulWidget {
  const NgTitleRow({
    super.key,
    required this.title,
    required this.focusKey,
    required this.onKey,
    this.onFocused,
    this.artwork,
    this.shareWatched = true,
    this.selected,
  });

  final TitleGroup title;
  final NgFocusKey focusKey;
  final bool Function(NgCardKey key) onKey;
  final VoidCallback? onFocused;
  final Widget? artwork;
  final bool shareWatched;

  /// Selection mode: whether this row is picked (null = not selecting).
  final bool? selected;

  /// Poster thumb of a row.
  static const Size thumb = Size(32, 48);

  /// Row pitch of the list.
  static const double pitch = 56;

  @override
  State<NgTitleRow> createState() => _NgTitleRowState();
}

class _NgTitleRowState extends State<NgTitleRow> {
  bool _focused = false;

  String _caption(MediaItem item) {
    final quality = NgCaptions.quality(widget.title.format);
    return quality;
  }

  /// The right-aligned columns: year, how big (seasons, episodes, runtime), rating, watched; the pick box last.
  Widget _columns(BuildContext context, MediaItem item) {
    final tokens = NgTokens.of(context);
    final style = NgKit.text(14, 20, tokens.textSecondary, weight: FontWeight.w500);
    Widget column(String? text, double width) => SizedBox(
      width: width,
      child: Text(
        text ?? '',
        key: text == null ? null : ValueKey('ng-title-col-$text'),
        textAlign: TextAlign.end,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
    final year = NgCaptions.year(item);
    final size = switch (item.kind) {
      MediaKind.show => () {
        final seasons = item.childCount ?? 0;
        final s = t.ng.s3c.detail;
        return seasons <= 0 ? null : (seasons == 1 ? s.oneSeason : s.seasons(n: seasons));
      }(),
      MediaKind.season => item.leafCount == null ? null : t.ng.s3c.detail.episodeCount(n: item.leafCount!),
      _ => item.durationMs != null && item.durationMs! > 0 ? ngRuntime(item.durationMs!) : null,
    };
    final rating = item.rating == null || item.rating! <= 0 ? null : item.rating!.toStringAsFixed(1);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        column(year, 56),
        const SizedBox(width: 20),
        column(size, 112),
        const SizedBox(width: 20),
        column(rating, 44),
        const SizedBox(width: 20),
        SizedBox(
          width: 28,
          child: item.isWatched
              ? Align(
                  alignment: Alignment.centerRight,
                  child: NgGlyph('check', size: 16, color: tokens.textSecondary, strokeWidth: 2.2),
                )
              : null,
        ),
        if (widget.selected != null) ...[const SizedBox(width: 16), NgRowEnd.checkbox(widget.selected!)],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.title.cardItem(shared: widget.shareWatched);
    final caption = _caption(item);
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
        child: SizedBox(
          height: NgTitleRow.pitch,
          child: NgRowView(
            label: item.displayTitle,
            caption: caption.isEmpty ? null : caption,
            state: _focused ? NgPartState.focus : NgPartState.rest,
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox.fromSize(
                size: NgTitleRow.thumb,
                child: widget.artwork ?? NgCardArt(item: item, shape: HomeCardShape.poster, size: NgTitleRow.thumb),
              ),
            ),
            end: NgRowEnd.custom(_columns(context, item)),
            width: double.infinity,
            height: NgTitleRow.pitch - 4,
          ),
        ),
      ),
    );
  }
}
