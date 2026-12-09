import 'package:plezy/widgets/visibility_aware_image.dart';
import 'app_icon.dart';
import '../utils/apple_store_profile.dart';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:simple_icons/simple_icons.dart';

/// Brand marks used for official provider hand-offs and connection actions.
///
/// The icon glyphs come from Simple Icons and are kept in their published
/// shapes and brand colors. When neither a bundled asset nor Simple Icons has
/// the provider's mark, the widget can hotlink its official-domain logo from
/// Brandfetch when the build has been configured with a public client ID.
class ConnectorBrandMark extends StatelessWidget {
  const ConnectorBrandMark({super.key, required this.providerId, required this.name, this.size = 24, this.logoDomain});

  final String providerId;
  final String name;
  final double size;

  /// Curated official domain for directory entries whose provider ID is not
  /// itself a domain. Caller supplied values are validated before use.
  final String? logoDomain;

  /// Brandfetch documents this as a public client ID for its Logo API.
  static const String _brandfetchClientId = String.fromEnvironment('BRANDFETCH_CLIENT_ID');

  /// Some providers explicitly reserve reproduction rights in their terms.
  /// Their domains require a separate build-time approval after an agreement.
  static const String _brandfetchApprovedDomains = String.fromEnvironment('BRANDFETCH_APPROVED_DOMAINS');
  static const Set<String> _explicitApprovalDomains = {
    if (!appleStoreRestricted) 'alldebrid.com',
    if (!appleStoreRestricted) 'torbox.app',
  };

  /// Official domains for connection-only providers without a directory host.
  static const Map<String, String> _logoDomains = {
    'hardcover': 'hardcover.app',
    if (!appleStoreRestricted) 'real-debrid': 'real-debrid.com',
    if (!appleStoreRestricted) 'all-debrid': 'alldebrid.com',
    if (!appleStoreRestricted) 'premiumize': 'premiumize.me',
    if (!appleStoreRestricted) 'torbox': 'torbox.app',
    if (!appleStoreRestricted) 'stremio': 'stremio.com',
    'plex': 'plex.tv',
    'plex-streaming': 'plex.tv',
    'jellyfin': 'jellyfin.org',
    'emby': 'emby.media',
    'seerr': 'seerr.dev',
    'komga': 'komga.org',
    'audiobookshelf': 'audiobookshelf.org',
    'discord': 'discord.com',
  };

  /// Provider IDs map to the corresponding curated Simple Icons slug. This is
  /// the shared mapping for title hand-offs, Watchmode results, and commerce links.
  static const Map<String, String> _iconNames = {
    'netflix': 'netflix',
    'max': 'max',
    'paramount-plus': 'paramountplus',
    'starz': 'starz',
    'apple-tv-plus': 'appletv',
    'apple-tv-store': 'appletv',
    'crunchyroll': 'crunchyroll',
    'mubi': 'mubi',
    'tubi': 'tubi',
    'cbc-gem': 'cbc',
    'plex-streaming': 'plex',
    'youtube': 'youtube',
    'itvx': 'itvx',
    'channel-4': 'channel4',
    'roku-channel': 'roku',
    'samsung-tv-plus': 'samsung',
    'dazn': 'dazn',
    'fubo': 'fubo',
    'youtube-movies': 'youtube',
    'fandango-at-home': 'fandango',
    'rakuten-tv': 'rakuten',
    'kobo': 'rakutenkobo',
    'kobo-audiobooks': 'rakutenkobo',
    'kobo-comics': 'rakutenkobo',
    'indigo': 'indigo',
    'google-play-books': 'googleplay',
    'apple-books': 'apple',
    'gutenberg': 'gutenberg',
    'audible': 'audible',
    'spotify-audiobooks': 'spotify',
    'humble-comics': 'humblebundle',
    'humble-store': 'humblebundle',
    'gumroad-comics': 'gumroad',
    'webtoon': 'webtoon',
    'apple-music': 'applemusic',
    'spotify': 'spotify',
    'tidal': 'tidal',
    'soundcloud': 'soundcloud',
    'bandcamp': 'bandcamp',
    'deezer': 'deezer',
    'youtube-music': 'youtubemusic',
    'pandora': 'pandora',
    'iheartradio': 'iheartradio',
    'steam-store': 'steam',
    'gog': 'gogdotcom',
    'epic-games': 'epicgames',
    'playstation-store': 'playstation',
    'itch': 'itchdotio',
    'plex': 'plex',
    'jellyfin': 'jellyfin',
    'emby': 'emby',
    'trakt': 'trakt',
    'myanimelist': 'myanimelist',
    'anilist': 'anilist',
    'simkl': 'simkl',
    'mdblist': 'mdblist',
    'discord': 'discord',
    if (!appleStoreRestricted) 'stremio': 'stremio',
    'google-drive': 'googledrive',
    'dropbox': 'dropbox',
  };

