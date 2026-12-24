import 'dart:async';

import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../utils/media_navigation_helper.dart' show navigateToMediaItem;
import '../../../utils/video_player_navigation.dart' show promptAndPlayVersion;
import '../../core/detail/ng_detail_app_source.dart';
import '../../core/detail/ng_versions.dart';
import '../../core/titles/library_roles.dart';
import '../../core/titles/title_group.dart';
import '../../core/titles/title_grouper.dart';
import '../home/ng_captions.dart';
import 'package:flutter/material.dart';

import '../../../i18n/strings.g.dart';
import '../../../widgets/media_context_menu.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_overlays.dart';
import '../kit/ng_rows.dart';
import '../theme/ng_tokens.dart';
import 'ng_version_pick.dart';

/// What the More panel shows besides the menu's own entries.
class NgMoreInfo {
  const NgMoreInfo({
    required this.subtitle,
    this.onPage = const {},
    this.copies = 1,
    this.userRating,
    this.versionPicks = const [],
    this.onEpisodeDetails,
  });

  /// "2009 · Movie · 3 copies · 1h 29m left".
  final String subtitle;

  /// Menu values the page already has a button for (Trailer, Watchlist, Mark watched): left out of the panel.
  final Set<String> onPage;
  final int copies;

  /// The user's own rating out of 10, if any.
  final double? userRating;

  /// The title's copies and versions, when there is more than one: Version & Quality asks which first.
  final List<NgVersionPick> versionPicks;

  /// Opens the episode's own page. Set for an episode that is not itself the page (a card of the strip or a season
  /// row): the panel then lists "Episode details" first among the Details entries.
  final VoidCallback? onEpisodeDetails;

  /// The value of the menu entry that opens [onEpisodeDetails] (the app's menu has no details entry outside
  /// Continue watching, so the actions add it as its first extra entry).
  static const String episodeDetailsValue = 'extra_0';
}

enum NgMoreSection { play, library, details, share, manage }

/// The menu value of the Resume entry a card's menu gets for a partly watched title (it sits first in Play).
const String ngResumeValue = 'ng_resume';

const _order = [
  ngResumeValue,
  'play_from_beginning',
  'play_version',
  'play_external',
  'shuffle_play',
  'show_rotation',
  'play_trailer',
  'watch',
  'unwatch',
  'toggle_watchlist',
  'rate',
  'add_to',
  'download',
  'manage_sync',
  'remove_sync',
  'delete_download',
  'quick_tag',
  'fileinfo',
  'details',
  'series',
  'seerr_request',
  'seerr_availability_alert',
  'show_link',
  'show_watch_link',
  'refresh_metadata',
  'match',
  'unmatch',
  'edit_metadata',
  'delete_media',
];

/// Where an entry of the app's item menu goes in the More panel, with the panel's own words and glyph.
/// Entries this does not know go to Your library under the menu's label.
({NgMoreSection section, String? label, String glyph}) ngMoreEntry(String value) {
  final s = t.ng.s3c.detail;
  return switch (value) {
    ngResumeValue => (section: NgMoreSection.play, label: s.resume, glyph: 'play'),
    'play_from_beginning' => (section: NgMoreSection.play, label: s.playFromStart, glyph: 'restart'),
    'play_version' => (section: NgMoreSection.play, label: t.videoControls.versionQualityButton, glyph: 'layers'),
    'play_external' => (section: NgMoreSection.play, label: s.playOtherApp, glyph: 'ext'),
    'play_trailer' => (section: NgMoreSection.play, label: null, glyph: 'trailer'),
    'shuffle_play' || 'show_rotation' => (section: NgMoreSection.play, label: null, glyph: 'shuffle'),
    'watch' || 'unwatch' => (section: NgMoreSection.library, label: null, glyph: 'eye'),
    'toggle_watchlist' => (section: NgMoreSection.library, label: null, glyph: 'plus'),
    'rate' => (section: NgMoreSection.library, label: null, glyph: 'star'),
    'add_to' => (section: NgMoreSection.library, label: s.addToList, glyph: 'list'),
    'download' => (section: NgMoreSection.library, label: s.downloadHere, glyph: 'download'),
    'manage_sync' || 'remove_sync' => (section: NgMoreSection.library, label: null, glyph: 'download'),
    'delete_download' => (section: NgMoreSection.library, label: null, glyph: 'trash'),
    'quick_tag' => (section: NgMoreSection.library, label: s.quickTag, glyph: 'tag'),
    'remove_from_continue_watching' ||
    'remove_from_collection' => (section: NgMoreSection.library, label: null, glyph: 'x'),
    final v when v.startsWith('extra_') => (section: NgMoreSection.details, label: null, glyph: 'ext'),
    'fileinfo' => (section: NgMoreSection.details, label: s.fileInfo, glyph: 'file'),
    'details' => (section: NgMoreSection.details, label: null, glyph: 'info'),
    'series' => (section: NgMoreSection.details, label: null, glyph: 'tv'),
    'seerr_request' => (section: NgMoreSection.details, label: null, glyph: 'globe'),
    'seerr_availability_alert' => (section: NgMoreSection.details, label: null, glyph: 'bell'),
    'show_link' => (section: NgMoreSection.share, label: s.shareLink, glyph: 'qr'),
    'show_watch_link' => (section: NgMoreSection.share, label: null, glyph: 'link'),
    'refresh_metadata' => (section: NgMoreSection.manage, label: s.refreshMetadata, glyph: 'refresh'),
    'match' => (section: NgMoreSection.manage, label: null, glyph: 'edit'),
    'unmatch' => (section: NgMoreSection.manage, label: null, glyph: 'x'),
    'edit_metadata' => (section: NgMoreSection.manage, label: s.editDetails, glyph: 'edit'),
    'delete_media' => (section: NgMoreSection.manage, label: null, glyph: 'trash'),
    _ => (section: NgMoreSection.library, label: null, glyph: 'more'),
  };
}

