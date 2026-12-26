import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/games/steam_player_invite.dart';

void main() {
  final key = 'a' * 64;
  test('keeps a Steam secret in the top-level HTTPS fragment', () {
    final link = parseSteamPlayerInvite('https://games.example:8443/#$key');
    expect(link?.origin, 'https://games.example:8443');
    expect(link?.fragment, key);
    expect(link?.query, isEmpty);
  });

  test('normalizes an origin-only invite to a root path for native surfaces', () {
    final link = parseSteamPlayerInvite('https://games.example:8443#$key');
    expect(link?.toString(), 'https://games.example:8443/#$key');
  });

  test('rejects leaked, weak and off-path invitations', () {
    for (final link in [
      'http://games.example/#$key',
      'https://user@web.example/#$key',
      'https://games.example/?key=$key',
      'https://games.example/play/#$key',
      'https://games.example/#short',
    ]) {
      expect(parseSteamPlayerInvite(link), isNull);
    }
  });

  test('only permits the originating player page', () {
    final link = parseSteamPlayerInvite('https://games.example:8443/#$key')!;
    expect(permitsSteamPlayerPage(link, Uri.parse('https://games.example:8443/')), isTrue);
    for (final target in ['https://elsewhere.example/', 'https://games.example/', 'https:///']) {
      expect(permitsSteamPlayerPage(link, Uri.parse(target)), isFalse);
    }
  });
}
