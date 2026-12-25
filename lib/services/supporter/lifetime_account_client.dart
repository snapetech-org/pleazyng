import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../billing_environment.dart';
import '../credential_key_store.dart';
import '../../utils/abortable_http_request.dart';

typedef LifetimeStoreProof = ({String receipt, String? aux});

enum LifetimeGiftResult { pending, revoked, fulfilled }

enum LifetimeAccountError { invalid, conflict, unavailable, noPurchase, signedOut }

class LifetimeAccountFailure implements Exception {
  const LifetimeAccountFailure(this.reason);

  final LifetimeAccountError reason;
}

/// One optional Pleazyng identity, independent of media-server and storefront
/// accounts. Signed lifetime grants remain usable during service outages.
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

  // Keep LOCALTEST credentials isolated on every platform. Windows and tvOS
  // use native credential channels that accept lowercase letters, digits, and
  // hyphens only, so the sandbox key follows that restricted format too.
  static final _cacheKey = cacheKeyForTesting(
    sandbox: billingSandbox,
    nativeCredentialStore: Platform.isWindows || const bool.fromEnvironment('TVOS_BUILD'),
  );

  @visibleForTesting
  static String cacheKeyForTesting({required bool sandbox, required bool nativeCredentialStore}) {
    if (sandbox) return 'pleazyng-lifetime-account-sandbox-v1';
    return nativeCredentialStore ? 'pleazyng-lifetime-account-v1' : 'pleazyng.lifetime.account.v1';
  }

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
  bool _nativeTips = false;
  bool _giftPairing = false;
  bool _recoverNativeGift = false;
  bool _accountSecurity = false;
  bool _durableOffline = false;
  bool _disposed = false;
  bool _loaded = false;
  DateTime? _lastRefresh;

  bool get available => _available || signedIn;
  bool get canImport => _canImport;
  bool get nativeGift => _nativeGift;
  bool get nativeTips => _nativeTips;
  bool get giftPairing => signedIn && _giftPairing;
  bool get recoverNativeGift => _recoverNativeGift;
  bool get accountSecurity => _accountSecurity;
  bool get signedIn => _session != null;
  String? get handle => _session?.handle;
  String? get accountId => _session?.accountId;
  bool get owned => _session?.grantsAccess(_now()) ?? false;
  bool get accessConfirmed => _session?.offlineGrant != null || owned || _session?.checkedOwned == false;

  Future<void> refresh({bool force = false}) => _serial.run(() async {
    if (_disposed) return;
    if (!_loaded) {
      final saved = await _read(_cacheKey);
      _loaded = true;
      if (saved != null && saved.isNotEmpty) {
        try {
          _setSession(await _LifetimeSession.fromCache(jsonDecode(saved), store));
        } on FormatException {
          // A corrupt cache never grants access. Explicit login can replace it.
        }
      }
    }
    final last = _lastRefresh;
    if (!force && last != null && _now().difference(last) < const Duration(minutes: 2)) return;
    _lastRefresh = _now();
    late final Map<String, dynamic> capabilities;
    try {
      capabilities = await _request('capabilities', get: true);
    } on Exception {
      // A capability outage or a disabled tip-only store must stop new tips.
      if (_nativeTips) {
        _nativeTips = false;
        _notify();
      }
      rethrow;
    }
    _available = capabilities['available'] == true;
    _canImport = _available && capabilities['import'] == true;
    _giftPairing = _available && capabilities['giftPairing'] == true;
    _nativeGift = _available && capabilities['nativeGift'] == true;
    _nativeTips = capabilities['nativeTips'] == true;
    _recoverNativeGift = _available && capabilities['recoverNativeGift'] == true;
    _accountSecurity = _available && capabilities['accountSecurity'] == true;
    _durableOffline = _durableOffline || capabilities['durableOffline'] == true;
    _notify();
    if (_available) {
      await _updateEntitlement();
    }
  });

  Future<String?> signIn(String handle, String password, {required bool create}) => _serial.run(() async {
    final normalized = handle.trim().toLowerCase();
    if (!_handlePattern.hasMatch(normalized) || !_validPassword(password)) {
      throw const LifetimeAccountFailure(LifetimeAccountError.invalid);
    }
    final json = await _request(create ? 'register' : 'login', body: {'handle': normalized, 'password': password});
    return _acceptAuthentication(json);
  });

  Future<String> recover(String handle, String recoveryCode, String password) => _serial.run(() async {
    final normalized = handle.trim().toLowerCase();
    final code = recoveryCode.trim().toLowerCase();
    if (!_handlePattern.hasMatch(normalized) || !_validPassword(password) || !_recoveryCodePattern.hasMatch(code)) {
      throw const LifetimeAccountFailure(LifetimeAccountError.invalid);
    }
    final json = await _request('recover', body: {'handle': normalized, 'recoveryCode': code, 'password': password});
    final replacement = _recoveryCode(json);
    await _acceptAuthentication(json);
    return replacement;
  });

  Future<String> replaceRecoveryCode(String password) => _serial.run(() async {
    final session = _requireSession();
    if (!_validPassword(password)) throw const LifetimeAccountFailure(LifetimeAccountError.invalid);
    return _recoveryCode(await _request('recovery-code', token: session.token, body: {'password': password}));
  });

  Future<String> changePassword(String currentPassword, String password) => _serial.run(() async {
    final session = _requireSession();
    if (!_validPassword(currentPassword) || !_validPassword(password)) {
      throw const LifetimeAccountFailure(LifetimeAccountError.invalid);
    }
    final json = await _request(
      'password',
      token: session.token,
      body: {'currentPassword': currentPassword, 'password': password},
    );
    final replacement = _recoveryCode(json);
    await _acceptAuthentication(json);
    return replacement;
  });

  Future<void> revokeSessions(String password, {required bool all}) => _serial.run(() async {
    final session = _requireSession();
    if (!_validPassword(password)) throw const LifetimeAccountFailure(LifetimeAccountError.invalid);
    await _request('revoke-sessions', token: session.token, body: {'password': password, 'all': all});
    if (all) await _save(null);
  });

  static bool _validPassword(String password) {
    final length = utf8.encode(password).length;
    return length >= 14 && length <= 256;
  }

  static final _recoveryCodePattern = RegExp(r'^plr1-[0-9a-f]{64}$');

  static String _recoveryCode(Map<String, dynamic> json) {
    final code = json['recoveryCode'];
    if (code is! String || !_recoveryCodePattern.hasMatch(code)) {
      throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
    }
    return code;
  }

  Future<String> giftPair() => _serial.run(() async {
    final session = _requireSession();
    if (!giftPairing) throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
    final result = await _request('gift-pair', token: session.token);
    final pair = result['pair'];
    if (pair is! String || !pair.startsWith('$store.') || !RegExp(r'^(apple|play)\.[0-9a-f]{32}$').hasMatch(pair)) {
      throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
    }
    return pair;
  });

  _LifetimeSession _requireSession() =>
      _session ?? (throw const LifetimeAccountFailure(LifetimeAccountError.signedOut));

  Future<String?> _acceptAuthentication(Map<String, dynamic> json) async {
    final session = _LifetimeSession.fromAuthentication(json, previous: _session);
    await _save(session);
    _available = true;
    _loaded = true;
    _notify();
    // Authentication already committed. An unavailable store must not hide the
    // single-use recovery code or discard an existing signed offline grant.
    try {
      await _updateEntitlement();
    } on LifetimeAccountFailure catch (error) {
      if (error.reason != LifetimeAccountError.unavailable) rethrow;
    }
    return json['recoveryCode'] == null ? null : _recoveryCode(json);
  }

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
        'country': ?country,
        'password': ?password,
        'presentation': ?presentation,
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
      final state = await _request(
        'state',
        get: true,
        token: session.token,
        query: {'offline': '1', 'device': session.device},
      );
      final owned = state['owned'];
      if (owned is! bool) throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
      final rawGrant = state['grant'];
      if (rawGrant != null) {
        // This key is learned only from the fixed authenticated HTTPS endpoint.
        // Cache loading never trusts a key supplied inside the grant itself.
        final publicKey = rawGrant is Map<String, dynamic> ? rawGrant['publicKey'] : null;
        final grant = await _LifetimeOfflineGrant.verify(
          rawGrant,
          publicKey,
          accountId: session.accountId,
          store: store,
          device: session.device,
        );
        if (grant == null || grant.owned != owned) {
          throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
        }
        await _save(session.withGrant(grant));
      } else {
        if (_durableOffline || session.offlineGrant != null) {
          throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
        }
        // Legacy deployments retain the original limited cache until their
        // first signed verification; unsigned state never becomes lifetime.
        await _save(session.withOwnership(owned ? _now().add(_offlineGrace) : null, owned));
      }
    } on LifetimeAccountFailure catch (error) {
      if (error.reason != LifetimeAccountError.signedOut) rethrow;
      if (_session != null) await _save(null);
      rethrow;
    }
  }

  Future<void> _save(_LifetimeSession? session) async {
    // Revocations and sign-out must remove access even if the keychain fails.
    if (!(session?.grantsAccess(_now()) ?? false)) _setSession(session);
    await _write(_cacheKey, session == null ? 'null' : jsonEncode(session.toJson()));
    if (session?.grantsAccess(_now()) ?? false) _setSession(session);
  }

  void _setSession(_LifetimeSession? session) {
    if (_disposed) return;
    _session = session;
    _expiryTimer?.cancel();
    final remaining = session?.accessExpiry?.difference(_now());
    if (remaining != null && remaining > Duration.zero && (session?.grantsAccess(_now()) ?? false)) {
      _expiryTimer = Timer(remaining, _notify);
    }
    _notify();
  }

  /// Verifies a one-time developer tip without an account token or entitlement.
  Future<bool> verifyTip(String productId, String proof) async {
    final result = await _request('tip', body: {'productId': productId, 'proof': proof});
    return result['verified'] == true;
  }

  Future<Map<String, dynamic>> _request(
    String operation, {
    bool get = false,
    String? token,
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    if (_disposed) throw const LifetimeAccountFailure(LifetimeAccountError.unavailable);
    try {
      final response = await sendAbortableHttpRequest(
        _client,
        get ? 'GET' : 'POST',
        Uri.https(billingHost, '/account/v1/$operation', {'store': store, ...?query}),
        headers: {
          if (billingSandbox) 'X-Billing-Test': billingTestPass,
          if (token != null) 'Authorization': 'Bearer $token',
          if (!get) 'Content-Type': 'application/json',
        },
        body: get ? null : jsonEncode(body ?? const <String, dynamic>{}),
        timeout: const Duration(seconds: 12),
        maxResponseBytes: 64 * 1024,
        followRedirects: false,
      );
      switch (response.statusCode) {
        case 200:
          final json = jsonDecode(response.body);
          if (json is Map<String, dynamic>) return json;
        case 204:
          return const {};
        case 400:
          throw const LifetimeAccountFailure(LifetimeAccountError.invalid);
        case 401:
          if (token != null && _session?.token == token) await _save(null);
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
  const _LifetimeSession(
    this.handle,
    this.accountId,
    this.token,
    this.device, {
    this.ownedUntil,
    this.checkedOwned,
    this.offlineGrant,
  });

  final String handle;
  final String accountId;
  final String token;
  final String device;
  final DateTime? ownedUntil;
  final bool? checkedOwned;
  final _LifetimeOfflineGrant? offlineGrant;

  factory _LifetimeSession.fromAuthentication(Object? decoded, {_LifetimeSession? previous}) {
    if (decoded case {'handle': final String handle, 'accountId': final String id, 'token': final String token}
        when LifetimeAccountClient._handlePattern.hasMatch(handle) &&
            LifetimeAccountClient._accountIdPattern.hasMatch(id) &&
            LifetimeAccountClient._tokenPattern.hasMatch(token)) {
      final sameAccount = previous?.accountId == id && previous?.handle == handle;
      return _LifetimeSession(
        handle,
        id,
        token,
        sameAccount ? previous!.device : _newDevice(),
        ownedUntil: sameAccount ? previous?.ownedUntil : null,
        checkedOwned: sameAccount ? previous?.checkedOwned : null,
        offlineGrant: sameAccount ? previous?.offlineGrant : null,
      );
    }
    throw const FormatException('Invalid lifetime account session');
  }

  static Future<_LifetimeSession> fromCache(Object? decoded, String store) async {
    final identity = _LifetimeSession.fromAuthentication(decoded);
    final data = decoded as Map<String, dynamic>;
    final savedDevice = data['device'];
    final device = savedDevice is String && LifetimeAccountClient._tokenPattern.hasMatch(savedDevice)
        ? savedDevice
        : identity.device;
    if (data.containsKey('offlineGrant')) {
      final grant = await _LifetimeOfflineGrant.verify(
        data['offlineGrant'],
        data['offlinePublicKey'],
        accountId: identity.accountId,
        store: store,
        device: device,
      );
      // A damaged signed grant must never fall back to an unsigned timestamp.
      return _LifetimeSession(identity.handle, identity.accountId, identity.token, device, offlineGrant: grant);
    }
    final timestamp = data['ownedUntil'];
    final until = timestamp is String ? DateTime.tryParse(timestamp) : null;
    return _LifetimeSession(
      identity.handle,
      identity.accountId,
      identity.token,
      device,
      ownedUntil: until,
      checkedOwned: data['checkedOwned'] is bool ? data['checkedOwned'] as bool : (until == null ? null : true),
    );
  }

  static String _newDevice() {
    final random = Random.secure();
    return List.generate(32, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  DateTime? get accessExpiry {
    final grant = offlineGrant;
    if (grant == null) return ownedUntil;
    return grant.owned ? grant.issuedAt.add(const Duration(days: 30)) : null;
  }

  bool grantsAccess(DateTime now) {
    final expiry = accessExpiry;
    if (expiry == null || !expiry.isAfter(now)) return false;
    // Reject future grants after a clock rollback. Allow ordinary clock skew.
    final issued = offlineGrant?.issuedAt;
    return issued == null
        ? expiry.difference(now) <= const Duration(days: 3, minutes: 5)
        : !issued.isAfter(now.add(const Duration(minutes: 5)));
  }

  _LifetimeSession withOwnership(DateTime? expires, bool owned) =>
      _LifetimeSession(handle, accountId, token, device, ownedUntil: expires, checkedOwned: owned);

  _LifetimeSession withGrant(_LifetimeOfflineGrant grant) =>
      _LifetimeSession(handle, accountId, token, device, checkedOwned: grant.owned, offlineGrant: grant);

  Map<String, dynamic> toJson() => {
    'version': 2,
    'handle': handle,
    'accountId': accountId,
    'token': token,
    'device': device,
    'ownedUntil': ownedUntil?.toUtc().toIso8601String(),
    'checkedOwned': checkedOwned,
    if (offlineGrant case final grant?) 'offlineGrant': grant.envelope,
    if (offlineGrant case final grant?) 'offlinePublicKey': grant.publicKey,
  };
}

class _LifetimeOfflineGrant {
  const _LifetimeOfflineGrant(this.envelope, this.publicKey, this.owned, this.issuedAt);

  final Map<String, dynamic> envelope;
  final String publicKey;
  final bool owned;
  final DateTime issuedAt;

  static Future<_LifetimeOfflineGrant?> verify(
    Object? raw,
    Object? trustedKey, {
    required String accountId,
    required String store,
    required String device,
  }) async {
    try {
      if (raw is! Map<String, dynamic> || raw['algorithm'] != 'Ed25519' || trustedKey is! String) return null;
      final payload = raw['payload'];
      final signature = raw['signature'];
      if (payload is! String ||
          payload.length > 4096 ||
          signature is! String ||
          signature.length > 88 ||
          trustedKey.length > 44 ||
          (raw['publicKey'] != null && raw['publicKey'] != trustedKey)) {
        return null;
      }
      final key = base64Url.decode(base64Url.normalize(trustedKey));
      final message = base64Url.decode(base64Url.normalize(payload));
      final signed = base64Url.decode(base64Url.normalize(signature));
      if (key.length != 32 || signed.length != 64) return null;
      if (!await Ed25519().verify(
        message,
        signature: Signature(signed, publicKey: SimplePublicKey(key, type: KeyPairType.ed25519)),
      )) {
        return null;
      }
      final value = jsonDecode(utf8.decode(message));
      if (value is! Map<String, dynamic> ||
          value['version'] != 1 ||
          value['audience'] != billingAudience ||
          value['accountId'] != accountId ||
          value['store'] != store ||
          value['device'] != device ||
          value['issuedAt'] is! int ||
          (value['issuedAt'] as int) < 0 ||
          (value['issuedAt'] as int) > 253402300799 ||
          value['owned'] is! bool) {
        return null;
      }
      return _LifetimeOfflineGrant(
        {'algorithm': 'Ed25519', 'payload': payload, 'signature': signature},
        trustedKey,
        value['owned'] as bool,
        DateTime.fromMillisecondsSinceEpoch((value['issuedAt'] as int) * 1000, isUtc: true),
      );
    } on Exception {
      return null;
    }
  }
}

class _LifetimeAccountQueue {
  Future<void> _pending = Future.value();

  Future<T> run<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }
}
