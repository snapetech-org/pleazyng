import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../focus/focusable_text_field.dart';
import '../../focus/focusable_wrapper.dart';
import '../../i18n/strings.g.dart';
import '../../navigation/ui_hooks.dart';
import '../../theme/mono_tokens.dart';
import '../../utils/layout_constants.dart';
import '../../utils/platform_detector.dart';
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
    this.searchTerms = const [],
  });

  final String id;
  final String title;
  final String description;
  final ConnectorArtwork artwork;
  final String action;
  final VoidCallback? onOpen;
  final ConnectorStatus? status;
  final List<String> searchTerms;
}

class ConnectorGroup {
  const ConnectorGroup({required this.id, required this.title, required this.entries});

  final String id;
  final String title;
  final List<ConnectorCardEntry> entries;
}

class ConnectorGrid extends StatefulWidget {
  const ConnectorGrid({super.key, required this.groups, this.onSettings, this.initialQuery = ''});

  final List<ConnectorGroup> groups;
  final VoidCallback? onSettings;
  final String initialQuery;

  @override
  State<ConnectorGrid> createState() => _ConnectorGridState();
}

class _ConnectorGridState extends State<ConnectorGrid> {
  final _search = TextEditingController();
  final _firstCard = FocusNode(debugLabel: 'First connector');
  String? _groupId;
  String _filter = '';

  @override
  void initState() {
    super.initState();
    _search.text = widget.initialQuery;
    _filter = widget.initialQuery.trim().toLowerCase();
  }

  @override
  void didUpdateWidget(covariant ConnectorGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_groupId != null && !widget.groups.any((group) => group.id == _groupId && group.entries.isNotEmpty)) {
      _groupId = null;
    }
  }

  void _setFilter(String value) => setState(() => _filter = value.trim().toLowerCase());

  void _clearSearch() {
    _search.clear();
    _setFilter('');
  }

  @override
  void dispose() {
    _search.dispose();
    _firstCard.dispose();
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
                      entry.searchTerms.any((term) => term.toLowerCase().contains(_filter)) ||
                      group.title.toLowerCase().contains(_filter),
                )
                .toList(growable: false),
          ),
    ].where((group) => group.entries.isNotEmpty).toList(growable: false);
    final onSettings = widget.onSettings;
    // Opened on its own (no settings button to keep), the TV design draws the same groups as tiles.
    final tvPage = onSettings == null ? UiHooks.tvScreens?.connectors : null;
    if (tvPage != null) {
      final built = tvPage(
        context,
        TvConnectors(
          title: t.connectorBrowser.title,
          query: _search.text,
          onSearch: (query) {
            if (!mounted) return;
            _search.text = query;
            _setFilter(query);
          },
          categories: [
            TvSourcesKind(
              label: t.fileSources.all,
              selected: _groupId == null,
              onTap: () => setState(() => _groupId = null),
            ),
            for (final group in widget.groups)
              if (group.entries.isNotEmpty)
                TvSourcesKind(
                  label: group.title,
                  selected: _groupId == group.id,
                  onTap: () => setState(() => _groupId = group.id),
                ),
          ],
          groups: [
            for (final group in groups)
              TvConnectorGroup(
                title: group.title,
                tiles: [
                  for (final entry in group.entries)
                    TvConnectorTile(
                      id: entry.id,
                      title: entry.title,
                      caption: entry.description,
                      mark: ConnectorEmblem(entry.artwork, size: 34),
                      onOpen: entry.onOpen,
                      status: _statusLabel(entry.status),
                      connected: entry.status == ConnectorStatus.connected,
                    ),
                ],
              ),
          ],
        ),
      );
      if (built != null) return built;
    }
    final isTV = PlatformDetector.usesTvHomeLayout();
    final layoutScale = isTV ? 1.3 * TvLayoutConstants.scaleOf(context) : 1.0;
    final typography = Theme.of(context).textTheme;
    final searchStyle = isTV ? typography.bodyLarge?.apply(fontSizeFactor: layoutScale) : null;
    return FocusedScrollScaffold(
      title: Text(
        t.connectorBrowser.title,
        style: isTV ? typography.titleLarge?.apply(fontSizeFactor: layoutScale) : null,
      ),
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
            final minimumInset = isTV ? TvLayoutConstants.shelfHorizontalInset : 16.0;
            final inset = math.max(minimumInset, (width - 1240 * layoutScale) / 2);
            final contentWidth = math.max(1.0, width - inset * 2);
            return SliverPadding(
              padding: EdgeInsets.fromLTRB(inset, 12 * layoutScale, inset, 24 * layoutScale),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8 * layoutScale,
                          runSpacing: 8,
                          children: [
                            _category(null, t.fileSources.all, layoutScale),
                            for (final group in widget.groups)
                              if (group.entries.isNotEmpty) _category(group.id, group.title, layoutScale),
                          ],
                        ),
                        SizedBox(height: 12 * layoutScale),
                        FocusableTextField(
                          controller: _search,
                          onChanged: _setFilter,
                          onNavigateDown: isTV && groups.isNotEmpty
                              ? () {
                                  if (_firstCard.context != null) {
                                    _firstCard.requestFocus();
                                  } else {
                                    FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down);
                                  }
                                }
                              : null,
                          textInputAction: TextInputAction.search,
                          tvTextInputAutoOpenBehavior: TvTextInputAutoOpenBehavior.never,
                          style: searchStyle,
                          decoration: InputDecoration(
                            labelText: t.connectorBrowser.search,
                            labelStyle: searchStyle,
                            prefixIcon: AppIcon(Symbols.search_rounded, size: isTV ? 22 * layoutScale : null),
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
                        padding: EdgeInsets.only(top: 24 * layoutScale, bottom: 10 * layoutScale),
                        child: Semantics(
                          header: true,
                          child: Text(group.title, style: typography.titleMedium?.apply(fontSizeFactor: layoutScale)),
                        ),
                      ),
                    ),
                    _ConnectorCardSliver(
                      key: ValueKey(group.id),
                      width: contentWidth,
                      entries: group.entries,
                      layoutScale: layoutScale,
                      firstFocus: isTV && group == groups.first ? _firstCard : null,
                    ),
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

  Widget _category(String? id, String label, double layoutScale) {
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
      child: ChoiceChip(
        label: Text(label),
        labelStyle: layoutScale == 1
            ? null
            : Theme.of(context).textTheme.labelLarge?.apply(fontSizeFactor: layoutScale),
        selected: selected,
        onSelected: (_) => select(),
      ),
    );
  }
}

