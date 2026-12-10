import 'dart:async';
import 'dart:convert';

import '../services/plezy_server.dart';
import '../sources/source_database.dart';
import '../sources/source_models.dart';
import '../sources/source_transport.dart';

class OverDriveLibrary {
  const OverDriveLibrary({required this.id, required this.name, required this.integration, required this.brand});

  final String id;
  final String name;
  final bool integration;
  final String brand;

  factory OverDriveLibrary.fromJson(Object? value) {
    final data = sourceMap(value);
    final id = data['id'], name = data['name'], integration = data['integration'], brand = data['brand'];
    if (id is! String ||
        !RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$').hasMatch(id) ||
        name is! String ||
        name.trim().isEmpty ||
        name.length > 200 ||
        integration is! bool ||
        (brand != 'libby' && brand != 'sora')) {
      throw const SourceException(SourceFailure.invalidData);
    }
    return OverDriveLibrary(id: id, name: name, integration: integration, brand: brand as String);
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'integration': integration, 'brand': brand};
}

class OverDriveAuthorization {
  const OverDriveAuthorization._(this.secret, this.url, this.library, this.expires);
  final String secret;
  final Uri url;
  final OverDriveLibrary library;
  final DateTime expires;
}

class _OverDriveSession {
  const _OverDriveSession(this.library, this.access, this.refresh, this.expires);
  final OverDriveLibrary library;
  final String access, refresh;
  final DateTime expires;
}

/// The relay holds the approved library's client secret. Patron credentials are
/// entered only on OverDrive's hosted page; tokens are encrypted per profile.
class OverDriveAccount {
  OverDriveAccount({
    required this.repository,
    required this.profile,
    required String relay,
    required this.valid,
    SourceTransport? transport,
    DateTime Function()? now,
  }) : relay = normalizeUserRelayBaseUrl(relay),
       _transport = transport ?? SourceTransport(),
       _now = now ?? DateTime.now;

  static const _key = 'overdrive-account-v1';
  final SourceRepository repository;
  final String profile;
  final String relay;
  final bool Function() valid;
  final SourceTransport _transport;
  final DateTime Function() _now;
  _OverDriveSession? _session;
  OverDriveAuthorization? _authorization, _sessionAuthorization;
  Future<String>? _refreshing;
  Future<void>? _writing;
  Future<void>? _forgetting;
  bool _needsPersistence = false;
  int _revision = 0;
  bool _closed = false;

  OverDriveLibrary? get library => _session?.library;
  bool get signedIn => _session != null;

  void _check([int? revision]) {
    if (_closed || !valid() || (revision != null && revision != _revision)) {
      throw const SourceException(SourceFailure.cancelled);
    }
  }

  Uri _endpoint(String operation) => Uri.parse('$relay/auth/overdrive/$operation');

  static bool _token(Object? value) =>
      value is String && value.isNotEmpty && value.length <= 16384 && value.codeUnits.every((c) => c > 32 && c < 127);

  Future<Map<String, dynamic>> _json(String method, String operation, {Map<String, dynamic>? body}) async {
    _check();
    final text = await _transport.text(
      method,
      _endpoint(operation),
      headers: {'Accept': 'application/json', if (body != null) 'Content-Type': 'application/json'},
      body: body == null ? null : jsonEncode(body),
      limit: 64 * 1024,
    );
    _check();
    return sourceMap(jsonDecode(text));
  }

  Future<void> restore() async {
    _check();
    await _forgetting;
    _check();
    final revision = _revision;
    final saved = await repository.privatePreference(profile, _key);
    _check(revision);
    if (saved.isEmpty || saved['relay'] != relay) return;
    final expires = DateTime.tryParse(saved['expires']?.toString() ?? '');
    if (!_token(saved['accessToken']) || !_token(saved['refreshToken']) || expires == null) return;
    final OverDriveLibrary library;
    try {
      library = OverDriveLibrary.fromJson(saved['library']);
    } on SourceException catch (error) {
      if (error.reason != SourceFailure.invalidData) rethrow;
      // Invalid cached metadata must not trap the user in a restore/retry
      // loop. Offer sign-in again; leave vault failures visible and do not
      // erase encrypted credentials merely because metadata is unreadable.
      return;
    }
    _session = _OverDriveSession(library, saved['accessToken'] as String, saved['refreshToken'] as String, expires);
  }

