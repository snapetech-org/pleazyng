import 'dart:async';

import '../../../media/media_item.dart';
import '../../../services/watch_actions.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/watch_state_notifier.dart';
import '../titles/library_roles.dart';
import '../titles/title_group.dart';

/// The films with more than one copy that a loaded merged library knows, by each copy's global key.
class NgCopyRegistry {
  NgCopyRegistry._();

  static final NgCopyRegistry instance = NgCopyRegistry._();

  final Map<String, TitleGroup> _byCopy = {};
  final _owners = <String, Set<String>>{};
  final _loads = <String, Object>{};
  final _members = <String, Set<String>>{};
  bool _merge = true;
  Set<String> _excluded = const {};
  Object _session = Object();
  Object groupingToken(String group) => _members[group] ?? _session;

  int _generation = 0;
  int get generation => _generation;

  /// Retire only groups whose membership changed. Person results are partial
  /// and have no owner, so drop them when the library layout changes.
  void configure(List<NgLibraryGroup> groups, {bool merge = true, Set<String> excluded = const {}}) {
    final next = {
      for (final g in groups) g.key: {for (final m in g.members) m.globalKey},
    };
    final changed = {...next.keys, ..._members.keys}.where((key) {
      final old = _members[key];
      final current = next[key];
      return old == null || current == null || old.length != current.length || !old.containsAll(current);
    }).toList();
    if (changed.isEmpty && _merge == merge && _excluded.length == excluded.length && _excluded.containsAll(excluded)) {
      return;
    }
    _merge = merge;
    _excluded = Set.unmodifiable(excluded);
    _generation++;
    for (final key in changed) {
      _loads.remove(key);
      _owners.remove(key);
      final members = next[key];
      if (members == null) {
        _members.remove(key);
      } else {
        _members[key] = members;
      }
    }
    final retained = _owners.values.expand((keys) => keys).toSet();
    _byCopy.removeWhere((key, _) => !retained.contains(key));
  }

  Object beginLoad(String group) => _loads[group] = Object();

  /// Publish only the latest complete, unfiltered snapshot for this group.
  void replace(String group, Object load, Iterable<TitleGroup> titles) {
    if (!identical(_loads[group], load)) return;
    final keys = _owners[group] ??= {};
    for (final key in keys) {
      _byCopy.remove(key);
    }
    keys.clear();
    for (final title in titles) {
      for (final copy in title.copies) {
        final previous = _byCopy[copy.item.globalKey];
        if (previous != null) {
          for (final sibling in previous.copies) {
            _byCopy.remove(sibling.item.globalKey);
          }
        }
      }
      if (title.copies.length < 2) continue;
      for (final copy in title.copies) {
        keys.add(copy.item.globalKey);
        _byCopy[copy.item.globalKey] = title;
      }
    }
  }

  /// Partial results may supplement a snapshot but never split a known group.
  void addAll(Iterable<TitleGroup> titles) {
    if (!_merge) return;
    for (final title in titles) {
      if (title.copies.length < 2 ||
          title.copies.any(
            (c) => _excluded.contains(c.item.libraryGlobalKey) || _byCopy.containsKey(c.item.globalKey),
          )) {
        continue;
      }
      for (final copy in title.copies) {
        _byCopy[copy.item.globalKey] = title;
      }
    }
  }

  /// The other copies of the film [globalKey] is a copy of (empty when unknown or single).
  List<MediaItem> siblingsOf(String globalKey) {
    final title = _byCopy[globalKey];
    if (title == null) return const [];
    return [
      for (final copy in title.copies)
        if (copy.item.globalKey != globalKey) copy.item,
    ];
  }

  void clear() {
    _generation++;
    _session = Object();
    _loads.clear();
    _owners.clear();
    _members.clear();
    _merge = true;
    _excluded = const {};
    _byCopy.clear();
  }
}

/// Shared watched state (ARCHITECTURE §3.4): when one copy of a film is marked or finishes watched (or is marked
/// unwatched), the other copies follow, so the server's On Deck never brings the 1080p copy back after the 4K
/// one was watched. Runs while [enabled] says so (the "Share watched state" choice).
class NgCopyWatchSync {
  NgCopyWatchSync({
    required this.enabled,
    required this.mark,
    NgCopyRegistry? registry,
    Stream<WatchStateEvent>? events,
  }) : _registry = registry ?? NgCopyRegistry.instance {
    _subscription = (events ?? WatchStateNotifier().stream).listen(_onEvent);
  }

  final bool Function() enabled;

  /// Marks one copy (the app's normal watch action, so offline queues and trackers behave as usual).
  final Future<WatchMarkOutcome> Function(MediaItem item, bool watched, Object operation) mark;
  final NgCopyRegistry _registry;
  late final StreamSubscription<WatchStateEvent> _subscription;

  /// The last watched state seen or set per copy. A copy already in the wanted state is left alone, so the
  /// copies' own events never bounce back and forth.
  // A failed write leaves the server state unknown. The original library
  // snapshot can predate a successful mark in the opposite direction.
  final Map<String, bool?> _known = {};
  final _pending = <String, Object>{};

  Future<void> _mark(MediaItem copy, bool watched) async {
    final key = copy.globalKey;
    final operation = _pending[key] = Object();
    try {
      final result = await mark(copy, watched, operation);
      if (!identical(_pending[key], operation)) {
        // A newer mark or an explicit event superseded this write while it
        // was in flight. Its server completion may have landed last, so
        // restore the most recent known intent after the stale write settles.
        final desired = _known[key];
        if (enabled() && desired != null && desired != watched) {
          unawaited(_mark(copy, desired));
        }
        return;
      }
      if (result == WatchMarkOutcome.skipped && identical(_pending[key], operation)) _known[key] = null;
    } catch (error) {
      if (identical(_pending[key], operation)) _known[key] = null;
      appLogger.w('NG: could not mark the other copy $key', error: error);
    } finally {
      if (identical(_pending[key], operation)) _pending.remove(key);
    }
  }

  void _onEvent(WatchStateEvent event) {
    final operation = event.copyWatchSyncOperation;
    if (operation != null && !identical(_pending[event.globalKey], operation)) {
      // This is a completion from a superseded sibling write. _mark will
      // restore the latest intent when that write returns; don't let its event
      // fan the stale state back across the group first.
      return;
    }
    final watched = switch (event.changeType) {
      WatchStateChangeType.watched => event.isNowWatched ?? true,
      WatchStateChangeType.unwatched => event.isNowWatched ?? false,
      _ => null,
    };
    if (watched == null) return;
    _pending.remove(event.globalKey);
    _known[event.globalKey] = watched;
    if (!enabled()) return;
    for (final copy in _registry.siblingsOf(event.globalKey)) {
      final current = _known.containsKey(copy.globalKey) ? _known[copy.globalKey] : copy.isWatched;
      if (current == watched) continue;
      _known[copy.globalKey] = watched;
      unawaited(_mark(copy, watched));
    }
  }

  /// Another profile: what the one before had watched, and the films it was shown, say nothing about this one.
  void reset() {
    _pending.clear();
    _known.clear();
    _registry.clear();
  }

  void dispose() => unawaited(_subscription.cancel());
}
