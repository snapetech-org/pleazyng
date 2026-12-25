import 'dart:async';

import 'package:flutter/material.dart';

import '../../../navigation/tv_screen_hooks.dart';
import '../debug/ng_legacy_detector.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_dialogs.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_overlays.dart';
import '../kit/ng_pressable.dart';
import '../kit/ng_progress.dart';
import '../kit/ng_rows.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_surfaces.dart';

/// The Sources page in the library-browse language (lib-05; the other screens of that family use the same tabs,
/// poster grid and side panels): the title, a row of pills (the page's actions, Options, Search), the kind filter
/// as chosen pills, rows for the sources, downloads and links, posters for a shelf. Hold OK or press Right on a
/// row for what can be done with it; Options opens the sort, status and tools panel.
Widget? ngSourcesPage(BuildContext context, TvSources page) => _NgSources(page: page);

Widget? ngSourcePoster(BuildContext context, TvSourcePoster poster) => _Poster(poster: poster);

String _glyph(TvSourcesGlyph g) => switch (g) {
  TvSourcesGlyph.podcast => 'mic',
  TvSourcesGlyph.play => 'play',
  TvSourcesGlyph.library => 'book',
  TvSourcesGlyph.cloud => 'server',
  TvSourcesGlyph.tune => 'gear',
  TvSourcesGlyph.source => 'server',
  TvSourcesGlyph.download => 'download',
  TvSourcesGlyph.bookmark => 'pin',
  TvSourcesGlyph.folder => 'folder',
  TvSourcesGlyph.book => 'book',
  TvSourcesGlyph.audio => 'audio',
  TvSourcesGlyph.music => 'music',
  TvSourcesGlyph.video => 'film',
  TvSourcesGlyph.file => 'file',
  TvSourcesGlyph.comic => 'cards',
};

/// Asks for a search text and hands it to [onSearch]; saving it empty clears the search.
Future<void> ngSourcesSearch(BuildContext context, String label, String query, void Function(String) onSearch) async {
  final text = await showNgInputDialog(context, title: label, initial: query, placeholder: label, required: false);
  if (text != null) onSearch(text.trim());
}

/// The large page title of the Sources pages.
TextStyle ngSourcesTitle(NgTokens tokens) =>
    NgKit.text(34, 38, tokens.textPrimary, weight: FontWeight.w700).copyWith(letterSpacing: -0.34);

/// The title over a shelf or a group of tiles.
TextStyle ngShelfTitle(NgTokens tokens) => NgKit.text(17, 22, tokens.textPrimary, weight: FontWeight.w700);

/// The side panel of a page's Options or of one row: the groups of [groups] under each other.
Future<void> ngSourcesMenu(BuildContext context, String title, List<TvSourcesMenuGroup> groups) async {
  final tokens = NgTokens.of(context);
  final pick = await showNgOverlay<TvSourcesMenuItem>(
    context,
    name: 'ng-sources-menu',
    dim: NgKit.sheetDim,
    motion: NgOverlayMotion.fromRight,
    builder: (sheet) {
      var first = true;
      return NgSheetFrame(
        title: title,
        width: 380,
        child: NgSheetList(
          children: [
            for (final g in groups) ...[
              if (g.header != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                  child: Text(g.header!, style: NgKit.text(12, 16, tokens.textSecondary, weight: FontWeight.w700)),
                ),
              for (final item in g.items)
                NgRow(
                  label: item.label,
                  enabled: item.enabled,
                  destructive: item.destructive,
                  autofocus: first && item.enabled ? (first = false) == false : false,
                  end: item.selected ? NgRowEnd.check() : null,
                  onPressed: () => Navigator.of(sheet).pop(item),
                ),
            ],
          ],
        ),
      );
    },
  );
  pick?.onTap();
}

class _NgSources extends StatelessWidget {
  const _NgSources({required this.page});

