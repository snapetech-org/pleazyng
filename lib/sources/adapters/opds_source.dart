import 'dart:convert';

import 'package:xml/xml.dart';

import '../../services/book_identifiers.dart';
import '../comic_document.dart';
import '../kavita_opds.dart';
import '../source_models.dart';
import '../source_transport.dart';
import 'webdav_source.dart';

class OpdsSourceAdapter extends SourceAdapter {
  OpdsSourceAdapter(super.source, super.transport, this.credentials);
  final SourceCredentials credentials;
  final Map<String, Uri> _acquisitions = {};
  final Map<String, Uri> _covers = {};
  final _embeddedCovers = <String, List<int>>{};
  static const _maxEmbeddedCoverCacheBytes = 8 * 1024 * 1024;
  var _embeddedCoverCacheBytes = 0;
  final Map<(String, String), Uri> _loanOffers = {};
  final Map<String, ({String template, int count})> _streams = {};
  String _kavitaAuthKey = '';
  static const _pse = 'http://vaemendis.net/opds-pse/stream';
  static const _pseNamespace = 'http://vaemendis.net/opds-pse/ns';
  static const _sampleRel = 'http://opds-spec.org/acquisition/sample';
  static const _acquisitionRel = 'http://opds-spec.org/acquisition';
  static const _borrowRel = 'http://opds-spec.org/acquisition/borrow';
  static const _publicationMime = 'application/opds-publication+json';
  static const _loanTypes = {'application/pdf', 'application/epub+zip', PublicationFile.readiumLicenseMime};
  String _streamKey(Uri catalog, String id) => jsonEncode([catalog.toString(), id]);
  void _stream(String id, Uri catalog, String? href, Object? count, String type) {
    final pages = sourceInt(count);
    if (href == null ||
        !href.contains('{pageNumber}') ||
        pages == null ||
        pages < 1 ||
        pages > 10000 ||
        !const {'image/jpeg', 'image/png', 'image/gif'}.contains(type)) {
      return;
    }
    final uri = _catalog(catalog.resolve(href));
    transport.validate(uri);
    _streams[_streamKey(catalog, id)] = (template: uri.toString(), count: pages);
  }

  PublicationFile _streamFile(Uri uri, String id, String title) => PublicationFile(
    id: jsonEncode({'catalog': uri.toString(), 'entry': id, 'stream': true}),
    name: '$title.cbz',
    mimeType: 'application/vnd.comicbook+zip',
    streamOnly: true,
  );

  Uri _catalog(Uri uri, {bool allowTransientCredentialQuery = false}) {
    validatePublicSourceUri(
      uri,
      allowHttp: transport.allowHttp,
      allowTransientCredentialQuery: allowTransientCredentialQuery,
    );
    return protectKavitaOpdsUri(uri, _kavitaAuthKey, sourceEndpoint: Uri.parse(source.endpoint));
  }

  void _storeCover(String id, Uri catalog, String href) {
    _covers.remove(id);
    _removeEmbeddedCover(id);
    try {
      final uri = catalog.resolve(href);
      if (uri.scheme == 'data') {
        if (uri.toString().length > 1400000) return;
        final match = RegExp(
          r'^data:image/(?:png|jpeg|gif|webp);base64,(.+)$',
          caseSensitive: false,
          dotAll: true,
        ).firstMatch(uri.toString());
        if (match == null) return;
        final bytes = base64.decode(match.group(1)!);
        if (bytes.isEmpty || bytes.length > 1024 * 1024) return;
        _storeEmbeddedCover(id, bytes);
        return;
      }
      _covers[id] = _catalog(uri);
    } on FormatException {
      // Invalid optional artwork does not make the catalogue unusable.
    } on SourceException {
      // An unsafe cover link is skipped without rejecting its catalogue entry.
    }
  }

  void _removeEmbeddedCover(String id) {
    final previous = _embeddedCovers.remove(id);
    if (previous != null) _embeddedCoverCacheBytes -= previous.length;
  }

