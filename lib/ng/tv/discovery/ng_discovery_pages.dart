import 'dart:async';

import 'package:flutter/material.dart';

import '../../../focus/back_press.dart';
import '../../../i18n/strings.g.dart';
import '../../../navigation/tv_screen_hooks.dart';
import '../detail/ng_detail_backdrop.dart';
import '../detail/ng_movie_page.dart' show NgMovieLayout;
import '../kit/ng_buttons.dart';
import '../kit/ng_dialogs.dart';
import '../kit/ng_glyph.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_rows.dart';
import '../kit/ng_states.dart';
import '../onboarding/ng_onb_page.dart' show NgClock;
import '../parts/ng_art.dart';
import '../theme/ng_tokens.dart';

/// One press at a time reaches these pages, so they share one gate.
final _backGate = BackPressGate();

/// Back (Escape, the remote's back key) pops the route, like the system back does on a device. It pops on the key's
/// release, and only for a press this page saw begin: popping on the press let the release reach Find your next
/// below as a system Back, which left a second Find your next page under it (12-17).
KeyEventResult _popOnBack(BuildContext context, KeyEvent event) =>
    _backGate.handle(event, () => unawaited(Navigator.of(context).maybePop()));

/// Find your next, saved picks (`hb-02`) and history, over Keith's `_SavedPicksScreen` and DiscoveryHistoryScreen: the
/// title (while picking for compare or vote it counts the chosen ones), his header actions as chips with his enabling
/// rules, his search as a chip, and one row per pick. OK does what his tap did; Hold OK or Right opens the row's own
/// actions (Remove; Details and Restore in the history). While picking, OK toggles the row and shows a checkbox.
/// His compare sheet stays his.
class NgDiscoveryList extends StatefulWidget {
  const NgDiscoveryList({super.key, required this.request});

  final TvDiscoveryListRequest request;

  @override
  State<NgDiscoveryList> createState() => _NgDiscoveryListState();
}

class _NgDiscoveryListState extends State<NgDiscoveryList> {
  Future<void> _search() async {
    final r = widget.request;
    final onQuery = r.onQuery;
    if (onQuery == null) return;
    final text = await showNgInputDialog(context, title: t.common.search, initial: r.query, required: false);
    if (!mounted || text == null) return;
    onQuery(text.trim());
  }

  Future<void> _menu(TvDiscoveryRow row) async {
    if (row.menu.isEmpty) return;
    final picked = await showNgChoiceDialog<int>(
      context,
      title: row.title,
      options: [for (var i = 0; i < row.menu.length; i++) (i, row.menu[i].label)],
    );
    if (!mounted || picked == null) return;
    row.menu[picked].onPressed?.call();
  }

