import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../theme/mono_tokens.dart';
import 'app_icon.dart';
import 'provider_mark.dart';

/// Graphic identities for the in-app connector catalog. Bundled provider marks
/// are listed in assets/provider_marks/sources.json alongside their usage terms.
enum ConnectorArtwork {
  plex(Symbols.video_library_rounded, _Motif.screens),
  jellyfin(Symbols.movie_rounded, _Motif.screens, asset: 'jellyfin.svg'),
  emby(Symbols.movie_rounded, _Motif.screens),
  iptv(Symbols.live_tv_rounded, _Motif.screens),
  local(Symbols.folder_open_rounded, _Motif.files),
  googleDrive(Symbols.cloud_queue_rounded, _Motif.files, asset: 'google_drive.png', lightPlate: true),
  oneDrive(Symbols.cloud_sync_rounded, _Motif.files),
  dropbox(Symbols.folder_shared_rounded, _Motif.files, asset: 'dropbox.png', lightPlate: true),
  webdav(Symbols.language_rounded, _Motif.files),
  smb(Symbols.folder_shared_rounded, _Motif.files),
  sftp(Symbols.lock_rounded, _Motif.files),
  ftp(Symbols.swap_horiz_rounded, _Motif.files),
  nfs(Symbols.dns_rounded, _Motif.files),
  dlna(Symbols.cast_connected_rounded, _Motif.screens),
  s3(Symbols.inventory_2_rounded, _Motif.files),
  audiobookshelf(Symbols.headphones_rounded, _Motif.shelves, asset: 'audiobookshelf.png'),
  bookorbit(Symbols.menu_book_rounded, _Motif.shelves),
  komga(Symbols.collections_bookmark_rounded, _Motif.shelves, asset: 'komga.png'),
  opds(Symbols.library_books_rounded, _Motif.shelves),
  openSubsonic(Symbols.library_music_rounded, _Motif.sound),
  podcasts(Symbols.podcasts_rounded, _Motif.sound),
  hardcover(Symbols.bookmarks_rounded, _Motif.shelves),
  appleMusic(Symbols.music_note_rounded, _Motif.sound),
  games(Symbols.sports_esports_rounded, _Motif.screens),
  trakt(Symbols.playlist_add_check_rounded, _Motif.activity),
  mal(Symbols.list_alt_rounded, _Motif.activity),
  anilist(Symbols.event_note_rounded, _Motif.activity),
  simkl(Symbols.history_rounded, _Motif.activity),
  mdblist(Symbols.star_half_rounded, _Motif.activity),
  seerr(Symbols.playlist_add_rounded, _Motif.activity, asset: 'seerr.png'),
  realDebrid(Symbols.cloud_download_rounded, _Motif.streams),
  allDebrid(Symbols.cloud_queue_rounded, _Motif.streams),
  premiumize(Symbols.cloud_circle_rounded, _Motif.streams),
  torbox(Symbols.cloud_done_rounded, _Motif.streams),
  stremio(Symbols.extension_rounded, _Motif.streams);

  const ConnectorArtwork(this.symbol, this._motif, {this.asset, this.lightPlate = false});

  final IconData symbol;
  final _Motif _motif;
  final String? asset;
  final bool lightPlate;
}

enum _Motif { screens, files, shelves, sound, activity, streams }

/// Compact mark for connector lists and setup actions. Names stay readable
/// alongside the mark, including when a generic symbol represents a service.
class ConnectorEmblem extends StatelessWidget {
  const ConnectorEmblem(this.artwork, {super.key, this.size = 30});

  final ConnectorArtwork artwork;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final asset = artwork.asset;
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size / 4),
          color: artwork.lightPlate ? Colors.white : colors.surfaceContainerHigh,
        ),
        child: Center(
          child: asset == null
              ? AppIcon(artwork.symbol, color: colors.onSurface, size: size * .58, fill: 0)
              : ProviderMark(asset, size: size * .78),
        ),
      ),
    );
  }
}

