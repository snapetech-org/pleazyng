import '../../../widgets/video_controls/widgets/performance_overlay/performance_overlay.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../theme/mono_theme.dart' show MonoPalette, monoTheme;
import '../../../database/app_database.dart';
import '../../../focus/transport_keys.dart';
import '../../../i18n/strings.g.dart';
import '../../../media/ids.dart';
import '../../../media/media_item.dart';
import '../../../media/media_item_types.dart';
import '../../../media/media_item_labels.dart';
import '../../../media/media_kind.dart';
import '../../../media/media_source_info.dart';
import '../../../media/media_version.dart';
import '../../../models/transcode_quality_preset.dart';
import '../../../mpv/mpv.dart';
import '../../../providers/multi_server_provider.dart';
import '../../../providers/playback_state_provider.dart';
import '../../../screens/video_player_screen.dart';
import '../../../services/episode_file_boundaries.dart';
import '../../../services/fullscreen_state_manager.dart';
import '../../../services/playback_initialization_types.dart';
import '../../../services/playback_subtitle_resolver.dart';
import '../../../services/player_sync_offsets.dart';
import '../../../services/scoped_player_prefs.dart';
import '../../../services/scrub_preview_source.dart';
import '../../../services/settings_service.dart';
import '../../../services/sleep_timer_service.dart';
import '../../../services/track_selection_service.dart';
import '../../../utils/error_message_utils.dart';
import '../../../utils/formatters.dart';
import '../../../utils/media_image_helper.dart';
import '../../../utils/provider_extensions.dart';
import '../../../utils/resolution_label.dart';
import 'ng_player_drawer.dart';
import '../../../utils/snackbar_helper.dart';
import '../../../utils/track_label_builder.dart';
import '../../../utils/quality_preset_labels.dart';
import '../../../widgets/overlay_sheet.dart';
import '../../../widgets/video_controls/helpers/track_filter_helper.dart';
import '../../../widgets/video_controls/models/track_controls_state.dart';
import '../../../widgets/video_controls/playback_extras_loader.dart';
import '../../../widgets/video_controls/sheets/subtitle_search_sheet.dart';
import '../../../widgets/video_controls/sheets/subtitle_style_sheet.dart';
import '../../../widgets/video_controls/sheets/track_sheet.dart';
import '../../../widgets/video_controls/sheets/version_quality_sheet.dart';
import '../../../widgets/video_controls/sheets/video_settings_sheet.dart';
import '../../../widgets/video_controls/video_controls.dart';
import '../../../widgets/video_controls/widgets/sync_offset_control.dart';
import '../../core/detail/ng_versions.dart';
import '../../core/media/ng_format.dart';
import '../../core/player/ng_player_model.dart';
import '../home/ng_captions.dart';
import '../../../focus/back_press.dart';
import '../kit/ng_dialogs.dart' show showNgChoiceSheet;
import '../kit/ng_kit_theme.dart';
import '../kit/ng_overlays.dart';
import '../settings/pages/ng_set_subtitle_style.dart';
import '../parts/ng_art.dart';
import '../theme/ng_classic_theme.dart';
import '../theme/ng_tokens.dart';
import 'ng_track_dialogs.dart' show ngInkTheme;
import 'ng_live_osd.dart';
import 'ng_player_osd.dart';
import 'ng_player_more.dart';
import 'ng_version_quality.dart';
import 'ng_player_panels.dart';
import '../kit/ng_transient.dart' show NgRaisesToasts;

/// Adapts [PlexVideoControls] for the TV [NgPlayerOsd] hook when eligible, or returns `null` to keep
/// [defaultControls].
///
/// Live TV gets its own overlay ([NgLiveOsd]). Watch Together and restricted playback use the NG overlay too, locked
/// (no play, pause or seeking) when the viewer has no say over playback.
Widget? ngPlayerControlsBuilder(BuildContext context, Widget defaultControls) {
  if (defaultControls is! PlexVideoControls) return null;
  // Watch Together and restricted playback get the NG overlay too: [NgPlayerState.locked] switches play, pause and
  // seeking off when the viewer has no say (the host decides).
  return NgPlayerControlsHost(controls: defaultControls);
}

// ---------------------------------------------------------------------------------------------------------------
// Pure state mapping helpers (tested directly without a real Player)
// ---------------------------------------------------------------------------------------------------------------

/// Maps a server/chapter [MediaMarker] type to the NG [NgSkipKind], or `null` when unsupported.
NgSkipKind? ngSkipKindForMarker(MediaMarker marker) {
  if (marker.isCredits) return NgSkipKind.credits;
  if (marker.isCommercial) return NgSkipKind.commercial;
  return switch (marker.type.trim().toLowerCase()) {
    'recap' => NgSkipKind.recap,
    'intro' => NgSkipKind.intro,
    _ => null,
  };
}

/// Resolves the viewer's configured [SkipMarkerMode] for [marker], matching `PlexVideoControls._skipModeFor`.
SkipMarkerMode ngSkipModeForMarker(MediaMarker marker, SettingsService settings) {
  if (marker.isCommercial) return settings.read(SettingsService.skipAdsMode);
  if (marker.isCredits) return settings.read(SettingsService.skipCreditsMode);
  return settings.read(SettingsService.skipIntroMode);
}

/// Whether [marker] is a credits marker reaching within 1 second of [duration].
bool ngMarkerRunsToEnd(MediaMarker marker, Duration duration) =>
    marker.isCredits && duration > Duration.zero && (duration - marker.endTime).inMilliseconds <= 1000;

/// Resolves the active [MediaMarker] and [NgSkipOffer] at [position], honouring skip-mode settings and
/// end-of-item credits rules.
({MediaMarker marker, NgSkipOffer offer})? ngResolveActiveSkipOffer({
  required List<MediaMarker> markers,
  required Duration position,
  required Duration duration,
  required SkipMarkerMode Function(MediaMarker marker) modeForMarker,
  bool hasCompletionTarget = true,
}) {
  for (final marker in markers) {
    final kind = ngSkipKindForMarker(marker);
    if (kind == null) continue;
    if (modeForMarker(marker) == SkipMarkerMode.off) continue;
    if (ngMarkerRunsToEnd(marker, duration) && !hasCompletionTarget) continue;
    if (!marker.containsPosition(position)) continue;
    return (
      marker: marker,
      offer: NgSkipOffer(kind: kind, end: marker.endTime, shownFrom: marker.startTime, shownUntil: marker.endTime),
    );
  }
  return null;
}

// ignore: unused-code
/// Maps [markers] to the active [NgSkipOffer] at [position], or `null` when none should show.
NgSkipOffer? ngMapSkipOffer({
  required List<MediaMarker> markers,
  required Duration position,
  required Duration duration,
  required SkipMarkerMode Function(MediaMarker marker) modeForMarker,
  bool hasCompletionTarget = true,
}) => ngResolveActiveSkipOffer(
  markers: markers,
  position: position,
  duration: duration,
  modeForMarker: modeForMarker,
  hasCompletionTarget: hasCompletionTarget,
)?.offer;

/// The synopsis the pause panel shows: the item's own summary, none when it is empty or a hide-spoilers episode.
String? ngPauseSummary(MediaItem metadata, {required bool hideSpoilers}) {
  final text = metadata.summary?.trim();
  if (text == null || text.isEmpty) return null;
  if (hideSpoilers && metadata.shouldHideSpoiler) return null;
  return text;
}

/// A track's second line, unless the first already says it ("English [SRT]" needs no "SRT" after it).
String? ngTrackDetail(String label, String? detail) {
  final word = detail?.trim() ?? '';
  if (word.isEmpty) return null;
  return label.toLowerCase().contains(word.toLowerCase()) ? null : detail;
}

/// Maps server [chapters] into [NgPlayerChapter] entries, falling back to a localized chapter number when untitled.
/// The number is the chapter's place in the list: servers count their own index from 0 or from 1.
List<NgPlayerChapter> ngMapChapters(List<MediaChapter> chapters) => [
  for (var i = 0; i < chapters.length; i++)
    NgPlayerChapter(
      start: chapters[i].startTime,
      title: (chapters[i].title?.trim().isNotEmpty ?? false)
          ? chapters[i].title!.trim()
          : t.common.chapterNumber(number: i + 1),
      thumbPath: (chapters[i].thumb?.trim().isNotEmpty ?? false) ? chapters[i].thumb!.trim() : null,
    ),
];

