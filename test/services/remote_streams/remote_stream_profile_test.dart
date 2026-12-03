import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/remote_streams/remote_stream_models.dart';
import 'package:plezy/utils/apple_store_profile.dart';

void main() {
  test('remote streaming services are absent only from Apple Store builds', () {
    expect(
      RemoteStreamService.values,
      appleStoreRestricted
          ? isEmpty
          : containsAll([
              RemoteStreamService.realDebrid,
              RemoteStreamService.allDebrid,
              RemoteStreamService.premiumize,
              RemoteStreamService.torbox,
            ]),
    );
  });
}
