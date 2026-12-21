import 'package:flutter/material.dart';
import '../i18n/strings.g.dart';
import '../utils/layout_constants.dart';
import '../utils/platform_detector.dart';
import 'app_icon.dart';

import 'focused_scroll_scaffold.dart';
import 'settings_search.dart';

/// Standard scaffold for settings pages made of ordinary list rows.
class SettingsPage extends StatefulWidget {
  final Widget title;
  final List<Widget>? children;
  final List<Widget>? slivers;
  final List<Widget>? actions;
  final EdgeInsetsGeometry? padding;
  final bool pinned;
  final bool automaticallyImplyLeading;
  final VoidCallback? onBackPressed;
  final bool searchable;
  final List<Widget> advancedChildren;

  const SettingsPage({
    super.key,
    required this.title,
    required List<Widget> this.children,
    this.actions,
    this.padding,
    this.pinned = true,
    this.automaticallyImplyLeading = true,
    this.onBackPressed,
    this.searchable = false,
    this.advancedChildren = const [],
  }) : slivers = null;

  const SettingsPage.slivers({
    super.key,
    required this.title,
    required List<Widget> this.slivers,
    this.actions,
    this.pinned = true,
    this.automaticallyImplyLeading = true,
    this.onBackPressed,
    this.searchable = false,
    this.advancedChildren = const [],
  }) : children = null,
       padding = null;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _search = TextEditingController();
  bool _initializedQuery = false;
  bool _hasSearchRequest = false;
  String? _lastSearchRequest;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final requested = SettingsSearchRequest.of(context);
    final hasSearchRequest = requested != null;
    if (!_initializedQuery || _hasSearchRequest != hasSearchRequest || _lastSearchRequest != requested) {
      _hasSearchRequest = hasSearchRequest;
      _lastSearchRequest = requested;
      _search.text = requested ?? '';
      _initializedQuery = true;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim();
    final pageSlivers = widget.slivers ?? [_buildListSliver(context, query)];
    return AppIconStyle(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxContentWidth = PlatformDetector.isTV() ? 1100 * TvLayoutConstants.scaleOf(context) : 960.0;
          final horizontalInset = ((constraints.maxWidth - maxContentWidth) / 2).clamp(0.0, double.infinity);
          return SettingsSearchScope(
            query: query,
            child: FocusedScrollScaffold(
              title: widget.title,
              actions: widget.actions,
              pinned: widget.pinned,
              automaticallyImplyLeading: widget.automaticallyImplyLeading,
              onBackPressed: widget.onBackPressed,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: horizontalInset),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      if (widget.searchable || _hasSearchRequest)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: SettingsSearchField(controller: _search, onChanged: (_) => setState(() {})),
                          ),
                        ),
                      ...pageSlivers,
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildListSliver(BuildContext context, String query) {
    final children = query.isEmpty
        ? widget.children!
        : widget.children!.where((child) => settingsWidgetMatches(context, child, query)).toList();
    final advanced = query.isEmpty || settingsSearchMatches([t.settings.advanced], query)
        ? widget.advancedChildren
        : widget.advancedChildren.where((child) => settingsWidgetMatches(context, child, query)).toList();
    final list = SliverList(
      delegate: SliverChildListDelegate([
        ...children,
        if (advanced.isNotEmpty) SettingsAdvancedSection(children: advanced),
        if (query.isNotEmpty && children.isEmpty && advanced.isEmpty)
          Padding(padding: const EdgeInsets.all(24), child: Text(t.messages.noResultsFound)),
        if (advanced.isNotEmpty) const SizedBox(height: 24),
      ]),
    );
    final pagePadding = widget.padding;
    if (pagePadding == null) return list;
    return SliverPadding(padding: pagePadding, sliver: list);
  }
}
