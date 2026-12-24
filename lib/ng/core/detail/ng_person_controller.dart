import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../utils/app_logger.dart';
import '../library/ng_copy_watch_sync.dart';
import '../titles/title_grouper.dart';

/// One title a person worked on: the [item], the character they play in it (when the title's cast says), and
/// whether it is on one of the viewer's servers.
typedef NgPersonTitle = ({MediaItem item, String? role, bool onServer});

/// What the server (or the metadata provider) knows about the person. [facts] is one ready line, built by the
/// source ("Born Nov 4, 1960 · Age 66 · Sydney, Australia").
typedef NgPersonDetailsView = ({String? biography, String? facts});

/// Everything the person page draws.
@immutable
class NgPersonData {
  const NgPersonData({required this.name, this.thumbPath, this.bio, this.facts, this.titles = const []});

  final String name;
  final String? thumbPath;
  final String? bio;
  final String? facts;
  final List<NgPersonTitle> titles;
}

/// What the person page needs from the servers. The app version calls the media clients; tests feed fixtures.
abstract interface class NgPersonSource {
  /// The biography and the facts line, or null when there is none.
  Future<NgPersonDetailsView?> details();

  /// The person's titles, one item per title, in the order to show them.
  Future<List<MediaItem>> titles();
}

/// The filter chips of the person page (det-03).
enum NgPersonFilter { all, movies, shows, outside }

/// The data of one person page. The details and the titles load on their own; a part that fails stays empty.
class NgPersonController extends ChangeNotifier {
  NgPersonController({
    required this.name,
    this.thumbPath,
    this.role,
    this.thumbServerId,
    this.serverName,
    this.mergeCopies = true,
    this.excludedLibraries = const {},
    required this.source,
  });

  final String name;
  final String? thumbPath;

  /// The character the person plays in the title the page was opened from (what the cast row knew).
  final String? role;

  /// The server [thumbPath] belongs to, when the opener knows it.
  final String? thumbServerId;

  /// The server the page was opened on: the row says "On (server name)" when the titles carry no server name.
  final String? serverName;
  final NgPersonSource source;
  final bool mergeCopies;
  final Set<String> excludedLibraries;

  String? _bio;
  String? _facts;
  List<NgPersonTitle> _titles = const [];
  NgPersonFilter _filter = NgPersonFilter.all;
  bool _titlesLoaded = false;
  bool _titlesFailed = false;
  bool _acts = false;
  bool _directs = false;
  bool _picked = false;
  bool _disposed = false;

  NgPersonData get data => NgPersonData(name: name, thumbPath: thumbPath, bio: _bio, facts: _facts, titles: _titles);

  /// The titles answer is in (also when it failed).
  bool get titlesLoaded => _titlesLoaded;

  /// The last titles load failed; the titles from before it (if any) are kept.
  bool get titlesFailed => _titlesFailed;

  /// The person is in the cast of a title (or was opened from a cast row with a character).
  bool get acts => _acts || (role ?? '').trim().isNotEmpty;

  /// The person directed one of the titles.
  bool get directs => _directs;

  /// The chips: All, Movies, Shows, then "Not on your servers" only when some titles are not on a server.
  List<NgPersonFilter> get filters => [
    NgPersonFilter.all,
    NgPersonFilter.movies,
    NgPersonFilter.shows,
    if (_titles.any((x) => !x.onServer)) NgPersonFilter.outside,
  ];

  /// The index of the chosen chip in [filters].
  int get selected {
    final i = filters.indexOf(_filter);
    return i < 0 ? 0 : i;
  }

  /// The titles under [filter]. All, Movies and Shows hold titles on a server only.
  List<NgPersonTitle> titlesFor(NgPersonFilter filter) => [
    for (final x in _titles)
      if (switch (filter) {
        NgPersonFilter.all => x.onServer,
        NgPersonFilter.movies => x.onServer && x.item.kind == MediaKind.movie,
        NgPersonFilter.shows => x.onServer && x.item.kind == MediaKind.show,
        NgPersonFilter.outside => !x.onServer,
      })
        x,
  ];

