import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../i18n/strings.g.dart';
import '../../../navigation/tv_screen_hooks.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_glyph.dart';
import '../kit/ng_kit_theme.dart';
import '../onboarding/ng_onb_page.dart';
import '../theme/ng_tokens.dart';

/// Native S5 Obsidian Cinema catalog detail page for Explore / Search
/// "Not in your library" titles (replaces stock CatalogItemDetailScreen on TV).
Widget? ngCatalogDetail(BuildContext context, TvCatalogDetailRequest request) => _NgCatalogDetailPage(request: request);

class _NgCatalogDetailPage extends StatefulWidget {
  const _NgCatalogDetailPage({required this.request});

  final TvCatalogDetailRequest request;

  @override
  State<_NgCatalogDetailPage> createState() => _NgCatalogDetailPageState();
}

class _NgCatalogDetailPageState extends State<_NgCatalogDetailPage> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final req = widget.request;
    final size = MediaQuery.sizeOf(context);

    return Scaffold(
      backgroundColor: tokens.base,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (req.backdropUrl != null && req.backdropUrl!.isNotEmpty)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: size.height * 0.72,
              child: Image.network(
                req.backdropUrl!,
                width: size.width,
                height: size.height * 0.72,
                fit: BoxFit.cover,
                cacheWidth: 1280,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          // S5 Obsidian directional scrim: left-to-right and bottom-to-top
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    tokens.base.withValues(alpha: 0.96),
                    tokens.base.withValues(alpha: 0.80),
                    tokens.base.withValues(alpha: 0.30),
                  ],
                  stops: const [0.0, 0.48, 1.0],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, tokens.base.withValues(alpha: 0.65), tokens.base],
                  stops: const [0.0, 0.56, 0.86],
                ),
              ),
            ),
          ),
          // Minimal top-right clock matching NgMoviePage / NgShowPage
          const Positioned(top: 24, right: 36, child: NgClock()),
          SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(56, 72, 56, 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (req.tagline != null && req.tagline!.trim().isNotEmpty) ...[
                  Text(
                    req.tagline!.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NgKit.text(
                      13,
                      18,
                      tokens.textTertiary,
                      weight: FontWeight.w500,
                    ).copyWith(fontStyle: FontStyle.italic),
                  ),
                  const SizedBox(height: 6),
                ],
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: size.width * 0.58),
                  child: Text(
                    req.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: NgKit.text(36, 42, tokens.textPrimary, weight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (req.metaLine.isNotEmpty)
                      Text(req.metaLine, style: NgKit.text(13.5, 19, tokens.textSecondary, weight: FontWeight.w500)),
                    if (req.ratingBadge != null && req.ratingBadge!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: tokens.restFill,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: tokens.hairline),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            NgGlyph('star', size: 12, color: tokens.textPrimary, filled: true),
                            const SizedBox(width: 4),
                            Text(
                              req.ratingBadge!,
                              style: NgKit.text(12, 16, tokens.textPrimary, weight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    if (req.genres.isNotEmpty)
                      Text(
                        req.genres.take(4).join(' · '),
                        style: NgKit.text(13, 18, tokens.textTertiary, weight: FontWeight.w500),
                      ),
                  ],
                ),
                if (req.overview != null && req.overview!.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: size.width * 0.54),
                    child: Text(
                      req.overview!.trim(),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: NgKit.text(14.5, 22, tokens.textSecondary, weight: FontWeight.w400),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                // One row of the kit's pills, as on the movie page. A title the viewer already has leads with its
                // library copy ("In Movies"), so OK goes to the page that plays it; the catalog actions follow.
                if (req.actions.isNotEmpty || req.libraryCopies.isNotEmpty)
                  Wrap(
                    spacing: ngPillGap,
                    runSpacing: 10,
                    children: [
                      for (var i = 0; i < req.libraryCopies.length; i++)
                        NgPill(
                          key: ValueKey('catalog-copy-$i'),
                          label: t.ng.inLibrary(title: req.libraryCopies[i].title),
                          detail: req.libraryCopies.length > 1 && req.libraryCopies[i].subtitle.isNotEmpty
                              ? req.libraryCopies[i].subtitle
                              : null,
                          icon: 'play',
                          overArt: true,
                          autofocus: i == 0,
                          onPressed: req.libraryCopies[i].onOpen,
                        ),
                      for (var i = 0; i < req.actions.length; i++)
                        NgPill(
                          key: ValueKey(req.actions[i].id),
                          label: req.actions[i].label,
                          icon: req.actions[i].glyph,
                          overArt: true,
                          autofocus: i == 0 && req.libraryCopies.isEmpty,
                          onPressed: req.actions[i].onPressed,
                        ),
                    ],
                  ),
                // Cast & Crew horizontal strip
                if (req.cast.isNotEmpty) ...[
                  const SizedBox(height: 32),
                  Text(t.explore.cast, style: NgKit.text(16, 22, tokens.textPrimary, weight: FontWeight.w600)),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 152,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: req.cast.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 16),
                      itemBuilder: (_, i) => _CatalogPersonTile(person: req.cast[i]),
                    ),
                  ),
                ],
                // Clean facts band (Studios, Country, Released, Age guidance)
                if (req.facts.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: tokens.panelSurface.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: tokens.hairline),
                    ),
                    child: Wrap(
                      spacing: 32,
                      runSpacing: 14,
                      children: [
                        for (final (label, value) in req.facts)
                          SizedBox(
                            width: 220,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(label, style: NgKit.text(11.5, 16, tokens.textTertiary, weight: FontWeight.w600)),
                                const SizedBox(height: 3),
                                Text(
                                  value,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: NgKit.text(13.5, 19, tokens.textPrimary, weight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogPersonTile extends StatefulWidget {
  const _CatalogPersonTile({required this.person});

  final TvCatalogPerson person;

  @override
  State<_CatalogPersonTile> createState() => _CatalogPersonTileState();
}

class _CatalogPersonTileState extends State<_CatalogPersonTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return Focus(
      onFocusChange: (f) {
        if (_focused != f) setState(() => _focused = f);
      },
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            widget.person.onOpen != null &&
            (event.logicalKey == LogicalKeyboardKey.select || event.logicalKey == LogicalKeyboardKey.enter)) {
          widget.person.onOpen!();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.person.onOpen,
        child: SizedBox(
          width: 108,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _focused ? tokens.accent : Colors.transparent, width: 2.5),
                ),
                child: ClipOval(
                  child: SizedBox(
                    width: 88,
                    height: 88,
                    child: widget.person.photoUrl != null && widget.person.photoUrl!.isNotEmpty
                        ? Image.network(
                            widget.person.photoUrl!,
                            width: 88,
                            height: 88,
                            fit: BoxFit.cover,
                            cacheWidth: 176,
                            errorBuilder: (_, _, _) => ColoredBox(
                              color: tokens.panelSurface,
                              child: Center(child: NgGlyph('person', size: 28, color: tokens.textTertiary)),
                            ),
                          )
                        : ColoredBox(
                            color: tokens.panelSurface,
                            child: Center(child: NgGlyph('person', size: 28, color: tokens.textTertiary)),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.person.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: NgKit.text(12.5, 16, tokens.textPrimary, weight: FontWeight.w600),
              ),
              if (widget.person.role != null && widget.person.role!.isNotEmpty)
                Text(
                  widget.person.role!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: NgKit.text(11.5, 15, tokens.textTertiary, weight: FontWeight.w400),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
