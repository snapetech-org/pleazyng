import 'package:flutter/material.dart';

import '../../../i18n/strings.g.dart';
import '../../../navigation/tv_screen_hooks.dart';
import '../../../sources/source_models.dart' show FileSourceKind;
import '../../../widgets/provider_mark.dart';
import '../debug/ng_legacy_detector.dart';
import '../kit/ng_capsule.dart';
import '../kit/ng_glyph.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_overlays.dart' show NgKeepVisible;
import '../kit/ng_pressable.dart';
import '../kit/ng_rows.dart';
import '../settings/ng_settings.dart' show NgSettingsScope;
import '../settings/pages/ng_set_form.dart';
import '../theme/ng_tokens.dart';
import 'ng_sources_page.dart';

/// Adding a source, step one: a tile for every kind of source this device can add, grouped by where the files are.
Widget? ngAddSourcePage(BuildContext context, TvAddSource page) => _AddSource(page: page);

/// Step two: the short form for one kind, with the rare fields folded away. Opened from Settings it is a page of
/// the settings pane instead.
Widget? ngSourceForm(BuildContext context, TvSourceForm page) =>
    NgSettingsScope.maybeOf(context) != null ? NgForm(request: page.form, check: page.check) : _SourceForm(page: page);

const double _side = 48;

(String, String?) _words(FileSourceKind kind) {
  final s = t.ng.s3c.sources;
  return switch (kind) {
    FileSourceKind.audiobookshelf => ('Audiobookshelf', s.audiobookshelf),
    FileSourceKind.bookorbit => ('BookOrbit', s.bookorbit),
    FileSourceKind.komga => ('Komga', t.fileSources.comics),
    FileSourceKind.opds => (s.opdsName, s.opds),
    FileSourceKind.podcastRss => (s.podcastName, s.podcast),
    FileSourceKind.googleDrive => (t.fileSources.googleDrive, s.signInWith(name: 'Google')),
    FileSourceKind.oneDrive => ('OneDrive', s.signInWith(name: 'Microsoft')),
    FileSourceKind.dropbox => ('Dropbox', s.signInWith(name: 'Dropbox')),
    FileSourceKind.webdav => ('WebDAV', s.webdav),
    FileSourceKind.s3 => ('S3', s.s3),
    FileSourceKind.smb => ('SMB / NAS', s.smb),
    FileSourceKind.nfs => ('NFS', s.nfs),
    FileSourceKind.dlna => ('DLNA', s.dlna),
    FileSourceKind.sftp => ('SFTP', s.sftp),
    FileSourceKind.ftp => ('FTP', 'FTP, FTPS'),
    FileSourceKind.openSubsonic => ('OpenSubsonic', s.openSubsonic),
    FileSourceKind.local => (t.fileSources.localFiles, null),
    FileSourceKind.remoteCloud => (t.streaming.cloudFiles, null),
  };
}

class _AddSource extends StatelessWidget {
  const _AddSource({required this.page});

  final TvAddSource page;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final s = t.ng.s3c.sources;
    const books = [
      FileSourceKind.audiobookshelf,
      FileSourceKind.bookorbit,
      FileSourceKind.komga,
      FileSourceKind.opds,
      FileSourceKind.podcastRss,
    ];
    const cloud = [
      FileSourceKind.googleDrive,
      FileSourceKind.oneDrive,
      FileSourceKind.dropbox,
      FileSourceKind.webdav,
      FileSourceKind.s3,
    ];
    const music = [FileSourceKind.openSubsonic];
    // Whatever is in no other group is a file share, so a new kind can never be missing here.
    const network = [
      FileSourceKind.smb,
      FileSourceKind.nfs,
      FileSourceKind.dlna,
      FileSourceKind.sftp,
      FileSourceKind.ftp,
    ];
    final rest = page.kinds.where((k) => ![...books, ...cloud, ...music, ...network].contains(k));
    final groups = [
      for (final (title, kinds) in [
        (s.groupBooks, books),
        (s.groupCloud, cloud),
        (s.groupNetwork, [...network, ...rest]),
        (t.downloads.music, music),
      ])
        (title, kinds.where(page.kinds.contains).toList()),
    ].where((g) => g.$2.isNotEmpty).toList();
    return NgSurface(
      name: 'add-source',
      child: ColoredBox(
        color: tokens.base,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(_side, 28, _side, 32),
          children: [
            for (final (i, (title, kinds)) in groups.indexed)
              NgKeepVisible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (i == 0) ...[
                      Text(page.title, style: ngSourcesTitle(tokens)),
                      const SizedBox(height: 4),
                      Text(s.choose, style: NgKit.text(14, 20, tokens.textSecondary, weight: FontWeight.w500)),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(top: 18, bottom: 10),
                      child: Text(title, style: ngShelfTitle(tokens)),
                    ),
                    LayoutBuilder(
                      builder: (context, box) {
                        const gap = 12.0;
                        final columns = (box.maxWidth / 212).floor().clamp(1, 5);
                        final width = (box.maxWidth - gap * (columns - 1)) / columns;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: [
                            for (final (j, kind) in kinds.indexed)
                              SizedBox(
                                width: width,
                                child: _KindTile(
                                  kind: kind,
                                  autofocus: i == 0 && j == 0,
                                  onPressed: () => page.onPick(kind),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _KindTile extends StatelessWidget {
  const _KindTile({required this.kind, required this.autofocus, required this.onPressed});

  final FileSourceKind kind;
  final bool autofocus;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final (name, caption) = _words(kind);
    return NgPressable(
      autofocus: autofocus,
      onPressed: onPressed,
      semanticLabel: caption == null ? name : '$name, $caption',
      builder: (context, state) {
        final white = state.focused || state.pressed;
        return Container(
          height: 74,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: ShapeDecoration(
            color: white ? NgCapsule.focusFill : const Color(0x0AFFFFFF),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NgCapsule.restRadius),
              side: white ? BorderSide.none : const BorderSide(color: Color(0x12FFFFFF)),
            ),
            shadows: white ? NgKit.lift : const [],
          ),
          child: Row(
            children: [
              IconTheme.merge(
                data: IconThemeData(color: white ? NgCapsule.ink : tokens.textPrimary),
                child: ExcludeSemantics(child: FileSourceMark(kind, size: 28)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NgKit.text(14.5, 19, white ? NgCapsule.ink : tokens.textPrimary, weight: FontWeight.w600),
                    ),
                    if (caption != null)
                      Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NgKit.text(
                          12,
                          16,
                          white ? const Color(0xFF4B5563) : tokens.textSecondary,
                          weight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SourceForm extends StatelessWidget {
  const _SourceForm({required this.page});

  final TvSourceForm page;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return NgSurface(
      name: 'source-form',
      child: ColoredBox(
        color: tokens.base,
        child: NgForm(
          request: page.form,
          check: page.check,
          frame: (context, fields, message, pills) => NgRowBoost(
            child: NgRowCards(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(_side, 28, _side, 40),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(page.form.title, style: ngSourcesTitle(tokens).copyWith(color: tokens.textTertiary)),
                          const SizedBox(width: 12),
                          NgGlyph('chev', size: 18, color: tokens.textTertiary),
                          const SizedBox(width: 12),
                          IconTheme.merge(
                            data: IconThemeData(color: tokens.textPrimary),
                            child: ExcludeSemantics(child: FileSourceMark(page.kind, size: 30)),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              page.name ?? _words(page.kind).$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ngSourcesTitle(tokens),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 700),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [...fields, ?message, pills],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
