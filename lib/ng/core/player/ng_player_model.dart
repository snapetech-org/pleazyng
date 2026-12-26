import 'package:flutter/widgets.dart';

import '../../../i18n/strings.g.dart';

/// A chapter of what is playing.
@immutable
class NgPlayerChapter {
  const NgPlayerChapter({required this.start, required this.title, this.thumbPath});

  final Duration start;
  final String title;

  /// Server image path of the chapter still, if the server has one.
  final String? thumbPath;
}

/// An audio or subtitle track ("English" / "TrueHD Atmos 7.1").
@immutable
class NgPlayerTrack {
  const NgPlayerTrack({required this.id, required this.label, this.detail, this.selected = false});

  final String id;
  final String label;
  final String? detail;
  final bool selected;
}

/// What the Audio & subtitles sheet shows beside its fine-tune rows ("0.0 s", "Medium", "0 ms", "Off"). A null value
/// shows no value; a null [secondSubtitle] hides that row (the player has no second subtitle).
@immutable
class NgFineTune {
  const NgFineTune({this.subtitleTiming, this.subtitleStyle, this.audioTiming, this.secondSubtitle});

  final String? subtitleTiming;
  final String? subtitleStyle;
  final String? audioTiming;
  final String? secondSubtitle;
}

enum NgSkipKind { intro, recap, credits, commercial }

/// A skip offer: the marker [kind] ends at [end]; the pill shows until [shownUntil] (its thin bar runs out then).
@immutable
class NgSkipOffer {
  const NgSkipOffer({required this.kind, required this.end, required this.shownFrom, required this.shownUntil});

  final NgSkipKind kind;
  final Duration end;
  final Duration shownFrom;
  final Duration shownUntil;
}

/// The Up Next card: [heading] "Next episode · S2 E5", the episode [title], its [length], a still, and the
/// countdown ([secondsLeft] of [totalSeconds]).
@immutable
class NgUpNext {
  const NgUpNext({
    required this.heading,
    required this.title,
    required this.secondsLeft,
    required this.totalSeconds,
    this.length,
    this.quality,
    this.stillPath,
  });

  final String heading;
  final String title;
  final Duration? length;

  /// The picture of the next episode ("4K"), shown after the length.
  final String? quality;
  final String? stillPath;
  final int secondsLeft;
  final int totalSeconds;
}

/// An item of the Up next tab in the chapter strip (ply-02).
@immutable
class NgQueueEntry {
  const NgQueueEntry({required this.id, required this.title, this.subtitle, this.thumbPath});

  final String id;
  final String title;
  final String? subtitle;
  final String? thumbPath;
}

/// What the Live TV overlay shows: the channel, the programme airing now (when the guide has it), and what the
/// remote can do on this channel.
@immutable
class NgLiveInfo {
  const NgLiveInfo({
    required this.channelName,
    this.channelNumber,
    this.programTitle,
    this.programDetail,
    this.start,
    this.end,
    this.canZap = false,
    this.canPick = false,
    this.canTimeshift = false,
    this.canRecord = false,
    this.recording = false,
    this.canJumpToLive = false,
    this.playhead,
  });

  final String channelName;
  final String? channelNumber;
  final String? programTitle;

  /// The episode line under the programme title ("S2 E4 · Title"), when there is one.
  final String? programDetail;

  /// The programme's start and end (local time), for the time line and the progress.
  final DateTime? start;
  final DateTime? end;

  /// There are other channels: the channel buttons zap and the Guide pill lists them.
  final bool canZap;
  final bool canPick;

  /// The stream can be rewound and held: the transport row seeks and pauses.
  final bool canTimeshift;
  final bool canRecord;
  final bool recording;
  final bool canJumpToLive;

  /// The wall-clock time the picture shows (behind now after rewinding); the progress runs on it, because the
  /// programme is the one airing at the playhead. Null: now.
  final DateTime? playhead;

  /// How far into the programme [now] is, 0 to 1; null without both ends.
  double? progressAt(DateTime now) {
    final s = start;
    final e = end;
    if (s == null || e == null || !e.isAfter(s)) return null;
    return (now.difference(s).inSeconds / e.difference(s).inSeconds).clamp(0.0, 1.0);
  }
}

/// Everything the TV player draws, as one snapshot. The player adapter builds a new one whenever something
/// changes; the widgets never talk to the player directly.
@immutable
class NgPlayerState {
  const NgPlayerState({
    required this.title,
    this.logoPath,
    this.facts = '',
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.rate = 1,
    this.playing = false,
    this.buffering = false,
    this.chapters = const [],
    this.versionLabel,
    this.isEpisode = false,
    this.audio = const [],
    this.subtitles = const [],
    this.skip,
    this.upNext,
    this.queue = const [],
    this.notice,
    this.fineTune = const NgFineTune(),
    this.canPrevious = false,
    this.canNext = false,
    this.canStop = false,
    this.skipStep = const Duration(seconds: 10),
    this.summary,
    this.promptOpen = false,
    this.live,
    this.locked = false,
  });

  /// The title (for an episode: the show) and its clear logo path, if any.
  final String title;
  final String? logoPath;

