import '../../providers/hidden_libraries_provider.dart';
import '../../utils/global_key_utils.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../media/canonical_library.dart';
import '../../media/ids.dart';
import '../../providers/multi_server_provider.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../sources/offline_readiness.dart';
import '../../utils/platform_detector.dart';
import '../../utils/dialogs.dart';
import '../../utils/media_navigation_helper.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/focusable_list_tile.dart';
import 'source_detail_screen.dart';
import 'source_widgets.dart';

Future<void> openCanonicalEntry(BuildContext context, SourceEntry entry, {required String profile}) =>
    sourceAction(context, () async {
      final sources = context.read<SourceController>();
      if (sources.profileId != profile || sources.blocked) return;
      final epoch = sources.generation;
      await sources.ready;
      if (!context.mounted || !sources.current(epoch) || sources.blocked) return;
      sources.requireSession(epoch);
      final identity = CanonicalLibrary(sources.repository.database);
      await identity.recordSource(profile, entry);
      final card = await identity.cardForCopy(profile, CanonicalLibrary.entryKey(entry));
      if (!context.mounted || sources.profileId != profile || card == null) return;
      await openCanonicalCard(context, card);
    });

Future<void> openCanonicalCard(BuildContext context, CanonicalLibraryCard card) async {
  final sources = context.read<SourceController>();
  final profile = sources.profileId;
  if (profile == null || profile != card.profile || sources.blocked) return;
  final servers = context.read<MultiServerProvider>();
  final hidden = context.read<HiddenLibrariesProvider?>()?.hiddenLibraryKeys ?? const <String>{};
  final copies = card.copies.where((copy) {
    final library = copy.serverItem?.libraryId;
    return library == null || !hidden.contains(buildGlobalKey(ServerId(copy.source), library));
  }).toList();
  if (copies.isEmpty) return;
  final epoch = sources.generation;
  Future<CanonicalLibraryCopy?> choose() async {
    if (copies.length == 1) return copies.single;
    final entries = copies.map((copy) => copy.entry).nonNulls.toList();
    final downloads = await sources.downloads.verifiedFiles(profile, entries);
    final progress = await sources.repository.progressForEntries(profile, entries.map((entry) => entry.key));
    if (!context.mounted || !sources.current(epoch)) return null;

    Widget list(BuildContext pickerContext) => ListView.builder(
      shrinkWrap: true,
      itemCount: copies.length,
      itemBuilder: (context, index) {
        final copy = copies[index], entry = copy.entry;
        final name =
            copy.serverItem?.serverName ??
            sources.sources.where((source) => source.id == copy.source).firstOrNull?.name ??
            t.streaming.cloudFiles;
        final formats =
            entry?.files
                .where((file) => !file.sampleOnly)
                .map((file) => file.name.split('.').last.toUpperCase())
                .where((value) => value.length <= 8)
                .toSet() ??
            const <String>{};
        final cursors = progress.where((value) => value.entryKey == entry?.key && !value.finished);
        final cursor = cursors.isEmpty ? null : cursors.reduce((a, b) => a.updatedAt > b.updatedAt ? a : b);
        final ready = entry != null && PublicationOfflineReadiness.evaluate(entry, downloads).isReady;
        final details = [
          copy.serverItem?.displayTitle ?? entry?.displayTitle ?? '',
          if (formats.isNotEmpty) formats.join(' / '),
          if (ready) t.fileSources.offline,
          if (cursor != null && cursor.fraction > 0) '${(cursor.fraction * 100).round()}%',
        ].where((value) => value.isNotEmpty).join(' · ');
        return FocusableListTile(
          autofocus: index == 0 && PlatformDetector.isTVDevice(),
          leading: AppIcon(
            ready
                ? Symbols.download_done_rounded
                : entry == null
                ? Symbols.dns_rounded
                : Symbols.cloud_rounded,
          ),
          title: Text(name),
          subtitle: Text(details, maxLines: 3, overflow: TextOverflow.ellipsis),
          enabled: entry != null || servers.getClientForServer(ServerId(copy.source)) != null,
          onTap: () => Navigator.pop(pickerContext, copy),
        );
      },
    );
    final size = MediaQuery.sizeOf(context);
    if (PlatformDetector.isTVDevice() || size.width >= 760) {
      return showScopedDialog<CanonicalLibraryCopy>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(t.streaming.availableCopies),
          content: SizedBox(width: 640, height: size.height * .50, child: list(dialog)),
        ),
      );
    }
    return showModalBottomSheet<CanonicalLibraryCopy>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SizedBox(
          height: size.height * .68,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Semantics(
                  header: true,
                  child: Text(t.streaming.availableCopies, style: Theme.of(sheet).textTheme.titleLarge),
                ),
              ),
              Expanded(child: list(sheet)),
            ],
          ),
        ),
      ),
    );
  }

  final selected = await choose();
  if (selected == null || !context.mounted || sources.profileId != profile || sources.blocked) return;
  if (selected.entry case final entry?) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => SourceDetailScreen(entry: entry)));
    return;
  }
  try {
    final client = servers.getClientForServer(ServerId(selected.source));
    final media = await client?.fetchItem(selected.item);
    if (!context.mounted || sources.profileId != profile || sources.blocked) return;
    if (media == null) {
      showAppSnackBar(context, t.errors.noClientAvailable);
      return;
    }
    await navigateToMediaItem(context, media);
  } on Object {
    if (context.mounted) showAppSnackBar(context, t.errors.noClientAvailable);
  }
}
