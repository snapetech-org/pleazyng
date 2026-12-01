import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../credential_key_store.dart';

typedef LifetimeStoreProof = ({String receipt, String? aux});

enum LifetimeGiftResult { pending, revoked, fulfilled }

enum LifetimeAccountError { invalid, conflict, unavailable, noPurchase, signedOut }

class LifetimeAccountFailure implements Exception {
  const LifetimeAccountFailure(this.reason);

  final LifetimeAccountError reason;
}

/// One optional Pleazyng identity, independent of media-server and storefront
/// accounts. Access checked by the server is available offline for three days.
class LifetimeAccountClient extends ChangeNotifier {
  LifetimeAccountClient({
    required this.store,
    @visibleForTesting http.Client? client,
    @visibleForTesting Future<String?> Function(String)? read,
    @visibleForTesting Future<void> Function(String, String)? write,
    @visibleForTesting DateTime Function()? now,
  }) : _client = client ?? http.Client(),
       _read = read ?? CredentialKeyStore.read,
       _write = write ?? CredentialKeyStore.write,
       _now = now ?? DateTime.now;

  // Windows and tvOS use native credential channels with restricted key names.
  static final _cacheKey = Platform.isWindows || const bool.fromEnvironment('TVOS_BUILD')
      ? 'pleazyng-lifetime-account-v1'
      : 'pleazyng.lifetime.account.v1';
  static const _offlineGrace = Duration(days: 3);
  static final _handlePattern = RegExp(r'^[a-z0-9][a-z0-9._-]{3,39}$');
  static final _tokenPattern = RegExp(r'^[0-9a-f]{64}$');
  static final _accountIdPattern = RegExp(r'^[0-9a-f-]{36}$');

  final String store;
  final http.Client _client;
  final Future<String?> Function(String) _read;
  final Future<void> Function(String, String) _write;
  final DateTime Function() _now;
  final _serial = _LifetimeAccountQueue();
  _LifetimeSession? _session;
  Timer? _expiryTimer;
  bool _available = false;
  bool _canImport = false;
  bool _nativeGift = false;
  bool _recoverNativeGift = false;
  bool _disposed = false;
  bool _loaded = false;
  DateTime? _lastRefresh;

  bool get available => _available || signedIn;
  bool get canImport => _canImport;
  bool get nativeGift => _nativeGift;
  bool get recoverNativeGift => _recoverNativeGift;
  bool get signedIn => _session != null;
  String? get handle => _session?.handle;
  String? get accountId => _session?.accountId;
  bool get owned => _session?.ownedUntil?.isAfter(_now()) ?? false;

  Future<void> refresh({bool force = false}) => _serial.run(() async {
    if (_disposed) return;
    if (!_loaded) {
      final saved = await _read(_cacheKey);
      _loaded = true;
      if (saved != null && saved.isNotEmpty) {
        try {
          _setSession(_LifetimeSession.parse(jsonDecode(saved)));
        } on FormatException {
          // A corrupt cache never grants access. Explicit login can replace it.
        }
      }
    }
    final last = _lastRefresh;
    if (!force && last != null && _now().difference(last) < const Duration(minutes: 2)) return;
    _lastRefresh = _now();
    final capabilities = await _request('capabilities', get: true);
    _available = capabilities['available'] == true;
    _canImport = _available && capabilities['import'] == true;
    _nativeGift = _available && capabilities['nativeGift'] == true;
    _recoverNativeGift = _available && capabilities['recoverNativeGift'] == true;
    _notify();
    if (_available) {
      await _updateEntitlement();
    } else if (_session?.ownedUntil != null) {
      await _save(_session!.withOwnership(null));
    }
  });

  Future<void> signIn(String handle, String password, {required bool create}) => _serial.run(() async {
    final normalized = handle.trim().toLowerCase();
    final length = utf8.encode(password).length;
    if (!_handlePattern.hasMatch(normalized) || length < 14 || length > 256) {
      throw const LifetimeAccountFailure(LifetimeAccountError.invalid);
    }
    final json = await _request(create ? 'register' : 'login', body: {'handle': normalized, 'password': password});
    final session = _LifetimeSession.parse(json);
    await _save(session);
    _available = true;
    _loaded = true;
    _notify();
    await _updateEntitlement();
  });

