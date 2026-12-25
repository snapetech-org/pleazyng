import 'package:flutter/widgets.dart';
import 'package:plezy/widgets/media_context_menu.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_part.dart';
import 'package:plezy/media/media_rating.dart';
import 'package:plezy/media/media_role.dart';
import 'package:plezy/media/media_stream.dart';
import 'package:plezy/media/media_version.dart';
import 'package:plezy/ng/core/detail/ng_detail_controller.dart';
import 'package:plezy/ng/core/detail/ng_extras.dart';
import 'package:plezy/ng/core/detail/ng_play_rule.dart';
import 'package:plezy/ng/core/detail/ng_versions.dart';
import 'package:plezy/ng/tv/detail/ng_detail_actions.dart';
import 'package:plezy/ng/tv/detail/ng_more_panel.dart';

import '../../test_helpers/media_items.dart';

/// Detail-page fixtures built from the S2 boards' titles (art from test/ng/s3c/art).

const int _min = 60000;

MediaVersion boardVersion({
  required String id,
  required int height,
  required String videoCodec,
  required String audioCodec,
  required int channels,
  String? audioTitle,
  bool hdr = false,
  MediaHdrType? hdrType,
  bool dolbyVision = false,
  String file = 'movie.mkv',
  int sizeGb10 = 0,
  int? bitrateKbps,
  int subtitles = 0,
  int audioTracks = 1,
}) {
  final streams = <MediaStream>[
    MediaStream(
      id: '$id-v',
      kind: MediaStreamKind.video,
      codec: videoCodec,
      hdr: hdr || hdrType != null,
      hdrType: hdrType,
      dolbyVision: dolbyVision,
    ),
    for (var i = 0; i < audioTracks; i++)
      MediaStream(
        id: '$id-a$i',
        kind: MediaStreamKind.audio,
        codec: audioCodec,
        channels: channels,
        title: audioTitle,
        displayTitle: audioTitle,
        language: 'English',
        languageCode: 'eng',
        isDefault: i == 0,
      ),
    for (var i = 0; i < subtitles; i++)
      MediaStream(id: '$id-s$i', kind: MediaStreamKind.subtitle, languageCode: 'l$i', language: 'L$i'),
  ];
  return MediaVersion(
    id: id,
    height: height,
    width: height * 16 ~/ 9,
    videoResolution: height >= 2160 ? '4k' : '$height',
    videoCodec: videoCodec,
    bitrate: bitrateKbps,
    container: 'mkv',
    parts: [MediaPart(id: '$id-p', file: '/media/$file', sizeBytes: sizeGb10 * 100000000, streams: streams)],
  );
}

MediaItem boardMovie({
  required String id,
  required String title,
  required int year,
  required String library,
  required MediaVersion version,
  String guid = 'plex://movie/board',
  String? summary,
  String? rating,
  int minutes = 120,
  int? playedMinutes,
  List<String> genres = const [],
  String? backdrop,
  String? logo,
  String? poster,
  List<MediaRole> roles = const [],
  List<MediaRole> directors = const [],
  String? edition,
  List<MediaVersion>? versions,
}) {
  final item = testMediaItem(
    id: id,
    guid: guid,
    title: title,
    year: year,
    summary: summary,
    contentRating: rating,
    durationMs: minutes * _min,
    viewOffsetMs: playedMinutes == null ? null : (playedMinutes * _min),
    lastViewedAt: playedMinutes == null ? null : 1796000000,
    genres: genres,
    artPath: backdrop,
    backdropPaths: backdrop == null ? null : [backdrop],
    clearLogoPath: logo,
    thumbPath: poster,
    roles: roles,
    directorRoles: directors,
    mediaVersions: versions ?? [version],
    libraryId: library.toLowerCase().replaceAll(' ', '-'),
    libraryTitle: library,
    serverId: 's1',
    serverName: 'Home server',
  );
  return edition == null ? item : (item as PlexMediaItem).copyWith(editionTitle: edition);
}

MediaRole person(String name, String file, String role) =>
    MediaRole(id: 'p-$file', tag: name, role: role, thumbPath: file == 'none' ? null : 'art:person-$file.jpg');

