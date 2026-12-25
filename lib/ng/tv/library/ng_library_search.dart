import '../../../media/library_filter_result.dart';
import '../../../media/ids.dart';
import '../../../utils/provider_extensions.dart';
import '../kit/ng_overlays.dart';
import '../kit/ng_rows.dart';
import 'ng_filters_panel.dart';
import '../search/ng_search_history.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../../widgets/app_icon.dart';

import '../../../i18n/strings.g.dart';
import '../../../widgets/system_clock.dart';
import '../../core/library/ng_browse_model.dart';
import '../../core/library/ng_library_data.dart';
import '../../core/titles/title_group.dart';
import '../../core/search/library_search.dart';
import '../focus/ng_focus_controller.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_region.dart';
import '../focus/ng_focus_scope.dart';
import '../home/ng_home_cards.dart';
import '../search/ng_search_keyboard.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_frost.dart';
import '../widgets/ng_surfaces.dart';
import 'ng_library_actions.dart';
import 'ng_library_grid.dart';

/// Focus keys of the scoped search.
abstract final class NgSearchKeys {
  static final NgFocusKey root = NgFocusKey('library-search');
  static final NgFocusKey keyboard = root.child('keyboard');

  /// The keys of the shared keyboard under [keyboard]; the members below forward to it.
  static final NgSearchKeyboardKeys keyboardKeys = NgSearchKeyboardKeys(keyboard);
  static NgFocusKey get voice => keyboardKeys.voice;
  static NgFocusKey get space => keyboardKeys.space;
  static NgFocusKey get delete => keyboardKeys.delete;
  static NgFocusKey get clear => keyboardKeys.clear;
  static NgFocusKey key(int index) => keyboardKeys.key(index);
  static NgFocusKey recent(int index) => keyboardKeys.recent(index);

  static final NgFocusKey tabs = root.child('tabs');
  static final NgFocusKey inLibrary = tabs.child('in-library');
  static final NgFocusKey everywhere = tabs.child('everywhere');
  static final NgFocusKey sort = tabs.child('sort');

  static final NgFocusKey results = root.child('results');
  static NgFocusKey result(int index) => results.child('i$index');
  static final NgFocusKey searchEverything = results.child('everything');
}

/// The scoped search (S2 search-scoped.png): the shared [NgSearchKeyboard] panel on the left (title, typed text,
/// Voice, the a-z 1-0 keyboard, Space / Delete / Clear and recent searches); results on the right under the scope
/// tabs ("In Movies", "Everywhere") as a five-column poster grid ending with a "Search everything" tile.
///
/// It opens on the keyboard. Right from the keyboard's last column reaches the first result, Up from the results
/// the scope tabs. Back: results to the keyboard, then closes ([onClose]) back to where it was opened.
class NgLibrarySearchPanel extends StatefulWidget {
  const NgLibrarySearchPanel({
    super.key,
    required this.subject,
    required this.data,
    required this.actions,
    required this.onClose,
    this.shareWatched = true,
    this.definitions = LibraryFilterResult.empty,
    this.onSearchEverywhere,
    this.debounce = const Duration(milliseconds: 500),
  });

  final NgLibrarySubject subject;
  final NgLibraryData data;
  final NgLibraryActions actions;
  final VoidCallback onClose;
  final bool shareWatched;
  final LibraryFilterResult definitions;
  final ValueChanged<String>? onSearchEverywhere;
  final Duration debounce;

  @override
  State<NgLibrarySearchPanel> createState() => NgLibrarySearchPanelState();
}

class NgLibrarySearchPanelState extends State<NgLibrarySearchPanel> with NgSearchHistory {
  static const String keys = NgSearchKeyboard.letters;
  static const int keyColumns = NgSearchKeyboard.columns;
  static const int maxRecents = NgSearchKeyboard.maxRecents;

  late final NgLibrarySearch _search = NgLibrarySearch(
    data: widget.data,
    subject: widget.subject,
    debounce: widget.debounce,
  )..addListener(_onSearch);
  final ScrollController _results = ScrollController();

