import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_part.dart';
import 'package:plezy/media/media_source_info.dart';
import 'package:plezy/media/media_stream.dart';
import 'package:plezy/media/media_version.dart';
import 'package:plezy/mpv/mpv.dart';
import 'package:plezy/ng/core/player/ng_player_model.dart';
import 'package:plezy/ng/tv/player/ng_player_adapter.dart';
import 'package:plezy/services/playback_subtitle_resolver.dart';
import 'package:plezy/services/settings_service.dart';

void main() {
  setUpAll(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  group('marker to skip offer', () {
    test('maps intro, recap, credits and commercial marker types', () {
      expect(
        ngSkipKindForMarker(MediaMarker(id: 1, type: 'intro', startTimeOffset: 0, endTimeOffset: 1000)),
        NgSkipKind.intro,
      );
      expect(
        ngSkipKindForMarker(MediaMarker(id: 2, type: ' Recap ', startTimeOffset: 0, endTimeOffset: 1000)),
        NgSkipKind.recap,
      );
      expect(
        ngSkipKindForMarker(MediaMarker(id: 3, type: 'credits', startTimeOffset: 0, endTimeOffset: 1000)),
        NgSkipKind.credits,
      );
      expect(
        ngSkipKindForMarker(MediaMarker(id: 4, type: 'commercial', startTimeOffset: 0, endTimeOffset: 1000)),
        NgSkipKind.commercial,
      );
      expect(
        ngSkipKindForMarker(MediaMarker(id: 5, type: 'ad', startTimeOffset: 0, endTimeOffset: 1000)),
        NgSkipKind.commercial,
      );
      expect(ngSkipKindForMarker(MediaMarker(id: 6, type: 'unknown', startTimeOffset: 0, endTimeOffset: 1000)), isNull);
    });

    test('shows offer only from marker start until marker end', () {
      final intro = MediaMarker(id: 1, type: 'intro', startTimeOffset: 15000, endTimeOffset: 65000);
      const duration = Duration(minutes: 42);

      expect(
        ngMapSkipOffer(
          markers: [intro],
          position: const Duration(milliseconds: 14999),
          duration: duration,
          modeForMarker: (_) => SkipMarkerMode.button,
        ),
        isNull,
      );

      final atStart = ngMapSkipOffer(
        markers: [intro],
        position: const Duration(milliseconds: 15000),
        duration: duration,
        modeForMarker: (_) => SkipMarkerMode.button,
      );
      expect(atStart, isNotNull);
      expect(atStart!.kind, NgSkipKind.intro);
      expect(atStart.shownFrom, const Duration(milliseconds: 15000));
      expect(atStart.shownUntil, const Duration(milliseconds: 65000));
      expect(atStart.end, const Duration(milliseconds: 65000));

      expect(
        ngMapSkipOffer(
          markers: [intro],
          position: const Duration(milliseconds: 65000),
          duration: duration,
          modeForMarker: (_) => SkipMarkerMode.button,
        ),
        isNull,
      );
    });

    test('honours SkipMarkerMode settings per marker type', () {
      final intro = MediaMarker(id: 1, type: 'intro', startTimeOffset: 10000, endTimeOffset: 30000);
      final recap = MediaMarker(id: 2, type: 'recap', startTimeOffset: 20000, endTimeOffset: 40000);

      final offer = ngMapSkipOffer(
        markers: [intro, recap],
        position: const Duration(seconds: 25),
        duration: const Duration(minutes: 30),
        modeForMarker: (m) => m.type == 'intro' ? SkipMarkerMode.off : SkipMarkerMode.auto,
      );

      expect(offer, isNotNull);
      expect(offer!.kind, NgSkipKind.recap);
      expect(offer.end, const Duration(seconds: 40));
    });

    test('suppresses end-of-item credits when nothing handles completion', () {
      final credits = MediaMarker(id: 3, type: 'credits', startTimeOffset: 110000, endTimeOffset: 119500);
      const duration = Duration(seconds: 120);

      expect(
        ngMapSkipOffer(
          markers: [credits],
          position: const Duration(seconds: 112),
          duration: duration,
          modeForMarker: (_) => SkipMarkerMode.button,
          hasCompletionTarget: false,
        ),
        isNull,
      );

      final withTarget = ngMapSkipOffer(
        markers: [credits],
        position: const Duration(seconds: 112),
        duration: duration,
        modeForMarker: (_) => SkipMarkerMode.button,
        hasCompletionTarget: true,
      );
      expect(withTarget?.kind, NgSkipKind.credits);
    });
  });

  group('chapters mapping', () {
    test('maps start, trimmed title, fallback label, and thumbPath', () {
      final chapters = [
        MediaChapter(id: 1, index: 0, startTimeOffset: 0, title: ' Arrival ', thumb: '/library/metadata/1/chapter/1'),
        MediaChapter(id: 2, index: 1, startTimeOffset: 120000, title: '  ', thumb: ''),
        MediaChapter(id: 3, startTimeOffset: 300000, title: null, thumb: null),
      ];

      final mapped = ngMapChapters(chapters);

      expect(mapped, hasLength(3));
      expect(mapped[0].start, Duration.zero);
      expect(mapped[0].title, 'Arrival');
      expect(mapped[0].thumbPath, '/library/metadata/1/chapter/1');
      expect(mapped[1].start, const Duration(minutes: 2));
      expect(mapped[1].title, t.common.chapterNumber(number: 2));
      expect(mapped[1].thumbPath, isNull);
      expect(mapped[2].start, const Duration(minutes: 5));
      expect(mapped[2].title, t.common.chapterNumber(number: 3));
      expect(mapped[2].thumbPath, isNull);
    });

    test('an unnamed chapter is numbered by its place, whatever index the server gives it', () {
      final mapped = ngMapChapters([
        MediaChapter(id: 1, index: 1, startTimeOffset: 0, title: null, thumb: null),
        MediaChapter(id: 2, index: 2, startTimeOffset: 60000, title: null, thumb: null),
      ]);
      expect(mapped.map((c) => c.title), [t.common.chapterNumber(number: 1), t.common.chapterNumber(number: 2)]);
    });

    test('the chapter line numbers a named chapter and leaves a numbered one alone', () {
      expect(ngChapterLabel(7, 'The Tree of Souls'), '7 · The Tree of Souls');
      expect(ngChapterLabel(2, 'Chapter 2'), 'Chapter 2');
      expect(ngChapterLabel(2, 'Kapitel 02'), 'Kapitel 02');
      expect(ngChapterLabel(3, '03'), '03');
      expect(ngChapterLabel(4, ''), t.common.chapterNumber(number: 4));
      expect(ngChapterLabel(5, 'Apollo 13'), 'Apollo 13', reason: 'reads as a numbered chapter: a word and a number');
      expect(ngChapterLabel(6, '2001: A Space Odyssey'), '6 · 2001: A Space Odyssey');
    });

    test('the empty-title fallback follows the active locale', () async {
      final previousLocale = LocaleSettings.currentLocale;
      try {
        await LocaleSettings.setLocale(AppLocale.de);
        expect(ngChapterLabel(4, ''), 'Kapitel 4');
      } finally {
        await LocaleSettings.setLocale(previousLocale);
      }
    });
  });

  group('track lines', () {
    test('the second line is dropped when the first already says it', () {
      expect(ngTrackDetail('English [SRT]', 'SRT'), isNull);
      expect(ngTrackDetail('English (srt)', 'SRT'), isNull);
      expect(ngTrackDetail('English', 'SRT'), 'SRT');
      expect(ngTrackDetail('English', '  '), isNull);
      expect(ngTrackDetail('English', null), isNull);
    });
  });

  group('track mapping', () {
    test('maps source audio tracks with plain-word label/detail and selected id', () {
      final sourceAudio = [
        MediaAudioTrack(
          id: 101,
          index: 1,
          codec: 'truehd',
          language: 'English',
          languageCode: 'en',
          channels: 8,
          selected: true,
        ),
        MediaAudioTrack(
          id: 102,
          index: 2,
          codec: 'aac',
          language: 'English',
          languageCode: 'en',
          title: 'Director Commentary',
          channels: 2,
          selected: false,
        ),
      ];

      final tracks = ngMapAudioTracks(sourceTracks: sourceAudio, selectedSourceStreamId: 102);

      expect(tracks, hasLength(2));
      expect(tracks[0].id, '101');
      expect(tracks[0].label, 'English');
      expect(tracks[0].detail, 'TrueHD · 7.1');
      expect(tracks[0].selected, isFalse);

      expect(tracks[1].id, '102');
      expect(tracks[1].label, 'English');
      expect(tracks[1].detail, 'Director Commentary · AAC · Stereo');
      expect(tracks[1].selected, isTrue);
    });

    test('maps direct-play audio selection from native engine track when present', () {
      final sourceAudio = [
        MediaAudioTrack(id: 101, index: 1, codec: 'truehd', languageCode: 'en', channels: 8, selected: true),
        MediaAudioTrack(id: 102, index: 2, codec: 'eac3', languageCode: 'es', channels: 6, selected: false),
      ];
      final nativeTracks = [
        AudioTrack.auto,
        const AudioTrack(id: '1', language: 'eng', codec: 'truehd', channels: 8),
        const AudioTrack(id: '2', language: 'spa', codec: 'eac3', channels: 6),
      ];

      final direct = ngMapAudioTracks(
        sourceTracks: sourceAudio,
        selectedSourceStreamId: 101,
        isTranscoding: false,
        nativeTracks: nativeTracks,
        selectedNativeTrack: nativeTracks[2],
      );
      expect(direct[0].selected, isFalse);
      expect(direct[1].selected, isTrue);

      final transcoded = ngMapAudioTracks(
        sourceTracks: sourceAudio,
        selectedSourceStreamId: 101,
        isTranscoding: true,
        nativeTracks: nativeTracks,
        selectedNativeTrack: nativeTracks[2],
      );
      expect(transcoded[0].selected, isTrue);
      expect(transcoded[1].selected, isFalse);
    });

    test('falls back to filtered native audio tracks when source catalog is empty', () {
      final native = [
        AudioTrack.auto,
        AudioTrack.off,
        const AudioTrack(id: '1', language: 'ja', codec: 'flac', channels: 2),
      ];

      final mapped = ngMapAudioTracks(sourceTracks: const [], nativeTracks: native, selectedNativeTrack: native[2]);

      expect(mapped, hasLength(1));
      expect(mapped[0].id, '1');
      expect(mapped[0].label, 'Japanese');
      expect(mapped[0].detail, 'FLAC · Stereo');
      expect(mapped[0].selected, isTrue);
    });

    test('maps source subtitle tracks, omits Off row, and honours choice', () {
      final sourceSubs = [
        MediaSubtitleTrack(
          id: 201,
          index: 3,
          codec: 'srt',
          language: 'English',
          languageCode: 'en',
          title: 'SDH',
          selected: true,
          forced: false,
        ),
        MediaSubtitleTrack(
          id: 202,
          index: 4,
          codec: 'ass',
          language: 'Spanish',
          languageCode: 'es',
          selected: false,
          forced: true,
        ),
      ];

      final selected = ngMapSubtitleTracks(
        sourceTracks: sourceSubs,
        selectedChoice: const PlaybackSourceSubtitleChoice.source(202),
      );
      expect(selected, hasLength(2));
      expect(selected[0].id, '201');
      expect(selected[0].label, 'English');
      expect(selected[0].detail, 'SDH · SRT');
      expect(selected[0].selected, isFalse);

      expect(selected[1].id, '202');
      expect(selected[1].label, t.videoControls.forcedTrack(label: 'Spanish'));
      expect(selected[1].detail, 'ASS');
      expect(selected[1].selected, isTrue);

      final off = ngMapSubtitleTracks(
        sourceTracks: sourceSubs,
        selectedChoice: const PlaybackSourceSubtitleChoice.off(),
      );
      expect(off.every((t) => !t.selected), isTrue);

      final engineOffOverridesStaleChoice = ngMapSubtitleTracks(
        sourceTracks: sourceSubs,
        selectedChoice: const PlaybackSourceSubtitleChoice.source(201),
        burnsSelectedSubtitle: false,
        selectedNativeTrack: SubtitleTrack.off,
      );
      expect(engineOffOverridesStaleChoice.every((t) => !t.selected), isTrue);

      final burnedInHonoursChoiceWhenEngineOff = ngMapSubtitleTracks(
        sourceTracks: sourceSubs,
        selectedChoice: const PlaybackSourceSubtitleChoice.source(201),
        burnsSelectedSubtitle: true,
        selectedNativeTrack: SubtitleTrack.off,
      );
      expect(burnedInHonoursChoiceWhenEngineOff[0].selected, isTrue);
    });
  });

  group('facts line and version label', () {
    const version4kHdr = MediaVersion(
      id: 'v1',
      width: 3840,
      height: 2160,
      videoResolution: '4k',
      parts: [
        MediaPart(
          id: 'p1',
          streams: [
            MediaStream(id: 'v', kind: MediaStreamKind.video, codec: 'hevc', hdr: true),
            MediaStream(id: 'a', kind: MediaStreamKind.audio, codec: 'truehd', channels: 8, isDefault: true),
          ],
        ),
      ],
    );
    const version1080pSdr = MediaVersion(
      id: 'v2',
      width: 1920,
      height: 1080,
      videoResolution: '1080',
      parts: [
        MediaPart(
          id: 'p2',
          streams: [
            MediaStream(id: 'v', kind: MediaStreamKind.video, codec: 'h264'),
            MediaStream(id: 'a', kind: MediaStreamKind.audio, codec: 'aac', channels: 2, isDefault: true),
          ],
        ),
      ],
    );

    test('sets versionLabel only when more than one version exists', () {
      final movie = MediaItem.plex(id: 'm1', kind: MediaKind.movie, title: 'Avatar');

      expect(ngBuildVersionLabel(metadata: movie, availableVersions: [version4kHdr], selectedMediaIndex: 0), isNull);
      expect(
        ngBuildVersionLabel(metadata: movie, availableVersions: [version4kHdr, version1080pSdr], selectedMediaIndex: 0),
        '4K',
      );
      expect(
        ngBuildVersionLabel(metadata: movie, availableVersions: [version4kHdr, version1080pSdr], selectedMediaIndex: 1),
        '1080p',
      );

      final namedSameRes = [
        version1080pSdr.copyWith(name: 'Theatrical'),
        version1080pSdr.copyWith(name: "Director's Cut"),
      ];
      expect(
        ngBuildVersionLabel(metadata: movie, availableVersions: namedSameRes, selectedMediaIndex: 1),
        "Director's Cut",
      );
    });

    test('builds movie facts with resolution, HDR, and audio summary while omitting SDR', () {
      final movie = MediaItem.plex(id: 'm1', kind: MediaKind.movie, title: 'Avatar');

      final hdrFacts = ngBuildPlayerFacts(
        metadata: movie,
        availableVersions: [version4kHdr],
        selectedMediaIndex: 0,
        audio: const [NgPlayerTrack(id: '101', label: 'English', detail: 'TrueHD · 7.1', selected: true)],
      );
      expect(hdrFacts, '4K · HDR · English TrueHD 7.1');

      final sdrFacts = ngBuildPlayerFacts(
        metadata: movie,
        availableVersions: [version1080pSdr],
        selectedMediaIndex: 0,
        audio: const [NgPlayerTrack(id: '102', label: 'English', detail: 'AAC · Stereo', selected: true)],
      );
      expect(sdrFacts, '1080p · English AAC Stereo');
    });

    test('prefixes episode facts with season, episode, and title', () {
      final episode = MediaItem.plex(
        id: 'ep1',
        kind: MediaKind.episode,
        title: 'Man City',
        grandparentTitle: 'Ted Lasso',
        parentIndex: 2,
        index: 4,
      );
      const versionDv = MediaVersion(
        id: 'v-dv',
        width: 3840,
        height: 2160,
        videoResolution: '4k',
        parts: [
          MediaPart(
            id: 'p-dv',
            streams: [MediaStream(id: 'v', kind: MediaStreamKind.video, codec: 'hevc', dolbyVision: true)],
          ),
        ],
      );

      final facts = ngBuildPlayerFacts(
        metadata: episode,
        availableVersions: [versionDv],
        selectedMediaIndex: 0,
        audio: const [NgPlayerTrack(id: '10', label: 'English', detail: 'E-AC3 · 5.1', selected: true)],
      );

      expect(facts, 'S2 E4 · Man City · 4K · Dolby Vision · English E-AC3 5.1');
    });

    test('the playing audio says the codec once and the layout last', () {
      expect(
        ngAudioFactsSummary(const NgPlayerTrack(id: '1', label: 'Japanese', detail: '2.0 FLAC · FLAC Stereo')),
        'Japanese FLAC 2.0',
      );
      expect(
        ngAudioFactsSummary(const NgPlayerTrack(id: '2', label: 'English', detail: 'TrueHD 7.1')),
        'English TrueHD 7.1',
      );
      expect(
        ngAudioFactsSummary(const NgPlayerTrack(id: '3', label: 'English', detail: 'AAC Stereo')),
        'English AAC Stereo',
      );
      expect(ngAudioFactsSummary(const NgPlayerTrack(id: '4', label: 'English')), 'English');
      expect(
        ngAudioFactsSummary(const NgPlayerTrack(id: '5', label: 'Commentary 2', detail: 'AC3 5.1')),
        'Commentary 2 AC3 5.1',
        reason: 'a bare number in the name is not a layout',
      );
    });
  });
}
