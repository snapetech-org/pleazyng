import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../focus/focusable_text_field.dart';
import '../../focus/focusable_wrapper.dart';
import '../../i18n/strings.g.dart';
import '../../theme/mono_tokens.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/connector_artwork.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/sliver_cross_axis_layout_builder.dart';

enum ConnectorStatus { connected, configured, setupRequired }

class ConnectorCardEntry {
  const ConnectorCardEntry({
    required this.id,
    required this.title,
    required this.description,
    required this.artwork,
    required this.action,
    required this.onOpen,
    this.status,
  });

  final String id;
  final String title;
  final String description;
  final ConnectorArtwork artwork;
  final String action;
  final VoidCallback? onOpen;
  final ConnectorStatus? status;
}

class ConnectorGroup {
  const ConnectorGroup({required this.id, required this.title, required this.entries});

  final String id;
  final String title;
  final List<ConnectorCardEntry> entries;
}

class ConnectorGrid extends StatefulWidget {
  const ConnectorGrid({super.key, required this.groups, this.onSettings});

  final List<ConnectorGroup> groups;
  final VoidCallback? onSettings;

  @override
  State<ConnectorGrid> createState() => _ConnectorGridState();
}

class _ConnectorGridState extends State<ConnectorGrid> {
  final _search = TextEditingController();
  String? _groupId;
  String _filter = '';

  void _setFilter(String value) => setState(() => _filter = value.trim().toLowerCase());

  void _clearSearch() {
    _search.clear();
    _setFilter('');
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final groups = <ConnectorGroup>[
      for (final group in widget.groups)
        if (_groupId == null || _groupId == group.id)
          ConnectorGroup(
            id: group.id,
            title: group.title,
            entries: group.entries
                .where(
                  (entry) =>
                      _filter.isEmpty ||
                      entry.title.toLowerCase().contains(_filter) ||
                      entry.description.toLowerCase().contains(_filter) ||
                      group.title.toLowerCase().contains(_filter),
                )
                .toList(growable: false),
          ),
    ].where((group) => group.entries.isNotEmpty).toList(growable: false);
    final onSettings = widget.onSettings;
    return FocusedScrollScaffold(
      title: Text(t.connectorBrowser.title),
      focusableAppBarActions: onSettings != null,
      actions: [
        if (onSettings != null)
          IconButton(
            tooltip: t.connectorBrowser.settings,
            icon: const AppIcon(Symbols.settings_rounded),
            onPressed: onSettings,
          ),
      ],
      slivers: [
        SliverCrossAxisLayoutBuilder(
          builder: (context, width) {
            final inset = math.max(16.0, (width - 1240) / 2);
            final contentWidth = math.max(1.0, width - inset * 2);
            return SliverPadding(
              padding: EdgeInsets.fromLTRB(inset, 12, inset, 24),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _category(null, t.fileSources.all),
                            for (final group in widget.groups)
                              if (group.entries.isNotEmpty) _category(group.id, group.title),
                          ],
                        ),
                        const SizedBox(height: 12),
                        FocusableTextField(
                          controller: _search,
                          onChanged: _setFilter,
                          textInputAction: TextInputAction.search,
                          tvTextInputAutoOpenBehavior: TvTextInputAutoOpenBehavior.never,
                          decoration: InputDecoration(
                            labelText: t.connectorBrowser.search,
                            prefixIcon: const AppIcon(Symbols.search_rounded),
                            suffixIcon: _filter.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: t.common.clear,
                                    icon: const AppIcon(Symbols.close_rounded),
                                    onPressed: _clearSearch,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final group in groups) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 24, bottom: 10),
                        child: Semantics(
                          header: true,
                          child: Text(group.title, style: Theme.of(context).textTheme.titleMedium),
                        ),
                      ),
                    ),
                    _ConnectorCardSliver(key: ValueKey(group.id), width: contentWidth, entries: group.entries),
                  ],
                  if (groups.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(child: Text(t.messages.noResultsFound)),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _category(String? id, String label) {
    final selected = id == _groupId;
    void select() => setState(() => _groupId = id);
    return FocusableWrapper(
      key: ValueKey(id),
      onSelect: select,
      checked: selected,
      semanticLabel: label,
      descendantsAreFocusable: false,
      disableScale: true,
      borderRadius: MonoTokens.radiusFull,
      child: ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => select()),
    );
  }
}

class _ConnectorCardSliver extends StatelessWidget {
  const _ConnectorCardSliver({super.key, required this.width, required this.entries});

  final double width;
  final List<ConnectorCardEntry> entries;

