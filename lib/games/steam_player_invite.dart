/// The Steam web player uses a high-entropy key in the URL fragment. The
/// fragment stays in the embedded player when the initial document is fetched.
Uri? parseSteamPlayerInvite(String value) {
  final input = value.trim();
  if (input.length > 512 || RegExp(r'[\s\\\x00-\x1f\x7f]').hasMatch(input)) return null;
  final url = Uri.tryParse(input);
  if (url == null ||
      url.scheme != 'https' ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty ||
      url.port < 1 ||
      url.port > 65535 ||
      url.hasQuery ||
      (url.path.isNotEmpty && url.path != '/') ||
      !RegExp(r'^[A-Fa-f0-9]{64}$').hasMatch(url.fragment)) {
    return null;
  }
  // Native desktop WebViews validate the initial URL as origin + path. Keep
  // origin-only invite forms valid while giving those surfaces a canonical
  // root URL before the secret fragment is handed to the web player.
  return url.path.isEmpty ? url.replace(path: '/') : url;
}

bool permitsSteamPlayerPage(Uri invite, Uri page) =>
    page.scheme == 'https' &&
    page.host.isNotEmpty &&
    page.userInfo.isEmpty &&
    page.origin == invite.origin &&
    !page.hasQuery &&
    (page.path.isEmpty || page.path == '/');