/// Maps source audio tracks (or native fallback tracks when source tracks are absent) to [NgPlayerTrack] rows.
List<NgPlayerTrack> ngMapAudioTracks({
  required List<MediaAudioTrack> sourceTracks,
  int? selectedSourceStreamId,
  bool isTranscoding = false,
  List<AudioTrack> nativeTracks = const [],
  AudioTrack? selectedNativeTrack,
}) {
  if (sourceTracks.isNotEmpty) {
    final int? selectedId;
    final hasExplicitId =
        selectedSourceStreamId != null && sourceTracks.any((track) => track.id == selectedSourceStreamId);
    final hasNativeSelection =
        selectedNativeTrack != null &&
        selectedNativeTrack.id != AudioTrack.auto.id &&
        selectedNativeTrack.id != AudioTrack.off.id;
    if (!isTranscoding && hasNativeSelection) {
      selectedId =
          playingSourceAudioTrack(
            selectedMpvTrack: selectedNativeTrack,
            mpvTracks: nativeTracks,
            sourceTracks: sourceTracks,
          )?.id ??
          (hasExplicitId ? selectedSourceStreamId : sourceTracks.where((track) => track.selected).firstOrNull?.id);
    } else if (hasExplicitId) {
      selectedId = selectedSourceStreamId;
    } else {
      selectedId = sourceTracks.where((track) => track.selected).firstOrNull?.id;
    }

    return [
      for (final track in sourceTracks)
        () {
          final label = track.label;
          return NgPlayerTrack(
            id: track.id.toString(),
            label: label.primary,
            detail: ngTrackDetail(label.primary, label.secondary),
            selected: track.id == selectedId,
          );
        }(),
    ];
  }

  final filtered = TrackFilterHelper.filterTracks<AudioTrack>(nativeTracks);
  return [
    for (var i = 0; i < filtered.length; i++)
      () {
        final track = filtered[i];
        final label = TrackLabelBuilder.audioLabel(
          title: track.title,
          language: track.language,
          codec: track.codec,
          codecProfile: track.codecProfile,
          channels: track.channelsCount,
          index: i,
        );
        return NgPlayerTrack(
          id: track.id,
          label: label.primary,
          detail: ngTrackDetail(label.primary, label.secondary),
          selected: selectedNativeTrack != null && selectedNativeTrack.id == track.id,
        );
      }(),
  ];
}

/// Maps source subtitle tracks (or native fallback tracks) to [NgPlayerTrack] rows, excluding the synthetic Off row
/// rendered by [NgTracksSheet].
List<NgPlayerTrack> ngMapSubtitleTracks({
  required List<MediaSubtitleTrack> sourceTracks,
  PlaybackSourceSubtitleChoice? selectedChoice,
  bool burnsSelectedSubtitle = false,
  List<SubtitleTrack> nativeTracks = const [],
  SubtitleTrack? selectedNativeTrack,
}) {
  if (sourceTracks.isNotEmpty) {
    final int? selectedId;
    if (burnsSelectedSubtitle) {
      selectedId = selectedChoice == null
          ? sourceTracks.where((track) => track.selected).firstOrNull?.id
          : (selectedChoice.isOff ? null : selectedChoice.sourceStreamId);
    } else if (selectedNativeTrack != null) {
      if (selectedNativeTrack.id == SubtitleTrack.off.id) {
        selectedId = null;
      } else {
        selectedId =
            findPlexTrackForMpvSubtitle(selectedNativeTrack, sourceTracks, allMpvTracks: nativeTracks)?.id ??
            (selectedChoice?.isOff == true ? null : selectedChoice?.sourceStreamId);
      }
    } else if (selectedChoice != null) {
      selectedId = selectedChoice.isOff ? null : selectedChoice.sourceStreamId;
    } else {
      selectedId = sourceTracks.where((track) => track.selected).firstOrNull?.id;
    }

    return [
      for (var i = 0; i < sourceTracks.length; i++)
        () {
          final track = sourceTracks[i];
          final label = track.labelForIndex(i);
          return NgPlayerTrack(
            id: track.id.toString(),
            label: label.primary,
            detail: ngTrackDetail(label.primary, label.secondary),
            selected: track.id == selectedId,
          );
        }(),
    ];
  }

  final filtered = TrackFilterHelper.filterTracks<SubtitleTrack>(nativeTracks);
  return [
    for (var i = 0; i < filtered.length; i++)
      () {
        final track = filtered[i];
        final label = TrackLabelBuilder.subtitleLabel(
          title: track.title,
          language: track.language,
          codec: track.codec,
          forced: track.isForced,
          index: i,
        );
        return NgPlayerTrack(
          id: track.id,
          label: label.primary,
          detail: ngTrackDetail(label.primary, label.secondary),
          selected:
              selectedNativeTrack != null &&
              selectedNativeTrack.id != SubtitleTrack.off.id &&
              selectedNativeTrack.id == track.id,
        );
      }(),
  ];
}

String? _versionResolutionLabel(MediaVersion version) {
  final res = ngResolutionOf(version);
  if (res != null) return ngResolutionWord(res);
  final raw = version.videoResolution?.trim();
  if (raw == null || raw.isEmpty) return null;
  return resolutionDisplayLabel(raw);
}

MediaVersion? _selectedVersion(MediaItem metadata, List<MediaVersion> availableVersions, int selectedMediaIndex) {
  final versions = availableVersions.isNotEmpty
      ? availableVersions
      : (metadata.mediaVersions ?? const <MediaVersion>[]);
  if (versions.isEmpty) return null;
  final index = (selectedMediaIndex >= 0 && selectedMediaIndex < versions.length) ? selectedMediaIndex : 0;
  return versions[index];
}

/// Short label for the active version when more than one copy exists (e.g. `"4K"`), or `null` for single-version titles.
String? ngBuildVersionLabel({
  required MediaItem metadata,
  required List<MediaVersion> availableVersions,
  required int selectedMediaIndex,
}) {
  final versions = availableVersions.isNotEmpty
      ? availableVersions
      : (metadata.mediaVersions ?? const <MediaVersion>[]);
  if (versions.length <= 1) return null;
  final index = (selectedMediaIndex >= 0 && selectedMediaIndex < versions.length) ? selectedMediaIndex : 0;
  final version = versions[index];
  final resLabel = _versionResolutionLabel(version);
  final is3d = ngIs3D(version, libraryTitle: metadata.libraryTitle);
  final techLabel = switch ((resLabel, is3d)) {
    (final r?, true) => '$r${NgCaptions.separator}$ngThreeDWord',
    (final r?, false) => r,
    (null, true) => ngThreeDWord,
    (null, false) => null,
  };
  final name = version.name?.trim();
  if (name != null && name.isNotEmpty) {
    if (techLabel == null) return name;
    final duplicateCount = versions
        .where(
          (candidate) =>
              _versionResolutionLabel(candidate) == resLabel &&
              ngIs3D(candidate, libraryTitle: metadata.libraryTitle) == is3d,
        )
        .length;
    if (duplicateCount > 1) return name;
  }
  return techLabel ?? version.displayLabel;
}

/// The playing audio for the facts line: the language, the codec once and the channel layout last
/// ("Japanese FLAC 2.0"). Repeated words drop, and a channel word (Stereo, Mono) goes when the layout is numeric.
String ngAudioFactsSummary(NgPlayerTrack track) {
  final words = <String>[
    ...track.label.split(RegExp(r'\s+')),
    ...(track.detail ?? '').replaceAll(NgCaptions.separator, ' ').split(RegExp(r'\s+')),
  ].where((w) => w.isNotEmpty).toList();
  final layout = RegExp(r'^\d\.\d$');
  final numeric = words.where(layout.hasMatch).toList();
  final seen = <String>{};
  final kept = <String>[];
  for (final word in words) {
    if (layout.hasMatch(word)) continue;
    if (numeric.isNotEmpty && const {'stereo', 'mono', 'surround'}.contains(word.toLowerCase())) continue;
    if (seen.add(word.toLowerCase())) kept.add(word);
  }
  if (numeric.isNotEmpty) kept.add(numeric.first);
  return kept.join(' ');
}

/// Builds the facts line under the title (e.g. `"4K · HDR10 · English TrueHD 7.1"` or `"S2 E4 · Title · ..."`).
String ngBuildPlayerFacts({
  required MediaItem metadata,
  required List<MediaVersion> availableVersions,
  required int selectedMediaIndex,
  List<NgPlayerTrack> audio = const [],
}) {
  final parts = <String>[];
  if (metadata.kind == MediaKind.episode) {
    if (metadata.parentIndex != null && metadata.index != null) {
      parts.add(t.ng.seasonEpisode(season: metadata.parentIndex!, episode: metadata.index!));
    }
    final episodeTitle = metadata.title?.trim();
    if (episodeTitle != null && episodeTitle.isNotEmpty) {
      parts.add(episodeTitle);
    }
  }

  final version = _selectedVersion(metadata, availableVersions, selectedMediaIndex);
  if (version != null) {
    final format = NgCopyFormat.of(version, libraryTitle: metadata.libraryTitle);
    final resLabel = _versionResolutionLabel(version);
    if (resLabel != null) parts.add(resLabel);
    if (format.is3D) parts.add(ngThreeDWord);
    if (format.dynamicRange != null) {
      final rangeWord = ngRangeWord(format, version);
      if (rangeWord != null) parts.add(rangeWord);
    }
  }

  final selectedAudio = audio.where((track) => track.selected).firstOrNull;
  if (selectedAudio != null) {
    final summary = ngAudioFactsSummary(selectedAudio);
    if (summary.isNotEmpty) parts.add(summary);
  } else if (version != null) {
    final audioWords = ngAudioWords(version);
    if (audioWords != null && audioWords.isNotEmpty) parts.add(audioWords);
  }

  return parts.join(NgCaptions.separator);
}