/// Theme-aware artwork panel for a connector card or a connection detail.
/// The pattern is original Pleazyng artwork. Provider marks sit on their own
/// solid background, with padding and no blending or recoloring.
class ConnectorArtworkBand extends StatelessWidget {
  const ConnectorArtworkBand(this.artwork, {super.key, this.scale = 1, this.trailing});

  static const height = 64.0;
  static const emblemSize = 48.0;
  static const inset = 8.0;
  static const gap = 8.0;

  final ConnectorArtwork artwork;
  final double scale;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(theme.extension<MonoTokens>()?.radiusMd ?? 12);
    final background = Color.alphaBlend(colors.primary.withValues(alpha: .08), colors.surfaceContainerHigh);
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        decoration: BoxDecoration(color: background),
        child: CustomPaint(
          painter: _ArtworkPattern(
            artwork._motif,
            colors.onSurface.withValues(alpha: .14),
            Directionality.of(context),
            scale,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height * scale),
            child: Padding(
              padding: EdgeInsets.all(inset * scale),
              child: Row(
                children: [
                  ExcludeSemantics(child: ConnectorEmblem(artwork, size: emblemSize * scale)),
                  if (trailing case final status?) ...[
                    SizedBox(width: gap * scale),
                    Expanded(
                      child: Align(alignment: AlignmentDirectional.centerEnd, child: status),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArtworkPattern extends CustomPainter {
  const _ArtworkPattern(this.motif, this.color, this.direction, this.scale);

  final _Motif motif;
  final Color color;
  final TextDirection direction;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (direction == TextDirection.rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    // Anchor the composition to the end of the band at all card widths.
    canvas.translate(size.width - 112 * scale, (size.height - 64 * scale) / 2);
    canvas.scale(scale);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (motif) {
      case _Motif.screens:
        for (var i = 0; i < 3; i++) {
          final rect = Rect.fromLTWH(20.0 + i * 14, 8.0 + i * 7, 82, 42);
          canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(7)), paint);
        }
      case _Motif.files:
        for (var i = 0; i < 4; i++) {
          final y = 6.0 + i * 13;
          final line = Path()
            ..moveTo(36.0 + (i.isEven ? 13 : 0), y)
            ..lineTo(86, y)
            ..lineTo(92, y + 6)
            ..lineTo(116, y + 6);
          canvas.drawPath(line, paint);
        }
      case _Motif.shelves:
        for (var i = 0; i < 6; i++) {
          final top = i.isEven ? 12.0 : 21.0;
          final rect = Rect.fromLTWH(35.0 + i * 13, top, 9, 67 - top);
          canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)), paint);
        }
      case _Motif.sound:
        const bars = [8.0, 12.0, 22.0, 10.0, 29.0, 18.0, 34.0, 22.0, 42.0];
        for (var i = 0; i < bars.length; i++) {
          final x = 42.0 + i * 8;
          canvas.drawLine(Offset(x, 32 - bars[i] / 2), Offset(x, 32 + bars[i] / 2), paint);
        }
      case _Motif.activity:
        for (var i = 0; i < 3; i++) {
          final y = 14.0 + i * 17;
          final check = Path()
            ..moveTo(44, y + 4)
            ..lineTo(48, y + 8)
            ..lineTo(55, y);
          canvas.drawPath(check, paint);
          canvas.drawLine(Offset(67, y + 4), Offset(116 - i * 8.0, y + 4), paint);
        }
      case _Motif.streams:
        for (var i = 0; i < 4; i++) {
          canvas.drawCircle(const Offset(105, 32), 18.0 + i * 10, paint);
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ArtworkPattern oldDelegate) =>
      motif != oldDelegate.motif ||
      color != oldDelegate.color ||
      direction != oldDelegate.direction ||
      scale != oldDelegate.scale;
}