  void _storeEmbeddedCover(String id, List<int> bytes) {
    if (bytes.length > _maxEmbeddedCoverCacheBytes) return;
    while (_embeddedCoverCacheBytes + bytes.length > _maxEmbeddedCoverCacheBytes && _embeddedCovers.isNotEmpty) {
      _removeEmbeddedCover(_embeddedCovers.keys.first);
    }
    _embeddedCovers[id] = bytes;
    _embeddedCoverCacheBytes += bytes.length;
  }

  List<int>? _touchEmbeddedCover(String id) {
    final bytes = _embeddedCovers.remove(id);
    if (bytes == null) return null;
    _embeddedCovers[id] = bytes;
    return bytes;
  }

  Uri _requestUri(Uri uri) =>
      sameSourceOrigin(Uri.parse(source.endpoint), uri) ? authorizeKavitaOpdsUri(uri, _kavitaAuthKey) : uri;

  String _safeEntryId(String value) =>
      _kavitaAuthKey.isEmpty ? value : value.replaceAll(_kavitaAuthKey, kavitaOpdsAuthKeyMarker);

  String _identity(Uri uri) => uri
      .replace(
        queryParameters: {
          for (final entry in uri.queryParametersAll.entries)
            if (!sourceCredentialParameter.hasMatch(entry.key)) entry.key: entry.value,
        },
        fragment: '',
      )
      .toString();
  String _fileRef(Uri catalog, String id, Uri download, String type, {required bool sampleOnly}) => jsonEncode({
    'catalog': catalog.toString(),
    'entry': id,
    'link': sourceDigest(jsonEncode(sampleOnly ? [_identity(download), type, true] : [_identity(download), type])),
  });
  bool _hasRel(Iterable<String> rels, String expected) =>
      rels.any((value) => value.split(RegExp(r'\s+')).contains(expected));
  bool _sampleAcquisition(Iterable<String> rels) => _hasRel(rels, _sampleRel);
  bool _openAccessAcquisition(Iterable<String> rels) => _hasRel(rels, 'http://opds-spec.org/acquisition/open-access');
  bool _supportedFileAcquisition(Iterable<String> rels) => _sampleAcquisition(rels) || _openAccessAcquisition(rels);
  bool _downloadable(String rel) => _supportedFileAcquisition([rel]);
  SourceItemKind _entryKind(List<PublicationFile> files) {
    if (files.any((file) => file.kind == SourceItemKind.audiobook)) return SourceItemKind.audiobook;
    // OPDS book entries can offer an audio sample alongside an open EPUB.
    // Keep the publication classified as an audiobook instead of letting the
    // first acquisition link make the entire edition look like music.
    if (files.any((file) => file.sampleOnly && file.kind == SourceItemKind.music) &&
        files.any((file) => file.kind == SourceItemKind.ebook)) {
      return SourceItemKind.audiobook;
    }
    return files
        .map((file) => file.kind)
        .firstWhere((kind) => kind != SourceItemKind.unknown, orElse: () => files.first.kind);
  }

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();

  Future<Map<String, String>> _headers(Uri uri) async {
    if (!sameSourceOrigin(Uri.parse(source.endpoint), uri)) return {};
    final c = await credentials();
    return {
      if (c['username']?.isNotEmpty == true)
        'Authorization': 'Basic ${base64Encode(utf8.encode('${c['username']}:${c['password'] ?? ''}'))}',
      if (c['token']?.isNotEmpty == true) 'Authorization': 'Bearer ${c['token']}',
    };
  }

