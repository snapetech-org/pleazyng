import '../../../discovery/discovery_store.dart';
import '../../../games/game_library_controller.dart';
import '../../../games/romm/romm_controller.dart';
import '../../../sources/source_controller.dart';
import '../../../sources/source_database.dart';
import '../../../sources/source_models.dart';
import '../../../sources/publication_shelf.dart';
import '../../../screens/sources/source_navigation.dart';

/// Wait for the profile's source database before exposing it to navigation.
/// The NG shell can mount while a new Files and books profile is still opening
/// its database, so reading [SourceController.repository] immediately throws.
Future<SourceRepository?> readySourceRepository(
  SourceController? sources, {
  required String? profileId,
  required int? generation,
}) async {
  if (sources == null || profileId == null || generation == null) return null;
  try {
    await sources.ready;
  } on Object {
    return null;
  }
  if (sources.blocked || !sources.current(generation) || sources.profileId != profileId) return null;
  return sources.repository;
}

/// Use the profile's configured or indexed shelves, not the larger set offered for setup.
Set<String> configuredSourceDestinations(Iterable<FileSource> sources, Set<PublicationShelf> shelves) => {
  if (sources.isNotEmpty) 'source:files',
  for (final shelf in shelves) 'source:${shelf.name}',
  if (sources.any((source) => source.kind == FileSourceKind.podcastRss || source.kind == FileSourceKind.audiobookshelf))
    podcastSourceKey,
};

/// Read only local configuration. A malformed preference must not hide other destinations.
Future<Set<String>> configuredPreferenceDestinations(SourceRepository repository, String profile) async {
  Future<Map<String, dynamic>> read(String key) async {
    try {
      return await repository.preference(profile, key);
    } catch (_) {
      return const {};
    }
  }

  bool populated(Object? field) => field is List && field.isNotEmpty;
  final games = await read(GameLibraryController.preferenceKey);
  final romm = await read(RommController.preferenceKey);
  final discovery = await read(DiscoveryStore.preferenceKey);
  return {
    if (populated(games['hosts']) || games['steamAccountId'] is String || populated(romm['connections'])) 'tab:games',
    if (populated(discovery['saved'])) 'saved-picks',
  };
}