MediaItem boardTrailer() => testMediaItem(
  id: 'trailer-1',
  backend: MediaBackend.jellyfin,
  kind: MediaKind.clip,
  title: 'Trailer',
  raw: const {'ExtraType': 'Trailer'},
);

List<MediaItem> boardRelated() => [
  for (final (i, p) in const [
    'kit-dune-2021-poster.jpg',
    'kit-arrival-2016-poster.jpg',
    'kit-gravity-2013-poster.jpg',
    'kit-coco-2017-poster.jpg',
    'kit-godzilla-minus-one-2023-poster.jpg',
    'kit-elf-2003-poster.jpg',
    'kit-coraline-2009-poster.jpg',
    'kit-finding-nemo-2003-poster.jpg',
    'kit-back-to-the-future-1985-poster.jpg',
    'kit-home-alone-1990-poster.jpg',
  ].indexed)
    testMediaItem(
      id: 'rel-$i',
      guid: 'plex://movie/rel-$i',
      title: 'Related $i',
      year: 2000 + i,
      thumbPath: 'art:$p',
      serverId: 's1',
    ),
];

/// Answers from memory, at once.
class FakeDetailSource implements NgDetailSource {
  FakeDetailSource({
    this.copyList = const [],
    this.relatedList = const [],
    this.extrasList = const [],
    this.watchlist,
    this.fulls = const {},
    this.goneIds = const {},
    this.seasonsList = const [],
    this.episodesBySeason = const {},
    this.onDeckItem,
    this.parents = const {},
  });

  /// Parent of a child, by the child's id.
  final Map<String, MediaItem> parents;

  final List<MediaItem> seasonsList;
  final Map<String, List<MediaItem>> episodesBySeason;
  final MediaItem? onDeckItem;

  final List<MediaItem> copyList;
  final List<MediaItem> relatedList;
  final List<MediaItem> extrasList;
  final bool? watchlist;
  final Map<String, MediaItem> fulls;

  /// Items the server says are not there (a 404).
  final Set<String> goneIds;

  @override
  Future<MediaItem?> full(MediaItem item) async => goneIds.contains(item.id) ? null : (fulls[item.id] ?? item);

  @override
  Future<List<MediaItem>> copies(MediaItem item) async => copyList;

  @override
  Future<List<MediaItem>> related(MediaItem item) async => relatedList;

  @override
  Future<List<MediaItem>> extras(MediaItem item) async => extrasList;

  @override
  Future<List<MediaItem>> children(MediaItem parent) async =>
      parent.kind == MediaKind.show ? seasonsList : (episodesBySeason[parent.id] ?? const []);

  @override
  Future<MediaItem?> parent(MediaItem item) async => parents[item.id];

  @override
  Future<MediaItem?> onDeck(MediaItem show) async => onDeckItem;

  /// Tracker scores the source answers with (tests set them).
  List<MediaRatingSource> community = const [];

  @override
  Stream<List<MediaRatingSource>> communityRatings(MediaItem item) =>
      community.isEmpty ? const Stream.empty() : Stream.value(community);

  @override
  Future<bool?> inWatchlist(MediaItem item) async => watchlist;
}

/// Records what the page asked for.
class FakeDetailActions implements NgDetailActions {
  final List<String> calls = [];
  bool watchlistResult = true;

  /// What the quiet audio and subtitles line says; null leaves it out.
  String? tracksLine;

  @override
  Future<String?> playbackTracksLine(
    BuildContext context,
    MediaItem item, {
    int? mediaIndex,
    bool short = false,
  }) async => tracksLine;

  /// How many times the Audio & subtitles chooser was opened, and what it answers.
  int trackChoosers = 0;
  bool trackChoice = true;

  @override
  Future<bool> chooseAudioAndSubtitles(BuildContext context, MediaItem item, {int? mediaIndex}) async {
    trackChoosers++;
    return trackChoice;
  }

  @override
  void play(BuildContext context, NgVersionOption option) => calls.add('play ${option.key}');