  @override
  Future<SourcePage> browse({String? parent, String? cursor, String? query}) async {
    _kavitaAuthKey = (await credentials())[kavitaOpdsAuthKeyCredential]?.trim() ?? '';
    if (_kavitaAuthKey.isNotEmpty) {
      secureKavitaOpdsEndpoint(Uri.parse(source.endpoint), authKey: _kavitaAuthKey);
    }
    final uri = _catalog(Uri.parse(cursor ?? parent ?? source.endpoint));
    _acquisitions.removeWhere((key, _) => sourceMap(jsonDecode(key))['catalog'] == uri.toString());
    _streams.removeWhere((key, _) => (jsonDecode(key) as List).first == uri.toString());
    _loanOffers.removeWhere((key, _) => key.$1 == uri.toString());
    final raw = await transport.text(
      'GET',
      _requestUri(uri),
      headers: {...await _headers(uri), 'Accept': 'application/opds+json, application/atom+xml'},
      redirects: true,
    );
    final page = raw.trimLeft().startsWith('{')
        ? _json(uri, sourceMap(jsonDecode(raw)))
        : _atom(uri, XmlDocument.parse(raw));
    return SourcePage(
      query == null
          ? page.entries
          : page.entries.where((e) => '${e.title} ${e.author}'.toLowerCase().contains(query.toLowerCase())).toList(),
      next: page.next,
      title: page.title,
    );
  }

  String _label(Object? value) {
    if (value is String) return value;
    if (value is List) return value.map(_label).join(', ');
    final map = sourceMap(value);
    return '${map['name'] ?? map['en'] ?? map.values.firstOrNull ?? ''}';
  }

  Map<String, String> _portableIdentifiers(Object? raw) {
    final values = <String>[];
    void collect(Object? value) {
      if (value is String) {
        values.add(value.trim());
      } else if (value is List) {
        for (final item in value) {
          collect(item);
        }
      } else if (value is Map) {
        final item = sourceMap(value);
        final scheme = '${item['scheme'] ?? item['type'] ?? ''}'.trim();
        final normalizedScheme = scheme.toLowerCase();
        final prefix = normalizedScheme.contains('isbn')
            ? 'isbn'
            : normalizedScheme.contains('asin')
            ? 'asin'
            : normalizedScheme.contains('doi')
            ? 'doi'
            : scheme;
        for (final key in const ['value', 'identifier', 'id', 'text']) {
          if (item[key] is String) {
            final text = (item[key] as String).trim();
            values.add(prefix.isEmpty ? text : '$prefix:$text');
          }
        }
      }
    }

    collect(raw);
    final result = <String, String>{};
    for (final original in values.where((value) => value.isNotEmpty)) {
      final value = original.trim();
      final isbn = value
          .replaceFirst(RegExp(r'^(?:(?:urn:)?isbn\s*:\s*)+', caseSensitive: false), '')
          .replaceAll(RegExp(r'[\s-]'), '')
          .toUpperCase();
      if (RegExp(r'^[0-9]{13}$').hasMatch(isbn)) {
        result.putIfAbsent('isbn13', () => isbn);
        continue;
      }
      if (RegExp(r'^[0-9]{9}[0-9X]$').hasMatch(isbn)) {
        result.putIfAbsent('isbn10', () => isbn);
        continue;
      }
      final asinValue = value.replaceFirst(RegExp(r'^(?:(?:urn:)?asin\s*:\s*)+', caseSensitive: false), '');
      final asin = RegExp(r'^([A-Z0-9]{10})$', caseSensitive: false).firstMatch(asinValue);
      if (asin != null) {
        result.putIfAbsent('asin', () => asin.group(1)!.toUpperCase());
        continue;
      }
      final doi = value
          .replaceFirst(RegExp(r'^(?:(?:urn:)?doi\s*:\s*)+', caseSensitive: false), '')
          .replaceFirst(RegExp(r'^https?://(?:dx\.)?doi\.org/', caseSensitive: false), '');
      if (RegExp(r'^10\.[0-9]{4,9}/[^\s]{1,100}$', caseSensitive: false).hasMatch(doi)) {
        result.putIfAbsent('doi', () => doi.toLowerCase());
      }
    }
    return Map.unmodifiable(result);
  }

  Map<String, String> _identifiers(Object? raw) {
    final result = Map<String, String>.from(_portableIdentifiers(raw));
    result.remove('isbn10');
    result.remove('isbn13');
    result.addAll(BookIdentifiers.fromValues(raw));
    return Map.unmodifiable(result);
  }