  int count(NgPersonFilter filter) => titlesFor(filter).length;

  /// The titles of the chosen chip.
  List<NgPersonTitle> get shown => titlesFor(filters[selected]);

  /// Chooses the chip at [index] of [filters].
  void select(int index) {
    final all = filters;
    if (index < 0 || index >= all.length || all[index] == _filter) return;
    _filter = all[index];
    _picked = true;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<T?> _guard<T>(String what, Future<T> Function() run) async {
    try {
      return await run();
    } catch (error, stackTrace) {
      appLogger.w('NG person: $what failed', error: error, stackTrace: stackTrace);
      return null;
    }
  }

  /// Starts both loads. Safe to call once.
  Future<void> load() async {
    await Future.wait([_loadDetails(), _loadTitles()]);
  }

  /// Asks for the titles again (the page's "Try again").
  Future<void> reloadTitles() => _loadTitles();

  static String? _clean(String? text) {
    final trimmed = text?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  bool _isPerson(String tag) => tag.trim().toLowerCase() == name.trim().toLowerCase();

  Future<void> _loadDetails() async {
    final details = await _guard('details', source.details);
    if (_disposed || details == null) return;
    _bio = _clean(details.biography);
    _facts = _clean(details.facts);
    _notify();
  }

  final _registryGeneration = NgCopyRegistry.instance.generation;

  // Group only after paging is complete. Keep outside results, shows and
  // libraries explicitly excluded from merging in their original positions.
  List<NgPersonTitle> _groupMovies(List<NgPersonTitle> titles) {
    bool eligible(NgPersonTitle t) =>
        t.onServer && t.item.kind == MediaKind.movie && !excludedLibraries.contains(t.item.libraryGlobalKey);
    final groups = groupTitles([
      for (final t in titles)
        if (eligible(t)) t.item,
    ]);
    final registry = NgCopyRegistry.instance;
    // Do not replace a broader library group with a partial filmography.
    if (registry.generation == _registryGeneration) registry.addAll(groups);
    final byCopy = {
      for (final g in groups)
        for (final item in g.items) item.globalKey: g,
    };
    final seen = <String>{};
    final result = <NgPersonTitle>[];
    for (final title in titles) {
      final group = eligible(title) ? byCopy[title.item.globalKey] : null;
      if (group == null) {
        result.add(title);
      } else if (seen.add(group.key)) {
        result.add((item: group.display, role: title.role, onServer: true));
      }
    }
    return result;
  }

  Future<void> _loadTitles() async {
    final found = await _guard('titles', source.titles);
    if (_disposed) return;
    _titlesLoaded = true;
    _titlesFailed = found == null;
    if (found != null) {
      var acts = false;
      var directs = false;
      final out = <NgPersonTitle>[];
      for (final item in found) {
        String? played;
        for (final r in item.roles ?? const []) {
          if (!_isPerson(r.tag)) continue;
          acts = true;
          played = _clean(r.role);
          break;
        }
        for (final d in item.directorRoles ?? const []) {
          if (_isPerson(d.tag)) directs = true;
        }
        for (final d in item.directors ?? const <String>[]) {
          if (_isPerson(d)) directs = true;
        }
        out.add((item: item, role: played, onServer: (item.serverId ?? '').isNotEmpty));
      }
      _titles = List.unmodifiable(mergeCopies ? _groupMovies(out) : out);
      _acts = acts;
      _directs = directs;
      // Nothing on a server: open on the outside titles rather than on an empty row.
      if (!_picked && count(NgPersonFilter.all) == 0 && count(NgPersonFilter.outside) > 0) {
        _filter = NgPersonFilter.outside;
      }
      if (!filters.contains(_filter)) _filter = NgPersonFilter.all;
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
