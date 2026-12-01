import 'dart:convert';

import '../sources/source_models.dart';
import '../sources/source_transport.dart';

class OverDriveLoan {
  const OverDriveLoan._(this.reserveId, this.title, this.expires, this.fulfillment, this.returnable);

  final String reserveId;
  final String? title;
  final DateTime expires;
  final Uri? fulfillment;
  final bool returnable;
}

/// Runs circulation against an OverDrive patron session provisioned externally.
class OverDriveCirculation {
  OverDriveCirculation(String accessToken, {bool integration = false, SourceTransport? transport})
    : _token = _validatedToken(accessToken),
      _transport = transport ?? SourceTransport(),
      _host = integration ? 'integration-patron.api.overdrive.com' : 'patron.api.overdrive.com';

  final String _token;
  final SourceTransport _transport;
  final String _host;
  static const _path = '/v1/patrons/me/checkouts';
  static final _id = RegExp(r'^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$');

  static bool isReserveId(String value) => value.length == 36 && _id.hasMatch(value);

  static String _validatedToken(String token) {
    if (token.isEmpty || token.length > 4096 || token.codeUnits.any((code) => code <= 32 || code >= 127)) {
      throw const SourceException(SourceFailure.authentication);
    }
    return token;
  }

  Uri _endpoint([String suffix = '']) => Uri.https(_host, '$_path$suffix');

  Map<String, String> get _headers => {
    'Authorization': 'Bearer $_token',
    'Accept': 'application/vnd.overdrive.circulation.api+json',
    'User-Agent': 'Pleazyng',
  };

  Future<List<OverDriveLoan>> checkouts() async {
    final data = jsonDecode(await _transport.text('GET', _endpoint(), headers: _headers, limit: 2 * 1024 * 1024));
    final items = sourceMap(data)['checkouts'];
    if (items is! List) throw const SourceException(SourceFailure.invalidData);
    return items.map((item) => _loan(sourceMap(item))).nonNulls.toList(growable: false);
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
    final response = await _transport.send(
      'POST',
      _endpoint(),
      headers: {..._headers, 'Content-Type': 'application/json; charset=utf-8'},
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
    final response = await _transport.send('DELETE', _endpoint('/${loan.reserveId}'), headers: _headers);
    await response.stream.listen(null).cancel();
    SourceTransport.check(response.statusCode);
  }

  Future<Uri> fulfill(OverDriveLoan loan) async {
    final url = loan.fulfillment;
    if (url == null || !sameSourceOrigin(url, _endpoint()) || !loan.expires.isAfter(DateTime.now())) {
      throw const SourceException(SourceFailure.permission);
    }
    final response = await _transport.send('GET', url, headers: _headers);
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

  void close() => _transport.close();
}
