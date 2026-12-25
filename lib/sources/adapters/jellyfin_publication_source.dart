import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

import '../../media/library_query.dart';
import '../../media/media_item.dart';
import '../source_models.dart';
import '../source_transport.dart';

typedef JellyfinPublicationPageLoader = Future<LibraryPage<MediaItem>> Function(String libraryId, LibraryQuery query);
typedef JellyfinPublicationItemLoader = Future<MediaItem?> Function(String itemId);
typedef JellyfinPublicationUriBuilder = Uri Function(String itemId);

/// Read-only bridge from Jellyfin book collections to the existing local
/// publication shelves and readers.
class JellyfinPublicationSourceAdapter extends SourceAdapter {
  JellyfinPublicationSourceAdapter(
    super.source,
    super.transport, {
    required this.collectionType,
    required this.fetchPage,
    required this.fetchItem,
    required this.bookUri,
    required this.audioUri,
    required this.coverUri,
  });

  static const _pageSize = 100;
  final String collectionType;
  final JellyfinPublicationPageLoader fetchPage;
  final JellyfinPublicationItemLoader fetchItem;
  final JellyfinPublicationUriBuilder bookUri;
  final JellyfinPublicationUriBuilder audioUri;
  final JellyfinPublicationUriBuilder coverUri;

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();

  @override
  Future<SourcePage> browse({String? parent, String? cursor, String? query}) async {
    if (parent != null) return const SourcePage([]);
    final offset = cursor == null ? 0 : int.tryParse(cursor);
    if (offset == null || offset < 0) throw const SourceException(SourceFailure.invalidData);
    final page = await fetchPage(
      source.root,
      LibraryQuery(offset: offset, limit: _pageSize, search: query?.trim().isEmpty == true ? null : query?.trim()),
    );
    final entries = <SourceEntry>[];
    for (final item in page.items) {
      final dto = item.raw;
      if (dto == null) continue;
      final entry = entryFromDto(source.id, dto, collectionType: collectionType);
      if (entry != null) entries.add(entry);
    }
    final nextOffset = offset + page.items.length;
    return SourcePage(entries, next: page.items.isNotEmpty && nextOffset < page.totalCount ? '$nextOffset' : null);
  }

  @override
  Future<SourceEntry> hydrate(SourceEntry entry) async {
    final item = await fetchItem(entry.id);
    final dto = item?.raw;
    if (dto == null) throw const SourceException(SourceFailure.unavailable);
    return entryFromDto(source.id, dto, collectionType: collectionType) ??
        (throw const SourceException(SourceFailure.unsupported));
  }

  @override
  Future<ContentLease> resolve(PublicationFile file) async {
    final audio =
        file.mimeType.toLowerCase().startsWith('audio/') ||
        file.kind == SourceItemKind.music ||
        file.kind == SourceItemKind.audiobook;
    return ContentLease(audio ? audioUri(file.id) : bookUri(file.id), size: file.size);
  }

  @override
  Future<int?> contentSize(PublicationFile file) async => file.size;

  @override
  Future<ContentLease?> cover(SourceEntry entry) async {
    final id = entry.coverId;
    return id == null || id.isEmpty ? null : ContentLease(coverUri(id));
  }

