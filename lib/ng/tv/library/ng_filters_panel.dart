import 'dart:async';

import 'package:flutter/material.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/library_filter_selection.dart';
import '../../../media/library_query.dart';
import '../../../media/media_filter.dart';
import '../../../screens/libraries/filters/filter_summary.dart';
import '../../../screens/libraries/filters_bottom_sheet.dart' show FilterValuesLoader;
import '../../../utils/app_logger.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_dialogs.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_overlays.dart';
import '../kit/ng_rows.dart';
import '../kit/ng_states.dart';

/// The filters editor of a library or a hub grid as an NG right-hand panel over Keith's filter logic: the category list
/// (booleans in place), and one page per category by its [FilterEditorKind] (value list with include/exclude and a
/// search box, number bounds, relative dates, free text with match modes). Every edit is staged and reported at once
/// ([onFiltersChanged]); the caller commits when the panel closes, as with his sheet.
Future<void> showNgFiltersPanel(
  BuildContext context, {
  required List<MediaFilter> filters,
  required List<LibraryFilter> selected,
  required ValueChanged<List<LibraryFilter>> onFiltersChanged,
  required String serverId,
  required String libraryKey,
  required FilterValuesLoader loadFilterValues,
  Map<String, List<MediaFilterValue>>? cachedValues,
}) => showNgOverlay<void>(
  context,
  name: 'ng-filters-panel',
  dim: NgKit.sheetDim,
  motion: NgOverlayMotion.fromRight,
  builder: (_) => NgFiltersPanel(
    filters: filters,
    selected: selected,
    onFiltersChanged: onFiltersChanged,
    serverId: serverId,
    libraryKey: libraryKey,
    loadFilterValues: loadFilterValues,
    cachedValues: cachedValues,
  ),
);

class NgFiltersPanel extends StatefulWidget {
  const NgFiltersPanel({
    super.key,
    required this.filters,
    required this.selected,
    required this.onFiltersChanged,
    required this.serverId,
    required this.libraryKey,
    required this.loadFilterValues,
    this.cachedValues,
  });

  final List<MediaFilter> filters;
  final List<LibraryFilter> selected;
  final ValueChanged<List<LibraryFilter>> onFiltersChanged;
  final String serverId;
  final String libraryKey;
  final FilterValuesLoader loadFilterValues;
  final Map<String, List<MediaFilterValue>>? cachedValues;

  @override
  State<NgFiltersPanel> createState() => _NgFiltersPanelState();
}

class _NgFiltersPanelState extends State<NgFiltersPanel> {
  static const int _searchThreshold = 15;

  MediaFilter? _current;
  String? _returnField;
  double _categoryOffset = 0;
  List<MediaFilterValue> _values = const [];
  bool _loading = false;
  String? _error;
  int _generation = 0;
  late List<LibraryFilter> _selection = List.of(widget.selected);
  late final List<MediaFilter> _sorted = [
    ...widget.filters.where((f) => f.isBoolean),
    ...widget.filters.where((f) => !f.isBoolean),
  ];
  String _search = '';

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  void _commit(List<LibraryFilter> next) {
    setState(() => _selection = next);
    widget.onFiltersChanged(List.of(next));
  }

  void _setField(String field, List<LibraryFilter> clauses) => _commit(_selection.withField(field, clauses));

  Future<void> _open(MediaFilter filter) async {
    final generation = ++_generation;
    if (filter.editorKind != FilterEditorKind.valueList) {
      setState(() {
        _current = filter;
        _values = const [];
        _loading = false;
        _error = null;
        _search = '';
      });
      return;
    }
    setState(() {
      _current = filter;
      _values = const [];
      _loading = true;
      _error = null;
      _search = '';
    });
    try {
      final values = widget.cachedValues?[filter.filter] ?? await widget.loadFilterValues(filter);
      if (!mounted || generation != _generation) return;
      setState(() {
        _values = values;
        _loading = false;
      });
    } catch (error, stackTrace) {
      if (!mounted || generation != _generation) return;
      appLogger.w('Failed to load values for filter ${filter.filter}', error: error, stackTrace: stackTrace);
      setState(() {
        _loading = false;
        _error = t.errors.unableToLoad(context: filter.title);
      });
    }
  }

  void _back() {
    _generation++;
    _returnField = _current?.filter;
    setState(() {
      _current = null;
      _values = const [];
      _loading = false;
      _error = null;
      _search = '';
    });
  }

  String _id(MediaFilter filter, MediaFilterValue value) => libraryFilterValueId(value.key, filter.filter);