  @override
  Future<void> shuffleSeason(BuildContext context, MediaItem season) async => calls.add('shuffle ${season.id}');
  @override
  void playEpisode(BuildContext context, MediaItem episode) => calls.add('episode ${episode.id}');

  @override
  void playFromStart(BuildContext context, MediaItem item, {int? mediaIndex}) =>
      calls.add('start ${item.id} ${mediaIndex ?? ''}'.trimRight());

  @override
  Future<bool> playVersionAndQuality(BuildContext context, NgVersionOption option) async {
    calls.add('version ${option.copy.id} ${option.mediaIndex}');
    return true;
  }

  @override
  void playTrailer(BuildContext context, MediaItem trailer) => calls.add('trailer ${trailer.id}');

  @override
  Future<void> setWatched(BuildContext context, List<MediaItem> copies, bool watched) async =>
      calls.add('watched $watched ${copies.length}');

  @override
  Future<bool> setWatchlist(BuildContext context, MediaItem item, bool add) async {
    calls.add('watchlist $add');
    return watchlistResult;
  }

  @override
  void openPerson(BuildContext context, MediaItem title, NgPerson person) => calls.add('person ${person.name}');

  @override
  void openItem(BuildContext context, MediaItem item) => calls.add('open ${item.id}');

  NgExtras? extrasHandle;

  @override
  NgExtras? extras(BuildContext context, MediaItem item) => extrasHandle;

  /// What the gone page offers (tests set it).
  bool goneLookFor = false;
  bool goneRequest = false;

  @override
  Future<NgGoneOffers> goneOffers(BuildContext context, MediaItem item) async => NgGoneOffers(
    lookFor: goneLookFor ? (_) => calls.add('lookFor ${item.id}') : null,
    request: goneRequest ? (_) => calls.add('request ${item.id}') : null,
  );

  @override
  Future<void> openSeason(BuildContext context, NgDetailController show) async =>
      calls.add('season ${show.season?.id}');

  @override
  Future<bool> openEpisode(BuildContext context, MediaItem episode) async {
    calls.add('openEpisode ${episode.id}');
    return false;
  }

  @override
  void showMenu(BuildContext focusContext) {
    calls.add('menu');
    final more = lastMore;
    if (more == null) return;
    showNgMorePanel(
      focusContext,
      title: lastTitle ?? '',
      info: more,
      choices: menuChoices,
    ).then((value) => calls.add('menu:$value'));
  }

  /// The app menu's entries for a movie as an admin sees them (the S2 more-panel board).
  List<MediaMenuChoice> menuChoices = const [
    MediaMenuChoice(value: 'play_from_beginning', label: 'Play from Beginning'),
    MediaMenuChoice(value: 'play_trailer', label: 'Play trailer'),
    MediaMenuChoice(value: 'watch', label: 'Mark as Watched'),
    MediaMenuChoice(value: 'rate', label: 'Rate'),
    MediaMenuChoice(value: 'edit_metadata', label: 'Edit Metadata'),
    MediaMenuChoice(value: 'refresh_metadata', label: 'Refresh Metadata'),
    MediaMenuChoice(value: 'quick_tag', label: 'Quick Tag'),
    MediaMenuChoice(value: 'match', label: 'Fix Match'),
    MediaMenuChoice(value: 'show_link', label: 'Show link'),
    MediaMenuChoice(value: 'show_watch_link', label: 'Show watch link'),
    MediaMenuChoice(value: 'play_version', label: 'Play Version...'),
    MediaMenuChoice(value: 'fileinfo', label: 'File Info'),
    MediaMenuChoice(value: 'play_external', label: 'Play in External Player'),
    MediaMenuChoice(value: 'download', label: 'Download'),
    MediaMenuChoice(value: 'toggle_watchlist', label: 'Add to Watchlist'),
    MediaMenuChoice(value: 'add_to', label: 'Add to...'),
    MediaMenuChoice(value: 'delete_media', label: 'Delete movie from server', destructive: true),
  ];