  final TvSources page;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final p = page;
    return NgSurface(
      name: 'sources',
      child: ColoredBox(
        color: tokens.base,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(48, 28, 48, 48),
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ngSourcesTitle(tokens)),
                ),
                if (p.loading || p.indexing) ...[const SizedBox(width: 14), const NgSpinnerMark(size: 18)],
              ],
            ),
            if (p.hint != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(p.hint!, style: NgKit.text(14, 20, tokens.textSecondary, weight: FontWeight.w500)),
              ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                NgPill(
                  label: p.query.isEmpty ? p.searchLabel : '“${p.query}”',
                  icon: 'search',
                  small: true,
                  autofocus: true,
                  onPressed: () => unawaited(ngSourcesSearch(context, p.searchLabel, p.query, p.onSearch)),
                ),
                for (final a in p.actions)
                  NgPill(label: a.label, icon: a.glyph, small: true, enabled: a.enabled, onPressed: a.onTap),
                NgPill(
                  label: p.optionsLabel,
                  icon: 'more',
                  small: true,
                  onPressed: () => unawaited(ngSourcesMenu(context, p.optionsLabel, p.menu)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final k in p.kinds) NgPill(label: k.label, small: true, chosen: k.selected, onPressed: k.onTap),
              ],
            ),
            if (p.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: NgStatusLine(icon: 'alert', color: NgKit.error, text: p.error!),
              ),
            const SizedBox(height: 14),
            for (final s in p.sections) ...[
              if (s.title != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
                  child: Text(s.title!, style: NgKit.text(14, 18, tokens.textSecondary, weight: FontWeight.w700)),
                ),
              for (final r in s.rows) NgSourceRow(row: r),
              const SizedBox(height: 8),
            ],
            for (final r in p.rows) NgSourceRow(row: r),
            if (p.posters.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(spacing: 20, runSpacing: 26, children: [for (final w in p.posters) w]),
              ),
            if (p.showEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 18, 12, 4),
                child: Text(p.emptyText, style: NgKit.text(14, 20, tokens.textSecondary, weight: FontWeight.w500)),
              ),
            if (p.onLoadMore != null)
              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: NgPill(label: p.loadMoreLabel, small: true, onPressed: p.onLoadMore),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A source, a file, a download or a link.
class NgSourceRow extends StatelessWidget {
  const NgSourceRow({super.key, required this.row});

  final TvSourcesRow row;

  @override
  Widget build(BuildContext context) {
    final r = row;
    final percent = r.progress == null ? null : '${(r.progress!.clamp(0, 1) * 100).round()}%';
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: NgRow(
        label: r.title,
        caption: r.subtitle == null || r.subtitle!.isEmpty ? null : r.subtitle,
        icon: _glyph(r.glyph),
        leading: r.marker == null ? null : SizedBox(width: 22, height: 22, child: FittedBox(child: r.marker)),
        enabled: r.onTap != null,
        end: percent != null ? NgRowEnd.value(percent, chevron: false) : (r.chevron ? NgRowEnd.chevron() : null),
        onPressed: r.onTap,
        onMenu: r.menu.isEmpty
            ? null
            : () => unawaited(ngSourcesMenu(context, r.title, [TvSourcesMenuGroup(items: r.menu)])),
      ),
    );
  }
}

/// A poster of a shelf.
class _Poster extends StatelessWidget {
  const _Poster({required this.poster});

  final TvSourcePoster poster;

  @override
  Widget build(BuildContext context) => NgSourceCard(
    title: poster.title,
    subtitle: poster.subtitle,
    cover: poster.cover,
    progress: poster.progress,
    size: const Size(150, 225),
    onTap: poster.onTap,
    semanticLabel: poster.semanticLabel,
  );
}

/// A cover with the kit's card frame, the title and a second line under it.
class NgSourceCard extends StatelessWidget {
  const NgSourceCard({
    super.key,
    required this.title,
    required this.cover,
    required this.size,
    required this.onTap,
    this.subtitle,
    this.progress,
    this.semanticLabel,
    this.onMenu,
    this.focusNode,
  });

  final String title;
  final String? subtitle;
  final Widget cover;
  final double? progress;
  final Size size;
  final VoidCallback? onTap;

  /// Hold OK or the Menu key.
  final VoidCallback? onMenu;
  final String? semanticLabel;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return SizedBox(
      width: size.width,
      child: NgPressable(
        onPressed: onTap,
        onLongPress: onMenu,
        focusNode: focusNode,
        semanticLabel: semanticLabel ?? (subtitle == null ? title : '$title, $subtitle'),
        builder: (context, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NgCardFrame(
              size: size,
              radius: tokens.posterRadius,
              focused: state.focused,
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    cover,
                    if (progress != null)
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: LinearProgressIndicator(
                          value: progress!.clamp(0, 1),
                          minHeight: 3,
                          backgroundColor: const Color(0x66000000),
                          color: tokens.accent,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: NgKit.text(13, 17, state.focused ? tokens.textPrimary : tokens.textBody, weight: FontWeight.w600),
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NgKit.text(12, 16, tokens.textSecondary, weight: FontWeight.w500),
              ),
          ],
        ),
      ),
    );
  }
}