  static const _gap = 12.0;
  static const _padding = 14.0;
  static const _radius = 20.0;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    final narrow = width < 560;
    final requestedColumns = width >= 1000
        ? 4
        : width >= 650
        ? 3
        : 2;
    final minCardWidth = scale.scale(narrow ? 150 : 190);
    final columns = ((width + _gap) / (minCardWidth + _gap)).floor().clamp(1, requestedColumns);
    final cardWidth = (width - _gap * (columns - 1)) / columns;
    final padding = cardWidth < 190 ? 12.0 : _padding;
    final contentWidth = cardWidth - padding * 2;
    final theme = Theme.of(context);
    final typography = theme.textTheme;
    final titleStyle = typography.titleMedium!;
    final bodyStyle = typography.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final actionStyle = typography.labelLarge!.copyWith(color: theme.colorScheme.primary);
    final statusStyle = typography.labelSmall!;
    final direction = Directionality.of(context);

    double heightOf(String text, TextStyle style, double availableWidth) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textScaler: scale,
        locale: Localizations.maybeLocaleOf(context),
      )..layout(maxWidth: math.max(1, availableWidth));
      final height = painter.height;
      painter.dispose();
      return height;
    }

    var extent = 0.0;
    for (final entry in entries) {
      final statusLabel = _statusLabel(entry.status);
      const artworkInsets =
          ConnectorArtworkBand.emblemSize + ConnectorArtworkBand.inset * 2 + ConnectorArtworkBand.gap + 16;
      final topRow = statusLabel == null
          ? ConnectorArtworkBand.height
          : math.max(
              ConnectorArtworkBand.height,
              ConnectorArtworkBand.inset * 2 + 8 + heightOf(statusLabel, statusStyle, contentWidth - artworkInsets),
            );
      final titleHeight = heightOf(entry.title, titleStyle, contentWidth);
      final bodyHeight = heightOf(entry.description, bodyStyle, contentWidth);
      final actionHeight = heightOf(entry.action, actionStyle, contentWidth - 24);
      extent = math.max(extent, padding * 2 + topRow + titleHeight + bodyHeight + math.max(18, actionHeight) + 28);
    }

    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: _gap,
        mainAxisSpacing: _gap,
        mainAxisExtent: extent.ceilToDouble(),
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final statusLabel = _statusLabel(entry.status);
        final colors = theme.colorScheme;
        final radius = BorderRadius.circular(theme.extension<MonoTokens>()?.radiusLg ?? _radius);
        return Material(
          key: ValueKey(entry.id),
          color: colors.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: colors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: FocusableWrapper(
            disableScale: true,
            useBackgroundFocus: true,
            borderRadii: radius,
            descendantsAreFocusable: false,
            semanticLabel: entry.title,
            semanticValue: [if (statusLabel != null) statusLabel, entry.description, entry.action].join(', '),
            onSelect: entry.onOpen,
            child: InkWell(
              canRequestFocus: false,
              onTap: entry.onOpen,
              child: Padding(
                padding: EdgeInsets.all(padding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ArtworkWithTooltip(
                      artwork: entry.artwork,
                      tooltip: entry.artwork == ConnectorArtwork.googleDrive ? entry.description : null,
                      trailing: statusLabel == null
                          ? null
                          : DecoratedBox(
                              decoration: BoxDecoration(
                                color: entry.status == ConnectorStatus.connected
                                    ? colors.primaryContainer
                                    : colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                child: Text(
                                  statusLabel,
                                  style: statusStyle.copyWith(
                                    color: entry.status == ConnectorStatus.connected
                                        ? colors.onPrimaryContainer
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(height: 10),
                    Text(entry.title, style: titleStyle),
                    const SizedBox(height: 5),
                    Text(entry.description, style: bodyStyle),
                    const SizedBox(height: 9),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.action,
                            style: entry.onOpen == null
                                ? actionStyle.copyWith(color: colors.onSurfaceVariant)
                                : actionStyle,
                          ),
                        ),
                        if (entry.onOpen != null) ...[
                          const SizedBox(width: 6),
                          AppIcon(
                            direction == TextDirection.rtl
                                ? Symbols.chevron_left_rounded
                                : Symbols.chevron_right_rounded,
                            color: colors.primary,
                            size: 18,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

String? _statusLabel(ConnectorStatus? status) => switch (status) {
  ConnectorStatus.connected => t.connectorBrowser.connected,
  ConnectorStatus.configured => t.connectorBrowser.configured,
  ConnectorStatus.setupRequired => t.connectorBrowser.setupRequired,
  null => null,
};

// The Google Drive developer brand guide calls for an action tooltip when
// its icon is used in an actionable control.
class _ArtworkWithTooltip extends StatelessWidget {
  const _ArtworkWithTooltip({required this.artwork, required this.tooltip, this.trailing});

  final ConnectorArtwork artwork;
  final String? tooltip;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final band = ConnectorArtworkBand(artwork, trailing: trailing);
    final message = tooltip;
    return message == null ? band : Tooltip(message: message, excludeFromSemantics: true, child: band);
  }
}
