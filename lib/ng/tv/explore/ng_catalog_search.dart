import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_item.dart';
import '../../core/memory/ng_memory_store.dart';
import '../../core/titles/title_group.dart';
import '../detail/ng_movie_page.dart' show NgMovieLayout;
import '../focus/ng_focus_controller.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_region.dart';
import '../focus/ng_focus_scope.dart';
import '../home/ng_home_cards.dart' show NgCardKey;
import '../kit/ng_states.dart';
import '../library/ng_library_grid.dart';
import '../onboarding/ng_onb_page.dart' show NgClock;
import '../search/ng_search_history.dart';
import '../search/ng_search_keyboard.dart';
import '../theme/ng_tokens.dart';

abstract final class NgCatalogSearchKeys {
  static final NgFocusKey root = NgFocusKey('catalog-search');
  static final NgSearchKeyboardKeys keyboard = NgSearchKeyboardKeys(root.child('keyboard'));
  static NgFocusKey cell(int index) => root.child('cell:$index');
}

/// Search of one Explore catalog source (his `CatalogSearchScreen`): the shared search keyboard on the left, the
/// source's results as the poster grid on the right. [search] is his source search (already mapped to titles);
/// OK on a result calls [onOpen], Back leaves. The text goes to the source after [debounce] (or at once from a
/// recent search or the voice button).
class NgCatalogSearchScreen extends StatefulWidget {
  const NgCatalogSearchScreen({
    super.key,
    required this.sourceName,
    required this.search,
    required this.onOpen,
    this.debounce = const Duration(milliseconds: 500),
  });

  final String sourceName;
  final Future<List<MediaItem>> Function(String query) search;
  final void Function(BuildContext context, MediaItem item) onOpen;
  final Duration debounce;

  @override
  State<NgCatalogSearchScreen> createState() => _NgCatalogSearchScreenState();
}

class _NgCatalogSearchScreenState extends State<NgCatalogSearchScreen> with NgSearchHistory<NgCatalogSearchScreen> {
  final GlobalKey<NgSearchKeyboardState> _keyboard = GlobalKey<NgSearchKeyboardState>();
  final ScrollController _grid = ScrollController();
  final NgRouteMemory _memory = NgRouteMemory();
  NgFocusController? _owned;
  Timer? _timer;
  int _generation = 0;

  String _text = '';
  List<MediaItem> _results = const [];
  bool _searching = false;
  bool _searched = false;
  bool _failed = false;
  String _lastQuery = '';

  NgFocusController? get _focus => _owned ?? NgFocusScope.maybeOf(context);

  @override
  void initState() {
    super.initState();
    // Opens on the keyboard, as the other searches do.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus?.focus(NgCatalogSearchKeys.keyboard.key(0));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (NgFocusScope.maybeOf(context) == null) _owned ??= NgFocusController(memory: _memory);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _generation++;
    _owned?.dispose();
    _grid.dispose();
    super.dispose();
  }

  @override
  void resetSearchProfile() {
    _timer?.cancel();
    _generation++;
    _text = '';
    _lastQuery = '';
    _results = const [];
    _searching = false;
    _searched = false;
    _failed = false;
  }

  void _type(String character) => _setText(_text + character);

  void _delete() {
    if (_text.isNotEmpty) _setText(_text.characters.skipLast(1).toString());
  }

  void _setText(String text, {bool immediate = false}) {
    _timer?.cancel();
    _generation++;
    searchTextChanged(text);
    setState(() {
      _text = text;
      _results = const [];
      _searching = text.trim().isNotEmpty;
      _searched = false;
      _failed = false;
    });
    if (!_searching) return;
    if (immediate) {
      unawaited(_run(text.trim()));
    } else {
      _timer = Timer(widget.debounce, () => unawaited(_run(text.trim())));
    }
  }

  Future<void> _run(String query) async {
    final generation = ++_generation;
    setState(() {
      _searching = true;
      _failed = false;
    });
    try {
      final found = await widget.search(query);
      if (!mounted || generation != _generation) return;
      rememberSearch(query);
      setState(() {
        _results = found;
        _searching = false;
        _searched = true;
        _lastQuery = query;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _results = const [];
        _searching = false;
        _searched = true;
        _failed = true;
      });
    }
  }

  int _columns(NgTokens tokens) {
    final room = MediaQuery.sizeOf(context).width - tokens.contentRightInset - 422 - tokens.gridPosterSize.width;
    return (room / NgTitleGrid.columnPitch(tokens)).floor().clamp(2, 9) + 1;
  }

