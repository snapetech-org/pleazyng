import 'dart:convert';

import 'package:http/http.dart' as http;

import '../sources/source_models.dart';
import '../sources/source_transport.dart';

class OverDriveLoan {
  const OverDriveLoan._(this.reserveId, this.title, this.expires, this.fulfillment, this.returnable, {this.metadata});

  final String reserveId;
  final String? title;
  final DateTime expires;
  final Uri? fulfillment;
  final bool returnable;
  final OverDriveTitle? metadata;
}

class OverDriveTitle {
  const OverDriveTitle({
    required this.id,
    required this.title,
    this.author = '',
    this.cover,
    this.formats = const [],
    this.sample,
  });
  final String id, title, author;
  final Uri? cover, sample;
  final List<String> formats;
}

class OverDriveCatalogPage {
  const OverDriveCatalogPage(this.titles, this.offset, this.total);
  final List<OverDriveTitle> titles;
  final int offset, total;
  bool get more => offset + 25 < total;
}

class OverDriveHold {
  const OverDriveHold({
    required this.id,
    required this.ready,
    required this.removable,
    this.position,
    this.waitDays,
    this.metadata,
  });
  final String id;
  final bool ready, removable;
  final int? position, waitDays;
  final OverDriveTitle? metadata;
}

/// Circulation and discovery use only the provider's fixed API origins.
/// The authenticated constructor refreshes expiring patron tokens through the
/// configured confidential-client relay, without exposing partner credentials.
class OverDriveCirculation {
  OverDriveCirculation(String accessToken, {bool integration = false, SourceTransport? transport})
    : _token = _validatedToken(accessToken),
      _resolveToken = null,
      _transport = transport ?? SourceTransport(),
      _host = integration ? 'integration-patron.api.overdrive.com' : 'patron.api.overdrive.com',
      _discoveryHost = integration ? 'integration.api.overdrive.com' : 'api.overdrive.com';

  OverDriveCirculation.authenticated(
    Future<String> Function(bool force) resolveToken, {
    bool integration = false,
    SourceTransport? transport,
  }) : _token = null,
       _resolveToken = resolveToken,
       _transport = transport ?? SourceTransport(),
       _host = integration ? 'integration-patron.api.overdrive.com' : 'patron.api.overdrive.com',
       _discoveryHost = integration ? 'integration.api.overdrive.com' : 'api.overdrive.com';

  final String? _token;
  final Future<String> Function(bool)? _resolveToken;
  final SourceTransport _transport;
  final String _host;
  final String _discoveryHost;
  final Map<String, OverDriveTitle> _metadata = {};
  static const _path = '/v1/patrons/me/checkouts';
  static final _id = RegExp(r'^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$');

  static bool isReserveId(String value) => value.length == 36 && _id.hasMatch(value);

  static String _validatedToken(String token) {
    if (token.isEmpty || token.length > 16384 || token.codeUnits.any((code) => code <= 32 || code >= 127)) {
      throw const SourceException(SourceFailure.authentication);
    }
    return token;
  }

  Uri _endpoint([String suffix = '']) => Uri.https(_host, '$_path$suffix');