  // Constant references keep only the supported provider glyphs reachable.
  // Looking up Simple Icons' complete catalog at runtime retains every glyph
  // and its color table in every native release.
  static const Map<String, ({IconData icon, Color color})> _brandIcons = {
    'anilist': (icon: SimpleIcons.anilist, color: SimpleIconColors.anilist),
    'apple': (icon: SimpleIcons.apple, color: SimpleIconColors.apple),
    'applemusic': (icon: SimpleIcons.applemusic, color: SimpleIconColors.applemusic),
    'appletv': (icon: SimpleIcons.appletv, color: SimpleIconColors.appletv),
    'audible': (icon: SimpleIcons.audible, color: SimpleIconColors.audible),
    'bandcamp': (icon: SimpleIcons.bandcamp, color: SimpleIconColors.bandcamp),
    'cbc': (icon: SimpleIcons.cbc, color: SimpleIconColors.cbc),
    'channel4': (icon: SimpleIcons.channel4, color: SimpleIconColors.channel4),
    'crunchyroll': (icon: SimpleIcons.crunchyroll, color: SimpleIconColors.crunchyroll),
    'dazn': (icon: SimpleIcons.dazn, color: SimpleIconColors.dazn),
    'deezer': (icon: SimpleIcons.deezer, color: SimpleIconColors.deezer),
    'discord': (icon: SimpleIcons.discord, color: SimpleIconColors.discord),
    'dropbox': (icon: SimpleIcons.dropbox, color: SimpleIconColors.dropbox),
    'emby': (icon: SimpleIcons.emby, color: SimpleIconColors.emby),
    'epicgames': (icon: SimpleIcons.epicgames, color: SimpleIconColors.epicgames),
    'fandango': (icon: SimpleIcons.fandango, color: SimpleIconColors.fandango),
    'fubo': (icon: SimpleIcons.fubo, color: SimpleIconColors.fubo),
    'gogdotcom': (icon: SimpleIcons.gogdotcom, color: SimpleIconColors.gogdotcom),
    'googledrive': (icon: SimpleIcons.googledrive, color: SimpleIconColors.googledrive),
    'googleplay': (icon: SimpleIcons.googleplay, color: SimpleIconColors.googleplay),
    'gumroad': (icon: SimpleIcons.gumroad, color: SimpleIconColors.gumroad),
    'gutenberg': (icon: SimpleIcons.gutenberg, color: SimpleIconColors.gutenberg),
    'humblebundle': (icon: SimpleIcons.humblebundle, color: SimpleIconColors.humblebundle),
    'iheartradio': (icon: SimpleIcons.iheartradio, color: SimpleIconColors.iheartradio),
    'indigo': (icon: SimpleIcons.indigo, color: SimpleIconColors.indigo),
    'itchdotio': (icon: SimpleIcons.itchdotio, color: SimpleIconColors.itchdotio),
    'itvx': (icon: SimpleIcons.itvx, color: SimpleIconColors.itvx),
    'jellyfin': (icon: SimpleIcons.jellyfin, color: SimpleIconColors.jellyfin),
    'max': (icon: SimpleIcons.max, color: SimpleIconColors.max),
    'mdblist': (icon: SimpleIcons.mdblist, color: SimpleIconColors.mdblist),
    'mubi': (icon: SimpleIcons.mubi, color: SimpleIconColors.mubi),
    'myanimelist': (icon: SimpleIcons.myanimelist, color: SimpleIconColors.myanimelist),
    'netflix': (icon: SimpleIcons.netflix, color: SimpleIconColors.netflix),
    'pandora': (icon: SimpleIcons.pandora, color: SimpleIconColors.pandora),
    'paramountplus': (icon: SimpleIcons.paramountplus, color: SimpleIconColors.paramountplus),
    'playstation': (icon: SimpleIcons.playstation, color: SimpleIconColors.playstation),
    'plex': (icon: SimpleIcons.plex, color: SimpleIconColors.plex),
    'rakuten': (icon: SimpleIcons.rakuten, color: SimpleIconColors.rakuten),
    'rakutenkobo': (icon: SimpleIcons.rakutenkobo, color: SimpleIconColors.rakutenkobo),
    'roku': (icon: SimpleIcons.roku, color: SimpleIconColors.roku),
    'samsung': (icon: SimpleIcons.samsung, color: SimpleIconColors.samsung),
    'simkl': (icon: SimpleIcons.simkl, color: SimpleIconColors.simkl),
    'soundcloud': (icon: SimpleIcons.soundcloud, color: SimpleIconColors.soundcloud),
    'spotify': (icon: SimpleIcons.spotify, color: SimpleIconColors.spotify),
    'starz': (icon: SimpleIcons.starz, color: SimpleIconColors.starz),
    'steam': (icon: SimpleIcons.steam, color: SimpleIconColors.steam),
    if (!appleStoreRestricted) 'stremio': (icon: SimpleIcons.stremio, color: SimpleIconColors.stremio),
    'tidal': (icon: SimpleIcons.tidal, color: SimpleIconColors.tidal),
    'trakt': (icon: SimpleIcons.trakt, color: SimpleIconColors.trakt),
    'tubi': (icon: SimpleIcons.tubi, color: SimpleIconColors.tubi),
    'webtoon': (icon: SimpleIcons.webtoon, color: SimpleIconColors.webtoon),
    'youtube': (icon: SimpleIcons.youtube, color: SimpleIconColors.youtube),
    'youtubemusic': (icon: SimpleIcons.youtubemusic, color: SimpleIconColors.youtubemusic),
  };