/// Maps loaded queue [items] into [NgQueueEntry] items for the strip's Up Next tab.
List<NgQueueEntry> ngMapQueue({
  required List<MediaItem> items,
  int? Function(MediaItem item)? queueItemIdFor,
  int? currentQueueItemId,
}) {
  if (items.isEmpty) return const [];
  final currentIndex = currentQueueItemId == null || queueItemIdFor == null
      ? -1
      : items.indexWhere((item) => queueItemIdFor(item) == currentQueueItemId);
  final visible = currentIndex >= 0 ? items.skip(currentIndex + 1) : items;
  return [
    for (final item in visible)
      NgQueueEntry(
        id: queueItemIdFor?.call(item)?.toString() ?? item.globalKey,
        title: (item.title?.trim().isNotEmpty ?? false) ? item.title!.trim() : item.displayTitle,
        subtitle: formatQueueItemSubtitle(item),
        thumbPath: item.thumbPath ?? item.posterThumb(),
      ),
  ];
}

// ---------------------------------------------------------------------------------------------------------------
// Host widget + command adapter
// ---------------------------------------------------------------------------------------------------------------

enum _NgPlayerPanel { none, tracks, chapters }

/// Hosts [NgPlayerOsd] and its overlay panels against a configured [PlexVideoControls] widget.
class NgPlayerControlsHost extends StatefulWidget {
  const NgPlayerControlsHost({super.key, required this.controls});

  final PlexVideoControls controls;

  @override
  State<NgPlayerControlsHost> createState() => _NgPlayerControlsHostState();
}

class _NgPlayerControlsHostState extends State<NgPlayerControlsHost> with NgRaisesToasts {
  static const Duration _positionPublishInterval = Duration(milliseconds: 250);

  late final ValueNotifier<NgPlayerState> _state;

  /// On its own, so the position ticks of [_state] do not rebuild the Up next card's slot.
  final ValueNotifier<NgUpNext?> _upNext = ValueNotifier(null);
  late final _AdapterPlayerCommands _commands;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<double>? _rateSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<bool>? _bufferingSub;
  StreamSubscription<Tracks>? _tracksSub;
  StreamSubscription<TrackSelection>? _trackSub;

  Timer? _positionThrottleTimer;
  DateTime? _lastPositionPublishAt;

  Timer? _autoSkipTimer;
  MediaMarker? _autoSkipMarker;
  MediaMarker? _declinedMarker;
  bool _autoSkipScheduled = false;

  SettingsService? _settingsService;
  Listenable? _skipSettingsListenable;
  PlaybackStateProvider? _playbackState;

  List<MediaChapter> _chapters = const [];
  List<MediaMarker> _markers = const [];
  List<MediaChapter> _unclippedChapters = const [];
  bool _isLoadingExtras = false;
  String? _extrasLoadKey;

  _NgPlayerPanel _panel = _NgPlayerPanel.none;
  FocusNode? _tracksReturnFocus;
  final FocusNode _tracksPanelNode = FocusNode(debugLabel: 'ng-tracks-panel');

  @override
  void initState() {
    super.initState();
    _commands = _AdapterPlayerCommands(this);
    _chapters = const [];
    _markers = const [];
    _unclippedChapters = _chapters;
    _state = ValueNotifier<NgPlayerState>(_buildSnapshot());
    _subscribePlayer(widget.controls.player);
    widget.controls.hasFirstFrame?.addListener(_onFirstFrameChanged);
    _attachSettings();
    unawaited(_loadPlaybackExtras());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    PlaybackStateProvider? nextPlaybackState;
    try {
      nextPlaybackState = context.read<PlaybackStateProvider>();
    } catch (_) {
      nextPlaybackState = null;
    }
    if (!identical(nextPlaybackState, _playbackState)) {
      _playbackState?.removeListener(_onPlaybackStateChanged);
      _playbackState = nextPlaybackState;
      _playbackState?.addListener(_onPlaybackStateChanged);
      _publishState();
    }
  }

  @override
  void didUpdateWidget(covariant NgPlayerControlsHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldControls = oldWidget.controls;
    final nextControls = widget.controls;

    if (!identical(oldControls.hasFirstFrame, nextControls.hasFirstFrame)) {
      oldControls.hasFirstFrame?.removeListener(_onFirstFrameChanged);
      nextControls.hasFirstFrame?.addListener(_onFirstFrameChanged);
    }

    if (!identical(oldControls.player, nextControls.player)) {
      _cancelPlayerSubscriptions();
      _positionThrottleTimer?.cancel();
      _positionThrottleTimer = null;
      _lastPositionPublishAt = null;
      _cancelAutoSkip();
      _subscribePlayer(nextControls.player);
    }

    if (oldControls.metadata.globalKey != nextControls.metadata.globalKey ||
        oldControls.isEpisodeSegment != nextControls.isEpisodeSegment) {
      _cancelAutoSkip();
      _chapters = const [];
      _markers = const [];
      _declinedMarker = null;
      _unclippedChapters = _chapters;
      unawaited(_loadPlaybackExtras());
    }

    _publishState();
  }

  @override
  void dispose() {
    _tracksPanelNode.dispose();
    _cancelPlayerSubscriptions();
    _positionThrottleTimer?.cancel();
    _positionThrottleTimer = null;
    _cancelAutoSkip();
    widget.controls.hasFirstFrame?.removeListener(_onFirstFrameChanged);
    _skipSettingsListenable?.removeListener(_onSettingsChanged);
    _playbackState?.removeListener(_onPlaybackStateChanged);
    _state.dispose();
    _upNext.dispose();
    super.dispose();
  }

  void _attachSettings() {
    final immediate = SettingsService.instanceOrNull;
    if (immediate != null) {
      _bindSettings(immediate);
      return;
    }
    unawaited(
      SettingsService.getInstance()
          .then((service) {
            if (mounted) _bindSettings(service);
          })
          .catchError((Object _) {}),
    );
  }

  void _bindSettings(SettingsService service) {
    if (identical(_settingsService, service)) return;
    _skipSettingsListenable?.removeListener(_onSettingsChanged);
    _settingsService = service;
    final listenable = service.listenableOfAll([
      SettingsService.skipIntroMode,
      SettingsService.skipCreditsMode,
      SettingsService.skipAdsMode,
      SettingsService.autoSkipDelay,
      SettingsService.showFinishTime,
      SettingsService.showChapterMarkersOnTimeline,
      SettingsService.showPerformanceOverlay,
      SettingsService.autoHidePerformanceOverlay,
    ]);
    _skipSettingsListenable = listenable;
    listenable.addListener(_onSettingsChanged);
    _publishState();
  }

  void _subscribePlayer(Player player) {
    _positionSub = player.streams.position.listen(_onPosition);
    _rateSub = player.streams.rate.listen((_) => _publishState());
    _durationSub = player.streams.duration.listen((_) => _publishState());
    _playingSub = player.streams.playing.listen((_) => _publishState());
    _bufferingSub = player.streams.buffering.listen((_) => _publishState());
    _tracksSub = player.streams.tracks.listen((_) => _publishState());
    _trackSub = player.streams.track.listen((_) => _publishState());
  }

  void _cancelPlayerSubscriptions() {
    _positionSub?.cancel();
    _durationSub?.cancel();
    _rateSub?.cancel();
    _playingSub?.cancel();
    _bufferingSub?.cancel();
    _tracksSub?.cancel();
    _trackSub?.cancel();
    _positionSub = null;
    _durationSub = null;
    _rateSub = null;
    _playingSub = null;
    _bufferingSub = null;
    _tracksSub = null;
    _trackSub = null;
  }

  void _onPosition(Duration _) {
    final now = DateTime.now();
    if (_lastPositionPublishAt == null || now.difference(_lastPositionPublishAt!) >= _positionPublishInterval) {
      _positionThrottleTimer?.cancel();
      _positionThrottleTimer = null;
      _lastPositionPublishAt = now;
      _publishState();
      return;
    }
    if (_positionThrottleTimer != null) return;
    final remaining = _positionPublishInterval - now.difference(_lastPositionPublishAt!);
    _positionThrottleTimer = Timer(remaining, () {
      _positionThrottleTimer = null;
      if (!mounted) return;
      _lastPositionPublishAt = DateTime.now();
      _publishState();
    });
  }

  void _onSettingsChanged() {
    if (!mounted) return;
    _publishState();
    setState(() {});
  }

