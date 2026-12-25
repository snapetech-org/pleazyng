import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/ids.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_browser_dialect.dart';
import 'package:plezy/services/jellyfin_mappers.dart';
import 'package:plezy/sources/adapters/jellyfin_publication_source.dart';
import 'package:plezy/sources/publication_shelf.dart';
import 'package:plezy/sources/source_models.dart';

void main() {
  group('Jellyfin publication mapping', () {
    test('preserves the books collection type for virtual source discovery', () {
      final library = JellyfinMappers.library(
        {'Id': 'books-1', 'Name': 'Books', 'CollectionType': 'books'},
        serverId: ServerId('server-1'),
        dialect: MediaBrowserDialect.jellyfin,
      );

      expect(library?.backend, MediaBackend.jellyfin);
      expect(library?.kind, MediaKind.unknown);
      expect(library?.collectionType, 'books');
    });

    test('maps supported Jellyfin Book items into the ebook shelf', () {
      final entry = JellyfinPublicationSourceAdapter.entryFromDto('virtual-books', {
        'Id': 'item-1',
        'Name': 'A useful book',
        'Type': 'Book',
        'Container': 'epub',
        'Overview': 'A description',
        'People': [
          {'Name': 'A. Author', 'Type': 'Author'},
        ],
      }, collectionType: 'books');

      expect(entry, isNotNull);
      expect(entry!.kind, SourceItemKind.ebook);
      expect(entry.ebooks.single.name, 'A useful book.epub');
      expect(entry.author, 'A. Author');
      expect(PublicationShelf.ebooks.includes(entry), isTrue);
    });

    test('maps audio in a books collection to the audiobook shelf', () {
      final entry = JellyfinPublicationSourceAdapter.entryFromDto('virtual-books', {
        'Id': 'audio-1',
        'Name': 'A useful audiobook',
        'Type': 'Audio',
        'Container': 'm4b',
      }, collectionType: 'books');

      expect(entry, isNotNull);
      expect(entry!.kind, SourceItemKind.audiobook);
      expect(entry.audio.single.id, 'audio-1');
      expect(PublicationShelf.audiobooks.includes(entry), isTrue);
    });

    test('only imports explicitly marked audiobook audio from music libraries', () {
      final ordinaryTrack = JellyfinPublicationSourceAdapter.entryFromDto('virtual-music', {
        'Id': 'track-1',
        'Name': 'A song',
        'Type': 'Audio',
        'Container': 'mp3',
        'Genres': ['Rock'],
      }, collectionType: 'music');
      final spokenWord = JellyfinPublicationSourceAdapter.entryFromDto('virtual-music', {
        'Id': 'track-2',
        'Name': 'A spoken book',
        'Type': 'Audio',
        'Container': 'mp3',
        'Genres': ['Spoken Word'],
      }, collectionType: 'music');

      expect(ordinaryTrack, isNull);
      expect(spokenWord?.kind, SourceItemKind.audiobook);
      expect(PublicationShelf.audiobooks.includes(spokenWord!), isTrue);
    });

    test('skips book rows without a reader-supported format', () {
      final entry = JellyfinPublicationSourceAdapter.entryFromDto('virtual-books', {
        'Id': 'item-2',
        'Name': 'Unknown format',
        'Type': 'Book',
      }, collectionType: 'books');
      expect(entry, isNull);
    });
  });
}
