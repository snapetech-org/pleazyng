import 'source_models.dart';

enum PublicationSort { title, author, narrator, series, recent, issueDate }

enum PublicationStatus { all, unstarted, inProgress, finished }

bool startedPublication(PublicationProgress? progress) =>
    progress != null && (progress.positionMs > 0 || progress.fraction > 0 || progress.locator != null);

/// Select the exact edition with a usable cursor, falling back to an offline
/// copy ahead of a primary provider format that still needs fetching.
PublicationFile? preferredReadingEdition(
  SourceEntry entry,
  Iterable<PublicationProgress> progress, {
  Set<String> offlineFileIds = const {},
  SourceItemKind? kind,
}) {
  final editions = entry.ebooks.where((file) => kind == null || file.kind == kind).toList();
  if (editions.isEmpty) return null;
  final eligible = offlineFileIds.isEmpty
      ? editions
      : editions.where((file) => offlineFileIds.contains(file.id)).toList();
  final files = eligible.isEmpty ? editions : eligible;
  final byEdition = {for (final file in files) file.progressFingerprint: file};
  PublicationProgress? mostRecent;
  for (final value in progress) {
    if (value.entryKey == entry.key &&
        value.mode == PublicationMode.reading &&
        !value.finished &&
        startedPublication(value) &&
        byEdition.containsKey(value.edition) &&
        (mostRecent == null || value.updatedAt > mostRecent.updatedAt)) {
      mostRecent = value;
    }
  }
  return byEdition[mostRecent?.edition] ?? files.where((file) => file.primary).firstOrNull ?? files.first;
}

List<SourceEntry> organizePublications(
  List<SourceEntry> entries,
  List<PublicationProgress> progress, {
  PublicationSort sort = PublicationSort.title,
  PublicationStatus status = PublicationStatus.all,
  PublicationMode? mode,
}) {
  final latest = <String, PublicationProgress>{};
  final states = <String, PublicationStatus>{};
  for (final p in progress) {
    if (mode != null && p.mode != mode) continue;
    if ((latest[p.entryKey]?.updatedAt ?? -1) < p.updatedAt) latest[p.entryKey] = p;
    final state = states[p.entryKey] ?? PublicationStatus.unstarted;
    if (!p.finished && startedPublication(p)) {
      states[p.entryKey] = PublicationStatus.inProgress;
    } else if (p.finished && state != PublicationStatus.inProgress) {
      states[p.entryKey] = PublicationStatus.finished;
    }
  }
  final result = entries.where((e) {
    if (e.isFolder) return true;
    return status == PublicationStatus.all || status == (states[e.key] ?? PublicationStatus.unstarted);
  }).toList();
  int text(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
  result.sort((a, b) {
    if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
    final primary = switch (sort) {
      PublicationSort.title => text(a.title, b.title),
      PublicationSort.author => text(a.author, b.author),
      PublicationSort.narrator => text(a.narrator, b.narrator),
      PublicationSort.series =>
        text(a.series, b.series) != 0
            ? text(a.series, b.series)
            : (a.seriesOrder ?? double.infinity).compareTo(b.seriesOrder ?? double.infinity),
      PublicationSort.recent => (latest[b.key]?.updatedAt ?? 0).compareTo(latest[a.key]?.updatedAt ?? 0),
      PublicationSort.issueDate => (b.periodical?.sortDate ?? '').compareTo(a.periodical?.sortDate ?? ''),
    };
    if (primary != 0) return primary;
    final title = text(a.title, b.title);
    return title != 0 ? title : a.key.compareTo(b.key);
  });
  return result;
}