  SourcePage _json(Uri uri, Map<String, dynamic> feed) {
    final entries = <SourceEntry>[];
    for (final link in sourceList(feed['links']).map(sourceMap)) {
      final href = link['href'];
      if (!_hasRel(_rels(link), 'http://opds-spec.org/shelf') || href is! String) continue;
      final shelf = _periodicalLoanUri(uri, href);
      if (shelf != null && shelf != uri) {
        entries.add(
          SourceEntry(
            sourceId: source.id,
            id: shelf.toString(),
            title: _label(link['title']).trim().isEmpty ? 'Loans' : _label(link['title']),
            kind: SourceItemKind.folder,
            parentId: uri.toString(),
            identifiers: const {'opdsLoansShelf': 'true'},
          ),
        );
      }
    }
    for (final node in sourceList(feed['navigation'])) {
      final j = sourceMap(node), link = j['href'] as String?;
      if (link != null) {
        entries.add(
          SourceEntry(
            sourceId: source.id,
            id: _catalog(uri.resolve(link)).toString(),
            title: _label(j['title']),
            kind: SourceItemKind.folder,
            parentId: uri.toString(),
          ),
        );
      }
    }
    final publications = [...sourceList(feed['publications'])];
    if (feed['metadata'] != null &&
        feed['links'] != null &&
        feed['publications'] == null &&
        feed['navigation'] == null) {
      publications.add(feed);
    }
    for (final group in sourceList(feed['groups'])) {
      final j = sourceMap(group);
      publications.addAll(sourceList(j['publications']));
      final link = sourceList(j['links']).map(sourceMap).where((l) => l['rel'] == 'self').firstOrNull;
      if (link?['href'] != null) {
        entries.add(
          SourceEntry(
            sourceId: source.id,
            id: _catalog(uri.resolve(link!['href'] as String)).toString(),
            title: _label(sourceMap(j['metadata'])['title']),
            kind: SourceItemKind.folder,
            parentId: uri.toString(),
          ),
        );
      }
    }
    for (final value in publications) {
      final j = sourceMap(value), meta = sourceMap(j['metadata']);
      final links = sourceList(j['links']).map(sourceMap).toList();
      final self = links.where((l) => _rels(l).contains('self')).firstOrNull?['href'];
      final id = _safeEntryId(
        '${meta['identifier'] ?? (self == null ? sourceDigest(jsonEncode([uri.toString(), meta['title'], meta['author'], links.where((l) => _supportedFileAcquisition(_rels(l))).map((l) => _identity(_catalog(uri.resolve(l['href'] as String), allowTransientCredentialQuery: true))).toList()])) : _identity(_catalog(uri.resolve(self as String))))}',
      );
      final image = sourceList(j['images']).map(sourceMap).where((i) => i['href'] is String).firstOrNull;
      if (image != null) _storeCover(id, uri, image['href'] as String);
      final periodical = _periodical(
        _label(meta['@type'] ?? meta['type']),
        _label(sourceMap(meta['belongsTo'] ?? meta['belongsto'])['series']),
        _label(meta['published']),
        _label(meta['number'] ?? meta['issueNumber']),
      );
      final offer = periodical == null ? null : _periodicalLoanOffer(uri, links);
      if (offer != null) _loanOffers[(uri.toString(), id)] = offer;
      final files = <PublicationFile>[];
      if (periodical != null && self is String) {
        final manifest = _periodicalLoanUri(uri, self);
        if (manifest != null && manifest != offer) {
          files.addAll(_activeLoanFiles(manifest, uri, id, _label(meta['title']), links));
        }
      }
      for (final link in links.where((l) => _rels(l).contains(_pse))) {
        _stream(
          id,
          uri,
          link['href'] as String?,
          sourceMap(link['properties'])['numberOfItems'] ?? link['count'],
          '${link['type'] ?? ''}',
        );
      }
      for (var index = 0; index < links.length; index++) {
        final link = links[index];
        final rels = _rels(link);
        if (!_supportedFileAcquisition(rels) || link['href'] is! String) {
          continue;
        }
        final mime = link['type'] as String? ?? '';
        final acquisition = _catalog(uri.resolve(link['href'] as String), allowTransientCredentialQuery: true);
        final name = '${_label(meta['title'])}${_extension(mime, acquisition)}';
        final sampleOnly = _sampleAcquisition(rels);
        final ref = _fileRef(uri, id, acquisition, mime, sampleOnly: sampleOnly);
        _acquisitions[ref] = acquisition;
        files.add(
          PublicationFile(id: ref, name: name, mimeType: mime, size: sourceInt(link['length']), sampleOnly: sampleOnly),
        );
      }
      if (files.isEmpty && _streams.containsKey(_streamKey(uri, id))) {
        files.add(_streamFile(uri, id, _label(meta['title'])));
      }
      if (files.isEmpty && offer == null) continue;
      entries.add(
        SourceEntry(
          sourceId: source.id,
          id: id,
          title: _label(meta['title']),
          kind: files.isEmpty || files.every((file) => file.isReadiumLoanLicense)
              ? SourceItemKind.ebook
              : _entryKind(files),
          parentId: uri.toString(),
          author: _label(meta['author']),
          language: _label(meta['language']),
          description: _label(meta['description']),
          files: files,
          identifiers: {
            ..._identifiers(meta['identifier'] ?? meta['identifiers']),
            if (offer != null) 'opdsPeriodicalLoan': 'available',
          },
          periodical: periodical,
        ),
      );
    }
    final next =
        sourceList(feed['links']).map(sourceMap).where((l) => _rels(l).contains('next')).firstOrNull?['href']
            as String?;
    return SourcePage(
      entries,
      next: next == null ? null : _catalog(uri.resolve(next)).toString(),
      title: _label(sourceMap(feed['metadata'])['title']),
    );
  }