/// Presents the item menu of a card on Home, a library or a hub grid as the More panel (the card's long press).
MediaMenuPresenter ngItemMenuPresenter(MediaItem item) => (context, _, choices) async {
  // A partly watched film or episode offers Resume before everything else (the app's menu only has Play from the
  // beginning for it). Continue-watching episodes also offer Go to series so the user can jump straight to the show.
  final resumable = (item.kind == MediaKind.movie || item.kind == MediaKind.episode) && item.hasActiveProgress;
  final addSeries =
      item.kind == MediaKind.episode && item.grandparentId != null && !choices.any((c) => c.value == 'series');
  final picked = await showNgMorePanel(
    context,
    title: item.displayTitle,
    info: NgMoreInfo(subtitle: NgCaptions.heroMeta(item, library: true)),
    choices: [
      if (resumable) MediaMenuChoice(value: ngResumeValue, label: t.ng.s3c.detail.resume),
      ...choices,
      if (addSeries) MediaMenuChoice(value: 'series', label: t.mediaMenu.goToSeries),
    ],
  );
  if (picked == ngResumeValue) {
    if (context.mounted) unawaited(navigateToMediaItem(context, item, playDirectly: true, forcePlay: true));
    return null;
  }
  // Version & Quality on a title with several copies asks which copy first, like the movie page's More (his flow
  // only knows the one item's versions).
  if (picked == 'play_version' && context.mounted && await ngAskCopyThenPlay(context, item)) return null;
  return picked;
};

/// The copy question of Version & Quality for a card: the title's copies (other libraries and servers) are looked
/// up, the viewer picks one, and his quality step and playback follow. False when there is only one copy (his own
/// version flow then runs).
Future<bool> ngAskCopyThenPlay(BuildContext context, MediaItem item) async {
  if (item.kind != MediaKind.movie) return false;
  final source = AppDetailSource.of(context);
  List<MediaItem> found;
  try {
    found = await source.copies(item);
  } catch (_) {
    return false;
  }
  final all = <String, MediaItem>{item.globalKey: item};
  for (final f in found) {
    all.putIfAbsent(f.globalKey, () => f);
  }
  if (all.length < 2) return false;
  // Exact labels need each copy's streams: list results are replaced by the full item where the server answers.
  for (final key in all.keys.toList()) {
    final full = await source.full(all[key]!).catchError((Object _) => null);
    if (full != null) all[key] = full;
  }
  final group =
      groupTitles(
        all.values.toList(),
        roles: {
          for (final i in all.values)
            if (i.libraryGlobalKey != null && i.libraryTitle != null)
              i.libraryGlobalKey!: detectLibraryRole(i.libraryTitle!),
        },
      ).firstWhere(
        (g) => g.copies.any((c) => c.item.globalKey == item.globalKey),
        orElse: () => TitleGroup.single(item, role: NgLibraryRole.standard),
      );
  final options = ngVersionOptions(group);
  final picks = ngVersionPicks(options, ngStartOption(options));
  if (picks.length < 2 || !context.mounted) return false;
  final option = await showNgVersionPicker(context, picks: picks);
  if (option != null && context.mounted) {
    await promptAndPlayVersion(context, option.copy, presetVersionIndex: option.mediaIndex);
  }
  return true;
}

/// Opens the More panel (S2 more-panel) for the app's item menu and completes with the picked value.
Future<String?> showNgMorePanel(
  BuildContext context, {
  required String title,
  required NgMoreInfo info,
  required List<MediaMenuChoice> choices,
}) => showNgOverlay<String>(
  context,
  name: 'ng-more-panel',
  dim: NgKit.sheetDim,
  motion: NgOverlayMotion.fromRight,
  builder: (_) => NgMorePanel(title: title, info: info, choices: choices),
);

