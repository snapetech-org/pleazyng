import 'dart:async';

import 'package:flutter/material.dart';

import '../../../i18n/strings.g.dart';
import '../../../navigation/tv_screen_hooks.dart';
import '../debug/ng_legacy_detector.dart';
import '../kit/ng_capsule.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_glyph.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_pressable.dart';
import '../theme/ng_tokens.dart';
import 'ng_sources_page.dart';

/// The Connectors page opened from the sidebar: every connector as a tile under its group's title, in the design
/// of the Add source page. The groups and the connectors are the app's own list, so none can be missing here.
Widget? ngConnectorsPage(BuildContext context, TvConnectors page) => _Connectors(page: page);

const double _side = 48;

class _Connectors extends StatelessWidget {
  const _Connectors({required this.page});

  final TvConnectors page;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return NgSurface(
      name: 'connectors',
      child: ColoredBox(
        color: tokens.base,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(_side, 28, _side, 32),
          children: [
            Text(page.title, style: ngSourcesTitle(tokens)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (page.onSearch case final search?)
                  NgPill(
                    small: true,
                    icon: 'search',
                    label: page.query.isEmpty ? t.connectorBrowser.search : page.query,
                    onPressed: () => unawaited(ngSourcesSearch(context, t.connectorBrowser.search, page.query, search)),
                  ),
                if (page.query.isNotEmpty)
                  NgPill(small: true, icon: 'x', label: t.common.clear, onPressed: () => page.onSearch?.call('')),
                for (final category in page.categories)
                  NgPill(small: true, label: category.label, chosen: category.selected, onPressed: category.onTap),
              ],
            ),
            if (page.groups.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Text(
                  t.messages.noResultsFound,
                  style: NgKit.text(14, 20, tokens.textSecondary, weight: FontWeight.w500),
                ),
              ),
            for (final (i, group) in page.groups.indexed)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 18, bottom: 10),
                    child: Text(group.title, style: ngShelfTitle(tokens)),
                  ),
                  LayoutBuilder(
                    builder: (context, box) {
                      const gap = 12.0;
                      final columns = (box.maxWidth / 340).floor().clamp(1, 4);
                      final width = (box.maxWidth - gap * (columns - 1)) / columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final (j, tile) in group.tiles.indexed)
                            SizedBox(
                              width: width,
                              child: _ConnectorTile(tile: tile, autofocus: i == 0 && j == 0),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ConnectorTile extends StatelessWidget {
  const _ConnectorTile({required this.tile, required this.autofocus});

  final TvConnectorTile tile;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final status = tile.status;
    final usable = tile.onOpen != null;
    return NgPressable(
      key: ValueKey('connector-${tile.id}'),
      autofocus: autofocus,
      enabled: usable,
      focusableWhenDisabled: true,
      // A group can be taller than the screen: the tile with focus is brought to the middle, so neither it nor the
      // row after it sits cut off at the edge.
      onFocusChange: (focused) {
        if (focused) {
          unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 160)));
        }
      },
      onPressed: tile.onOpen,
      semanticLabel: [tile.title, ?status, tile.caption].join(', '),
      builder: (context, state) {
        final white = state.focused || state.pressed;
        final ink = white ? NgCapsule.ink : tokens.textPrimary;
        final quiet = white ? const Color(0xFF4B5563) : tokens.textSecondary;
        return Opacity(
          opacity: usable ? 1 : 0.5,
          child: Container(
            height: 88,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: ShapeDecoration(
              color: white ? NgCapsule.focusFill : const Color(0x0AFFFFFF),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(NgCapsule.restRadius),
                side: white ? BorderSide.none : const BorderSide(color: Color(0x12FFFFFF)),
              ),
              shadows: white ? NgKit.lift : const [],
            ),
            child: Row(
              children: [
                ExcludeSemantics(child: tile.mark),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              tile.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: NgKit.text(14.5, 19, ink, weight: FontWeight.w600),
                            ),
                          ),
                          if (status != null) ...[
                            const SizedBox(width: 8),
                            if (tile.connected) ...[NgGlyph('check', size: 12, color: quiet), const SizedBox(width: 3)],
                            Text(status, maxLines: 1, style: NgKit.text(11.5, 16, quiet, weight: FontWeight.w600)),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tile.caption,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: NgKit.text(12, 16, quiet, weight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