  Future<void> signOut({bool delete = false}) => _serial.run(() async {
    final session = _session;
    if (session == null) return;
    try {
      await _request(delete ? 'delete' : 'logout', token: session.token);
    } on LifetimeAccountFailure catch (error) {
      if (delete && error.reason != LifetimeAccountError.signedOut) rethrow;
      // The local session can be removed during an outage.
    }
    await _save(null);
  });

  Future<void> claim(String accountId, List<LifetimeStoreProof> proofs) => _serial.run(() async {
    final session = _session;
    if (session == null || session.accountId != accountId) {
      throw const LifetimeAccountFailure(LifetimeAccountError.signedOut);
    }
    if (!_canImport) throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
    for (final proof in proofs) {
      try {
        await _request(
          'claim',
          token: session.token,
          body: {'store': store, 'receipt': proof.receipt, 'aux': ?proof.aux},
        );
      } on LifetimeAccountFailure catch (error) {
        if (error.reason == LifetimeAccountError.noPurchase) continue;
        rethrow;
      }
      await _updateEntitlement();
      return;
    }
    throw const LifetimeAccountFailure(LifetimeAccountError.noPurchase);
  });

  Future<({String order, String buyer, Uri? checkout})> reserveGift(
    String accountId,
    String email,
    String confirm, {
    String? country,
    String? password,
    String? presentation,
  }) => _serial.run(() async {
    final session = _session;
    if (session == null || session.accountId != accountId) {
      throw const LifetimeAccountFailure(LifetimeAccountError.signedOut);
    }
    final result = await _request(
      'gift-order',
      token: session.token,
      body: {
        'email': email,
        'confirm': confirm,
        if (country != null) 'country': country,
        if (password != null) 'password': password,
        if (presentation != null) 'presentation': presentation,
      },
    );
    final order = result['order'];
    final buyer = result['buyer'];
    if (order is! String || !_accountIdPattern.hasMatch(order) || buyer is! String || !_tokenPattern.hasMatch(buyer)) {
      throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
    }
    final rawCheckout = result['checkout'];
    final checkout = rawCheckout is String ? Uri.tryParse(rawCheckout) : null;
    return (order: order, buyer: buyer, checkout: checkout);
  });

  Future<({String order, LifetimeGiftResult status})?> giftStatus() => _serial.run(() async {
    final session = _session;
    if (session == null) return null;
    final result = await _request('gift-status', token: session.token);
    final order = result['order'];
    if (order is! String || !_accountIdPattern.hasMatch(order)) return null;
    final status = switch (result['status']) {
      'pending' => LifetimeGiftResult.pending,
      'revoked' => LifetimeGiftResult.revoked,
      'fulfilled' => LifetimeGiftResult.fulfilled,
      _ => null,
    };
    return status == null ? null : (order: order, status: status);
  });

  Future<void> cancelGift(String accountId, String order) => _serial.run(() async {
    final session = _session;
    if (session == null || session.accountId != accountId) return;
    await _request('gift-cancel', token: session.token, body: {'order': order});
  });

  Future<LifetimeGiftResult> fulfillGift(String accountId, String receipt) => _serial.run(() async {
    final session = _session;
    if (session == null || session.accountId != accountId) {
      throw const LifetimeAccountFailure(LifetimeAccountError.signedOut);
    }
    final result = await _request('gift-purchase', token: session.token, body: {'receipt': receipt});
    if (result['pending'] == true) return LifetimeGiftResult.pending;
    if (result['revoked'] == true) return LifetimeGiftResult.revoked;
    return LifetimeGiftResult.fulfilled;
  });