/// The More panel: the item menu in two columns of sections (Play and Your library on the left; Details, Share
/// and Manage on the right), on a side panel 524 wide.
class NgMorePanel extends StatelessWidget {
  const NgMorePanel({super.key, required this.title, required this.info, required this.choices});

  final String title;
  final NgMoreInfo info;
  final List<MediaMenuChoice> choices;

  static const double width = 524;
  static const double columnWidth = 241;
  static const double listTop = 82;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final s = t.ng.s3c.detail;
    final shown = [
      for (final c in choices)
        if (!info.onPage.contains(c.value)) c,
    ];
    // The board's order within each section; entries it does not list keep the menu's order after them.
    int rank(MediaMenuChoice c) {
      if (info.onEpisodeDetails != null && c.value == NgMoreInfo.episodeDetailsValue) return -1;
      final i = _order.indexOf(c.value);
      return i < 0 ? _order.length + choices.indexOf(c) : i;
    }

    shown.sort((a, b) => rank(a).compareTo(rank(b)));
    // Focus starts on the first entry in reading order: down the left column, then the right.
    String? focusValue;
    for (final section in NgMoreSection.values) {
      focusValue = shown.where((c) => ngMoreEntry(c.value).section == section).firstOrNull?.value;
      if (focusValue != null) break;
    }
    final bySection = <NgMoreSection, List<Widget>>{};
    for (final c in shown) {
      final entry = ngMoreEntry(c.value);
      final end = switch (c.value) {
        'rate' => NgRowEnd.value(
          info.userRating == null ? s.notRated : s.ratedOutOf10(n: info.userRating!.round()),
          chevron: false,
        ),
        'fileinfo' when info.copies > 1 => NgRowEnd.value(s.copies(n: info.copies), chevron: false),
        _ => null,
      };
      final isEpisodeDetails = info.onEpisodeDetails != null && c.value == NgMoreInfo.episodeDetailsValue;
      (bySection[entry.section] ??= []).add(
        NgRow(
          key: ValueKey('ng-more-${c.value}'),
          label: isEpisodeDetails
              ? s.moreEpisodeDetails
              : entry.label ?? (c.label == t.matchScreen.fixMatch ? s.fixMatch : c.label),
          // One menu value covers both ways; a title already on the watchlist offers its removal, not a plus.
          icon: isEpisodeDetails
              ? 'info'
              : c.value == 'toggle_watchlist' && c.label == t.explore.removeFromWatchlist
              ? 'x'
              : entry.glyph,
          end: end,
          small: true,
          destructive: c.destructive,
          autofocus: c.value == focusValue,
          width: columnWidth,
          onPressed: () => Navigator.of(context).pop(c.value),
        ),
      );
    }
    String heading(NgMoreSection section) => switch (section) {
      NgMoreSection.play => s.sectionPlay,
      NgMoreSection.library => s.sectionLibrary,
      NgMoreSection.details => s.sectionDetails,
      NgMoreSection.share => s.sectionShare,
      NgMoreSection.manage => s.sectionManage,
    };
    Widget column(List<NgMoreSection> sections) {
      final children = <Widget>[];
      for (final section in sections) {
        final rows = bySection[section];
        if (rows == null || rows.isEmpty) continue;
        children.add(
          Padding(
            padding: EdgeInsets.only(left: 11, top: children.isEmpty ? 0 : 14, bottom: 4),
            child: NgGroupLabel(heading(section)),
          ),
        );
        children.addAll(rows);
      }
      return NgSheetList(children: children);
    }

    return Stack(
      children: [
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: width,
          child: NgSurfaceBox(
            sheet: true,
            over: NgSurfaceOver.page,
            child: Stack(
              children: [
                Positioned(
                  left: 25,
                  right: 25,
                  top: 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NgPanelTitle(title),
                      const SizedBox(height: 4),
                      Text(
                        info.subtitle,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: NgKit.text(13, 18, tokens.textSecondary, weight: FontWeight.w500, tabular: true),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 14,
                  width: columnWidth,
                  top: listTop,
                  bottom: 44,
                  child: column(const [NgMoreSection.play, NgMoreSection.library]),
                ),
                Positioned(
                  left: 14 + columnWidth + 14,
                  width: columnWidth,
                  top: listTop,
                  bottom: 44,
                  child: column(const [NgMoreSection.details, NgMoreSection.share, NgMoreSection.manage]),
                ),
                Positioned(left: 25, bottom: 15, child: NgKeyHints(ngBackCloses())),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