  Future<List<OverDriveLibrary>> libraries() async {
    final result = await _json('GET', 'libraries');
    final libraries = result['libraries'];
    if (libraries is! List || libraries.length > 100) throw const SourceException(SourceFailure.invalidData);
    return libraries.map(OverDriveLibrary.fromJson).toList(growable: false);
  }

  Future<OverDriveAuthorization> begin(OverDriveLibrary library) async {
    _check();
    await _forgetting;
    _check();
    final revision = ++_revision;
    _authorization = null;
    _refreshing = null;
    final result = await _json('POST', 'start', body: {'library': library.id});
    _check(revision);
    final secret = result['session'];
    final url = result['url'] is String ? Uri.tryParse(result['url'] as String) : null;
    final returned = OverDriveLibrary.fromJson(result['library']);
    final expires = sourceInt(result['expiresIn']);
    if (secret is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(secret) ||
        url == null ||
        url.scheme != 'https' ||
        url.host != 'oauth-patron.overdrive.com' ||
        url.port != 443 ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        url.path != '/device/initiate' ||
        returned.id != library.id ||
        returned.integration != library.integration ||
        expires == null ||
        expires < 1 ||
        expires > 600) {
      throw const SourceException(SourceFailure.invalidData);
    }
    final parameters = url.queryParametersAll;
    if (parameters.values.any((values) => values.length != 1) ||
        parameters['client_id']?.single.isNotEmpty != true ||
        !RegExp(r'^[0-9]{1,12}$').hasMatch(parameters['website_id']?.single ?? '')) {
      throw const SourceException(SourceFailure.invalidData);
    }
    String? state;
    for (final name in ['redirect_url', 'abandon_url', 'error_url']) {
      final callback = Uri.tryParse(parameters[name]?.single ?? '');
      final expected = _endpoint('callback');
      if (callback == null ||
          !sameSourceOrigin(callback, expected) ||
          callback.userInfo.isNotEmpty ||
          callback.hasFragment ||
          callback.path != expected.path ||
          callback.queryParametersAll.values.any((values) => values.length != 1) ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(callback.queryParameters['state'] ?? '')) {
        throw const SourceException(SourceFailure.invalidData);
      }
      state ??= callback.queryParameters['state'];
      if (callback.queryParameters['state'] != state || state == secret) {
        throw const SourceException(SourceFailure.invalidData);
      }
    }
    return _authorization = OverDriveAuthorization._(secret, url, returned, _now().add(Duration(seconds: expires)));
  }

  Future<void> finish(OverDriveAuthorization authorization) async {
    _check();
    if (!identical(_authorization, authorization)) throw const SourceException(SourceFailure.cancelled);
    final revision = _revision;
    try {
      while (_now().isBefore(authorization.expires)) {
        _check(revision);
        final response = await _transport.send(
          'GET',
          _endpoint('result'),
          headers: {'Authorization': 'Bearer ${authorization.secret}'},
        );
        if (response.statusCode == 204) {
          await response.stream.listen(null).cancel();
          _check(revision);
          // Normal relay polls wait up to 25 seconds. Bound request churn if an
          // unhealthy relay returns empty responses immediately.
          await Future<void>.delayed(const Duration(milliseconds: 250));
          continue;
        }
        if (response.statusCode != 200) {
          await response.stream.listen(null).cancel();
          SourceTransport.check(response.statusCode);
          throw const SourceException(SourceFailure.authentication);
        }
        final bytes = <int>[];
        await for (final chunk in response.stream) {
          if (bytes.length + chunk.length > 64 * 1024) throw const SourceException(SourceFailure.invalidData);
          bytes.addAll(chunk);
        }
        final result = sourceMap(jsonDecode(utf8.decode(bytes)));
        _check(revision);
        if (result['error'] != null) throw const SourceException(SourceFailure.authentication);
        await _accept(result, authorization.library, revision, authorization: authorization);
        return;
      }
      throw const SourceException(SourceFailure.authentication);
    } finally {
      if (identical(_authorization, authorization)) _authorization = null;
      if (identical(_sessionAuthorization, authorization)) _sessionAuthorization = null;
    }
  }