  List<String> _rels(Map<String, dynamic> link) =>
      link['rel'] is List ? (link['rel'] as List).map((e) => '$e').toList() : ['${link['rel'] ?? ''}'];

  String _mime(Map<String, dynamic> link) => '${link['type'] ?? ''}'.split(';').first.trim().toLowerCase();

  Uri? _periodicalLoanUri(Uri base, String href) {
    if (href.isEmpty || href.length > 2048) return null;
    try {
      final uri = _catalog(base.resolve(href));
      return uri.scheme == 'https' && sameSourceOrigin(Uri.parse(source.endpoint), uri) ? uri : null;
    } on Object {
      return null;
    }
  }

  Uri? _periodicalLoanOffer(Uri catalog, List<Map<String, dynamic>> links) {
    for (final link in links) {
      if (!_hasRel(_rels(link), _borrowRel) || _mime(link) != _publicationMime || link['href'] is! String) continue;
      final properties = sourceMap(link['properties']);
      final state = sourceMap(properties['availability'])['state'];
      if (state != null && !const {'available', 'ready'}.contains(state)) continue;
      if (!sourceList(
        properties['indirectAcquisition'],
      ).map(sourceMap).any((format) => _loanTypes.contains(_mime(format)))) {
        continue;
      }
      final uri = _periodicalLoanUri(catalog, link['href'] as String);
      if (uri != null) return uri;
    }
    return null;
  }

  List<PublicationFile> _activeLoanFiles(
    Uri manifest,
    Uri base,
    String id,
    String title,
    List<Map<String, dynamic>> links,
  ) {
    final files = <PublicationFile>[];
    for (final link in links) {
      final types = _mime(link);
      final until = _loanExpiry(link);
      if (!_loanTypes.contains(types) ||
          !_hasRel(_rels(link), _acquisitionRel) ||
          until == null ||
          link['href'] is! String ||
          _periodicalLoanUri(base, link['href'] as String) == null ||
          files.any((file) => file.mimeType == types)) {
        continue;
      }
      files.add(
        PublicationFile(
          id: jsonEncode({'loanManifest': manifest.toString(), 'entry': id, 'type': types}),
          name: '$title${_extension(types, manifest)}',
          mimeType: types,
          loanUntil: until,
          relinkedEdition: sourceDigest(jsonEncode([source.id, id, 'opds-periodical-loan', types])),
        ),
      );
    }
    return files;
  }