  @override
  Widget decorate(
    BuildContext context,
    MediaItem item,
    Widget child, {
    VoidCallback? onPlayTrailer,
    NgMoreInfo? more,
    NgExtras? extras,
    MediaItem? streamItem,
  }) {
    lastMore = more;
    lastTitle = item.displayTitle;
    return child;
  }

  NgMoreInfo? lastMore;
  String? lastTitle;
  int? saved;

  @override
  Future<int?> savedVersion(MediaItem copy) async => saved;

  @override
  Future<void> rememberVersion(MediaItem copy, int? index) async {
    calls.add('remember:${copy.title}:$index');
    saved = index;
  }

  NgPlayRule? rule;

  @override
  Future<NgPlayRule?> playRule(MediaItem item) async => rule;

  @override
  Future<void> setPlayRule(MediaItem item, NgPlayRule? next) async {
    calls.add('rule:${next?.encoded}');
    rule = next;
  }
}

// ---- The four S2 movie boards ----

const String _avatarSummary =
    'A paraplegic Marine dispatched to the moon Pandora on a unique mission becomes torn between following his '
    'orders and protecting the world he feels is his home.';

List<MediaRole> get avatarCast => [
  person('Sam Worthington', 'sam-worthington', 'Jake Sully'),
  person('Zoe Saldaña', 'zoe-salda-a', 'Neytiri'),
  person('Sigourney Weaver', 'sigourney-weaver', 'Dr. Grace Augustine'),
  person('Stephen Lang', 'stephen-lang', 'Colonel Miles Quaritch'),
  person('Michelle Rodriguez', 'michelle-rodriguez', 'Trudy Chacon'),
  person('Giovanni Ribisi', 'giovanni-ribisi', 'Parker Selfridge'),
  person('Joel David Moore', 'joel-david-moore', 'Norm Spellman'),
  person('CCH Pounder', 'cch-pounder', 'Mo’at'),
  person('Wes Studi', 'none', 'Eytukan'),
];

List<MediaRole> get wayOfWaterCast => [
  person('Sam Worthington', 'sam-worthington', 'Jake Sully'),
  person('Zoe Saldaña', 'zoe-salda-a', 'Neytiri'),
  person('Sigourney Weaver', 'sigourney-weaver', 'Kiri'),
  person('Stephen Lang', 'stephen-lang', 'Colonel Miles Quaritch'),
  person('CCH Pounder', 'cch-pounder', 'Mo’at'),
  person('Giovanni Ribisi', 'giovanni-ribisi', 'Parker Selfridge'),
  person('Joel David Moore', 'joel-david-moore', 'Norm Spellman'),
];

List<MediaRole> get cameron => [MediaRole(id: 'p-jc', tag: 'James Cameron', thumbPath: 'art:person-james-cameron.jpg')];

/// movie-single: 180 (2026), one 1080p copy.
({MediaItem item, FakeDetailSource source}) movieSingle() {
  final item = boardMovie(
    id: '180',
    guid: 'plex://movie/180',
    title: '180',
    year: 2026,
    library: 'Movies',
    rating: 'TV-MA',
    minutes: 95,
    genres: const ['Crime'],
    summary:
        'When an unexpected road rage incident puts his son in critical condition, an enraged father spirals down a '
        'dark path of emotional turmoil and vengeance.',
    backdrop: 'art:kit-180-2026-backdrop.jpg',
    logo: 'art:kit-180-2026-logo.png',
    directors: const [MediaRole(id: 'p-ay', tag: 'Alex Yazbek')],
    roles: [
      person('Prince Grootboom', 'prince-grootboom', 'Zak'),
      person('Noxolo Dlamini', 'noxolo-dlamini', 'Portia'),
      person('Danica De La Rey', 'danica-de-la-rey', 'Layla'),
      person('Warren Masemola', 'warren-masemola', 'Lerumo'),
      person('Desmond Dube', 'desmond-dube', 'Floyd'),
      person('Fana Mokoena', 'fana-mokoena', 'Eezy'),
      person('Kabelo Thai', 'kabelo-thai', 'Karwas'),
    ],
    version: boardVersion(id: '180-v', height: 1080, videoCodec: 'h264', audioCodec: 'ac3', channels: 6),
  );
  return (
    item: item.withRatings(),
    source: FakeDetailSource(relatedList: boardRelated(), extrasList: [boardTrailer()], watchlist: false),
  );
}