  Future<String> microsoftTicket(String accountId) => _serial.run(() async {
    final session = _session;
    if (session == null || session.accountId != accountId) {
      throw const LifetimeAccountFailure(LifetimeAccountError.signedOut);
    }
    if (store != 'microsoft' || !_canImport) {
      throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
    }
    final data = await _request('microsoft-ticket', token: session.token);
    final ticket = data['ticket'];
    if (ticket is! String || ticket.isEmpty || ticket.length > 12000 || data['publisherUserId'] != accountId) {
      throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
    }
    return ticket;
  });

  Future<void> _updateEntitlement() async {
    final session = _session;
    if (session == null) return;
    try {
      final state = await _request('state', get: true, token: session.token);
      final owned = state['owned'];
      if (owned is! bool) throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
      await _save(session.withOwnership(owned ? _now().add(_offlineGrace) : null));
    } on LifetimeAccountFailure catch (error) {
      if (error.reason != LifetimeAccountError.signedOut) rethrow;
      await _save(null);
    }
  }

  Future<void> _save(_LifetimeSession? session) async {
    // Revocations and sign-out must remove access even if the keychain fails.
    if (session?.ownedUntil == null) _setSession(session);
    await _write(_cacheKey, session == null ? 'null' : jsonEncode(session.toJson()));
    if (session?.ownedUntil != null) _setSession(session);
  }

  void _setSession(_LifetimeSession? session) {
    if (_disposed) return;
    _session = session;
    _expiryTimer?.cancel();
    final remaining = session?.ownedUntil?.difference(_now());
    if (remaining != null && remaining > Duration.zero) _expiryTimer = Timer(remaining, _notify);
    _notify();
  }

  Future<Map<String, dynamic>> _request(
    String operation, {
    bool get = false,
    String? token,
    Map<String, dynamic>? body,
  }) async {
    if (_disposed) throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
    try {
      final request = http.Request(
        get ? 'GET' : 'POST',
        Uri.https('billing.pleazyng.app', '/account/v1/$operation', {'store': store}),
      )..followRedirects = false;
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
      if (!get) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body ?? const <String, dynamic>{});
      }
      final response = await _client.send(request).then(http.Response.fromStream).timeout(const Duration(seconds: 12));
      switch (response.statusCode) {
        case 200:
          final json = jsonDecode(response.body);
          if (json is Map<String, dynamic>) return json;
        case 204:
          return const {};
        case 400:
          throw const LifetimeAccountFailure(LifetimeAccountError.invalid);
        case 401:
          throw LifetimeAccountFailure(token == null ? LifetimeAccountError.invalid : LifetimeAccountError.signedOut);
        case 409:
          throw const LifetimeAccountFailure(LifetimeAccountError.conflict);
        case 422:
          throw const LifetimeAccountFailure(LifetimeAccountError.noPurchase);
      }
    } on LifetimeAccountFailure {
      rethrow;
    } on Exception {
      throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
    }
    throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _expiryTimer?.cancel();
    _client.close();
    super.dispose();
  }
}

class _LifetimeSession {
  const _LifetimeSession(this.handle, this.accountId, this.token, this.ownedUntil);

  final String handle;
  final String accountId;
  final String token;
  final DateTime? ownedUntil;

  factory _LifetimeSession.parse(Object? decoded) {
    if (decoded case {'handle': final String handle, 'accountId': final String id, 'token': final String token}
        when LifetimeAccountClient._handlePattern.hasMatch(handle) &&
            LifetimeAccountClient._accountIdPattern.hasMatch(id) &&
            LifetimeAccountClient._tokenPattern.hasMatch(token)) {
      final timestamp = decoded['ownedUntil'];
      return _LifetimeSession(handle, id, token, timestamp is String ? DateTime.tryParse(timestamp) : null);
    }
    throw const FormatException('Invalid lifetime account session');
  }

  _LifetimeSession withOwnership(DateTime? expires) => _LifetimeSession(handle, accountId, token, expires);

  Map<String, dynamic> toJson() => {
    'handle': handle,
    'accountId': accountId,
    'token': token,
    'ownedUntil': ownedUntil?.toUtc().toIso8601String(),
  };
}

class _LifetimeAccountQueue {
  Future<void> _pending = Future.value();

  Future<T> run<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }
}