  int? _loanExpiry(Map<String, dynamic> link) {
    final availability = sourceMap(sourceMap(link['properties'])['availability']);
    final until = DateTime.tryParse('${availability['until'] ?? ''}');
    return (availability['state'] == null || availability['state'] == 'available') &&
            until != null &&
            until.isAfter(DateTime.now())
        ? until.millisecondsSinceEpoch
        : null;
  }

  Future<SourceEntry> borrowPeriodical(SourceEntry entry) async {
    if (!entry.offersPeriodicalLoan || entry.parentId == null) throw const SourceException(SourceFailure.permission);
    await browse(parent: entry.parentId);
    final offer = _loanOffers[(entry.parentId!, entry.id)];
    if (offer == null) throw const SourceException(SourceFailure.unavailable);
    final response = await _fetchLoan(offer);
    final links = sourceList(response['links']).map(sourceMap).toList();
    final self = links.where((link) => _hasRel(_rels(link), 'self')).firstOrNull?['href'];
    final manifest = self is String ? _periodicalLoanUri(offer, self) : null;
    if (manifest == null || manifest == offer) throw const SourceException(SourceFailure.unsupported);
    final files = _activeLoanFiles(manifest, offer, entry.id, entry.displayTitle, links);
    if (files.isEmpty) throw const SourceException(SourceFailure.unsupported);
    return entry.copyWith(files: [...entry.files.where((file) => file.loanUntil == null), ...files]);
  }

  Future<Map<String, dynamic>> _fetchLoan(Uri uri) async => sourceMap(
    jsonDecode(
      await transport.text(
        'GET',
        _requestUri(uri),
        headers: {...await _headers(uri), 'Accept': _publicationMime},
        limit: 1024 * 1024,
      ),
    ),
  );
  SourcePage _atom(Uri uri, XmlDocument document) {
    final result = <SourceEntry>[];
    final root = document.rootElement;
    final entries = root.name.local == 'entry' ? [root] : root.childElements.where((e) => e.name.local == 'entry');
    for (final entry in entries) {
      String text(String tag) => entry.childElements.where((e) => e.name.local == tag).firstOrNull?.innerText ?? '';
      final title = text('title');
      final links = entry.childElements.where((e) => e.name.local == 'link').toList();
      final id = _safeEntryId(
        text('id').isEmpty
            ? sourceDigest(
                jsonEncode([
                  uri.toString(),
                  title,
                  text('author'),
                  links
                      .where((l) => _supportedFileAcquisition([l.getAttribute('rel') ?? '']))
                      .map(
                        (l) => _identity(
                          _catalog(uri.resolve(l.getAttribute('href') ?? ''), allowTransientCredentialQuery: true),
                        ),
                      )
                      .toList(),
                ]),
              )
            : text('id'),
      );
      final image = links
          .where(
            (l) => const {
              'http://opds-spec.org/image',
              'http://opds-spec.org/image/thumbnail',
            }.contains(l.getAttribute('rel')),
          )
          .firstOrNull
          ?.getAttribute('href');
      if (image != null) _storeCover(id, uri, image);
      final files = <PublicationFile>[];
      for (final link in links.where((l) => l.getAttribute('rel') == _pse)) {
        _stream(
          id,
          uri,
          link.getAttribute('href'),
          link.getAttribute('count', namespaceUri: _pseNamespace),
          link.getAttribute('type') ?? '',
        );
      }
      for (var index = 0; index < links.length; index++) {
        final link = links[index], href = link.getAttribute('href');
        if (href == null) continue;
        final rel = link.getAttribute('rel') ?? '', mime = link.getAttribute('type') ?? '';
        final rels = [rel];
        if (_downloadable(rel)) {
          final acquisition = _catalog(uri.resolve(href), allowTransientCredentialQuery: true);
          final sampleOnly = _sampleAcquisition(rels);
          final ref = _fileRef(uri, id, acquisition, mime, sampleOnly: sampleOnly);
          _acquisitions[ref] = acquisition;
          files.add(
            PublicationFile(
              id: ref,
              name: '$title${_extension(mime, acquisition)}',
              mimeType: mime,
              sampleOnly: sampleOnly,
            ),
          );
        } else if ((rel == 'subsection' || rel == 'alternate' || rel.isEmpty) &&
            (mime.contains('atom') || mime.contains('opds'))) {
          result.add(
            SourceEntry(
              sourceId: source.id,
              id: _catalog(uri.resolve(href)).toString(),
              title: title,
              kind: SourceItemKind.folder,
              parentId: uri.toString(),
            ),
          );
        }
      }
      if (files.isEmpty && _streams.containsKey(_streamKey(uri, id))) {
        files.add(_streamFile(uri, id, title));
      }
      if (files.isNotEmpty) {
        result.add(
          SourceEntry(
            sourceId: source.id,
            id: id,
            title: title,
            kind: _entryKind(files),
            author: entry.childElements
                .where((e) => e.name.local == 'author')
                .map((e) => e.innerText.trim())
                .join(', '),
            description: text('summary').isEmpty ? text('content') : text('summary'),
            periodical: _periodical(
              text('type'),
              text('isPartOf'),
              text('issued').isEmpty ? text('published') : text('issued'),
              text('issue'),
            ),
            parentId: uri.toString(),
            identifiers: _identifiers(
              entry.childElements
                  .where((element) => element.name.local == 'identifier')
                  .map((element) => element.innerText)
                  .toList(),
            ),
            files: files,
          ),
        );
      }
    }
    final next = root.childElements
        .where((e) => e.name.local == 'link' && e.getAttribute('rel') == 'next')
        .firstOrNull
        ?.getAttribute('href');
    return SourcePage(result, next: next == null ? null : _catalog(uri.resolve(next)).toString());
  }