/// movie-versions: Avatar (2009), 4K in progress, 1080p and 3D.
({MediaItem item, FakeDetailSource source}) movieVersions() {
  MediaItem copy(String id, String library, MediaVersion v, {int? played, String? edition, int minutes = 162}) =>
      boardMovie(
        id: id,
        guid: 'plex://movie/avatar',
        title: 'Avatar',
        year: 2009,
        library: library,
        rating: 'PG-13',
        minutes: minutes,
        playedMinutes: played,
        genres: const ['Action'],
        summary: _avatarSummary,
        backdrop: 'art:kit-avatar-2009-backdrop.jpg',
        logo: 'art:kit-avatar-2009-logo.png',
        directors: cameron,
        roles: avatarCast,
        edition: edition,
        version: v,
      );
  final main = copy(
    'av-4k',
    'Movies 4K',
    boardVersion(
      id: 'av-4k-v',
      height: 2160,
      videoCodec: 'hevc',
      audioCodec: 'truehd',
      channels: 8,
      audioTitle: 'TrueHD Atmos 7.1',
      hdrType: MediaHdrType.hdr10,
      file: 'Avatar (2009) Remux-2160p.mkv',
      sizeGb10: 765,
      bitrateKbps: 63000,
      subtitles: 44,
      audioTracks: 2,
    ),
    played: 73,
  );
  final hd = copy(
    'av-hd',
    'Movies',
    boardVersion(
      id: 'av-hd-v',
      height: 1080,
      videoCodec: 'h264',
      audioCodec: 'eac3',
      channels: 6,
      audioTitle: 'DD+ Atmos 5.1',
      file: 'Avatar (2009) Bluray-1080p.mkv',
      sizeGb10: 159,
      bitrateKbps: 13000,
      subtitles: 10,
    ),
  );
  final threeD = copy(
    'av-3d',
    '3D Movies',
    boardVersion(
      id: 'av-3d-v',
      height: 1080,
      videoCodec: 'h264',
      audioCodec: 'dca',
      channels: 6,
      audioTitle: 'DTS-HD MA 5.1',
      file: 'Avatar (2009) 3D HSBS Bluray-1080p.mkv',
      sizeGb10: 281,
      bitrateKbps: 21000,
      subtitles: 2,
      audioTracks: 2,
    ),
    minutes: 178,
  );
  return (
    item: main.withRatings(82),
    source: FakeDetailSource(
      copyList: [hd, threeD],
      relatedList: boardRelated(),
      extrasList: [boardTrailer()],
      watchlist: false,
    ),
  );
}