  Future<http.StreamedResponse> _send(String method, Uri url, {Object? body}) async {
    if (url.scheme != 'https' ||
        url.port != 443 ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        (url.host != _host && url.host != _discoveryHost)) {
      throw const SourceException(SourceFailure.permission);
    }
    var token = _validatedToken(_resolveToken == null ? _token! : await _resolveToken(false));
    for (var attempt = 0; ; attempt++) {
      final response = await _transport.send(
        method,
        url,
        body: body,
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
          'User-Agent': 'Pleazyng',
          if (body != null) 'Content-Type': 'application/json; charset=utf-8',
        },
      );
      if (response.statusCode != 401 || attempt > 0 || _resolveToken == null) return response;
      await response.stream.listen(null).cancel();
      token = _validatedToken(await _resolveToken(true));
    }
  }

  Future<Map<String, dynamic>> _json(Uri url) async {
    final response = await _send('GET', url);
    if (response.statusCode != 200) {
      await response.stream.listen(null).cancel();
      SourceTransport.check(response.statusCode);
      throw const SourceException(SourceFailure.invalidData);
    }
    final bytes = <int>[];
    await for (final chunk in response.stream) {
      if (bytes.length + chunk.length > 2 * 1024 * 1024) throw const SourceException(SourceFailure.invalidData);
      bytes.addAll(chunk);
    }
    return sourceMap(jsonDecode(utf8.decode(bytes)));
  }

  Future<String> _collection() async {
    // Patron collection tokens include Advantage access and can change. Obtain
    // a fresh value rather than persisting or guessing a library collection.
    final patron = await _json(Uri.https(_host, '/v1/patrons/me'));
    final collection = patron['collectionToken'];
    if (collection is! String ||
        collection.isEmpty ||
        collection.length > 4096 ||
        collection.codeUnits.any((c) => c <= 32 || c >= 127)) {
      throw const SourceException(SourceFailure.invalidData);
    }
    return collection;
  }

  Uri _product(String collection, {String version = 'v1', String? id, String? suffix, Map<String, String>? query}) =>
      Uri(
        scheme: 'https',
        host: _discoveryHost,
        pathSegments: [version, 'collections', collection, 'products', ?id, ?suffix],
        queryParameters: query,
      );

  Future<OverDriveCatalogPage> search(
    String query, {
    int offset = 0,
    String sort = 'relevancy:desc',
    String? format,
    bool availableOnly = false,
  }) async {
    if (offset < 0 ||
        offset > 100000 ||
        query.length > 500 ||
        !const ['relevancy:desc', 'title:asc', 'popularity:desc', 'dateAdded:desc'].contains(sort) ||
        (format != null && !const ['ebook-overdrive', 'audiobook-overdrive', 'magazine-overdrive'].contains(format))) {
      throw const SourceException(SourceFailure.invalidData);
    }
    final collection = await _collection();
    final data = await _json(
      _product(
        collection,
        query: {
          'q': query.trim(),
          'offset': '$offset',
          'limit': '25',
          'sort': sort,
          'formats': ?format,
          if (availableOnly) 'availability': 'true',
        },
      ),
    );
    if (data['products'] is! List) throw const SourceException(SourceFailure.invalidData);
    final titles = sourceList(data['products']).take(25).map((raw) => _title(sourceMap(raw))).nonNulls.toList();
    for (final title in titles) {
      _remember(title);
    }
    return OverDriveCatalogPage(titles, offset, sourceInt(data['totalItems']) ?? offset + titles.length);
  }

  Future<bool> available(String id) async {
    if (!isReserveId(id)) throw const SourceException(SourceFailure.invalidData);
    final result = await _json(_product(await _collection(), version: 'v2', id: id, suffix: 'availability'));
    if (result['available'] is! bool) throw const SourceException(SourceFailure.invalidData);
    return result['available'] as bool;
  }

  Future<OverDriveTitle?> details(String id) async {
    if (!isReserveId(id)) throw const SourceException(SourceFailure.invalidData);
    final title = _title(
      await _json(_product(await _collection(), id: id, suffix: 'metadata')),
      expected: id,
    );
    if (title != null) _remember(title);
    return title;
  }

  Uri? _publicMedia(Object? value) {
    final uri = value is String ? Uri.tryParse(value) : null;
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        !(uri.host.endsWith('.od-cdn.com') || uri.host.endsWith('.overdrive.com'))) {
      return null;
    }
    return uri;
  }

  OverDriveTitle? _title(Map<String, dynamic> value, {String? expected}) {
    final id = value['id'] ?? value['reserveId'] ?? expected, title = value['title'];
    if (id is! String ||
        !isReserveId(id) ||
        (expected != null && id.toLowerCase() != expected.toLowerCase()) ||
        title is! String ||
        title.trim().isEmpty) {
      return null;
    }
    final creator = sourceMap(value['primaryCreator'])['name'];
    final authors = sourceList(
      value['creators'],
    ).map(sourceMap).where((c) => c['role'] == 'Author').map((c) => c['name']).whereType<String>();
    final images = sourceMap(value['images']);
    final cover = _publicMedia(sourceMap(images['cover150Wide'])['href'] ?? sourceMap(images['thumbnail'])['href']);
    Uri? sample;
    for (final format in sourceList(value['formats']).map(sourceMap)) {
      for (final entry in sourceList(format['samples']).map(sourceMap)) {
        sample ??= _publicMedia(entry['url'] ?? entry['href']);
      }
    }
    return OverDriveTitle(
      id: id,
      title: title,
      author: creator is String ? creator : authors.join(', '),
      cover: cover,
      formats: sourceList(
        value['formats'],
      ).map(sourceMap).map((f) => f['name'] ?? f['id']).whereType<String>().take(12).toList(),
      sample: sample,
    );
  }

  void _remember(OverDriveTitle title) {
    _metadata.remove(title.id.toLowerCase());
    _metadata[title.id.toLowerCase()] = title;
    while (_metadata.length > 200) {
      _metadata.remove(_metadata.keys.first);
    }
  }

  Future<OverDriveTitle?> _loanMetadata(Map<String, dynamic> value, String id) async {
    final cached = _metadata[id.toLowerCase()];
    if (cached != null) return cached;
    final address = sourceMap(sourceMap(value['links'])['metadata'])['href'];
    final url = address is String ? Uri.tryParse(address) : null;
    final parts = url?.pathSegments ?? const <String>[];
    if (url == null ||
        url.host != _discoveryHost ||
        url.hasQuery ||
        parts.length != 6 ||
        parts[0] != 'v1' ||
        parts[1] != 'collections' ||
        parts[3] != 'products' ||
        parts[4].toLowerCase() != id.toLowerCase() ||
        parts[5] != 'metadata') {
      return null;
    }
    try {
      final title = _title(await _json(url), expected: id);
      if (title != null) _remember(title);
      return title;
    } on SourceException catch (error) {
      // A temporarily missing cover or title must not hide a valid loan's
      // return/fulfillment controls. Authentication and cancellation still stop.
      if (error.reason == SourceFailure.authentication || error.reason == SourceFailure.cancelled) rethrow;
      return null;
    }
  }

  Future<List<T>> _boundedMap<T>(List<dynamic> values, Future<T> Function(Object?) transform) async {
    final result = <T>[];
    for (var start = 0; start < values.length; start += 4) {
      result.addAll(await Future.wait(values.skip(start).take(4).map(transform)));
    }
    return result;
  }

  Future<List<OverDriveLoan>> checkouts({bool metadata = false}) async {
    final data = await _json(_endpoint());
    final items = data['checkouts'];
    if (items is! List) throw const SourceException(SourceFailure.invalidData);
    // Bound both metadata requests and retained catalogue objects.
    final result = await _boundedMap<OverDriveLoan?>(items.take(200).toList(), (raw) async {
      final data = sourceMap(raw);
      final loan = _loan(data);
      if (loan == null) return null;
      final title = metadata ? await _loanMetadata(data, loan.reserveId) : null;
      return OverDriveLoan._(
        loan.reserveId,
        title?.title ?? loan.title,
        loan.expires,
        loan.fulfillment,
        loan.returnable,
        metadata: title,
      );
    });
    return result.nonNulls.toList();
  }

  OverDriveLoan? _loan(Map<String, dynamic> data) {
    final id = data['reserveId'];
    final expiry = DateTime.tryParse(data['expires']?.toString() ?? '');
    if (id is! String || !isReserveId(id) || expiry == null) return null;
    final links = sourceMap(data['links']);
    final address = sourceMap(links['downloadRedirect'])['href'];
    final uri = address is String ? Uri.tryParse(address) : null;
    final fulfillment =
        uri != null &&
            sameSourceOrigin(uri, _endpoint()) &&
            uri.userInfo.isEmpty &&
            !uri.hasQuery &&
            !uri.hasFragment &&
            uri.path.toLowerCase() == '$_path/${id.toLowerCase()}/formats/downloadredirect'
        ? uri
        : null;
    final title = data['title'];
    final earlyReturn = sourceMap(sourceMap(data['actions'])['earlyReturn']);
    return OverDriveLoan._(
      id,
      title is String && title.trim().isNotEmpty ? title : null,
      expiry,
      fulfillment,
      earlyReturn['method']?.toString().toLowerCase() == 'delete',
    );
  }

  Future<void> borrow(String reserveId) async {
    if (!isReserveId(reserveId)) throw const SourceException(SourceFailure.invalidData);
    final response = await _send(
      'POST',
      _endpoint(),
      body: jsonEncode({
        'fields': [
          {'name': 'id', 'value': reserveId},
        ],
      }),
    );
    await response.stream.listen(null).cancel();
    SourceTransport.check(response.statusCode);
  }

  Future<void> returnLoan(OverDriveLoan loan) async {
    if (!loan.returnable) throw const SourceException(SourceFailure.permission);
    final response = await _send('DELETE', _endpoint('/${loan.reserveId}'));
    await response.stream.listen(null).cancel();
    SourceTransport.check(response.statusCode);
  }

  Future<Uri> fulfill(OverDriveLoan loan) async {
    final url = loan.fulfillment;
    if (url == null || !sameSourceOrigin(url, _endpoint()) || !loan.expires.isAfter(DateTime.now())) {
      throw const SourceException(SourceFailure.permission);
    }
    final response = await _send('GET', url);
    await response.stream.listen(null).cancel();
    if (response.statusCode != 302) {
      SourceTransport.check(response.statusCode);
      throw const SourceException(SourceFailure.invalidData);
    }
    final target = Uri.tryParse(response.headers['location'] ?? '');
    if (target == null ||
        target.scheme != 'https' ||
        target.port != 443 ||
        target.userInfo.isNotEmpty ||
        !target.host.endsWith('.overdrive.com') ||
        target.hasFragment ||
        target.path.toLowerCase() != '/fulfillment/${loan.reserveId.toLowerCase()}' ||
        target.queryParameters['code']?.isNotEmpty != true) {
      throw const SourceException(SourceFailure.permission);
    }
    return target;
  }

  Future<List<OverDriveHold>> holds() async {
    final data = await _json(Uri.https(_host, '/v1/patrons/me/holds'));
    if (data['holds'] is! List) throw const SourceException(SourceFailure.invalidData);
    final result = await _boundedMap<OverDriveHold?>(sourceList(data['holds']).take(200).toList(), (raw) async {
      final value = sourceMap(raw), id = sourceMap(raw)['reserveId'];
      if (id is! String || !isReserveId(id)) return null;
      final actions = sourceMap(value['actions']);
      return OverDriveHold(
        id: id,
        ready: sourceMap(actions['checkout'])['method']?.toString().toLowerCase() == 'post',
        removable: sourceMap(actions['removeHold'])['method']?.toString().toLowerCase() == 'delete',
        position: sourceInt(value['holdListPosition']),
        waitDays: sourceInt(value['estimatedWaitDays']),
        metadata: await _loanMetadata(value, id),
      );
    });
    return result.nonNulls.toList();
  }

  Future<void> placeHold(String id, {String? email}) async {
    if (!isReserveId(id) ||
        (email != null && (email.length > 254 || !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)))) {
      throw const SourceException(SourceFailure.invalidData);
    }
    final response = await _send(
      'POST',
      Uri.https(_host, '/v1/patrons/me/holds'),
      body: jsonEncode({
        'fields': [
          {'name': 'id', 'value': id},
          if (email != null) {'name': 'emailAddress', 'value': email} else {'name': 'ignoreHoldEmail', 'value': 'true'},
        ],
      }),
    );
    await response.stream.listen(null).cancel();
    SourceTransport.check(response.statusCode);
  }

  Future<void> removeHold(OverDriveHold hold) async {
    if (!hold.removable) throw const SourceException(SourceFailure.permission);
    final response = await _send('DELETE', Uri.https(_host, '/v1/patrons/me/holds/${hold.id}'));
    await response.stream.listen(null).cancel();
    SourceTransport.check(response.statusCode);
  }

  void close() => _transport.close();
}