  @override
  Future<ComicPageSource?> comicPages(PublicationFile file) async {
    if (file.kind != SourceItemKind.comic) return null;
    final ref = sourceMap(jsonDecode(file.id));
    await browse(parent: ref['catalog'] as String);
    final stream = _streams[_streamKey(Uri.parse(ref['catalog'] as String), ref['entry'] as String)];
    if (stream == null) return null;
    Future<ContentLease> resolve(int index, int maxWidth) async {
      if (index < 0 || index >= stream.count) throw const SourceException(SourceFailure.invalidData);
      final uri = Uri.parse(
        stream.template
            .replaceAll(RegExp(r'%7BpageNumber%7D|\{pageNumber\}', caseSensitive: false), '$index')
            .replaceAll(RegExp(r'%7BmaxWidth%7D|\{maxWidth\}', caseSensitive: false), '$maxWidth'),
      );
      return ContentLease(_requestUri(uri), headers: await _headers(uri));
    }

    return ComicPageSource(
      document: ComicDocument([
        for (var i = 0; i < stream.count; i++) ComicPage('page${i.toString().padLeft(6, '0')}.jpg'),
      ]),
      transport: transport,
      resolve: (index) => resolve(index, 2560),
      resolveThumbnail: (index) => resolve(index, 320),
    );
  }

  @override
  Future<List<int>?> coverBytes(SourceEntry entry) async {
    var bytes = _touchEmbeddedCover(entry.id);
    if (bytes == null && entry.parentId != null) {
      await browse(parent: entry.parentId);
      bytes = _touchEmbeddedCover(entry.id);
    }
    return bytes;
  }

  @override
  Future<ContentLease?> cover(SourceEntry entry) async {
    if (!_covers.containsKey(entry.id) && entry.parentId != null) {
      await browse(parent: entry.parentId);
    }
    final uri = _covers[entry.id];
    return uri == null ? null : ContentLease(_requestUri(uri), headers: await _headers(uri));
  }