/// movie-two4k: Alien: Romulus (2024), 4K Remux, 4K WEB (in progress), 1080p.
({MediaItem item, FakeDetailSource source}) movieTwo4k() {
  MediaItem copy(String id, String library, MediaVersion v, {int? played}) => boardMovie(
    id: id,
    guid: 'plex://movie/romulus',
    title: 'Alien: Romulus',
    year: 2024,
    library: library,
    rating: 'R',
    minutes: 119,
    playedMinutes: played,
    genres: const ['Science fiction'],
    summary:
        'While scavenging the deep ends of a derelict space station, a group of young space colonists come face to '
        'face with the most terrifying life form in the universe.',
    backdrop: 'art:kit-alien-romulus-2024-backdrop.jpg',
    logo: 'art:kit-alien-romulus-2024-logo.png',
    directors: [MediaRole(id: 'p-fa', tag: 'Fede Álvarez', thumbPath: 'art:person-fede-lvarez.jpg')],
    roles: [
      person('Cailee Spaeny', 'cailee-spaeny', 'Rain'),
      person('David Jonsson', 'david-jonsson', 'Andy'),
      person('Archie Renaux', 'archie-renaux', 'Tyler'),
      person('Isabela Merced', 'isabela-merced', 'Kay'),
      person('Spike Fearn', 'spike-fearn', 'Bjorn'),
      person('Aileen Wu', 'aileen-wu', 'Navarro'),
      person('Rosie Ede', 'rosie-ede', 'WY Officer'),
    ],
    version: v,
  );
  final remux = copy(
    'ar-remux',
    'Movies 4K',
    boardVersion(
      id: 'ar-remux-v',
      height: 2160,
      videoCodec: 'hevc',
      audioCodec: 'truehd',
      channels: 8,
      audioTitle: 'TrueHD Atmos 7.1',
      hdrType: MediaHdrType.hdr10,
      file: 'Alien Romulus (2024) Remux-2160p.mkv',
    ),
  );
  final web = copy(
    'ar-web',
    'Movies 4K Web',
    boardVersion(
      id: 'ar-web-v',
      height: 2160,
      videoCodec: 'hevc',
      audioCodec: 'truehd',
      channels: 6,
      audioTitle: 'Atmos',
      hdrType: MediaHdrType.hdr10,
      file: 'Alien Romulus (2024) WEBDL-2160p.mkv',
    ),
    played: 72,
  );
  final hd = copy(
    'ar-hd',
    'Movies',
    boardVersion(
      id: 'ar-hd-v',
      height: 1080,
      videoCodec: 'h264',
      audioCodec: 'ac3',
      channels: 6,
      file: 'Alien Romulus (2024) Bluray-1080p.mkv',
    ),
  );
  return (
    item: remux.withRatings(85),
    source: FakeDetailSource(
      copyList: [web, hd],
      relatedList: boardRelated(),
      extrasList: [boardTrailer()],
      watchlist: false,
    ),
  );
}

/// movie-four: Avatar: The Way of Water (2022), four copies, no logo (the title in text).
({MediaItem item, FakeDetailSource source}) movieFour() {
  MediaItem copy(String id, String library, MediaVersion v) => boardMovie(
    id: id,
    guid: 'plex://movie/way-of-water',
    title: 'Avatar: The Way of Water',
    year: 2022,
    library: library,
    rating: 'PG-13',
    minutes: 192,
    genres: const ['Science fiction'],
    summary:
        'Jake Sully lives with his new family on the moon Pandora. When a familiar threat returns to finish what was '
        'started, Jake must work with Neytiri and the army of the Na’vi to protect their home.',
    backdrop: 'art:kit-avatar-the-way-of-water-2022-backdrop.jpg',
    directors: cameron,
    roles: wayOfWaterCast,
    version: v,
  );
  final remux = copy(
    'ww-remux',
    'Movies 4K',
    boardVersion(
      id: 'ww-r',
      height: 2160,
      videoCodec: 'hevc',
      audioCodec: 'truehd',
      channels: 8,
      audioTitle: 'TrueHD Atmos 7.1',
      hdrType: MediaHdrType.hdr10,
      file: 'Avatar The Way of Water (2022) Remux-2160p.mkv',
    ),
  );
  final web = copy(
    'ww-web',
    'Movies 4K Web',
    boardVersion(
      id: 'ww-w',
      height: 2160,
      videoCodec: 'hevc',
      audioCodec: 'truehd',
      channels: 6,
      audioTitle: 'Atmos',
      hdrType: MediaHdrType.hdr10,
      file: 'Avatar The Way of Water (2022) WEBDL-2160p.mkv',
    ),
  );
  final hd = copy(
    'ww-hd',
    'Movies',
    boardVersion(
      id: 'ww-h',
      height: 1080,
      videoCodec: 'h264',
      audioCodec: 'ac3',
      channels: 6,
      file: 'Avatar The Way of Water (2022) Bluray-1080p.mkv',
    ),
  );
  final threeD = copy(
    'ww-3d',
    '3D Movies',
    boardVersion(
      id: 'ww-3',
      height: 1080,
      videoCodec: 'h264',
      audioCodec: 'ac3',
      channels: 6,
      file: 'Avatar The Way of Water (2022) 3D HSBS-1080p.mkv',
    ),
  );
  return (
    item: remux.withRatings(92),
    source: FakeDetailSource(
      copyList: [web, hd, threeD],
      relatedList: boardRelated(),
      extrasList: [boardTrailer()],
      watchlist: false,
    ),
  );
}

