import 'dart:io';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/sources/local_publication_metadata.dart';
import 'package:plezy/sources/publication_library.dart';
import 'package:plezy/sources/publication_shelf.dart';
import 'package:plezy/sources/source_models.dart';

void main() {
  const epub = PublicationFile(id: 'epub', name: 'Title.epub', mimeType: 'application/epub+zip');
  const pdf = PublicationFile(id: 'pdf', name: 'Title.pdf', mimeType: 'application/pdf', primary: false);
  const book = SourceEntry(
    sourceId: 'local',
    id: 'title',
    title: 'Title',
    kind: SourceItemKind.ebook,
    files: [epub, pdf],
  );
  const one = PublicationFile(id: 'one', name: 'One.mp3', mimeType: 'audio/mpeg');
  const two = PublicationFile(id: 'two', name: 'Two.mp3', mimeType: 'audio/mpeg');

  test('an alternate readable edition owns its resume and offline action', () {
    final reading = PublicationProgress(
      entryKey: book.key,
      edition: pdf.progressFingerprint,
      mode: PublicationMode.reading,
      session: 'reading',
      locator: const ReadingLocator(href: '', page: 5),
    );
    expect(preferredReadingEdition(book, [reading])?.id, pdf.id);
    expect(preferredReadingEdition(book, [], offlineFileIds: {pdf.id})?.id, pdf.id);
    expect(preferredReadingEdition(book, [reading], offlineFileIds: {epub.id})?.id, epub.id);
  });

  test('reordering an audiobook keeps its legacy whole-book identity', () {
    const before = SourceEntry(
      sourceId: 'local',
      id: 'group:title',
      title: 'Title',
      kind: SourceItemKind.audiobook,
      files: [one, two],
    );
    final edition = before.playbackEdition(before.audio);
    final reordered = before.copyWith(files: [two, one], identifiers: {'groupedAudioEdition': edition});
    expect(reordered.playbackEdition(reordered.audio), edition);
    expect(reordered.playbackEdition([one]), isNot(edition));
  });

  test('publication status preserves a started edition even if another completed later', () {
    PublicationProgress progress(PublicationFile file, {bool finished = false}) => PublicationProgress(
      entryKey: book.key,
      edition: file.progressFingerprint,
      mode: PublicationMode.reading,
      session: 'reading',
      locator: const ReadingLocator(href: '', page: 2),
      finished: finished,
      updatedAt: finished ? 20 : 10,
    );
    expect(
      organizePublications(
        [book],
        [progress(epub), progress(pdf, finished: true)],
        status: PublicationStatus.inProgress,
      ),
      [book],
    );
  });

  test('issue classification and normalized PDF viewport round-trip without changing file identity', () {
    final issue = book.copyWith(
      periodical: const PeriodicalIssue(publication: 'Journal', number: '11', published: '2026-11-01'),
    );
    final stored = SourceEntry.fromJson(issue.toJson());
    expect(PublicationShelf.magazines.includes(stored), isTrue);
    expect(stored.periodical?.publication, 'Journal');
    expect(stored.ebooks.last.progressFingerprint, pdf.progressFingerprint);
    const position = ReadingLocator(href: '', page: 12, viewX: .8, viewY: .6, viewScale: 1.25, fit: 'fit-width');
    expect(ReadingLocator.fromJson(position.toJson()).toJson(), position.toJson());
  });

  test('EPUB metadata indexing reads a small container and bounded cover', () async {
    final directory = await Directory.systemTemp.createTemp('publication-metadata');
    addTearDown(() => directory.delete(recursive: true));
    final archive = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'META-INF/container.xml',
          utf8.encode('<container><rootfiles><rootfile full-path="EPUB/package.opf"/></rootfiles></container>'),
        ),
      )
      ..addFile(
        ArchiveFile.bytes(
          'EPUB/package.opf',
          utf8.encode(
            '<package xmlns:dc="http://purl.org/dc/elements/1.1/"><metadata>'
            '<dc:title>Indexed title</dc:title><dc:creator>Named author</dc:creator>'
            '</metadata><manifest><item href="cover.png" properties="cover-image"/></manifest></package>',
          ),
        ),
      )
      ..addFile(ArchiveFile.bytes('EPUB/cover.png', [137, 80, 78, 71]));
    final file = await File('${directory.path}/book.epub').writeAsBytes(ZipEncoder().encode(archive));
    final indexed = await LocalPublicationMetadata.read(file.path);
    expect(indexed?.title, 'Indexed title');
    expect(indexed?.author, 'Named author');
    expect(indexed?.hasCover, isTrue);
    expect(indexed?.cover, isNull);
    expect((await LocalPublicationMetadata.read(file.path, includeCover: true))?.cover, [137, 80, 78, 71]);
  });
}
