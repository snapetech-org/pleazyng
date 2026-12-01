import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:koni_archive/io.dart' as karchive;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import 'source_models.dart';

class LocalPublicationMetadata {
  const LocalPublicationMetadata({
    this.title,
    this.author,
    this.series,
    this.language,
    this.description,
    this.issue,
    this.identifiers = const {},
    this.chapters = const [],
    this.hasCover = false,
    this.cover,
  });

  final String? title, author, series, language, description;
  final PeriodicalIssue? issue;
  final Map<String, String> identifiers;
  final List<BookChapter> chapters;
  final bool hasCover;
  final Uint8List? cover;

  static const _maxMetadata = 256 * 1024;
  static const _maxCover = 8 * 1024 * 1024;

  static Future<LocalPublicationMetadata?> read(String path, {bool includeCover = false}) async {
    try {
      final extension = p.extension(path).toLowerCase();
      if (extension == '.m4b') return await _readMp4(path, includeCover);
      if (!const {'.epub', '.cbz'}.contains(extension)) return null;
      final source = await karchive.FileByteSource.open(path);
      karchive.Archive? archive;
      try {
        archive = await karchive.Archive.open(
          source,
          options: const karchive.ArchiveReadOptions(
            maxEntryCount: 10000,
            maxEntrySize: 256 * 1024 * 1024,
            maxContainerDecodeSize: 16 * 1024 * 1024,
            verifyChecksums: true,
          ),
        );
        if (archive.format.name != 'zip') return null;
        return extension == '.epub' ? await _readEpub(archive, includeCover) : await _readCbz(archive, includeCover);
      } finally {
        if (archive == null) {
          await source.close();
        } else {
          await archive.close();
        }
      }
    } on Exception {
      // Optional metadata cannot make a supported file disappear from a shelf.
      return null;
    }
  }

  static bool _safeFile(karchive.ArchiveEntry? entry, int maxSize) =>
      entry != null &&
      entry.isFile &&
      !entry.pathEscapedRoot &&
      !entry.isEncrypted &&
      entry.uncompressedSize > 0 &&
      entry.uncompressedSize <= maxSize;

  static Future<XmlElement?> _xml(karchive.Archive archive, karchive.ArchiveEntry? entry) async {
    if (!_safeFile(entry, _maxMetadata)) return null;
    final raw = utf8.decode(await archive.readBytes(entry!, maxSize: _maxMetadata));
    if (RegExp(r'<!\s*(DOCTYPE|ENTITY)', caseSensitive: false).hasMatch(raw)) return null;
    return XmlDocument.parse(raw).rootElement;
  }

  static String? _label(XmlElement? element) {
    final value = element?.innerText.trim();
    if (value == null || value.isEmpty) return null;
    return value.length > 8192 ? value.substring(0, 8192) : value;
  }