extension on MediaItem {
  /// The board's audience score (180 shows 26 %).
  MediaItem withRatings([int pct = 26]) => (this as PlexMediaItem).copyWith(
    ratings: [MediaRatingSource(source: 'audience', value: pct / 10)],
  );
}

// ---- S2 show ----

/// show: Ted Lasso (2020 to 2023), season 2 open on its next episode, E4.
({MediaItem item, FakeDetailSource source}) showBoard() {
  final show = testMediaItem(
    id: 'ted',
    kind: MediaKind.show,
    guid: 'plex://show/ted',
    title: 'Ted Lasso',
    year: 2020,
    contentRating: 'TV-MA',
    genres: const ['Comedy'],
    summary:
        'In a shock development struggling English Premier League team AFC Richmond hires American football coach '
        'Ted Lasso as its new manager, despite his total lack of experience in soccer.',
    artPath: 'art:kit-ted-lasso-2020-backdrop.jpg',
    backdropPaths: const ['art:kit-ted-lasso-2020-backdrop.jpg'],
    clearLogoPath: 'art:kit-ted-lasso-2020-logo.png',
    libraryId: 'tv',
    libraryTitle: 'TV Shows',
    serverId: 's1',
    roles: [
      MediaRole(id: 'x-sudeikis', tag: 'Jason Sudeikis', role: 'Ted Lasso'),
      MediaRole(id: 'x-waddingham', tag: 'Hannah Waddingham', role: 'Rebecca Welton'),
      MediaRole(id: 'x-goldstein', tag: 'Brett Goldstein', role: 'Roy Kent'),
    ],
  ).withRatings(94);
  MediaItem season(int index, int count, int year) => testMediaItem(
    id: 'ted-s$index',
    kind: MediaKind.season,
    title: index == 0 ? 'Specials' : 'Season $index',
    index: index,
    year: year,
    parentId: 'ted',
    leafCount: count,
    serverId: 's1',
  );
  final seasons = [season(1, 10, 2020), season(2, 12, 2021), season(3, 12, 2023), season(0, 2, 2021)];
  const titles = [
    'Goodbye Earl',
    'Lavender',
    'Do the Right-Est Thing',
    'Carol of the Bells',
    'Rainbow',
    'The Signal',
    'Headspace',
    'Man City',
    'Beard After Hours',
    'No Weddings and a Funeral',
    'Midnight Train to Royston',
    'Inverting the Pyramid of Success',
  ];
  const minutes = [33, 31, 32, 31, 39, 35, 36, 46, 41, 38, 44, 48];
  final episodes = [
    for (var i = 0; i < 12; i++)
      testMediaItem(
        id: 'ted-s2e${i + 1}',
        kind: MediaKind.episode,
        title: titles[i],
        index: i + 1,
        parentIndex: 2,
        parentId: 'ted-s2',
        grandparentTitle: 'Ted Lasso',
        durationMs: minutes[i] * _min,
        viewCount: i < 3 ? 1 : null,
        thumbPath: 'art:ted-s2e${i + 1}.jpg',
        summary: i == 3
            ? 'It’s Christmas in Richmond. Rebecca enlists Ted for a secret mission, Roy and Keeley search for a miracle, '
                  'and the Higginses open up their home.'
            : 'An episode of the second season.',
        mediaVersions: [
          boardVersion(
            id: 'ted-v$i',
            height: i >= 3 && i <= 5 ? 2160 : 1080,
            videoCodec: 'hevc',
            audioCodec: 'eac3',
            channels: 6,
            audioTitle: 'Atmos',
            dolbyVision: i >= 3 && i <= 5,
            hdr: i >= 3 && i <= 5,
          ),
        ],
        serverId: 's1',
      ),
  ];
  return (
    item: show,
    source: FakeDetailSource(
      extrasList: [boardTrailer()],
      watchlist: false,
      seasonsList: seasons,
      episodesBySeason: {'ted-s2': episodes},
      onDeckItem: episodes[3],
    ),
  );
}