  /// What is playing, in TV-SPEC words: "4K · HDR10 · English TrueHD Atmos 7.1" (for an episode, prefixed with
  /// "S2 E4 · Title · ").
  final String facts;
  final Duration position;
  final Duration duration;
  final double rate;
  final bool playing;
  final bool buffering;
  final List<NgPlayerChapter> chapters;

  /// The copy playing ("4K"); the Version pill shows only when the title has more than one way to play.
  final String? versionLabel;

  /// Episodes say "Episodes" where films say "Chapters".
  final bool isEpisode;
  final List<NgPlayerTrack> audio;
  final List<NgPlayerTrack> subtitles;
  final NgSkipOffer? skip;
  final NgUpNext? upNext;
  final List<NgQueueEntry> queue;

  /// A warning that stays until it clears (ply-01 top right), e.g. "Weak connection".
  final String? notice;
  final NgFineTune fineTune;

  /// The previous / next item of a queue or series exists (the round Previous and Next buttons), and the
  /// Stop button is on (Settings > Playback > Show stop button).
  final bool canPrevious;
  final bool canNext;
  final bool canStop;

  /// The configured skip step (Settings > Playback > Skip back/forward): what the media skip keys move by in a
  /// title without chapters.
  final Duration skipStep;

  /// The synopsis of what is playing, drawn under the title while paused (null when hidden or unknown; a
  /// hide-spoilers episode has none).
  final String? summary;

  /// The app's own Play next or Still watching prompt is on screen: the skip pill and the pause panel step aside.
  final bool promptOpen;

  /// Set for Live TV: the overlay then draws the channel and programme instead of a seek bar.
  final NgLiveInfo? live;

  /// Watch Together without the say over playback: play, pause and seeking are off (the host decides).
  final bool locked;

  /// The chapter playing at [at], or null without chapters.
  NgPlayerChapter? chapterAt(Duration at) {
    NgPlayerChapter? found;
    for (final c in chapters) {
      if (c.start <= at) found = c;
    }
    return found;
  }

  NgPlayerState copyWith({
    Duration? position,
    bool? playing,
    bool? buffering,
    NgSkipOffer? skip,
    bool clearSkip = false,
    NgUpNext? upNext,
    bool clearUpNext = false,
    List<NgPlayerTrack>? audio,
    List<NgPlayerTrack>? subtitles,
  }) => NgPlayerState(
    title: title,
    logoPath: logoPath,
    facts: facts,
    position: position ?? this.position,
    duration: duration,
    playing: playing ?? this.playing,
    buffering: buffering ?? this.buffering,
    chapters: chapters,
    versionLabel: versionLabel,
    isEpisode: isEpisode,
    audio: audio ?? this.audio,
    subtitles: subtitles ?? this.subtitles,
    skip: clearSkip ? null : (skip ?? this.skip),
    upNext: clearUpNext ? null : (upNext ?? this.upNext),
    queue: queue,
    notice: notice,
    fineTune: fineTune,
    canPrevious: canPrevious,
    canNext: canNext,
    canStop: canStop,
    skipStep: skipStep,
    summary: summary,
    promptOpen: promptOpen,
    live: live,
    locked: locked,
  );
}

/// What the TV player widgets ask the player to do.
abstract interface class NgPlayerCommands {
  void playPause();
  void seekTo(Duration position);

  /// Skips the current [NgSkipOffer].
  void skip();
  void playNext();

  /// The previous item of the queue or series.
  void playPrevious();

  /// Stops playback and leaves the player (the Stop button).
  void stop();
  void dismissUpNext();
  void playQueueEntry(String id);
  void selectAudio(String id);

  /// Null turns subtitles off.
  void selectSubtitle(String? id);

  /// The Version pill (Quality / version sheet) and the More pill: the app's own panels for now.
  void openVersions(BuildContext context);
  void openMore(BuildContext context);

  /// Chips under the Audio & subtitles lists.
  void openSubtitleTiming(BuildContext context);
  void openSubtitleStyle(BuildContext context);
  void openAudioTiming(BuildContext context);
  void findSubtitles(BuildContext context);

  /// "More subtitle options": the app's own track sheet with its footer tools (episode groups, external audio,
  /// subtitle files, shared subtitles, replay cue, subtitle AI and captions, attach to server).
  void openSubtitleOptions(BuildContext context);
  void openSecondSubtitle(BuildContext context);

  /// The scrub thumbnail at [at] (192 x 108), or null when the server has none.
  ImageProvider? thumbnailAt(Duration at);

  /// Leaves the player (Back with nothing open).
  void exit();
}

/// A chapter's line: "7 · The Tree of Souls". A chapter with no name of its own ("Chapter 7", "Kapitel 7", "07")
/// keeps just that, so its number is not said twice.
String ngChapterLabel(int number, String title) {
  final name = title.trim();
  if (name.isEmpty) return t.common.chapterNumber(number: number);
  return _numberedChapter.hasMatch(name) ? name : '$number · $name';
}

final RegExp _numberedChapter = RegExp(r'^\D{0,16}\d{1,4}$');