  static const Map<String, String> _assetNames = {
    'amazon-books': 'fontawesome_amazon.svg',
    'amazon-kindle': 'fontawesome_amazon.svg',
    'amazon-music': 'fontawesome_amazon.svg',
    'comixology': 'fontawesome_amazon.svg',
    'xbox-store': 'fontawesome_xbox.svg',
    'hardcover': 'selfhst_hardcover.svg',
    'real-debrid': 'selfhst_real_debrid.svg',
    if (!appleStoreRestricted) 'premiumize': 'dashboard_premiumize.svg',
    'hulu': 'dashboard_hulu.svg',
    'peacock': 'dashboard_peacock.svg',
  };

  String? get _resolvedIconName {
    final explicit = _iconNames[providerId];
    if (explicit != null) return explicit;
    final exactSlug = providerId.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return _brandIcons.containsKey(exactSlug) ? exactSlug : null;
  }

  String get _monogram {
    final words = name.trim().split(RegExp(r'[^A-Za-z0-9]+')).where((part) => part.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) return words.first.substring(0, 1).toUpperCase();
    return (words.first.substring(0, 1) + words[1].substring(0, 1)).toUpperCase();
  }

  String? get _brandfetchUrl {
    if (_brandfetchClientId.trim().isEmpty) return null;
    final domain = _normalizeDomain(logoDomain ?? _logoDomains[providerId]);
    if (domain == null) return null;

    final requiresApproval = _explicitApprovalDomains.any(
      (protectedDomain) => domain == protectedDomain || domain.endsWith('.$protectedDomain'),
    );
    final approvedDomains = _brandfetchApprovedDomains
        .split(',')
        .map((entry) => entry.trim().toLowerCase())
        .where((entry) => entry.isNotEmpty)
        .toSet();
    if (requiresApproval && !approvedDomains.contains(domain)) return null;

    return Uri.https('cdn.brandfetch.io', '/domain/$domain', {'c': _brandfetchClientId.trim()}).toString();
  }

  static String? _normalizeDomain(String? value) {
    if (value == null) return null;
    var domain = value.trim().toLowerCase();
    domain = domain.replaceFirst(RegExp(r'^https?://'), '').split('/').first;
    if (!RegExp(
      r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$',
    ).hasMatch(domain)) {
      return null;
    }
    return domain;
  }

  Widget _monogramMark(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(size * .24)),
      child: Text(
        _monogram,
        maxLines: 1,
        style: TextStyle(
          color: scheme.onSurfaceVariant,
          fontSize: size * .36,
          fontWeight: FontWeight.w700,
          letterSpacing: -.4,
        ),
      ),
    );
  }

  Widget _brandfetchMark(BuildContext context, String url) {
    final placeholder = _monogramMark(context);
    return SizedBox(
      width: size,
      height: size,
      child: VisibilityAwareImage(
        builder: (context) => Image.network(
          url,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          loadingBuilder: (context, child, progress) => progress == null ? child : placeholder,
          errorBuilder: (context, error, stackTrace) => placeholder,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final assetName = _assetNames[providerId];
    if (assetName != null) {
      return Semantics(
        label: name,
        image: true,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0xfff4f4f4), borderRadius: BorderRadius.circular(size * .24)),
          padding: EdgeInsets.all(size * .13),
          child: SvgPicture.asset(
            'assets/provider_marks/$assetName',
            fit: BoxFit.contain,
            theme: const SvgTheme(currentColor: Color(0xff111111)),
          ),
        ),
      );
    }

    final iconName = _resolvedIconName;
    final brandIcon = iconName == null ? null : _brandIcons[iconName];
    if (brandIcon != null) {
      final brandColor = brandIcon.color;
      final needsLightSurface = brandColor.computeLuminance() < .16;
      return Semantics(
        label: name,
        image: true,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: needsLightSurface ? const Color(0xfff4f4f4) : Colors.transparent,
            borderRadius: BorderRadius.circular(size * .24),
          ),
          child: AppIcon(brandIcon.icon, size: size * .74, color: brandColor),
        ),
      );
    }

    final brandfetchUrl = _brandfetchUrl;
    return Semantics(
      label: name,
      image: true,
      child: brandfetchUrl == null ? _monogramMark(context) : _brandfetchMark(context, brandfetchUrl),
    );
  }
}
