import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../discovery/discovery_choice.dart';
import '../../discovery/discovery_store.dart';
import '../../i18n/strings.g.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../utils/snackbar_helper.dart';

/// Uses Find Next's existing durable, syncable saved picks.
Future<void> savePublicationForLater(BuildContext context, SourceEntry entry) async {
  final sources = context.read<SourceController>();
  sources.requireSession();
  final profile = sources.profileId!, epoch = sources.generation;
  final id = discoverySourceIdentity(entry);
  if (id.isEmpty ||
      (entry.ebooks.isEmpty &&
          !entry.offersPeriodicalLoan &&
          !entry.files.any((file) => file.isReadiumLoanLicense && !file.loanExpired))) {
    return;
  }
  try {
    await DiscoveryStore(sources.repository).decide(
      profile,
      DiscoveryChoice(
        id: id,
        type: discoveryTypeForSourceKind(entry.kind) ?? DiscoveryChoiceType.ebook,
        title: entry.displayTitle,
        subtitle: entry.author,
        reason: '',
        summary: entry.description,
        durationMs: null,
        totalDurationMs: null,
        isEstimate: false,
        serverId: null,
        mediaId: null,
        mediaKind: null,
        sourceId: entry.sourceId,
        entryId: entry.id,
        year: entry.releaseYear,
        portableIds: sanitizeDiscoveryPortableIds(entry.identifiers),
      ),
      DiscoveryDecisionAction.save,
    );
  } on DiscoverySaveLimitException {
    if (context.mounted && sources.current(epoch)) showErrorSnackBar(context, t.discover.findNext.savedLimit);
    return;
  }
  if (!sources.current(epoch)) return;
  sources.scheduleSync();
  if (context.mounted) showSnackBar(context, t.discover.findNext.savedFeedback);
}