  /// Maps only explicit book types or audio carrying a clear audiobook marker.
  /// Ordinary music tracks never leak into the audiobook shelf.
  static SourceEntry? entryFromDto(String sourceId, Map<String, Object?> dto, {required String collectionType}) {
    final id = dto['Id'];
    final titleValue = dto['Name'];
    final type = (dto['Type'] as String? ?? '').toLowerCase();
    if (id is! String || id.isEmpty || titleValue is! String || titleValue.trim().isEmpty) return null;

    final genres = _strings(dto['Genres']);
    final tags = _strings(dto['Tags']);
    final markerText = [...genres, ...tags].join(' ').toLowerCase();
    final audioBook =
        type == 'audiobook' ||
        (type == 'audio' && collectionType.toLowerCase() == 'books') ||
        (type == 'audio' &&
            (markerText.contains('audiobook') ||
                markerText.contains('audio book') ||
                markerText.contains('spoken word')));
    final book = type == 'book';
    if (!book && !audioBook) return null;

    final title = titleValue.trim();
    final path = dto['Path'] as String?;
    final extension = _extension(path) ?? _containerExtension(dto['Container']);
    final suppliedMime = (dto['MimeType'] as String? ?? '').trim();
    final fileName = extension == null || title.toLowerCase().endsWith(extension.toLowerCase())
        ? title
        : '$title$extension';
    var mimeType = suppliedMime.isNotEmpty ? suppliedMime : lookupMimeType(fileName) ?? '';
    final fileKind = classifySourceFile(fileName, mimeType);
    if (book && fileKind != SourceItemKind.ebook && fileKind != SourceItemKind.comic) return null;
    if (audioBook && !mimeType.toLowerCase().startsWith('audio/') && fileKind == SourceItemKind.unknown) {
      // Jellyfin may omit a container on list rows. `Audio` remains an audio
      // publication; the authenticated stream response supplies the real
      // format to the reader.
      mimeType = 'audio/mpeg';
    }

    final people = dto['People'] is List ? dto['People'] as List : const [];
    String personFor(Iterable<String> roles) {
      final accepted = roles.map((value) => value.toLowerCase()).toSet();
      for (final value in people) {
        if (value is! Map) continue;
        final role = (value['Type'] ?? value['Role'] ?? value['PersonType'] ?? '').toString().toLowerCase();
        final name = (value['Name'] ?? '').toString().trim();
        if (name.isNotEmpty && accepted.any(role.contains)) return name;
      }
      return '';
    }

    final providers = dto['ProviderIds'];
    final identifiers = providers is Map
        ? providers.map((key, value) => MapEntry('$key', '$value'))
        : const <String, String>{};
    final size = _integer(dto['Size']);
    final revision = (dto['DateModified'] ?? dto['DateCreated'] ?? dto['Etag'])?.toString();
    final file = PublicationFile(
      id: id,
      name: fileName,
      mimeType: mimeType,
      size: size,
      revision: revision,
      durationMs: _integer(dto['RunTimeTicks']) == null ? null : _integer(dto['RunTimeTicks'])! ~/ 10000,
    );
    return SourceEntry(
      sourceId: sourceId,
      id: id,
      title: title,
      kind: audioBook
          ? SourceItemKind.audiobook
          : (file.kind == SourceItemKind.comic ? SourceItemKind.comic : SourceItemKind.ebook),
      author: personFor(const ['author', 'writer']),
      narrator: personFor(const ['narrator', 'reader']),
      series: dto['SeriesName'] as String? ?? '',
      seriesOrder: _number(dto['IndexNumber']),
      description: dto['Overview'] as String? ?? '',
      language: dto['PreferredMetadataLanguage'] as String? ?? '',
      coverId: id,
      files: [file],
      identifiers: identifiers,
      releaseYear: _integer(dto['ProductionYear']),
      genres: genres,
    );
  }

  static List<String> _strings(Object? value) => value is List
      ? value.whereType<String>().map((item) => item.trim()).where((item) => item.isNotEmpty).toList(growable: false)
      : const [];

  static int? _integer(Object? value) => value is num ? value.toInt() : int.tryParse('$value');
  static double? _number(Object? value) => value is num ? value.toDouble() : double.tryParse('$value');

  static String? _extension(String? path) {
    if (path == null || path.isEmpty) return null;
    final extension = p.extension(path.replaceAll('\\', '/'));
    return extension.isEmpty ? null : extension;
  }

  static String? _containerExtension(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    final container = raw.split(',').first.trim().toLowerCase();
    if (container.isEmpty) return null;
    return container.startsWith('.') ? container : '.$container';
  }
}