  void _focusCell(int index) {
    final focus = _focus;
    if (focus == null) return;
    final columns = _columns(NgTokens.of(context));
    if (_grid.hasClients) {
      final target = ((index ~/ columns - 1).clamp(0, 1 << 30) * NgTokens.of(context).gridRowPitch).toDouble();
      _grid.jumpTo(target.clamp(0.0, _grid.position.maxScrollExtent));
    }
    focus.focus(NgCatalogSearchKeys.cell(index));
  }

  bool _onGridKey(int index, NgCardKey key) {
    final columns = _columns(NgTokens.of(context));
    switch (key) {
      case NgCardKey.left:
        if (index % columns > 0) {
          _focusCell(index - 1);
        } else {
          _keyboard.currentState?.focusLast();
        }
        return true;
      case NgCardKey.right:
        // The end of a grid row holds: Right never wraps to the first cell of the next row.
        if (index % columns < columns - 1 && index + 1 < _results.length) _focusCell(index + 1);
        return true;
      case NgCardKey.up:
        if (index - columns >= 0) _focusCell(index - columns);
        return true;
      case NgCardKey.down:
        if (index + columns < _results.length) {
          _focusCell(index + columns);
        } else if ((index ~/ columns) < ((_results.length - 1) ~/ columns)) {
          _focusCell(_results.length - 1);
        }
        return true;
      case NgCardKey.select:
      case NgCardKey.play:
        widget.onOpen(context, _results[index]);
        return true;
      case NgCardKey.menu:
        return false;
    }
  }

  KeyEventResult _onPageKey(FocusNode node, KeyEvent event) {
    final result = ngSearchInput(event, onType: _type, onDelete: _delete);
    if (result == KeyEventResult.handled) return result;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.escape && key != LogicalKeyboardKey.goBack) return KeyEventResult.ignored;
    final inGrid = _results.isNotEmpty && FocusManager.instance.primaryFocus != null && _focusIsInGrid();
    if (inGrid) {
      _keyboard.currentState?.focusLast();
    } else {
      unawaited(Navigator.of(context).maybePop());
    }
    return KeyEventResult.handled;
  }

  bool _focusIsInGrid() {
    final key = _focus?.focusedKey;
    if (key == null) return false;
    for (var i = 0; i < _results.length; i++) {
      if (key == NgCatalogSearchKeys.cell(i)) return true;
    }
    return false;
  }

  Widget _right(NgTokens tokens) {
    if (_searching) return const Align(alignment: Alignment.topLeft, child: SizedBox.shrink());
    if (!_searched) {
      return _message(t.explore.searchPrompt(source: widget.sourceName), 'search');
    }
    if (_failed) return _message(t.explore.searchFailed, 'compass');
    if (_results.isEmpty) return _message(t.explore.searchEmpty(query: _lastQuery), 'search');
    return NgTitleGrid(
      key: const ValueKey('ng-catalog-search-grid'),
      count: _results.length,
      titleAt: (index) => index < _results.length ? TitleGroup.single(_results[index]) : null,
      columns: _columns(tokens),
      fillRightInset: tokens.contentRightInset,
      keyFor: NgCatalogSearchKeys.cell,
      onKey: _onGridKey,
      controller: _grid,
      topPadding: 12,
      shareWatched: false,
    );
  }

  Widget _message(String text, String icon) => Align(
    alignment: Alignment.topLeft,
    child: Padding(
      padding: const EdgeInsets.only(top: 40),
      child: NgStateBlock(icon: icon, title: text, body: ''),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final page = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onPageKey,
      child: Scaffold(
        backgroundColor: tokens.base,
        body: NgFocusRegion(
          regionKey: NgCatalogSearchKeys.root,
          child: Stack(
            children: [
              Positioned(
                left: tokens.contentLeft - 12,
                top: 14,
                width: 318,
                bottom: 14,
                child: NgSearchKeyboard(
                  key: _keyboard,
                  keys: NgCatalogSearchKeys.keyboard,
                  title: t.explore.searchHint(source: widget.sourceName),
                  text: _text,
                  recents: recentQueries,
                  onType: _type,
                  onEdit: _setText,
                  onDelete: _delete,
                  onManageHistory: () => unawaited(manageSearchHistory((q) => _setText(q, immediate: true))),
                  onClear: () => _setText(''),
                  onPickRecent: (query) => _setText(query, immediate: true),
                  onExitRight: () {
                    if (_results.isNotEmpty) _focusCell(0);
                  },
                ),
              ),
              const Positioned(right: NgMovieLayout.right, top: 27, child: NgClock()),
              Positioned(left: 422, top: 58, right: 0, bottom: 0, child: ClipRect(child: _right(tokens))),
            ],
          ),
        ),
      ),
    );
    final owned = _owned;
    return owned == null ? page : NgFocusScope(memory: _memory, controller: owned, child: page);
  }
}
