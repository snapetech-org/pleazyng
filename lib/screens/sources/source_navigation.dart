import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../sources/publication_shelf.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/app_menu.dart';

String shelfLabel(PublicationShelf shelf) => switch (shelf) {
  PublicationShelf.ebooks => t.fileSources.ebooks,
  PublicationShelf.audiobooks => t.fileSources.audiobooks,
  PublicationShelf.music => t.downloads.music,
  PublicationShelf.comics => t.fileSources.comics,
  PublicationShelf.magazines => t.fileSources.magazines,
  PublicationShelf.videos => t.fileSources.video,
};
IconData shelfIcon(PublicationShelf shelf) => switch (shelf) {
  PublicationShelf.ebooks => Symbols.menu_book_rounded,
  PublicationShelf.audiobooks => Symbols.headphones_rounded,
  PublicationShelf.music => Symbols.library_music_rounded,
  PublicationShelf.comics => Symbols.auto_stories_rounded,
  PublicationShelf.magazines => Symbols.newspaper_rounded,
  PublicationShelf.videos => Symbols.movie_rounded,
};

const podcastSourceKey = 'source:podcasts';

const readingPublicationShelves = {
  PublicationShelf.ebooks,
  PublicationShelf.audiobooks,
  PublicationShelf.comics,
  PublicationShelf.magazines,
};

/// Configured shelves plus the reading and listening shelves users can set up here.
Set<PublicationShelf> visiblePublicationShelves(SourceController? sources) {
  if (sources == null || sources.blocked) return const {};
  final canRead = PlatformDetector.canReadPublications;
  return {
    if (canRead) PublicationShelf.ebooks,
    PublicationShelf.audiobooks,
    if (canRead) PublicationShelf.comics,
    if (canRead) PublicationShelf.magazines,
    ...sources.shelves,
  };
}

List<FileSourceKind> suggestedPublicationSources(PublicationShelf? shelf) => switch (shelf) {
  PublicationShelf.ebooks => [FileSourceKind.opds, FileSourceKind.bookorbit, FileSourceKind.audiobookshelf],
  PublicationShelf.audiobooks => [FileSourceKind.audiobookshelf, FileSourceKind.bookorbit],
  PublicationShelf.comics => [FileSourceKind.komga, FileSourceKind.opds],
  PublicationShelf.magazines => [FileSourceKind.opds],
  _ => const [],
};

List<AppMenuEntry<String>> sourceLibraryMenu(BuildContext context) => [
  for (final shelf in visiblePublicationShelves(context.read<SourceController?>()))
    AppMenuItem(value: 'source:${shelf.name}', label: shelfLabel(shelf), icon: shelfIcon(shelf)),
  AppMenuItem(value: 'source:files', label: t.fileSources.title, icon: Symbols.folder_open_rounded),
];