  /// Server order, alphabetical or newest year first.
  int _sort = 0;

  /// As many poster columns as fit between the results' left edge (x 422) and the right safe line (S3 search).
  int get resultColumns {
    final tokens = NgTokens.of(context);
    final room = MediaQuery.sizeOf(context).width - tokens.contentRightInset - 422 - tokens.gridPosterSize.width;
    return (room / NgTitleGrid.columnPitch(tokens)).floor().clamp(2, 9) + 1;
  }

  List<TitleGroup> get _sorted {
    final list = _search.results;
    if (_sort == 0) return list;
    final copy = [...list];
    if (_sort == 1) {
      copy.sort((a, b) => a.display.displayTitle.toLowerCase().compareTo(b.display.displayTitle.toLowerCase()));
    } else {
      copy.sort((a, b) => (b.display.year ?? 0).compareTo(a.display.year ?? 0));
    }
    return copy;
  }

  final GlobalKey<NgSearchKeyboardState> _keyboard = GlobalKey<NgSearchKeyboardState>();
  String _text = '';

  String get text => _text;
  NgLibrarySearch get search => _search;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus?.focus(NgSearchKeys.key(0));
    });
  }

  @override
  void dispose() {
    _search
      ..removeListener(_onSearch)
      ..dispose();
    _results.dispose();
    super.dispose();
  }

  void _onSearch() {
    if (mounted) setState(() {});
  }

  NgFocusController? get _focus => NgFocusScope.maybeOf(context);

  bool _focusIn(NgFocusKey region) => _focus?.focusedKey?.isWithin(region) ?? false;

  /// Back: from the results or tabs to the keyboard, else close.
  void back() {
    if (_focusIn(NgSearchKeys.results) || _focusIn(NgSearchKeys.tabs)) {
      _focusKeyboardLast();
      return;
    }
    _remember();
    widget.onClose();
  }

  // ---- Text ----

  void _setText(String value, {bool immediate = false}) {
    searchTextChanged(value);
    setState(() => _text = value);
    _search.setQuery(value, immediate: immediate);
    if (_results.hasClients) _results.jumpTo(0);
  }

  void _type(String character) => _setText(_text + character);

  void _delete() {
    if (_text.isEmpty) return;
    _setText(_text.characters.skipLast(1).toString());
  }

  void _remember() => rememberSearch(_text);

  @override
  void resetSearchProfile() {
    _text = '';
    _search.setQuery('');
  }

  void _searchEverywhere() {
    _remember();
    widget.onSearchEverywhere?.call(_text.trim());
  }

  KeyEventResult _onRawKey(FocusNode node, KeyEvent event) => ngSearchInput(event, onType: _type, onDelete: _delete);

  // ---- Keyboard focus ----

  /// Back to the keyboard key focused last (key 'a' at first).
  void _focusKeyboardLast() {
    final keyboard = _keyboard.currentState;
    if (keyboard != null) {
      keyboard.focusLast();
    } else {
      _focus?.focus(NgSearchKeys.key(0));
    }
  }

  bool get _hasFilters => widget.definitions.filters.isNotEmpty && widget.subject.primary.serverId != null;
  List<String> get _labels => [t.appIcon.defaultIcon, '${t.ng.sortFieldTitle} A–Z', t.metadataEdit.newestFirst];

  Future<void> _options() async {
    final labels = _labels;
    final choice = await showNgOverlay<int>(
      context,
      name: 'ng-search-sort',
      motion: NgOverlayMotion.fromRight,
      builder: (sheet) => NgSheetFrame(
        title: _hasFilters ? t.ng.sortAndFilter : t.libraries.sort,
        child: NgSheetList(
          children: [
            if (_search.unavailable.isNotEmpty)
              NgRow(
                label: t.common.retry,
                caption: _search.unavailable.map((e) => e.title).join(', '),
                autofocus: true,
                onPressed: () => Navigator.of(sheet).pop(5),
              ),
            for (var i = 0; i < labels.length; i++)
              NgRow(
                label: labels[i],
                current: _sort == i,
                autofocus: _sort == i && _search.unavailable.isEmpty,
                onPressed: () => Navigator.of(sheet).pop(i),
              ),
            if (_hasFilters)
              NgRow(label: t.libraries.filters, icon: 'filter', onPressed: () => Navigator.of(sheet).pop(3)),
            if (_search.filters.isNotEmpty || _sort != 0)
              NgRow(label: t.common.reset, onPressed: () => Navigator.of(sheet).pop(4)),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 5) {
      _search.retry();
    } else if (choice == 3) {
      final defs = widget.definitions;
      final library = widget.subject.primary;
      var pending = _search.filters;
      await showNgFiltersPanel(
        context,
        filters: defs.filters,
        selected: pending,
        serverId: library.serverId!,
        libraryKey: library.globalKey,
        loadFilterValues: (filter) async {
          final client = context.tryGetPlexClientForServer(serverIdOrNull(library.serverId));
          if (client == null) return const [];
          return client.getFilterValues(filter.key);
        },
        cachedValues: defs.cachedValues,
        onFiltersChanged: (filters) => pending = filters,
      );
      if (!mounted) return;
      if (pending != _search.filters) _search.applyFilters(pending);
    } else if (choice != null) {
      setState(() => _sort = choice == 4 ? 0 : choice);
      if (choice == 4 && _search.filters.isNotEmpty) _search.applyFilters(const []);
    }
    if (choice != null && choice != 5 && _results.hasClients) _results.jumpTo(0);
    _focus?.focus(NgSearchKeys.sort);
  }

  void _focusResultsStart() {
    final results = _sorted;
    if (results.isEmpty && _search.unavailable.isNotEmpty) {
      _focus?.focus(NgSearchKeys.sort);
      return;
    }
    if (results.isNotEmpty) {
      _focusResult(0);
    } else if (_search.hasQuery && widget.onSearchEverywhere != null) {
      _focus?.focus(NgSearchKeys.searchEverything);
    }
  }

  // ---- Tabs ----

  bool _onTabKey(int index, NgCardKey key) {
    switch (key) {
      case NgCardKey.left:
        if (index == 0) {
          _focusKeyboardLast();
        } else if (index == 2 && widget.onSearchEverywhere != null) {
          _focus?.focus(NgSearchKeys.everywhere);
        } else {
          _focus?.focus(NgSearchKeys.inLibrary);
        }
        return true;
      case NgCardKey.right:
        if (index == 0 && widget.onSearchEverywhere != null) {
          _focus?.focus(NgSearchKeys.everywhere);
        } else if (index < 2) {
          _focus?.focus(NgSearchKeys.sort);
        }
        return true;
      case NgCardKey.down:
        _focusResultsStart();
        return true;
      case NgCardKey.select:
        if (index == 1) {
          _searchEverywhere();
        } else if (index == 2) {
          unawaited(_options());
        }
        return true;
      case NgCardKey.up:
      case NgCardKey.play:
      case NgCardKey.menu:
        return true;
    }
  }

  // ---- Results ----

  bool get _hasEverythingTile => _search.hasQuery && widget.onSearchEverywhere != null;

  int get _everythingIndex => NgTitleGrid.trailingIndexOf(_sorted.length, resultColumns);

  void _focusResult(int index) {
    final tokens = NgTokens.of(context);
    if (_results.hasClients) {
      final row = index ~/ resultColumns;
      final target = ((row - 1).clamp(0, 1 << 30) * tokens.gridRowPitch).toDouble().clamp(
        0.0,
        _results.position.maxScrollExtent,
      );
      unawaited(_results.animateTo(target, duration: tokens.rowScroll, curve: Curves.easeOutCubic));
    }
    _focus?.focus(
      index == _everythingIndex && _hasEverythingTile ? NgSearchKeys.searchEverything : NgSearchKeys.result(index),
    );
  }

  bool _onResultKey(int index, NgCardKey key) {
    final count = _sorted.length;
    final column = index % resultColumns;
    final title = index < count ? _sorted[index] : null;
    final lastSlot = _hasEverythingTile ? _everythingIndex : count - 1;
    switch (key) {
      case NgCardKey.left:
        if (column == 0) {
          _focusKeyboardLast();
        } else {
          _focusResult(index - 1);
        }
        return true;
      case NgCardKey.right:
        if (index < count - 1) {
          _focusResult(index + 1);
        } else if (_hasEverythingTile && index < _everythingIndex) {
          _focusResult(_everythingIndex);
        }
        return true;
      case NgCardKey.up:
        if (index < resultColumns) {
          _focus?.focus(NgSearchKeys.inLibrary);
        } else {
          _focusResult(index - resultColumns);
        }
        return true;
      case NgCardKey.down:
        final next = index + resultColumns;
        if (next < count) {
          _focusResult(next);
        } else if (lastSlot ~/ resultColumns > index ~/ resultColumns) {
          _focusResult(lastSlot);
        }
        return true;
      case NgCardKey.select:
        if (index == _everythingIndex && _hasEverythingTile && title == null) {
          _searchEverywhere();
        } else if (title != null) {
          _remember();
          widget.actions.open(context, title.watchItem(shared: widget.shareWatched));
        }
        return true;
      case NgCardKey.play:
        if (title != null) widget.actions.play(context, title.watchItem(shared: widget.shareWatched));
        return true;
      case NgCardKey.menu:
        if (title == null) return true;
        final focusContext = FocusManager.instance.primaryFocus?.context;
        if (focusContext != null) widget.actions.showMenu(focusContext);
        return true;
    }
  }

  bool _onEverythingKey(NgCardKey key) {
    final index = _everythingIndex;
    final count = _sorted.length;
    switch (key) {
      case NgCardKey.left:
        if (index % resultColumns == 0 || count == 0) {
          _focusKeyboardLast();
        } else {
          _focusResult(count - 1);
        }
        return true;
      case NgCardKey.up:
        if (index < resultColumns) {
          _focus?.focus(NgSearchKeys.inLibrary);
        } else {
          _focusResult((index - resultColumns).clamp(0, count - 1));
        }
        return true;
      case NgCardKey.select:
        _searchEverywhere();
        return true;
      case NgCardKey.right:
      case NgCardKey.down:
      case NgCardKey.play:
      case NgCardKey.menu:
        return true;
    }
  }

  // ---- Build ----

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final rail = tokens.railRestWidth;
    final title = t.ng.searchIn(title: widget.subject.title);
    return Focus(
      onKeyEvent: _onRawKey,
      skipTraversal: true,
      canRequestFocus: false,
      child: NgFocusRegion(
        regionKey: NgSearchKeys.root,
        initial: NgSearchKeys.key(0),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned.fill(child: NgWarmVignette()),
            // S3: the panel clears the rail (x 92 to 410, 14 from the top and bottom), so its keys start on the content
            // edge (x 104) and five result columns from x 422 end on x 910.
            Positioned(
              left: tokens.contentLeft - 12 - rail,
              top: 14,
              width: 318,
              bottom: 14,
              child: NgSearchKeyboard(
                key: _keyboard,
                keys: NgSearchKeys.keyboardKeys,
                title: title,
                text: _text,
                recents: recentQueries,
                onType: _type,
                onEdit: _setText,
                onDelete: _delete,
                onClear: () => _setText(''),
                onManageHistory: () => unawaited(manageSearchHistory((q) => _setText(q, immediate: true))),
                onPickRecent: (query) => _setText(query, immediate: true),
                onExitRight: _focusResultsStart,
              ),
            ),
            Positioned(left: 422 - rail, top: 58, child: _tabs(tokens)),
            // The clock, 48 from the right like every page's (S2 search-scoped).
            Positioned(
              top: 27,
              right: tokens.contentRightInset,
              child: SystemClock(
                style: tokens
                    .text(13, 18, const Color(0xFFE2E8F0), weight: FontWeight.w600)
                    .copyWith(
                      shadows: const [Shadow(color: Color(0xBF000000), blurRadius: 8, offset: Offset(0, 1))],
                    ),
              ),
            ),
            Positioned.fill(left: 422 - rail, top: 102 - 6, child: _resultsBody(tokens)),
          ],
        ),
      ),
    );
  }

  Widget _tabs(NgTokens tokens) => NgFocusRegion(
    regionKey: NgSearchKeys.tabs,
    initial: NgSearchKeys.inLibrary,
    child: SizedBox(
      width: MediaQuery.sizeOf(context).width - tokens.contentRightInset - 422,
      child: Row(
        children: [
          NgFocusableBuilder(
            focusKey: NgSearchKeys.inLibrary,
            onKey: (key) => _onTabKey(0, key),
            builder: (context, focused) => NgTab(
              label: t.ng.inLibrary(title: widget.subject.title),
              focused: focused,
              chosen: true,
              count: _search.hasQuery && !_search.isSearching ? '${_search.results.length}' : null,
            ),
          ),
          if (widget.onSearchEverywhere != null) ...[
            const SizedBox(width: 16),
            NgFocusableBuilder(
              focusKey: NgSearchKeys.everywhere,
              onKey: (key) => _onTabKey(1, key),
              builder: (context, focused) => NgTab(label: t.ng.everywhere, focused: focused, chosen: false),
            ),
          ],

          const Spacer(),
          NgFocusableBuilder(
            focusKey: NgSearchKeys.sort,
            onKey: (key) => _onTabKey(2, key),
            builder: (context, focused) => NgPillButton(
              label: _search.unavailable.isNotEmpty
                  ? t.common.retry
                  : _search.filters.isNotEmpty
                  ? t.libraries.filtersWithCount(count: _search.filters.length)
                  : _sort == 0
                  ? (_hasFilters ? t.ng.sortAndFilter : t.libraries.sort)
                  : _labels[_sort],
              focused: focused,
              icon: Symbols.tune_rounded,
              iconFill: 0,
              growFrom: Alignment.centerRight,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _resultsBody(NgTokens tokens) {
    final results = _sorted;
    final missing = _search.unavailable.map((e) => e.title).join(', ');
    final message = !_search.hasQuery
        ? t.ng.typeToSearch
        : _search.failed
        ? '${t.ng.loadFailed} · $missing'
        : missing.isNotEmpty
        ? '${t.messages.searchPartialResults} · $missing'
        : (results.isEmpty && !_search.isSearching ? t.ng.noResults : null);
    return NgFocusRegion(
      regionKey: NgSearchKeys.results,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (message != null)
            Positioned(
              left: 0,
              right: tokens.contentRightInset,
              top: 6,
              child: Text(message, style: tokens.body, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          if (results.isNotEmpty || _hasEverythingTile)
            Positioned.fill(
              top: message == null
                  ? 0
                  : missing.isEmpty
                  ? 34
                  : 54,
              child: NgTitleGrid(
                key: const ValueKey('ng-search-results'),
                decorate: (context, item, card) => widget.actions.decorate(context, item, card),
                count: results.length,
                columns: resultColumns,
                titleAt: (index) => results[index],
                keyFor: NgSearchKeys.result,
                onKey: _onResultKey,
                controller: _results,
                topPadding: 6,
                shareWatched: widget.shareWatched,
                artworkFor: widget.actions.artworkFor,
                trailing: _hasEverythingTile ? _everythingTile(tokens) : null,
              ),
            ),
        ],
      ),
    );
  }

  Widget _everythingTile(NgTokens tokens) {
    const size = Size(190, 135);
    final first = _sorted.isEmpty ? null : _sorted.first.display;
    return NgLabelTile(
      key: const ValueKey('ng-search-everything'),
      focusKey: NgSearchKeys.searchEverything,
      size: size,
      onKey: _onEverythingKey,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.collectionRadius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (first != null) NgTileFrost(item: first),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppIcon(Symbols.travel_explore_rounded),
                  const SizedBox(height: 8),
                  Text(t.ng.searchEverything),
                  Text(
                    '"${_text.trim()}"',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.text(12, 16, tokens.textSecondary, weight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