  Widget _chips() {
    final r = widget.request;
    // Nothing listed and nothing being picked: the Compare, Vote, Shuffle and Undo pills would all be dead, so they
    // are not drawn (a pill that can only be greyed has nothing to act on).
    final nothingToAct = !r.loading && r.rows.isEmpty && !r.selecting;
    final actions = [
      for (final a in r.actions)
        if (!(nothingToAct && a.onPressed == null)) a,
    ];
    if (actions.isEmpty && r.onQuery == null) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            NgChip(
              key: ValueKey('ng-discovery-action-$i'),
              label: actions[i].label,
              icon: actions[i].icon,
              chosen: actions[i].chosen,
              enabled: actions[i].onPressed != null,
              onPressed: actions[i].onPressed ?? () {},
            ),
          ],
          if (r.onQuery != null) ...[
            if (actions.isNotEmpty) const SizedBox(width: 8),
            if (r.query.isEmpty)
              NgChip(
                key: const ValueKey('ng-discovery-search'),
                label: t.common.search,
                icon: 'search',
                onPressed: () => unawaited(_search()),
              )
            else
              NgChip(
                key: const ValueKey('ng-discovery-search'),
                label: r.query,
                chosen: true,
                removable: true,
                onPressed: () => r.onQuery!(''),
              ),
          ],
        ],
      ),
    );
  }

  Widget _body() {
    final r = widget.request;
    if (r.loading) return const SizedBox.shrink();
    if (r.rows.isEmpty) {
      final text = r.emptyText;
      if (text == null) return const SizedBox.shrink();
      // The first sentence is the headline, the rest explains; in the middle of the page, not under the title.
      final cut = text.indexOf(RegExp(r'[.!?](\s|$)'));
      final title = cut < 0 ? text : text.substring(0, cut).trim();
      final body = cut < 0 ? '' : text.substring(cut + 1).trim();
      return Center(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 60),
          child: NgStateBlock(
            key: const ValueKey('ng-discovery-empty'),
            icon: 'empty',
            title: title,
            body: body.isEmpty ? null : body,
            // The remote is never left on a page with nothing to press: one focused way back to the picks.
            actions: [
              NgPill(
                key: const ValueKey('ng-discovery-empty-cta'),
                label: t.discover.findNext.open,
                icon: 'next',
                autofocus: true,
                onPressed: () => unawaited(Navigator.of(context).maybePop()),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 6, bottom: 24),
      clipBehavior: Clip.none,
      itemExtent: 56,
      itemCount: r.rows.length,
      itemBuilder: (context, index) {
        final row = r.rows[index];
        return NgRow(
          key: ValueKey('ng-pick-${row.id}'),
          label: row.title,
          caption: row.subtitle.isEmpty ? null : row.subtitle,
          icon: null,
          leading: row.art == null
              ? SizedBox(
                  width: 32,
                  height: 44,
                  child: Center(child: NgGlyph(row.glyph, size: 22, color: NgTokens.of(context).textSecondary)),
                )
              : NgArt.poster(row.art!, width: 32, height: 44, radius: 4),
          enabled: row.onOpen != null,
          onPressed: row.onOpen ?? () {},
          onMenu: row.menu.isEmpty ? null : () => unawaited(_menu(row)),
          end: row.selected == null ? null : NgRowEnd.checkbox(row.selected!),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final r = widget.request;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) => _popOnBack(context, event),
      child: Scaffold(
        backgroundColor: tokens.base,
        body: Stack(
          children: [
            Positioned(left: 64, top: 36, right: 120, child: NgPageTitle(r.title, count: r.subtitle)),
            const Positioned(right: NgMovieLayout.right, top: 27, child: NgClock()),
            Positioned(left: 64, top: 84, right: 48, child: _chips()),
            Positioned(left: 64, top: 128, right: 48, bottom: 52, child: _body()),
            Positioned(
              left: 64,
              bottom: 22,
              child: IgnorePointer(
                child: NgKeyHints([('OK', r.selecting ? t.ng.s3c.discovery.hintPick : t.ng.s3c.discovery.hintOk)]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One stage of the shortlist vote (`hb-03` language) over Keith's DiscoveryShortlistVoteScreen: the mark, the headline
/// and words, the guest count (setup), the candidate with how far through he is (voting), and his buttons, the first
/// of which has focus. Back closes the vote; his ballots stay in his screen and nothing is drawn per voter.
class NgVoteStage extends StatelessWidget {
  const NgVoteStage({super.key, required this.request});

  final TvVoteStageRequest request;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final r = request;
    final voting = r.stage == TvVoteStage.voting;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) => _popOnBack(context, event),
      child: Scaffold(
        backgroundColor: tokens.base,
        body: Stack(
          children: [
            if (r.art != null)
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, box) => NgDetailBackdrop(
                    item: r.art!,
                    size: Size(box.maxWidth, box.maxHeight),
                    tone: NgDetailTone.show,
                    blurArt: true,
                  ),
                ),
              ),
            Positioned(left: 64, top: 36, child: NgPageTitle(r.title)),
            const Positioned(right: NgMovieLayout.right, top: 27, child: NgClock()),
            Center(
              child: SizedBox(
                width: 560,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (voting && r.art != null) ...[
                      NgArt.poster(r.art!, key: const ValueKey('ng-vote-poster'), width: 150, height: 225, radius: 8),
                      const SizedBox(height: 16),
                    ],
                    if (!voting) ...[NgGlyph(r.glyph, size: 40, color: tokens.accent), const SizedBox(height: 16)],
                    if (voting && r.progressLabel != null) ...[
                      Text(
                        r.progressLabel!,
                        key: const ValueKey('ng-vote-progress-label'),
                        style: NgKit.text(14, 20, tokens.textSecondary, weight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: 320,
                        height: 4,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: ColoredBox(
                            color: tokens.restFill,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: (r.progress ?? 0).clamp(0.0, 1.0),
                                heightFactor: 1,
                                child: ColoredBox(color: tokens.accent),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),
                    ],
                    Text(
                      r.headline,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: NgKit.text(30, 36, tokens.textPrimary, weight: FontWeight.w700),
                    ),
                    if (voting && (r.subjectDetail ?? '').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        r.subjectDetail!,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: NgKit.text(14, 20, tokens.textSecondary, weight: FontWeight.w500),
                      ),
                    ],
                    if (r.body != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        r.body!,
                        textAlign: TextAlign.center,
                        style: NgKit.text(14, 20, tokens.textSecondary, weight: FontWeight.w500),
                      ),
                    ],
                    if (r.counts.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (count, label) in r.counts)
                            NgChip(
                              key: ValueKey('ng-vote-count-$count'),
                              label: label,
                              chosen: r.selectedCount == count,
                              onPressed: () => r.onCount?.call(count),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 28),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (var i = 0; i < r.buttons.length; i++)
                          NgPill(
                            key: ValueKey('ng-vote-button-$i'),
                            label: r.buttons[i].label,
                            icon: r.buttons[i].icon,
                            autofocus: i == 0,
                            enabled: r.buttons[i].onPressed != null,
                            onPressed: r.buttons[i].onPressed ?? () {},
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 64,
              bottom: 22,
              child: IgnorePointer(child: NgKeyHints([(t.ng.s3c.discovery.keyBack, t.ng.s3c.discovery.hintBack)])),
            ),
          ],
        ),
      ),
    );
  }
}
