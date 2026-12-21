import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/settings_search.dart';
import 'settings_search_catalog.dart';

class SettingsSearchSelection {
  const SettingsSearchSelection(this.entry, this.query);
  final SettingsSearchEntry entry;
  final String query;
}

class SettingsSearchScreen extends StatefulWidget {
  const SettingsSearchScreen({super.key, this.initialQuery = ''});
  final String initialQuery;
  @override
  State<SettingsSearchScreen> createState() => _SettingsSearchScreenState();
}

class _SettingsSearchScreenState extends State<SettingsSearchScreen> {
  late final _search = TextEditingController(text: widget.initialQuery);
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim();
    final results = settingsSearchCatalog().where((entry) => entry.matches(query)).toList();
    results.sort((a, b) {
      final aTitle = settingsSearchMatches([a.title], query);
      final bTitle = settingsSearchMatches([b.title], query);
      return aTitle == bTitle
          ? 0
          : aTitle
          ? -1
          : 1;
    });
    return FocusedScrollScaffold(
      title: Text('${t.common.search} · ${t.settings.title}'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SettingsSearchField(controller: _search, autofocus: true, onChanged: (_) => setState(() {})),
          ),
        ),
        if (results.isEmpty)
          SliverToBoxAdapter(
            child: Padding(padding: const EdgeInsets.all(24), child: Text(t.messages.noResultsFound)),
          )
        else
          SliverList.builder(
            itemCount: results.length,
            itemBuilder: (context, index) {
              final entry = results[index];
              final matches = query.isEmpty ? const <String>[] : entry.matchingTerms(query);
              return FocusableListTile(
                key: ValueKey(entry.destination),
                leading: const AppIcon(Symbols.settings_rounded),
                title: Text(entry.title),
                subtitle: matches.isEmpty
                    ? null
                    : Text(matches.join(' · '), maxLines: 3, overflow: TextOverflow.ellipsis),
                trailing: const AppIcon(Symbols.chevron_right_rounded),
                onTap: () {
                  final selectedQuery = _queryForDestination(entry, query);
                  Navigator.pop(context, SettingsSearchSelection(entry, selectedQuery));
                },
              );
            },
          ),
      ],
    );
  }

  String _queryForDestination(SettingsSearchEntry entry, String query) {
    final clear = query.trim().toLowerCase() == entry.title.trim().toLowerCase();
    if (clear) return '';
    return query;
  }
}