  @override
  Widget build(BuildContext context) {
    final filter = _current;
    return PopScope(
      canPop: filter == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: NgSheetFrame(
        title: filter?.title ?? t.libraries.filters,
        hints: ngBackCloses(),
        child: KeyedSubtree(
          key: ValueKey(filter?.filter ?? '-categories'),
          child: filter == null ? _categories() : _page(filter),
        ),
      ),
    );
  }

  // ---- Categories ----

  Widget _categories() => NotificationListener<ScrollNotification>(
    onNotification: (event) {
      if (event.depth == 0 && event.metrics.axis == Axis.vertical) {
        _categoryOffset = event.metrics.pixels.clamp(0.0, event.metrics.maxScrollExtent);
      }
      return false;
    },
    child: NgSheetList(
      initialOffset: _categoryOffset,
      children: [
        if (_selection.isNotEmpty)
          NgRow(
            key: const ValueKey('ng-filters-clear-all'),
            label: t.ng.b11.library.clearAll,
            icon: 'x',
            autofocus: _returnField == null,
            onPressed: () => _commit(const []),
          ),
        for (var i = 0; i < _sorted.length; i++)
          _categoryRow(
            _sorted[i],
            autofocus: _returnField == null ? _selection.isEmpty && i == 0 : _sorted[i].filter == _returnField,
          ),
      ],
    ),
  );

  Widget _categoryRow(MediaFilter filter, {required bool autofocus}) {
    if (filter.isBoolean) {
      final clause = _selection.clauseFor(filter.filter);
      final bool? value = clause == null ? null : !clause.op.isNegated;
      final states = filter.supportsExclusion ? const <bool?>[null, true, false] : const <bool?>[null, true];
      String label(bool? s) => switch (s) {
        null => t.libraries.advancedFilters.any,
        true => t.libraries.advancedFilters.yes,
        false => t.libraries.advancedFilters.no,
      };
      return NgRow(
        key: ValueKey('ng-filter-${filter.filter}'),
        label: filter.title,
        autofocus: autofocus,
        end: NgRowEnd.value(label(value), chevron: false),
        onPressed: () {
          final next = states[(states.indexOf(value) + 1) % states.length];
          _setField(
            filter.filter,
            next == null
                ? const []
                : [
                    LibraryFilter(
                      field: filter.filter,
                      op: next ? LibraryFilterOperator.is_ : LibraryFilterOperator.isNot,
                      values: const ['1'],
                    ),
                  ],
          );
        },
      );
    }
    final summary = filterFieldSummary(
      filter: filter,
      clauses: _selection,
      serverId: widget.serverId,
      libraryKey: widget.libraryKey,
    );
    return NgRow(
      key: ValueKey('ng-filter-${filter.filter}'),
      label: filter.title,
      autofocus: autofocus,
      end: NgRowEnd.value(summary ?? '', chevron: true),
      onPressed: () => unawaited(_open(filter)),
    );
  }

  // ---- Pages ----

  Widget _page(MediaFilter filter) {
    if (_error != null) {
      return NgStateBlock(
        icon: 'alert',
        kind: NgStateKind.error,
        title: _error!,
        actions: [NgPill(label: t.common.retry, onPressed: () => unawaited(_open(filter)))],
      );
    }
    if (_loading) {
      return NgSheetList(
        children: [NgRow(label: t.common.loading, end: NgRowEnd.spinner(), autofocus: true, onPressed: null)],
      );
    }
    final clauses = _selection.clausesFor(filter.filter);
    return switch (filter.editorKind) {
      FilterEditorKind.valueList => _valuePage(filter, clauses.firstOrNull),
      FilterEditorKind.number => _numberPage(filter, clauses),
      FilterEditorKind.date => _datePage(filter, clauses),
      FilterEditorKind.text => _textPage(filter, clauses.firstOrNull),
      FilterEditorKind.toggle => const SizedBox.shrink(),
    };
  }

  Widget _clearRow(bool selected, VoidCallback onPressed, {String? title, bool radio = false, bool autofocus = true}) =>
      NgChoiceRow(
        key: const ValueKey('ng-filter-none'),
        label: title ?? t.libraries.all,
        chosen: selected,
        radio: radio,
        small: false,
        autofocus: autofocus,
        onPressed: onPressed,
      );