/// One copy with two versions in its own file list (4K and 1080p): the case the app's remembered version is for.
({MediaItem item, FakeDetailSource source}) movieTwoVersions() {
  final uhd = boardVersion(
    id: 'tv-4k',
    height: 2160,
    videoCodec: 'hevc',
    audioCodec: 'truehd',
    channels: 8,
    audioTitle: 'TrueHD Atmos 7.1',
    hdr: true,
  );
  final hd = boardVersion(id: 'tv-hd', height: 1080, videoCodec: 'h264', audioCodec: 'ac3', channels: 6);
  final item = boardMovie(
    id: 'two-versions',
    title: 'Arrival',
    year: 2016,
    library: 'Movies',
    version: uhd,
    versions: [uhd, hd],
  );
  return (item: item, source: FakeDetailSource());
}

/// Copies whose line 2 runs long ("Dolby Vision · DTS-HD MA 7.1"): no tile may cut its sound format.
({MediaItem item, FakeDetailSource source}) movieLongAudio() {
  MediaItem copy(String id, String library, MediaVersion v) =>
      boardMovie(id: id, guid: 'plex://movie/long', title: 'Long Audio', year: 2025, library: library, version: v);
  final remux = copy(
    'la-remux',
    'Movies 4K',
    boardVersion(
      id: 'la-remux-v',
      height: 2160,
      videoCodec: 'hevc',
      audioCodec: 'dca',
      channels: 8,
      audioTitle: 'DTS-HD MA 7.1',
      dolbyVision: true,
      file: 'Long Audio (2025) Remux-2160p.mkv',
    ),
  );
  final web = copy(
    'la-web',
    'Movies 4K Web',
    boardVersion(
      id: 'la-web-v',
      height: 2160,
      videoCodec: 'hevc',
      audioCodec: 'eac3',
      channels: 6,
      dolbyVision: true,
      file: 'Long Audio (2025) WEBDL-2160p.mkv',
    ),
  );
  final hd = copy(
    'la-hd',
    'Movies',
    boardVersion(
      id: 'la-hd-v',
      height: 1080,
      videoCodec: 'hevc',
      audioCodec: 'dca',
      channels: 8,
      audioTitle: 'DTS-HD MA 7.1',
      dolbyVision: true,
      file: 'Long Audio (2025) Bluray-1080p.mkv',
    ),
  );
  return (item: remux, source: FakeDetailSource(copyList: [web, hd]));
}

/// Two copies of one film, the one in progress with no resolution on the server (a file Plex never analysed).
({MediaItem item, FakeDetailSource source}) movieUnknownResolution() {
  MediaItem copy(String id, String library, MediaVersion v, {int? played}) => boardMovie(
    id: id,
    guid: 'plex://movie/unknown-res',
    title: 'Wildwood',
    year: 2025,
    library: library,
    rating: 'PG',
    minutes: 130,
    playedMinutes: played,
    genres: const ['Animation'],
    summary: _avatarSummary,
    backdrop: 'art:kit-avatar-2009-backdrop.jpg',
    logo: 'art:kit-avatar-2009-logo.png',
    directors: cameron,
    roles: avatarCast,
    version: v,
  );
  final main = copy(
    'uw-a',
    'Movies',
    boardVersion(id: 'uw-a-v', height: 0, videoCodec: 'h264', audioCodec: 'eac3', channels: 6, file: 'Wildwood.mkv'),
    played: 5,
  );
  final other = copy(
    'uw-b',
    'Movies',
    boardVersion(
      id: 'uw-b-v',
      height: 1080,
      videoCodec: 'h264',
      audioCodec: 'eac3',
      channels: 6,
      file: 'Wildwood-b.mkv',
    ),
  );
  return (
    item: main,
    source: FakeDetailSource(
      copyList: [other],
      relatedList: boardRelated(),
      extrasList: [boardTrailer()],
      watchlist: false,
    ),
  );
}
