import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/games/moonlight_web_invite.dart';

void main() {
  final token = 'a' * 43;

  test('accepts direct HTTPS and both MoonlightWeb rendezvous shapes', () {
    final direct = MoonlightWebInvite.parse(' https://sunshine.example:8443/p/$token ');
    expect(direct?.url.origin, 'https://sunshine.example:8443');
    final rendezvous = MoonlightWebInvite.parse('https://stream.example/host12345#t=$token');
    expect(rendezvous?.url.fragment, 't=$token');
    final legacy = MoonlightWebInvite.parse('https://stream.example/host12345#p=/p&t=$token');
    expect(legacy?.url.fragment, 'p=/p&t=$token');
    expect(MoonlightWebInvite.parse('https://[fd00::5]:8443/p/$token'), isNotNull);
  });

  test('accepts a Pleazyng gateway invitation and confines navigation to its origin', () {
    final key = 'a' * 64;
    final invite = MoonlightWebInvite.parse('https://gateway.example/moonlight#$key');
    expect(invite?.url.fragment, key);
    expect(invite?.permits(Uri.parse('https://gateway.example/moonlight')), isTrue);
    expect(invite?.permits(Uri.parse('https://other.example/moonlight')), isFalse);
    expect(MoonlightWebInvite.parse('https://gateway.example/moonlight#short'), isNull);
  });

  test('rejects credentials, insecure transport, non-player pages and token leakage', () {
    for (final value in [
      'http://host/p/$token',
      'https://user:password@host/p/$token',
      'https://host/admin',
      'https://host/p/short',
      'https://host/p/$token?redirect=https://elsewhere',
      'https://host/p/$token#extra',
      'https://host/host12345#t=$token',
      'https://stream.example/host12345?t=$token',
      'https://stream.example/host12345#t=$token&next=admin',
      'https://host:0/p/$token',
    ]) {
      expect(MoonlightWebInvite.parse(value), isNull, reason: value);
    }
  });

  test('navigation is confined to the original HTTPS origin and port', () {
    final invite = MoonlightWebInvite.parse('https://host:8443/p/$token')!;
    expect(invite.permits(Uri.parse('https://host:8443/p')), isTrue);
    expect(invite.permits(Uri.parse('http://host:8443/p')), isFalse);
    expect(invite.permits(Uri.parse('https://host/p')), isFalse);
    expect(invite.permits(Uri.parse('https://host.evil:8443/p')), isFalse);
    expect(invite.permits(Uri.parse('https://host@evil:8443/p')), isFalse);
  });
}