  static Future<LocalPublicationMetadata?> _readEpub(karchive.Archive archive, bool includeCover) async {
    final container = await _xml(archive, archive.entry('META-INF/container.xml'));
    if (container == null) return null;
    final packagePath = container.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'rootfile')
        .firstOrNull
        ?.getAttribute('full-path');
    if (packagePath == null) return null;
    final book = await _xml(archive, archive.entry(packagePath));
    if (book == null) return null;
    final metadata = book.childElements.where((element) => element.name.local == 'metadata').firstOrNull;
    final manifest = book.childElements.where((element) => element.name.local == 'manifest').firstOrNull;
    XmlElement? field(String name) =>
        metadata?.childElements.where((element) => element.name.local == name).firstOrNull;
    final metas = metadata?.childElements.where((element) => element.name.local == 'meta') ?? const [];
    final series =
        _label(metas.where((element) => element.getAttribute('property') == 'belongs-to-collection').firstOrNull) ??
        metas.where((element) => element.getAttribute('name') == 'calibre:series').firstOrNull?.getAttribute('content');
    final format = _label(field('type'))?.toLowerCase();
    final issue = const {'magazine', 'periodical', 'newspaper', 'serial'}.contains(format)
        ? PeriodicalIssue.fromJson({'publication': series, 'published': _label(field('date'))})
        : null;
    final coverId = metas
        .where((element) => element.getAttribute('name') == 'cover')
        .firstOrNull
        ?.getAttribute('content');
    final coverRef = manifest?.childElements.where((item) {
      final properties = item.getAttribute('properties')?.split(RegExp(r'\s+')) ?? const [];
      return properties.contains('cover-image') || (coverId != null && item.getAttribute('id') == coverId);
    }).firstOrNull;
    final href = Uri.tryParse(coverRef?.getAttribute('href') ?? '');
    final coverPath = href == null || href.hasScheme || href.hasAuthority || href.path.isEmpty
        ? null
        : p.posix.normalize(p.posix.join(p.posix.dirname(packagePath), Uri.decodeComponent(href.path)));
    final cover = coverPath == null ? null : archive.entry(coverPath);
    final hasCover = _safeFile(cover, _maxCover) && _isCover(cover!.path);
    return LocalPublicationMetadata(
      title: _label(field('title')),
      author: _label(field('creator')),
      series: series,
      language: _label(field('language')),
      description: _label(field('description')),
      issue: issue,
      hasCover: hasCover,
      cover: hasCover && includeCover ? await archive.readBytes(cover!, maxSize: _maxCover) : null,
    );
  }

  static bool _isCover(String path) =>
      const {'.jpg', '.jpeg', '.png', '.webp', '.gif', '.avif'}.contains(p.posix.extension(path).toLowerCase());

  static Future<LocalPublicationMetadata> _readCbz(karchive.Archive archive, bool includeCover) async {
    final metadata = await _xml(
      archive,
      archive.entries.where((entry) => p.posix.basename(entry.path).toLowerCase() == 'comicinfo.xml').firstOrNull,
    );
    String? field(String name) => _label(metadata?.getElement(name));
    final pages =
        archive.entries
            .where(
              (entry) =>
                  _safeFile(entry, _maxCover) &&
                  _isCover(entry.path) &&
                  !entry.path.split('/').any((part) => part.startsWith('.') || part == '__MACOSX'),
            )
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    final cover = pages.firstOrNull;
    return LocalPublicationMetadata(
      title: field('Title'),
      series: field('Series'),
      author: field('Writer'),
      language: field('LanguageISO'),
      description: field('Summary'),
      identifiers: {
        if (field('Number') case final number?) 'issueNumber': number,
        if (field('Volume') case final volume?) 'seriesVolume': volume,
      },
      hasCover: cover != null,
      cover: cover != null && includeCover ? await archive.readBytes(cover, maxSize: _maxCover) : null,
    );
  }

  static Future<LocalPublicationMetadata?> _readMp4(String path, bool includeCover) async {
    final input = await File(path).open();
    try {
      final end = await input.length();
      var visited = 0;
      Future<List<({String id, int start, int end})>> boxes(int start, int end) async {
        final result = <({String id, int start, int end})>[];
        while (start + 8 <= end && visited++ < 4096) {
          await input.setPosition(start);
          final bytes = await input.read(8);
          if (bytes.length != 8) break;
          var size = ByteData.sublistView(bytes).getUint32(0);
          var header = 8;
          if (size == 1) {
            final big = await input.read(8);
            if (big.length != 8) break;
            size = ByteData.sublistView(big).getUint64(0);
            header += 8;
          } else if (size == 0) {
            size = end - start;
          }
          if (size < header || size > end - start) break;
          result.add((id: latin1.decode(bytes.sublist(4)), start: start + header, end: start + size));
          start += size;
        }
        return result;
      }

      final moov = (await boxes(0, end)).where((box) => box.id == 'moov').firstOrNull;
      if (moov == null) return null;
      final movie = await boxes(moov.start, moov.end);
      final udta = movie.where((box) => box.id == 'udta').firstOrNull;
      final user = udta == null ? const <({String id, int start, int end})>[] : await boxes(udta.start, udta.end);
      final meta = [...user, ...movie].where((box) => box.id == 'meta').firstOrNull;
      final fields = <String, String>{};
      var hasCover = false;
      Uint8List? cover;
      if (meta != null) {
        final list = (await boxes(meta.start + 4, meta.end)).where((box) => box.id == 'ilst').firstOrNull;
        if (list != null) {
          for (final field in await boxes(list.start, list.end)) {
            if (!const {'©nam', '©ART', 'aART', '©wrt', 'desc', 'covr'}.contains(field.id)) continue;
            final value = (await boxes(field.start, field.end)).where((box) => box.id == 'data').firstOrNull;
            if (value == null || value.end - value.start <= 8) continue;
            final count = value.end - value.start - 8;
            if (field.id == 'covr') {
              hasCover = count <= _maxCover;
              if (!hasCover || !includeCover) continue;
            } else if (count > 8192) {
              continue;
            }
            await input.setPosition(value.start + 8);
            final bytes = await input.read(count);
            if (field.id == 'covr') {
              cover = bytes;
            } else {
              fields[field.id] = utf8.decode(bytes, allowMalformed: true).trim();
            }
          }
        }
      }

      final chapters = <BookChapter>[];
      final chapter = user.where((box) => box.id == 'chpl').firstOrNull;
      if (chapter != null && chapter.end - chapter.start <= _maxMetadata) {
        await input.setPosition(chapter.start);
        final bytes = await input.read(chapter.end - chapter.start);
        final data = ByteData.sublistView(bytes);
        var offset = bytes.isNotEmpty && bytes.first == 1 ? 8 : 4;
        if (offset < bytes.length) {
          final count = bytes[offset++];
          for (var index = 0; index < count && offset + 9 <= bytes.length; index++) {
            final start = data.getUint64(offset) ~/ 10000;
            final size = bytes[offset + 8];
            offset += 9;
            if (offset + size > bytes.length || start < 0 || start > 365 * 86400000) break;
            final label = utf8.decode(bytes.sublist(offset, offset + size), allowMalformed: true);
            offset += size;
            if (chapters.isNotEmpty) {
              final previous = chapters.removeLast();
              if (previous.startMs >= start) {
                chapters.add(previous);
                break;
              }
              chapters.add(BookChapter(title: previous.title, startMs: previous.startMs, endMs: start));
            }
            chapters.add(BookChapter(title: label, startMs: start, endMs: start));
          }
        }
      }

      return LocalPublicationMetadata(
        title: fields['©nam'],
        author: fields['©wrt'] ?? fields['aART'] ?? fields['©ART'],
        description: fields['desc'],
        chapters: chapters,
        hasCover: hasCover,
        cover: cover,
      );
    } finally {
      await input.close();
    }
  }
}