  Widget _statistics(bool visible) {
    final settings = _settingsService;
    if (settings == null ||
        !settings.read(SettingsService.showPerformanceOverlay) ||
        (!visible && settings.read(SettingsService.autoHidePerformanceOverlay))) {
      return const SizedBox.shrink();
    }
    final c = widget.controls;
    return Positioned(
      top: visible ? 86 : 16,
      left: 16,
      right: 16,
      bottom: visible ? 120 : 16,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment.topLeft,
          child: PlayerPerformanceOverlay(
            player: c.player,
            active: true,
            isLive: c.isLive,
            sourceDisplayCriteria: c.sourceDisplayCriteria,
            isTranscoding: c.isLive || c.isOfflinePlayback ? null : c.isTranscoding,
          ),
        ),
      ),
    );
  }

  void _onPlaybackStateChanged() => _publishState();

  void _onFirstFrameChanged() => _publishState();

  Future<void> _loadPlaybackExtras({bool forceRefresh = false}) async {
    final controls = widget.controls;
    if (controls.isLive) return;
    final loadKey = controls.metadata.globalKey;
    if (_isLoadingExtras && _extrasLoadKey == loadKey) return;
    _isLoadingExtras = true;
    _extrasLoadKey = loadKey;

    final metadata = controls.metadata;
    final serverId = metadata.serverId;
    final client = serverId != null ? context.tryGetMediaClientForServer(ServerId(serverId)) : null;
    AppDatabase? database;
    try {
      database = context.read<AppDatabase>();
    } catch (_) {
      database = null;
    }

    try {
      if (database == null) return;
      final extras = await VideoControlsPlaybackExtrasLoader(
        metadata: metadata,
        database: database,
        client: client,
      ).load(forceRefresh: forceRefresh);
      if (extras != null && mounted && widget.controls.metadata.globalKey == loadKey) {
        _applyPlaybackExtras(extras);
      }
    } finally {
      if (_extrasLoadKey == loadKey) _isLoadingExtras = false;
    }
  }

  void _applyPlaybackExtras(PlaybackExtras extras) {
    if (!mounted) return;
    final controls = widget.controls;
    _unclippedChapters = extras.chapters;
    final presented = controls.isEpisodeSegment
        ? EpisodeFileBounds.clipExtras(
            extras,
            startMs: -controls.player.timelineOffset.inMilliseconds,
            durationMs: controls.player.state.duration.inMilliseconds,
          )
        : extras;
    _chapters = presented.chapters;
    _markers = presented.markers;
    _publishState();
  }

  SkipMarkerMode _skipModeFor(MediaMarker marker) {
    final settings = _settingsService ?? SettingsService.instanceOrNull;
    if (settings == null) return SkipMarkerMode.button;
    return ngSkipModeForMarker(marker, settings);
  }

  bool get _hasCompletionTarget => widget.controls.onNext != null || widget.controls.onReachedEnd != null;

  ({MediaMarker marker, NgSkipOffer offer})? _resolveCurrentSkip() {
    final hasFirstFrame = widget.controls.hasFirstFrame?.value ?? true;
    if (!hasFirstFrame || _markers.isEmpty) return null;
    final playerState = widget.controls.player.state;
    final current = ngResolveActiveSkipOffer(
      markers: _markers,
      position: playerState.position,
      duration: playerState.duration,
      modeForMarker: _skipModeFor,
      hasCompletionTarget: _hasCompletionTarget,
    );
    if (_declinedMarker != null && current?.marker == _declinedMarker) return null;
    _declinedMarker = null;
    return current;
  }

  void _declineSkip() {
    _declinedMarker = _resolveCurrentSkip()?.marker;
    _cancelAutoSkip();
    _publishState();
  }

  void _syncAutoSkip(({MediaMarker marker, NgSkipOffer offer})? active) {
    if (active == null) {
      _cancelAutoSkip();
      return;
    }
    final mode = _skipModeFor(active.marker);
    if (mode != SkipMarkerMode.auto) {
      _cancelAutoSkip();
      return;
    }
    if (_autoSkipMarker == active.marker && (_autoSkipTimer != null || _autoSkipScheduled)) return;

    _cancelAutoSkip();
    _autoSkipMarker = active.marker;
    final settings = _settingsService ?? SettingsService.instanceOrNull;
    final delaySeconds = settings?.read(SettingsService.autoSkipDelay) ?? SettingsService.autoSkipDelay.defaultValue;
    if (delaySeconds <= 0) {
      _autoSkipScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _autoSkipScheduled = false;
        if (mounted && _autoSkipMarker == active.marker) {
          _commands._performSkip(autoSkipped: true);
        }
      });
      return;
    }
    _autoSkipTimer = Timer(Duration(seconds: delaySeconds), () {
      _autoSkipTimer = null;
      if (!mounted || _autoSkipMarker != active.marker) return;
      _commands._performSkip(autoSkipped: true);
    });
  }

  void _cancelAutoSkip() {
    _autoSkipTimer?.cancel();
    _autoSkipTimer = null;
    _autoSkipMarker = null;
    _autoSkipScheduled = false;
  }

  NgPlayerState _buildSnapshot() {
    final controls = widget.controls;
    final metadata = controls.metadata;
    final playerState = controls.player.state;
    // ignore: invalid_use_of_visible_for_testing_member
    final versionQuality = effectiveVersionQualityControls(
      isOfflinePlayback: controls.isOfflinePlayback,
      availableVersions: controls.availableVersions,
      serverSupportsTranscoding: controls.serverSupportsTranscoding,
      isTranscoding: controls.isTranscoding,
      sourceAudioTracks: controls.sourceAudioTracks,
      selectedAudioStreamId: controls.selectedAudioStreamId,
      sourceSubtitleTracks: controls.sourceSubtitleTracks,
      selectedSubtitleChoice: controls.selectedSubtitleChoice,
    );
    final burnsSelectedSubtitle = PlaybackSubtitleResolver.burnsCurrentSelection(
      isTranscoding: controls.isTranscoding,
      isLive: controls.isLive,
      choice: versionQuality.selectedSubtitleChoice,
      sidecars: controls.sourceSubtitleSidecars,
    );

    final audio = ngMapAudioTracks(
      sourceTracks: versionQuality.sourceAudioTracks,
      selectedSourceStreamId: versionQuality.selectedAudioStreamId,
      isTranscoding: versionQuality.isTranscoding,
      nativeTracks: playerState.tracks.audio,
      selectedNativeTrack: playerState.track.audio,
    );
    final subtitles = ngMapSubtitleTracks(
      sourceTracks: versionQuality.sourceSubtitleTracks,
      selectedChoice: versionQuality.selectedSubtitleChoice,
      burnsSelectedSubtitle: burnsSelectedSubtitle,
      nativeTracks: playerState.tracks.subtitle,
      selectedNativeTrack: playerState.track.subtitle,
    );
    final chapters = ngMapChapters(_chapters);
    final settings = _settingsService ?? SettingsService.instanceOrNull;
    final activeSkip = _resolveCurrentSkip();
    _syncAutoSkip(activeSkip);

    final playbackState = _playbackState;
    final queue = (playbackState != null && playbackState.isQueueActive && controls.canNavigateMediaItems)
        ? ngMapQueue(
            items: playbackState.loadedItems,
            queueItemIdFor: playbackState.playQueueItemIdFor,
            currentQueueItemId: playbackState.currentPlayQueueItemID,
          )
        : const <NgQueueEntry>[];

    return NgPlayerState(
      title: metadata.displayTitle,
      logoPath: metadata.clearLogoPath,
      facts: ngBuildPlayerFacts(
        metadata: metadata,
        availableVersions: controls.availableVersions,
        selectedMediaIndex: controls.selectedMediaIndex,
        audio: audio,
      ),
      position: playerState.position,
      duration: playerState.duration,
      rate: playerState.rate,
      playing: playerState.playing,
      buffering: playerState.buffering,
      chapters: chapters,
      versionLabel: ngBuildVersionLabel(
        metadata: metadata,
        availableVersions: controls.availableVersions,
        selectedMediaIndex: controls.selectedMediaIndex,
      ),
      isEpisode: metadata.kind == MediaKind.episode,
      audio: audio,
      subtitles: subtitles,
      fineTune: _buildFineTune(controls, subtitles),
      skip: activeSkip?.offer,
      summary: ngPauseSummary(metadata, hideSpoilers: settings?.read(SettingsService.hideSpoilers) ?? false),
      promptOpen: controls.playNextFocusNode != null || controls.playbackPromptOpen,
      // Up Next is rendered by VideoPlayerScreen (VideoPlayerPlayNextOverlay), not by PlexVideoControls.
      upNext: null,
      queue: queue,
      canPrevious: controls.onPrevious != null && controls.canNavigateMediaItems && !controls.isLive,
      canNext: controls.onNext != null && controls.canNavigateMediaItems && !controls.isLive,
      skipStep: Duration(
        seconds: (_settingsService ?? SettingsService.instanceOrNull)?.read(SettingsService.seekTimeSmall) ?? 10,
      ),
      live: controls.isLive ? _buildLiveInfo(controls) : null,
      locked: !controls.canControl,
      notice: controls.canControl ? null : t.ng.s3c.player.osd.hostControls,
      canStop:
          controls.onStop != null &&
          (_settingsService ?? SettingsService.instanceOrNull)?.read(SettingsService.showStopButton) != false,
    );
  }

  NgFineTune _buildFineTune(PlexVideoControls controls, List<NgPlayerTrack> subtitles) {
    final offsets = PlayerSyncOffsets.of(controls.player);
    var supportsSecondary = false;
    var canAudioDelay = false;
    try {
      supportsSecondary = controls.player.supportsSecondarySubtitles;
      canAudioDelay = controls.player.canAdjustAudioDelay;
    } catch (_) {
      // Minimal test fake players may not implement these optional getters.
    }
    String? secondLabel;
    if (supportsSecondary && subtitles.isNotEmpty) {
      final sec = controls.player.state.track.secondarySubtitle;
      if (sec == null || sec.id == 'no') {
        secondLabel = t.ng.s3c.player.panels.subtitlesOff;
      } else {
        final match = subtitles.where((s) => s.id == sec.id).firstOrNull;
        secondLabel =
            match?.label ??
            TrackLabelBuilder.subtitleLabel(
              title: sec.title,
              language: sec.language,
              codec: sec.codec,
              index: 0,
            ).primary;
      }
    }
    return NgFineTune(
      subtitleTiming: formatSyncOffset(offsets.subtitleMs.toDouble()),
      audioTiming: canAudioDelay ? formatSyncOffset(offsets.audioMs.toDouble()) : null,
      secondSubtitle: secondLabel,
    );
  }

  NgLiveInfo _buildLiveInfo(PlexVideoControls controls) {
    final program = controls.liveProgram?.call();
    final epoch = controls.liveTimelineForPosition?.call(controls.player.state.position).playback.epoch;
    final playhead = epoch == null ? null : DateTime.fromMillisecondsSinceEpoch((epoch * 1000).round());
    DateTime? at(int? epoch) => epoch == null ? null : DateTime.fromMillisecondsSinceEpoch(epoch * 1000);
    final series = program?.grandparentTitle;
    final episode = [
      if (program?.parentIndex != null && program?.index != null) 'S${program!.parentIndex} E${program.index}',
      if (series != null && series.isNotEmpty && program != null) program.title,
    ].join(' · ');
    return NgLiveInfo(
      channelName: controls.liveChannelName ?? controls.metadata.displayTitle,
      channelNumber: controls.liveChannelNumber,
      programTitle: program == null ? null : (series != null && series.isNotEmpty ? series : program.title),
      programDetail: episode.isEmpty ? null : episode,
      start: at(program?.beginsAt),
      end: at(program?.endsAt),
      canZap: controls.onLiveChannelStep != null,
      canPick: controls.onOpenLiveChannelPicker != null,
      canTimeshift: controls.onLiveSeekBy != null,
      canRecord: controls.onToggleLiveRecording != null,
      recording: controls.isRecordingLiveStream,
      canJumpToLive: controls.onJumpToLive != null,
      playhead: playhead,
    );
  }

  void _publishState() {
    if (!mounted) return;
    _state.value = _buildSnapshot();
    _upNext.value = _state.value.upNext;
  }

  void _openTracks() {
    if (_panel == _NgPlayerPanel.tracks) return;
    _tracksReturnFocus = FocusManager.instance.primaryFocus;
    setState(() => _panel = _NgPlayerPanel.tracks);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _panel == _NgPlayerPanel.tracks && !_tracksPanelNode.hasFocus) _tracksPanelNode.requestFocus();
    });
  }

  void _openChapters() {
    if (_panel == _NgPlayerPanel.chapters) return;
    setState(() => _panel = _NgPlayerPanel.chapters);
  }

  void _closePanel() {
    if (_panel == _NgPlayerPanel.none) return;
    final wasTracks = _panel == _NgPlayerPanel.tracks;
    final returnFocus = _tracksReturnFocus;
    _tracksReturnFocus = null;
    setState(() => _panel = _NgPlayerPanel.none);
    if (wasTracks && returnFocus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && returnFocus.context != null && returnFocus.canRequestFocus) {
          returnFocus.requestFocus();
        }
      });
    }
  }

  Widget _buildLogoImage(BuildContext context, String path) {
    final provider = ngArtProvider(
      context,
      path: path,
      serverId: widget.controls.metadata.serverId,
      width: NgPlayerLayout.logoBox.width,
      height: NgPlayerLayout.logoBox.height,
      type: ImageType.logo,
    );
    Widget titleFallback() => Text(
      _state.value.title,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: NgKit.text(30, 36, NgTokens.of(context).textPrimary, weight: FontWeight.w700),
    );
    if (provider == null) return titleFallback();
    return Image(
      image: provider,
      fit: BoxFit.contain,
      alignment: Alignment.bottomLeft,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => titleFallback(),
    );
  }

  Widget _buildStripThumbImage(BuildContext context, String path) {
    return NgArt(
      path: path,
      serverId: widget.controls.metadata.serverId,
      width: NgChapterStrip.cardWidth,
      height: NgChapterStrip.cardHeight,
      type: ImageType.thumb,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Video has its own dark scrim, independent of the browser canvas.
    final controls = _buildControls();
    return NgTokens.of(context).light ? Theme(data: monoTheme(MonoPalette.dark), child: controls) : controls;
  }

  Widget _buildControls() {
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: _panel == _NgPlayerPanel.tracks,
            child: widget.controls.isLive
                ? NgLiveOsd(
                    statistics: _statistics,
                    scheduledRecordingControl: widget.controls.scheduledRecordingControl,
                    state: _state,
                    commands: _commands,
                    live: _AdapterLiveCommands(this),
                    suspendFocusReclaim: _panel == _NgPlayerPanel.tracks,
                    onOpenTracks: _openTracks,
                  )
                : NgPlayerOsd(
                    statistics: _statistics,
                    onDismissSkip: _declineSkip,
                    state: _state,
                    commands: _commands,
                    scrubFrameAt: widget.controls.thumbnailDataBuilder,
                    suspendFocusReclaim: _panel == _NgPlayerPanel.tracks,
                    sheetReplacesControls: true,
                    sheetLayer: _panel == _NgPlayerPanel.chapters
                        ? NgChapterStrip(
                            state: _state,
                            commands: _commands,
                            onClose: _closePanel,
                            image: _buildStripThumbImage,
                          )
                        : null,
                    image: _buildLogoImage,
                    onOpenTracks: _openTracks,
                    onOpenChapters: _openChapters,
                  ),
          ),
          if (_panel == _NgPlayerPanel.tracks)
            Positioned.fill(
              // Back, by key or as the system's own (Android turns the remote's Back into a pop of the route), closes
              // only this panel: the gate owns the press from KeyDown to KeyUp so the release never reaches the route.
              child: BackKeyOwner(
                onBack: _closePanel,
                child: Focus(
                  // Holds the remote while the sheet has no row to take it (no tracks yet), so Back still closes it
                  // and the arrows never fall through to Keith's screen node.
                  focusNode: _tracksPanelNode,
                  skipTraversal: true,
                  child: ColoredBox(
                    color: NgKit.sheetDim,
                    child: NgTracksSheet(state: _state, commands: _commands),
                  ),
                ),
              ),
            ),
          ValueListenableBuilder<NgUpNext?>(
            valueListenable: _upNext,
            builder: (context, upNext, _) {
              if (upNext == null) return const SizedBox.shrink();
              return NgUpNextCard.positioned(
                context,
                constraints.biggest,
                NgUpNextCard.commands(upNext: upNext, commands: _commands, image: _buildStripThumbImage),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _AdapterLiveCommands implements NgLiveCommands {
  _AdapterLiveCommands(this._host);

  final _NgPlayerControlsHostState _host;

  PlexVideoControls get _controls => _host.widget.controls;

  @override
  void zap(int delta) => _controls.onLiveChannelStep?.call(delta);

  @override
  void pickChannel() => _controls.onOpenLiveChannelPicker?.call();

  @override
  void seekBy(int seconds) => (_controls.onLiveSeekByWithPreview ?? _controls.onLiveSeekBy)?.call(seconds);

  @override
  void jumpToLive() => _controls.onJumpToLive?.call();

  @override
  void toggleRecording() => _controls.onToggleLiveRecording?.call();
}

class _AdapterPlayerCommands implements NgPlayerCommands {
  _AdapterPlayerCommands(this._host);

  final _NgPlayerControlsHostState _host;

  PlexVideoControls get _controls => _host.widget.controls;

  @override
  void playPause() {
    if (!_controls.canControl) return;
    final handler = _controls.onPlayPauseRequested;
    if (handler != null) {
      unawaited(handler(TransportCommand.toggle));
    } else {
      unawaited(_controls.player.playOrPause());
    }
  }

  @override
  void seekTo(Duration position) {
    if (!_controls.canControl) return;
    unawaited(_seekAndNotify(position));
  }

  Future<void> _seekAndNotify(Duration position) async {
    final requested = _controls.onSeekRequested;
    if (requested != null) {
      await requested(position);
    } else {
      await _controls.player.seek(position);
    }
    _controls.onSeekCompleted?.call(position);
    if (_host.mounted) _host._publishState();
  }

  @override
  void skip() => _performSkip(autoSkipped: false);

  void _performSkip({required bool autoSkipped}) {
    final active = _host._resolveCurrentSkip();
    _host._cancelAutoSkip();
    if (active == null) return;

    final marker = active.marker;
    final runsToEnd = ngMarkerRunsToEnd(marker, _controls.player.state.duration);
    if (runsToEnd) {
      if (!autoSkipped && _controls.onNext != null) {
        _controls.onNext!();
      } else {
        _controls.onReachedEnd?.call(skipAutoPlayCountdown: autoSkipped);
      }
      return;
    }

    seekTo(active.offer.end);
  }

  @override
  void playNext() => _controls.onNext?.call();

  @override
  void playPrevious() => _controls.onPrevious?.call();

  @override
  void stop() => _controls.onStop?.call();

  @override
  void dismissUpNext() {
    // Up Next is managed directly by VideoPlayerScreen.
  }

  @override
  void playQueueEntry(String id) {
    if (!_controls.canNavigateMediaItems) return;
    PlaybackStateProvider? playbackState;
    try {
      playbackState = _host.context.read<PlaybackStateProvider>();
    } catch (_) {
      playbackState = null;
    }
    if (playbackState == null) return;

    final provider = playbackState;
    final item = provider.loadedItems
        .where((candidate) => (provider.playQueueItemIdFor(candidate)?.toString() ?? candidate.globalKey) == id)
        .firstOrNull;
    if (item == null) return;

    final screenState = _host.context.findAncestorStateOfType<VideoPlayerScreenState>();
    screenState?.navigateToQueueItem(item);
  }

  @override
  void selectAudio(String id) {
    final sourceTracks = _controls.sourceAudioTracks;
    final sourceId = int.tryParse(id);
    if (sourceTracks.isNotEmpty && sourceId != null) {
      final sourceTrack = sourceTracks.where((track) => track.id == sourceId).firstOrNull;
      if (sourceTrack != null) {
        final canReload = _controls.onPlaybackSourceChanged != null && !_controls.isOfflinePlayback;
        if (_controls.isTranscoding || sourceTrack.isExternal) {
          if (canReload) {
            unawaited(_switchSource(newAudioStreamId: sourceTrack.id));
          }
          return;
        }
        final mpvTrack = findMpvTrackForPlexAudio(
          sourceTrack,
          _controls.player.state.tracks.audio,
          allPlexTracks: sourceTracks,
        );
        if (mpvTrack != null) {
          unawaited(_controls.player.selectAudioTrack(mpvTrack));
          _controls.onAudioTrackChanged?.call(mpvTrack);
          _host._publishState();
          return;
        }
        if (canReload) {
          unawaited(_switchSource(newAudioStreamId: sourceTrack.id));
        }
        return;
      }
    }

    final nativeTrack = TrackFilterHelper.filterTracks<AudioTrack>(
      _controls.player.state.tracks.audio,
    ).where((track) => track.id == id).firstOrNull;
    if (nativeTrack == null) return;
    unawaited(_controls.player.selectAudioTrack(nativeTrack));
    _controls.onAudioTrackChanged?.call(nativeTrack);
    _host._publishState();
  }

  @override
  void selectSubtitle(String? id) {
    final canReload = _controls.onPlaybackSourceChanged != null && !_controls.isOfflinePlayback;
    if (id == null) {
      if ((_controls.isTranscoding || _controls.isLive) && canReload) {
        unawaited(_switchSource(newSubtitleChoice: const PlaybackSourceSubtitleChoice.off()));
        return;
      }
      unawaited(_controls.player.selectSubtitleTrack(SubtitleTrack.off));
      _controls.onSubtitleTrackChanged?.call(SubtitleTrack.off);
      _host._publishState();
      return;
    }

    final sourceTracks = _controls.sourceSubtitleTracks;
    final sourceId = int.tryParse(id);
    if (sourceTracks.isNotEmpty && sourceId != null) {
      final sourceTrack = sourceTracks.where((track) => track.id == sourceId).firstOrNull;
      if (sourceTrack != null) {
        if ((_controls.isTranscoding || _controls.isLive) && canReload) {
          unawaited(_switchSource(newSubtitleChoice: PlaybackSourceSubtitleChoice.source(sourceTrack.id)));
          return;
        }
        final sidecar = _controls.sourceSubtitleSidecars
            .where((entry) => entry.sourceStreamId == sourceTrack.id)
            .firstOrNull;
        final nativeTrack = PlaybackSubtitleResolver.nativeTrackForSource(
          sourceTrack: sourceTrack,
          nativeTracks: _controls.player.state.tracks.subtitle,
          allSourceTracks: sourceTracks,
          isResolvedSidecar: sidecar != null,
          isContainerSidecar: sidecar?.track.isContainer ?? false,
          currentSourceStreamId: _controls.selectedSubtitleChoice?.sourceStreamId,
          selectedNativeTrack: _controls.player.state.track.subtitle,
        );
        if (nativeTrack != null) {
          unawaited(_controls.player.setProperty('sub-visibility', 'yes'));
          unawaited(_controls.player.selectSubtitleTrack(nativeTrack));
          _controls.onSubtitleTrackChanged?.call(nativeTrack);
          _host._publishState();
          return;
        }
        if (canReload) {
          unawaited(_switchSource(newSubtitleChoice: PlaybackSourceSubtitleChoice.source(sourceTrack.id)));
        }
        return;
      }
    }

    final nativeTrack = TrackFilterHelper.filterTracks<SubtitleTrack>(
      _controls.player.state.tracks.subtitle,
    ).where((track) => track.id == id).firstOrNull;
    if (nativeTrack == null) return;
    unawaited(_controls.player.setProperty('sub-visibility', 'yes'));
    unawaited(_controls.player.selectSubtitleTrack(nativeTrack));
    _controls.onSubtitleTrackChanged?.call(nativeTrack);
    _host._publishState();
  }

  Future<void> _switchSource({
    int? newMediaIndex,
    TranscodeQualityPreset? newPreset,
    int? newAudioStreamId,
    PlaybackSourceSubtitleChoice? newSubtitleChoice,
  }) async {
    final handler = _controls.onPlaybackSourceChanged;
    if (handler == null) return;
    try {
      await handler(
        newMediaIndex: newMediaIndex,
        newPreset: newPreset,
        newAudioStreamId: newAudioStreamId,
        newSubtitleChoice: newSubtitleChoice,
      );
    } catch (error) {
      if (_host.mounted) {
        showErrorSnackBar(_host.context, t.messages.errorLoading(error: localizedErrorReason(error)));
      }
    }
  }

  bool _supportsSubtitleSearch(BuildContext context) {
    try {
      final serverId = _controls.metadata.serverId;
      if (serverId == null) return false;
      final client = context.read<MultiServerProvider>().serverManager.getClient(ServerId(serverId));
      return client?.capabilities.externalSubtitleSearch ?? false;
    } catch (_) {
      return false;
    }
  }

  TrackControlsState _buildTrackControlsState(BuildContext context) {
    PlaybackStateProvider? playbackState;
    try {
      playbackState = context.read<PlaybackStateProvider>();
    } catch (_) {
      playbackState = null;
    }
    // ignore: invalid_use_of_visible_for_testing_member
    final versionQuality = effectiveVersionQualityControls(
      isOfflinePlayback: _controls.isOfflinePlayback,
      availableVersions: _controls.availableVersions,
      serverSupportsTranscoding: _controls.serverSupportsTranscoding,
      isTranscoding: _controls.isTranscoding,
      sourceAudioTracks: _controls.sourceAudioTracks,
      selectedAudioStreamId: _controls.selectedAudioStreamId,
      sourceSubtitleTracks: _controls.sourceSubtitleTracks,
      selectedSubtitleChoice: _controls.selectedSubtitleChoice,
    );
    final canSwitchSourceSubtitles = versionQuality.canSwitch && versionQuality.sourceSubtitleTracks.isNotEmpty;
    final offsets = PlayerSyncOffsets.of(_controls.player);
    final settings = _host._settingsService ?? SettingsService.instanceOrNull;

    return TrackControlsState(
      availableVersions: versionQuality.availableVersions,
      selectedMediaIndex: _controls.selectedMediaIndex,
      selectedQualityPreset: _controls.selectedQualityPreset,
      serverSupportsTranscoding: versionQuality.serverSupportsTranscoding,
      isTranscoding: versionQuality.isTranscoding,
      sourceAudioTracks: versionQuality.sourceAudioTracks,
      selectedAudioStreamId: versionQuality.selectedAudioStreamId,
      sourceSubtitleTracks: canSwitchSourceSubtitles
          ? versionQuality.sourceSubtitleTracks
          : const <MediaSubtitleTrack>[],
      selectedSubtitleChoice: canSwitchSourceSubtitles ? versionQuality.selectedSubtitleChoice : null,
      selectedSecondarySubtitleStreamId: canSwitchSourceSubtitles ? _controls.selectedSecondarySubtitleStreamId : null,
      sourceSubtitleSidecars: canSwitchSourceSubtitles
          ? _controls.sourceSubtitleSidecars
          : const <PlaybackSubtitleSidecar>[],
      sourcePartId: _controls.sourcePartId,
      episodeChapters: _host._unclippedChapters,
      onEpisodeBoundaryMarked: _controls.onEpisodeBoundaryMarked,
      sourceDurationMs: _controls.metadata.durationMs,
      boxFitMode: _controls.boxFitMode,
      videoZoomScale: _controls.videoZoomScale,
      audioSyncOffset: offsets.audioMs,
      subtitleSyncOffset: offsets.subtitleMs,
      secondarySubtitleSyncOffset: offsets.secondarySubtitleMs,
      isRotationLocked: settings?.read(SettingsService.rotationLocked) ?? false,
      isFullscreen: FullscreenStateManager().isFullscreen,
      onTogglePIPMode: _controls.onTogglePIPMode,
      onPlayOn: _controls.onPlayOn,
      pipActionLabel: _controls.pipActionLabel,
      onCycleBoxFitMode: _controls.onCycleBoxFitMode,
      onVideoZoomChanged: _controls.onVideoZoomChanged,
      onResetVideoZoom: _controls.onResetVideoZoom,
      onSwitchVersion: versionQuality.canSwitch ? (i) => unawaited(_switchSource(newMediaIndex: i)) : null,
      onSwitchQualityPreset: versionQuality.canSwitch ? (p) => unawaited(_switchSource(newPreset: p)) : null,
      onSwitchAudioStreamId: versionQuality.canSwitch ? (id) => _switchSource(newAudioStreamId: id) : null,
      onSwitchSubtitle: canSwitchSourceSubtitles ? (c) => _switchSource(newSubtitleChoice: c) : null,
      onAudioTrackChanged: _controls.onAudioTrackChanged,
      onSubtitleTrackChanged: _controls.onSubtitleTrackChanged,
      onSecondarySubtitleTrackChanged: _controls.onSecondarySubtitleTrackChanged,
      onRateRequested: _controls.onRateRequested,
      serverId: _controls.metadata.serverId,
      metadata: _controls.metadata,
      isAmbientLightingEnabled: _controls.isAmbientLightingEnabled,
      onToggleAmbientLighting: _controls.onToggleAmbientLighting,
      shaderService: _controls.shaderService,
      onShaderChanged: _controls.onShaderChanged,
      onMotionClarityChanged: _host._publishState,
      canControl: _controls.canControl,
      isLive: _controls.isLive,
      showQueueButton: (playbackState?.isQueueActive ?? false) && _controls.canNavigateMediaItems,
      onQueueItemSelected: (playbackState?.isQueueActive ?? false) && _controls.canNavigateMediaItems
          ? (item) => context.findAncestorStateOfType<VideoPlayerScreenState>()?.navigateToQueueItem(item)
          : null,
      ratingKey: _controls.metadata.id,
      mediaTitle: _controls.metadata.title,
      onSubtitleDownloaded: _onSubtitleDownloaded,
      subtitleSearchSupported: _supportsSubtitleSearch(context),
      autoSubtitleFetch: _controls.autoSubtitleFetch,
    );
  }

  @override
  void openVersions(BuildContext context) {
    // ignore: invalid_use_of_visible_for_testing_member
    final versionQuality = effectiveVersionQualityControls(
      isOfflinePlayback: _controls.isOfflinePlayback,
      availableVersions: _controls.availableVersions,
      serverSupportsTranscoding: _controls.serverSupportsTranscoding,
      isTranscoding: _controls.isTranscoding,
      sourceAudioTracks: _controls.sourceAudioTracks,
      selectedAudioStreamId: _controls.selectedAudioStreamId,
      sourceSubtitleTracks: _controls.sourceSubtitleTracks,
      selectedSubtitleChoice: _controls.selectedSubtitleChoice,
    );
    if (!versionQuality.canSwitch) return;
    final showVersions = versionQuality.availableVersions.length > 1;
    final showQuality = versionQuality.serverSupportsTranscoding;
    if (!showVersions && !showQuality) return;

    final versions = versionQuality.availableVersions;
    final selectedVersion = _controls.selectedMediaIndex;
    int? sourceBitrate;
    int? sourceSize;
    if (selectedVersion >= 0 && selectedVersion < versions.length) {
      final version = versions[selectedVersion];
      if (version.bitrate != null && version.bitrate! > 0) sourceBitrate = version.bitrate;
      var total = 0;
      var known = version.parts.isNotEmpty;
      for (final part in version.parts) {
        final bytes = part.sizeBytes;
        if (bytes == null || bytes <= 0) {
          known = false;
          break;
        }
        total += bytes;
      }
      if (known && total > 0) sourceSize = total;
    }
    final presets = TranscodeQualityPreset.displayOrder;
    final selectedPreset = _controls.selectedQualityPreset;
    final canTranscode = versionQuality.serverSupportsTranscoding;
    unawaited(
      showNgVersionQualitySheet(
        context,
        config: NgVersionQualityConfig(
          title: versionQualityPickerTitle(showVersions: showVersions, showQuality: showQuality),
          versions: showVersions
              ? [
                  for (var i = 0; i < versions.length; i++)
                    NgVersionQualityOption(label: versions[i].displayLabel, selected: i == selectedVersion),
                ]
              : const [],
          qualities: showQuality
              ? [
                  for (final preset in presets)
                    NgVersionQualityOption(
                      label: qualityPresetLabel(preset, sourceBitrateKbps: sourceBitrate),
                      detail: qualityPresetSizeEstimate(
                        preset: preset,
                        sourceBitrateKbps: sourceBitrate,
                        sourceDurationMs: _controls.metadata.durationMs,
                        sourceSizeBytes: sourceSize,
                      ),
                      selected: preset == selectedPreset,
                      enabled: preset.isOriginal || canTranscode,
                    ),
                ]
              : const [],
          onVersion: (index) => unawaited(_switchSource(newMediaIndex: index)),
          onQuality: (index) => unawaited(_switchSource(newPreset: presets[index])),
        ),
      ),
    );
  }

  /// Closes the NG More sheet, then opens an app sheet over the player (those sheets live under the player screen,
  /// not under the NG overlay route).
  void _afterClosing(BuildContext sheet, VoidCallback open) {
    Navigator.of(sheet).pop();
    open();
  }

  @override
  void openMore(BuildContext context, {bool startOnAdvanced = false, NgMoreRow? startOn}) {
    final player = _controls.player;
    final controls = _controls;
    final settings = _host._settingsService ?? SettingsService.instanceOrNull;
    final offsets = PlayerSyncOffsets.of(player);
    final canRate = controls.canControl && !controls.isLive;
    unawaited(
      showNgMoreSheet(
        context,
        config: NgMoreConfig(
          title: controls.metadata.displayTitle,
          speed: canRate ? player.state.rate : null,
          onSpeed: canRate
              ? (rate) async {
                  await (controls.onRateRequested ?? player.setRate)(rate);
                  // Saved at the configured persistence scope, as Keith's sheet does.
                  await ScopedPlayerPrefs.write(ScopedPlayerPrefs.playbackSpeed, controls.metadata, rate);
                }
              : null,
          ambient: controls.onToggleAmbientLighting == null ? null : controls.isAmbientLightingEnabled,
          onAmbient: controls.onToggleAmbientLighting,
          zoom: controls.onVideoZoomChanged != null ? controls.videoZoomScale : null,
          onZoom: controls.onVideoZoomChanged == null
              ? null
              : (scale) {
                  if (scale == 1.0 && controls.onResetVideoZoom != null) {
                    controls.onResetVideoZoom!();
                  } else {
                    controls.onVideoZoomChanged!(scale);
                  }
                },
          // The next-episode switch belongs to episodes and to anything queued with something after it.
          showAutoPlayNext: controls.metadata.kind == MediaKind.episode || controls.onNext != null,
          autoPlayNext: settings == null
              ? ValueNotifier<bool>(true)
              : settings.listenable(SettingsService.autoPlayNextEpisode),
          onAutoPlayNext: (on) {
            if (settings != null) unawaited(settings.write(SettingsService.autoPlayNextEpisode, on));
          },
          sleepTimer: SleepTimerService(),
          subtitleTiming: formatSyncOffset(offsets.subtitleMs.toDouble()),
          openSubtitleTiming: (sheet) => _afterClosing(sheet, () => _timingThenMore(context, isSubtitle: true)),
          audioTiming: player.canAdjustAudioDelay ? formatSyncOffset(offsets.audioMs.toDouble()) : null,
          openAudioTiming: player.canAdjustAudioDelay
              ? (sheet) => _afterClosing(sheet, () => _timingThenMore(context, isSubtitle: false))
              : null,
          startOnAdvanced: startOnAdvanced,
          startOn: startOn,
          // Keith's full options sheet: motion, HDR, shaders, equalizer, channels, overlay, file info, room.
          openAdvanced: (sheet) => _afterClosing(sheet, () {
            final trackControlsState = _buildTrackControlsState(context);
            // Back from his options returns to the NG More sheet it was opened from.
            unawaited(
              showNgPlayerDrawer(
                context,
                builder: (_) => VideoSettingsSheet(player: player, trackControlsState: trackControlsState),
              ).then((_) {
                if (context.mounted) openMore(context, startOnAdvanced: true);
              }),
            );
          }),
        ),
      ),
    );
  }

  @override
  void openSubtitleTiming(BuildContext context) => unawaited(_openSyncBar(context, isSubtitle: true));

  @override
  void openAudioTiming(BuildContext context) => unawaited(_openSyncBar(context, isSubtitle: false));

  /// The timing bar from the More sheet: Back from it brings the More sheet back with focus on that row.
  void _timingThenMore(BuildContext context, {required bool isSubtitle}) {
    unawaited(
      _openSyncBar(context, isSubtitle: isSubtitle).then((_) {
        if (context.mounted) {
          openMore(context, startOn: isSubtitle ? NgMoreRow.subtitleTiming : NgMoreRow.audioTiming);
        }
      }),
    );
  }

  Future<void> _openSyncBar(BuildContext context, {required bool isSubtitle}) async {
    if (!isSubtitle && !_controls.player.canAdjustAudioDelay) return;
    final offsets = PlayerSyncOffsets.of(_controls.player);
    final metadata = _controls.metadata;

    await showNgOverlay<void>(
      context,
      name: 'ng-player-timing',
      dim: NgKit.sheetDim,
      motion: NgOverlayMotion.fromRight,
      builder: (sheet) => ngInkTheme(
        sheet,
        SyncOffsetControl(
          player: _controls.player,
          propertyName: isSubtitle ? PlayerSyncOffsets.subtitleProperty : PlayerSyncOffsets.audioProperty,
          contentIdentity: metadata.globalKey,
          initialOffset: isSubtitle ? offsets.subtitleMs : offsets.audioMs,
          initialSubtitleRate: isSubtitle
              ? ScopedPlayerPrefs.resolve(ScopedPlayerPrefs.subtitleSyncRate, metadata)
              : 1.0,
          onSubtitleRateChanged: isSubtitle
              ? (rate) => ScopedPlayerPrefs.write(ScopedPlayerPrefs.subtitleSyncRate, metadata, rate)
              : null,
          onOffsetChanged: (offset) => ScopedPlayerPrefs.write(
            isSubtitle ? ScopedPlayerPrefs.subtitleSyncOffset : ScopedPlayerPrefs.audioSyncOffset,
            metadata,
            offset,
          ),
        ),
      ),
    );
  }

  @override
  void openSubtitleStyle(BuildContext context) {
    unawaited(
      showNgOverlay<void>(
        context,
        name: 'ng-player-subtitle-style',
        dim: NgKit.sheetDim,
        motion: NgOverlayMotion.fromRight,
        builder: (_) => NgSubtitleStylePanel(child: InPlayerSubtitleStyleSheet(player: _controls.player)),
      ),
    );
  }

  @override
  void openSubtitleOptions(BuildContext context) {
    // Keith's own track sheet in a translucent S5 right-side drawer so video stays visible on the left.
    // Close the NG Audio & subtitles overlay first so two Audio & Subtitles sheets are never stacked.
    final hostContext = _host.context;
    final trackControlsState = _buildTrackControlsState(hostContext);
    // The Audio & subtitles panel is part of the player screen, not a route: popping here closed the PLAYER and
    // dropped the viewer back on Home. Close the panel itself; pop only an NG sheet opened above the player.
    // The panel hands focus back to the OSD a frame after it closes; that would pull focus out from under the drawer
    // (rows dead to the remote), so the hand-back waits until the drawer itself closes.
    FocusNode? returnFocus;
    if (_host._panel == _NgPlayerPanel.tracks) {
      returnFocus = _host._tracksReturnFocus;
      _host._tracksReturnFocus = null;
      _host._closePanel();
    } else if (ModalRoute.of(context) != ModalRoute.of(hostContext)) {
      Navigator.of(context).maybePop();
    }
    unawaited(
      showNgPlayerDrawer(
        hostContext,
        builder: (_) => TrackSheet(player: _controls.player, trackControlsState: trackControlsState),
      ).whenComplete(() {
        final node = returnFocus;
        if (_host.mounted && node != null && node.context != null && node.canRequestFocus) node.requestFocus();
      }),
    );
  }

  @override
  void openSecondSubtitle(BuildContext context) {
    final player = _controls.player;
    if (!player.supportsSecondarySubtitles) return;
    final primaryId = player.state.track.subtitle?.id;
    final tracks = [
      for (final tr in player.state.tracks.subtitle)
        if (tr.id != 'no' && tr.id != 'auto' && tr.id != primaryId) tr,
    ];
    final currentId = player.state.track.secondarySubtitle?.id;
    final current = currentId == null || currentId == 'no' ? '' : currentId;
    final options = <(String, String)>[
      ('', t.ng.s3c.player.panels.subtitlesOff),
      for (var i = 0; i < tracks.length; i++)
        (
          tracks[i].id,
          TrackLabelBuilder.subtitleLabel(
            title: tracks[i].title,
            language: tracks[i].language,
            codec: tracks[i].codec,
            forced: tracks[i].isForced,
            index: i,
          ).primary,
        ),
    ];
    unawaited(() async {
      final pick = await showNgChoiceSheet<String>(
        context,
        title: t.ng.s3c.player.panels.secondSubtitle,
        current: current,
        options: options,
      );
      if (pick == null) return;
      final chosen = pick.isEmpty
          ? SubtitleTrack.off
          : tracks.where((tr) => tr.id == pick).firstOrNull ?? SubtitleTrack.off;
      unawaited(player.selectSecondarySubtitleTrack(chosen));
      _controls.onSecondarySubtitleTrackChanged?.call(chosen);
      _host._publishState();
    }());
  }

  @override
  void findSubtitles(BuildContext context) {
    final serverId = _controls.metadata.serverId;
    final ratingKey = _controls.metadata.id;
    if (serverId == null || serverId.isEmpty || ratingKey.isEmpty) return;

    final theme = ngClassicTheme(context);
    unawaited(
      OverlaySheetController.showAdaptive<void>(
        context,
        builder: (_) => Theme(
          data: theme,
          child: SubtitleSearchSheet(
            ratingKey: ratingKey,
            serverId: serverId,
            mediaIndex: _controls.selectedMediaIndex,
            mediaTitle: _controls.metadata.title,
            onSubtitleDownloaded: _onSubtitleDownloaded,
          ),
        ),
      ),
    );
  }

  /// A finished download is loaded into the playing source and selected, exactly as in his controls (without
  /// this the sheet downloaded the file but the player never reloaded, so the new track could not be picked).
  Future<SubtitleDownloadApplyOutcome> _onSubtitleDownloaded({
    required String serverId,
    required String ratingKey,
    String? preferredLanguageCode,
  }) => applyDownloadedSubtitle(
    _host.context,
    controls: () => _host.widget.controls,
    isMounted: () => _host.mounted,
    serverId: serverId,
    ratingKey: ratingKey,
    preferredLanguageCode: preferredLanguageCode,
  ).whenComplete(_host._publishState);

  @override
  ImageProvider? thumbnailAt(Duration at) {
    final frame = _controls.thumbnailDataBuilder?.call(at);
    return switch (frame) {
      BytesScrubFrame(:final bytes) => MemoryImage(bytes),
      // ImageProvider cannot express a tile sub-rect inside a Jellyfin sprite sheet.
      SheetScrubFrame() || null => null,
    };
  }

  @override
  void exit() {
    final onBack = _controls.onBack;
    if (onBack != null) {
      onBack();
      return;
    }
    unawaited(Navigator.maybePop(_host.context));
  }
}