  // Value list: clauses OR their values; at most one clause per field.
  Widget _valuePage(MediaFilter filter, LibraryFilter? clause) {
    final selected = clause?.values ?? const <String>[];
    final op = clause?.op ?? LibraryFilterOperator.is_;
    void emit(List<String> values, LibraryFilterOperator o) => _setField(
      filter.filter,
      values.isEmpty ? const [] : [LibraryFilter(field: filter.filter, op: o, values: values)],
    );
    final needle = _search.toLowerCase();
    final visible = needle.isEmpty ? _values : _values.where((v) => v.title.toLowerCase().contains(needle)).toList();
    final single = filter.selectionLimit == 1;

    void toggle(MediaFilterValue value) {
      final id = _id(filter, value);
      final next = List<String>.from(selected);
      if (next.remove(id)) {
        if (filter.isRequired && next.isEmpty) return;
        emit(next, op);
        return;
      }
      final limit = filter.selectionLimit;
      if (limit == 1) {
        next
          ..clear()
          ..add(id);
      } else if (limit != null && next.length >= limit) {
        return;
      } else {
        next.add(id);
      }
      FilterValueNames.remember(
        serverId: widget.serverId,
        libraryKey: widget.libraryKey,
        field: filter.filter,
        value: id,
        title: value.title,
      );
      emit(next, op);
    }

    final negated = filter.operators.firstWhere((o) => o.isNegated, orElse: () => LibraryFilterOperator.isNot);
    final plain = filter.operators.firstWhere((o) => !o.isNegated, orElse: () => LibraryFilterOperator.is_);
    return NgSheetList(
      children: [
        if (filter.isRequired)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            child: Text(t.streaming.catalogRequiredLabel, style: NgKit.text(13, 18, const Color(0x99F5F7FA))),
          )
        else
          _clearRow(selected.isEmpty, () => emit(const [], LibraryFilterOperator.is_), radio: false),
        if (filter.supportsExclusion)
          NgRow(
            key: const ValueKey('ng-filter-exclude'),
            label: op.isNegated ? t.libraries.advancedFilters.exclude : t.libraries.advancedFilters.include,
            end: NgRowEnd.value(
              op.isNegated ? t.libraries.advancedFilters.include : t.libraries.advancedFilters.exclude,
              chevron: false,
            ),
            onPressed: () => emit(selected, op.isNegated ? plain : negated),
          ),
        if (_values.length > _searchThreshold)
          NgRow(
            key: const ValueKey('ng-filter-search'),
            label: _search.isEmpty ? t.libraries.advancedFilters.searchValues : _search,
            icon: 'search',
            onPressed: () async {
              final text = await showNgInputDialog(
                context,
                title: t.libraries.advancedFilters.searchValues,
                initial: _search,
                required: false,
              );
              if (text != null && mounted) setState(() => _search = text.trim());
            },
          ),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Text(t.libraries.advancedFilters.noValues, style: NgKit.text(14, 20, const Color(0x99F5F7FA))),
          ),
        for (var i = 0; i < visible.length; i++)
          NgChoiceRow(
            key: ValueKey('ng-filter-value-${_id(filter, visible[i])}'),
            label: visible[i].title,
            chosen: selected.contains(_id(filter, visible[i])),
            radio: single,
            small: false,
            autofocus: filter.isRequired && i == 0,
            onPressed: () => toggle(visible[i]),
          ),
      ],
    );
  }

  String? _boundText(MediaFilter filter, List<LibraryFilter> clauses, LibraryFilterOperator op) {
    for (final clause in clauses) {
      if (clause.op != op || clause.values.isEmpty) continue;
      final stored = int.tryParse(clause.values.first);
      if (stored == null) return clause.values.first;
      return (stored ~/ filter.unit.scale).toString();
    }
    return null;
  }

  Widget _numberPage(MediaFilter filter, List<LibraryFilter> clauses) {
    final from = _boundText(filter, clauses, LibraryFilterOperator.atLeast);
    final to = _boundText(filter, clauses, LibraryFilterOperator.atMost);
    String? stored(String? typed) {
      final n = int.tryParse(typed ?? '');
      return n == null ? null : (n * filter.unit.scale).toString();
    }

    void emit(String? f, String? tt) {
      final a = stored(f);
      final b = stored(tt);
      _setField(filter.filter, [
        if (a != null) LibraryFilter(field: filter.filter, op: LibraryFilterOperator.atLeast, values: [a]),
        if (b != null) LibraryFilter(field: filter.filter, op: LibraryFilterOperator.atMost, values: [b]),
      ]);
    }

    Future<void> edit(String title, String? current, void Function(String?) set) async {
      final text = await showNgInputDialog(context, title: title, initial: current ?? '', required: false);
      if (text == null || !mounted) return;
      final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
      set(digits.isEmpty ? null : digits);
    }

    final suffix = filter.unit.suffix;
    String show(String? v) => v == null ? '' : (suffix == null ? v : '$v $suffix');
    return NgSheetList(
      children: [
        _clearRow(clauses.isEmpty, () => _setField(filter.filter, const [])),
        NgRow(
          key: const ValueKey('ng-filter-from'),
          label: t.libraries.advancedFilters.from,
          end: NgRowEnd.value(show(from)),
          onPressed: () => unawaited(edit(t.libraries.advancedFilters.from, from, (v) => emit(v, to))),
        ),
        NgRow(
          key: const ValueKey('ng-filter-to'),
          label: t.libraries.advancedFilters.to,
          end: NgRowEnd.value(show(to)),
          onPressed: () => unawaited(edit(t.libraries.advancedFilters.to, to, (v) => emit(from, v))),
        ),
      ],
    );
  }

  Widget _datePage(MediaFilter filter, List<LibraryFilter> clauses) {
    ({LibraryFilterOperator op, String value})? current;
    for (final clause in clauses) {
      if (clause.values.isEmpty) continue;
      if (clause.op == LibraryFilterOperator.atLeast || clause.op == LibraryFilterOperator.atMost) {
        current = (op: clause.op, value: clause.values.first);
        break;
      }
    }
    final options = <({LibraryFilterOperator op, String value})>[
      for (final w in relativeDateWindows) (op: LibraryFilterOperator.atLeast, value: w),
      for (final w in relativeDateWindows) (op: LibraryFilterOperator.atMost, value: w),
    ];
    return NgSheetList(
      children: [
        _clearRow(current == null, () => _setField(filter.filter, const []), radio: true),
        for (final option in options)
          NgChoiceRow(
            key: ValueKey('ng-filter-date-${option.op.id}-${option.value}'),
            label: relativeDateLabel(option.value, older: option.op == LibraryFilterOperator.atMost),
            chosen: current != null && current.op == option.op && current.value == option.value,
            radio: true,
            small: false,
            autofocus: false,
            onPressed: () => _setField(filter.filter, [
              LibraryFilter(field: filter.filter, op: option.op, values: [option.value]),
            ]),
          ),
      ],
    );
  }

  Widget _textPage(MediaFilter filter, LibraryFilter? clause) {
    const preferred = [
      LibraryFilterOperator.is_,
      LibraryFilterOperator.isNot,
      LibraryFilterOperator.matches,
      LibraryFilterOperator.notMatches,
      LibraryFilterOperator.beginsWith,
      LibraryFilterOperator.endsWith,
    ];
    final available = preferred.where(filter.operators.contains).toList();
    final modes = available.isEmpty ? const [LibraryFilterOperator.is_] : available;
    final op = clause?.op ?? modes.first;
    final text = clause?.values.firstOrNull ?? '';
    String label(LibraryFilterOperator o) => switch (o) {
      LibraryFilterOperator.is_ => t.libraries.advancedFilters.matchContains,
      LibraryFilterOperator.isNot => t.libraries.advancedFilters.matchNotContains,
      LibraryFilterOperator.matches => t.libraries.advancedFilters.matchIs,
      LibraryFilterOperator.notMatches => t.libraries.advancedFilters.matchIsNot,
      LibraryFilterOperator.beginsWith => t.libraries.advancedFilters.matchBeginsWith,
      LibraryFilterOperator.endsWith => t.libraries.advancedFilters.matchEndsWith,
      _ => o.id,
    };
    void emit(String value, LibraryFilterOperator o) {
      final trimmed = value.trim();
      if (trimmed.isEmpty && filter.isRequired) return;
      _setField(
        filter.filter,
        trimmed.isEmpty
            ? const []
            : [
                LibraryFilter(field: filter.filter, op: o, values: [trimmed]),
              ],
      );
    }

    return NgSheetList(
      children: [
        if (!filter.isRequired) _clearRow(text.isEmpty, () => _setField(filter.filter, const [])),
        NgRow(
          key: const ValueKey('ng-filter-text'),
          label: text.isEmpty ? t.libraries.advancedFilters.textHint : text,
          icon: 'search',
          autofocus: filter.isRequired,
          onPressed: () async {
            final value = await showNgInputDialog(
              context,
              title: filter.title,
              initial: text,
              placeholder: t.libraries.advancedFilters.textHint,
              required: false,
            );
            if (value != null && mounted) emit(value, op);
          },
        ),
        if (modes.length > 1)
          for (final mode in modes)
            NgChoiceRow(
              key: ValueKey('ng-filter-mode-${mode.id}'),
              label: label(mode),
              chosen: mode == op,
              radio: true,
              small: false,
              onPressed: () => emit(text, mode),
            ),
      ],
    );
  }
}