  PeriodicalIssue? _periodical(String type, String series, String date, String number) {
    final kind = type.trim().toLowerCase().split(RegExp(r'[/#:]')).last;
    if (!const {'magazine', 'periodical', 'publicationissue', 'newspaper', 'serial'}.contains(kind)) return null;
    return PeriodicalIssue.fromJson({'publication': series, 'published': date, 'number': number});
  }

  String _extension(String type, Uri acquisition) {
    final declared = switch (type.split(';').first.trim().toLowerCase()) {
      'application/epub+zip' => '.epub',
      'application/pdf' => '.pdf',
      PublicationFile.readiumLicenseMime => '.lcpl',
      'application/vnd.comicbook+zip' => '.cbz',
      'application/vnd.comicbook-rar' || 'application/x-cbr' => '.cbr',
      'application/x-cb7' => '.cb7',
      'audio/mpeg' => '.mp3',
      'audio/mp4' => '.m4b',
      _ => null,
    };
    if (declared != null) return declared;
    final path = acquisition.pathSegments.lastOrNull ?? '';
    final suffix = RegExp(r'\.([A-Za-z0-9]{1,8})$').firstMatch(path)?.group(1)?.toLowerCase();
    if (suffix == null) return '';
    final extension = '.$suffix';
    return classifySourceFile('file$extension') == SourceItemKind.unknown ? '' : extension;
  }

  @override
  Future<ContentLease> resolve(PublicationFile file) async {
    if (file.loanUntil != null) {
      if (file.loanExpired) throw const SourceException(SourceFailure.permission);
      final ref = sourceMap(jsonDecode(file.id)), raw = ref['loanManifest'];
      final endpoint = Uri.parse(source.endpoint);
      final manifest = raw is String ? _periodicalLoanUri(endpoint, raw) : null;
      if (manifest == null) throw const SourceException(SourceFailure.permission);
      final current = await _fetchLoan(manifest);
      for (final link in sourceList(current['links']).map(sourceMap)) {
        final until = _loanExpiry(link);
        if (_mime(link) != file.mimeType ||
            !_hasRel(_rels(link), _acquisitionRel) ||
            until == null ||
            until < file.loanUntil! ||
            link['href'] is! String) {
          continue;
        }
        final url = _periodicalLoanUri(manifest, link['href'] as String);
        if (url != null) return ContentLease(_requestUri(url), headers: await _headers(url));
      }
      throw const SourceException(SourceFailure.permission);
    }
    if (file.streamOnly) throw const SourceException(SourceFailure.unsupported);
    final ref = sourceMap(jsonDecode(file.id));
    // Refresh acquisition links, including expired signed URLs, at every open.
    await browse(parent: ref['catalog'] as String);
    final uri = _acquisitions[file.id];
    if (uri == null) throw const SourceException(SourceFailure.unavailable);
    return ContentLease(_requestUri(uri), headers: await _headers(uri), size: file.size);
  }

  Future<List<int>> periodicalLicense(PublicationFile file) async {
    if (!file.isReadiumLoanLicense || file.loanExpired) throw const SourceException(SourceFailure.permission);
    final target = await resolve(file);
    final raw = await transport.text(
      'GET',
      target.uri,
      headers: {...target.headers, 'Accept': PublicationFile.readiumLicenseMime},
      limit: 256 * 1024,
    );
    if (file.loanExpired) throw const SourceException(SourceFailure.permission);
    final claim = sourceMap(jsonDecode(raw));
    if (claim['id'] is! String ||
        claim['provider'] is! String ||
        claim['signature'] is! Map ||
        claim['encryption'] is! Map) {
      throw const SourceException(SourceFailure.invalidData);
    }
    return utf8.encode(raw);
  }

  @override
  void close() {
    _kavitaAuthKey = '';
    _acquisitions.clear();
    _covers.clear();
    _embeddedCovers.clear();
    _embeddedCoverCacheBytes = 0;
    _loanOffers.clear();
    _streams.clear();
    super.close();
  }
}
