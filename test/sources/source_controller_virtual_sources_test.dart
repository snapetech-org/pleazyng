import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plezy/sources/source_controller.dart';
import 'package:plezy/sources/source_database.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/source_transport.dart';

import '../test_helpers/io_fakes.dart';

class _TrackedAdapter extends SourceAdapter {
  _TrackedAdapter(FileSource source, this.onClose)
    : super(source, SourceTransport(client: MockClient((_) async => throw StateError('unused'))));

  final void Function() onClose;

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();

  @override
  Future<SourcePage> browse({String? parent, String? cursor, String? query}) async => const SourcePage([]);

  @override
  Future<ContentLease> resolve(PublicationFile file) async => throw const SourceException(SourceFailure.unsupported);

  @override
  void close() {
    onClose();
    super.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('replaces an adapter when a retained virtual source changes configuration', () async {
    final root = Directory.systemTemp.createTempSync('plezy-virtual-source-replacement-');
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = FakePathProvider(root);
    final repository = SourceRepository(SourceDatabase(NativeDatabase.memory()));
    final controller = SourceController(repository: repository);
    final closed = <int>[];
    var created = 0;
    SourceAdapter create(FileSource source) {
      final id = created++;
      return _TrackedAdapter(source, () => closed.add(id));
    }

    final books = FileSource(
      id: 'jellyfin-library',
      profileId: 'profile',
      kind: FileSourceKind.local,
      name: 'Library',
      root: 'library-id',
      options: const {'collectionType': 'books', 'shelves': 'ebooks,audiobooks'},
    );
    final music = FileSource(
      id: books.id,
      profileId: books.profileId,
      kind: books.kind,
      name: books.name,
      root: books.root,
      options: const {'collectionType': 'music', 'shelves': 'music'},
    );

    try {
      await controller.ready;
      controller.attachProfile('profile', blocked: false);
      await controller.replaceVirtualSources([books], createAdapter: create);
      await controller.replaceVirtualSources([music], createAdapter: create);

      expect(created, 2);
      expect(closed, [0]);
    } finally {
      controller.dispose();
      await Future<void>.delayed(Duration.zero);
      PathProviderPlatform.instance = previous;
      root.deleteSync(recursive: true);
    }
  });
}
