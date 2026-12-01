/// Invitations for the embedded Moonlight player use either a provider guest
/// session or a Pleazyng gateway key.
class MoonlightWebInvite {
  MoonlightWebInvite._(this.url);

  final Uri url;

  static final _gatewayKey = RegExp(r'^[0-9a-fA-F]{64}$');
  static final _token = RegExp(r'^[A-Za-z0-9_-]{43}$');
  static final _id = RegExp(r'^[A-Za-z0-9_-]{8,96}$');
  static final _unsafe = RegExp(r'[\s\\\x00-\x1f\x7f]');

  static MoonlightWebInvite? parse(String value) {
    final input = value.trim();
    if (input.length > 512 || _unsafe.hasMatch(input)) return null;
    final url = Uri.tryParse(input);
    if (url == null || !_https(url) || url.hasQuery) return null;
    if (url.path == '/moonlight' && _gatewayKey.hasMatch(url.fragment)) return MoonlightWebInvite._(url);
    final parts = url.pathSegments;
    if (parts.length == 2 && parts.first == 'p' && _token.hasMatch(parts.last) && !url.hasFragment) {
      return MoonlightWebInvite._(url);
    }
    if (parts.length == 1 && _id.hasMatch(parts.single) && url.host.startsWith('stream.')) {
      final fragment = url.fragment;
      final token = fragment.startsWith('t=')
          ? fragment.substring(2)
          : fragment.startsWith('p=/p&t=')
          ? fragment.substring(7)
          : '';
      if (_token.hasMatch(token)) return MoonlightWebInvite._(url);
    }
    return null;
  }

  bool permits(Uri page) => _https(page) && page.origin == url.origin;

  static bool _https(Uri uri) =>
      uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty && uri.port > 0 && uri.port <= 65535;
}
