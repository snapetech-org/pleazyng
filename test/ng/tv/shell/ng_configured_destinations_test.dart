import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/discovery/discovery_store.dart';
import 'package:plezy/games/game_library_controller.dart';
import 'package:plezy/games/romm/romm_controller.dart';
import 'package:plezy/ng/tv/shell/ng_configured_destinations.dart';
import 'package:plezy/sources/source_database.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/publication_shelf.dart';

void main() {
  test('only configured shelves and podcast sources leave More', () {
    FileSource source(FileSourceKind kind) => FileSource(id: 'one', profileId: 'a', kind: kind, name: 'One');
    expect(configuredSourceDestinations([], {}), isEmpty);
    expect(configuredSourceDestinations([source(FileSourceKind.opds)], {PublicationShelf.ebooks}), {
      'source:files',
      'source:ebooks',
    });
    for (final kind in [FileSourceKind.podcastRss, FileSourceKind.audiobookshelf]) {
      expect(configuredSourceDestinations([source(kind)], {}), {'source:files', 'source:podcasts'});
    }
  });

  test('saved picks and games follow committed changes in the active profile', () async {
    final db = SourceDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = SourceRepository(db);
    final changes = repo.preferenceChanges({DiscoveryStore.preferenceKey, GameLibraryController.preferenceKey});
    final saved = changes.first;
    await repo.updatePreferenceAtomically(
      'a',
      DiscoveryStore.preferenceKey,
      (_) => {
        'saved': [
          {'id': 'one'},
        ],
      },
    );
    await saved;
    expect(await configuredPreferenceDestinations(repo, 'a'), {'saved-picks'});
    final connected = changes.first;
    await repo.savePreference('a', GameLibraryController.preferenceKey, {
      'hosts': [
        {'id': 'one'},
      ],
    });
    await connected;
    expect(await configuredPreferenceDestinations(repo, 'a'), {'saved-picks', 'tab:games'});
    expect(await configuredPreferenceDestinations(repo, 'b'), isEmpty);
    await repo.forgetPreference('a', GameLibraryController.preferenceKey);
    expect(await configuredPreferenceDestinations(repo, 'a'), {'saved-picks'});
    await repo.savePreference('b', RommController.preferenceKey, {
      'connections': [
        {'id': 'one'},
      ],
    });
    expect(await configuredPreferenceDestinations(repo, 'b'), {'tab:games'});
  });
}