class _ConnectorCardSliver extends StatelessWidget {
  const _ConnectorCardSliver({
    super.key,
    required this.width,
    required this.entries,
    required this.layoutScale,
    this.firstFocus,
  });

  final double width;
  final List<ConnectorCardEntry> entries;
  final double layoutScale;
  final FocusNode? firstFocus;

  static const _radius = 20.0;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    final layoutWidth = width / layoutScale;
    final narrow = layoutWidth < 560;
    final requestedColumns = layoutWidth >= 1000
        ? 4
        : layoutWidth >= 650
        ? 3
        : 2;
    final gap = 12 * layoutScale;
    final minCardWidth = scale.scale((narrow ? 150 : 190) * layoutScale);
    final columns = ((width + gap) / (minCardWidth + gap)).floor().clamp(1, requestedColumns);
    final cardWidth = (width - gap * (columns - 1)) / columns;
    final padding = (cardWidth / layoutScale < 190 ? 12 : 14) * layoutScale;
    final contentWidth = cardWidth - padding * 2;
    final theme = Theme.of(context);
    final typography = theme.textTheme;
    final titleStyle = typography.titleMedium!.apply(fontSizeFactor: layoutScale);
    final bodyStyle = typography.bodySmall!.apply(
      fontSizeFactor: layoutScale,
      color: theme.colorScheme.onSurfaceVariant,
    );
    final actionStyle = typography.labelLarge!.apply(fontSizeFactor: layoutScale, color: theme.colorScheme.primary);
    final statusStyle = typography.labelSmall!.apply(fontSizeFactor: layoutScale);
    final direction = Directionality.of(context);
    final artworkHeight = ConnectorArtworkBand.height * layoutScale;
    const artworkInsets =
        ConnectorArtworkBand.emblemSize + ConnectorArtworkBand.inset * 2 + ConnectorArtworkBand.gap + 16;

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
      final topRow = statusLabel == null
          ? artworkHeight
          : math.max(
              artworkHeight,
              (ConnectorArtworkBand.inset * 2 + 8) * layoutScale +
                  heightOf(statusLabel, statusStyle, contentWidth - artworkInsets * layoutScale),
            );
      final titleHeight = heightOf(entry.title, titleStyle, contentWidth);
      final bodyHeight = heightOf(entry.description, bodyStyle, contentWidth);
      final actionHeight = heightOf(entry.action, actionStyle, contentWidth - 24 * layoutScale);
      extent = math.max(
        extent,
        padding * 2 + topRow + titleHeight + bodyHeight + math.max(18 * layoutScale, actionHeight) + 28 * layoutScale,
      );
    }

    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: gap,
        mainAxisSpacing: gap,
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
            focusNode: index == 0 ? firstFocus : null,
            disableScale: true,
            useBackgroundFocus: true,
            borderRadii: radius,
            descendantsAreFocusable: false,
            semanticLabel: entry.title,
            semanticValue: [?statusLabel, entry.description, entry.action].join(', '),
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
                      layoutScale: layoutScale,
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
                                padding: EdgeInsets.symmetric(horizontal: 8 * layoutScale, vertical: 4 * layoutScale),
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
                    SizedBox(height: 10 * layoutScale),
                    Text(entry.title, style: titleStyle),
                    SizedBox(height: 5 * layoutScale),
                    Text(entry.description, style: bodyStyle),
                    SizedBox(height: 9 * layoutScale),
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
                          SizedBox(width: 6 * layoutScale),
                          AppIcon(
                            direction == TextDirection.rtl
                                ? Symbols.chevron_left_rounded
                                : Symbols.chevron_right_rounded,
                            color: colors.primary,
                            size: 18 * layoutScale,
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
  const _ArtworkWithTooltip({required this.artwork, required this.layoutScale, required this.tooltip, this.trailing});

  final ConnectorArtwork artwork;
  final double layoutScale;
  final String? tooltip;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final band = ConnectorArtworkBand(artwork, scale: layoutScale, trailing: trailing);
    final message = tooltip;
    return message == null ? band : Tooltip(message: message, excludeFromSemantics: true, child: band);
  }
}