  Future<void> cancel(OverDriveAuthorization authorization) async {
    if (!identical(_authorization, authorization)) return;
    _revision++;
    _authorization = null;
    Future<void>? forgetting;
    if (identical(_sessionAuthorization, authorization)) {
      _session = null;
      _sessionAuthorization = null;
      _needsPersistence = false;
      forgetting = _forgetSavedSession();
    }
    final cancelling = () async {
      if (_closed) return;
      final response = await _transport.send(
        'POST',
        _endpoint('cancel'),
        headers: {'Authorization': 'Bearer ${authorization.secret}'},
      );
      await response.stream.listen(null).cancel();
    }();
    await Future.wait<void>([cancelling, ?forgetting]);
  }

  Future<void> _accept(
    Map<String, dynamic> result,
    OverDriveLibrary expected,
    int revision, {
    OverDriveAuthorization? authorization,
  }) async {
    final returned = OverDriveLibrary.fromJson(result['library']);
    final expires = sourceInt(result['expiresIn']);
    if (!_token(result['accessToken']) ||
        !_token(result['refreshToken']) ||
        expires == null ||
        expires < 1 ||
        expires > 86400 ||
        returned.id != expected.id ||
        returned.integration != expected.integration) {
      throw const SourceException(SourceFailure.invalidData);
    }
    _check(revision);
    final session = _OverDriveSession(
      returned,
      result['accessToken'] as String,
      result['refreshToken'] as String,
      _now().add(Duration(seconds: expires)),
    );
    // A refresh rotates its credential. Retain the valid replacement in memory
    // if secure storage is temporarily locked; never overwrite it with stale data.
    _session = session;
    _sessionAuthorization = authorization;
    _needsPersistence = true;
    await _persist(session, revision);
  }

  Future<void> _persist(_OverDriveSession session, int revision) async {
    final previous = _writing;
    final write = () async {
      if (previous != null) {
        try {
          await previous;
        } on Object {
          /* retry with the current token */
        }
      }
      _check(revision);
      final sealed = await repository.protect(
        jsonEncode({
          'relay': relay,
          'library': session.library.toJson(),
          'accessToken': session.access,
          'refreshToken': session.refresh,
          'expires': session.expires.toUtc().toIso8601String(),
        }),
      );
      _check(revision);
      // Vault protection can wait for platform storage. Check ownership after
      // that wait, then roll back a database write invalidated before commit.
      await repository.database.transaction(() async {
        _check(revision);
        await repository.savePreference(profile, _key, {'sealed': sealed});
        _check(revision);
      });
      _check(revision);
      if (identical(_session, session)) _needsPersistence = false;
    }();
    _writing = write;
    try {
      await write;
    } finally {
      if (identical(_writing, write)) _writing = null;
    }
  }

  Future<String> token(bool force) async {
    _check();
    final session = _session;
    if (session == null) throw const SourceException(SourceFailure.authentication);
    if (_needsPersistence) await _persist(session, _revision);
    if (!force && session.expires.isAfter(_now().add(const Duration(seconds: 30)))) return session.access;
    if (_refreshing case final pending?) return pending;
    final revision = _revision;
    final future = _refresh(session, revision);
    _refreshing = future;
    try {
      return await future;
    } finally {
      if (identical(_refreshing, future)) _refreshing = null;
    }
  }

  Future<String> _refresh(_OverDriveSession session, int revision) async {
    try {
      final result = await _json(
        'POST',
        'refresh',
        body: {'library': session.library.id, 'refreshToken': session.refresh},
      );
      _check(revision);
      await _accept(result, session.library, revision);
      return _session!.access;
    } on SourceException catch (error) {
      if (error.reason == SourceFailure.authentication && revision == _revision) await signOut();
      rethrow;
    }
  }

  Future<void> signOut() async {
    _check();
    _revision++;
    _session = null;
    _authorization = null;
    _sessionAuthorization = null;
    _refreshing = null;
    _needsPersistence = false;
    await _forgetSavedSession();
  }

  Future<void> _forgetSavedSession() async {
    final previous = _forgetting;
    final pending = _writing;
    final forgetting = () async {
      if (previous != null) {
        try {
          await previous;
        } on Object {
          /* retry removal after an earlier storage failure */
        }
      }
      if (pending != null) {
        try {
          await pending;
        } on Object {
          /* removal must follow any late credential write */
        }
      }
      await repository.forgetPreference(profile, _key);
    }();
    _forgetting = forgetting;
    try {
      await forgetting;
    } finally {
      if (identical(_forgetting, forgetting)) _forgetting = null;
    }
  }

  void close() {
    _closed = true;
    _revision++;
    _session = null;
    _authorization = null;
    _sessionAuthorization = null;
    _transport.close();
  }
}
