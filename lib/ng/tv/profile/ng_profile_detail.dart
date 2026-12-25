import 'dart:async';

import 'package:flutter/material.dart';

import '../../../focus/back_press.dart';
import '../../../i18n/strings.g.dart';
import '../../../navigation/tv_screen_hooks.dart';
import '../detail/ng_movie_page.dart' show NgMovieLayout;
import '../kit/ng_dialogs.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_rows.dart';
import '../onboarding/ng_onb_page.dart' show NgClock;
import '../theme/ng_tokens.dart';

/// One profile page takes Back at a time.
final _profileBackGate = BackPressGate();

/// Manage one profile (`set-02`) over Keith's ProfileDetailScreen: the avatar and name, then rows for the name, the
/// PIN (On or Off only: no digit or hash ever reaches this page, and his own capture dialogs do the typing), the
/// automation link, Explore for the profile, the connections (each with its menu on OK or Hold OK), Add, and a coral
/// delete. Every action calls his method; Back pops.
class NgProfileDetail extends StatelessWidget {
  const NgProfileDetail({super.key, required this.request});

  final TvProfileDetailRequest request;

  Future<void> _rename(BuildContext context) async {
    final text = await showNgInputDialog(context, title: t.profiles.profileNameLabel, initial: request.name);
    if (text == null || !context.mounted) return;
    request.onRename(text.trim());
  }

  Future<void> _pin(BuildContext context) async {
    final r = request;
    if (!r.pinEditable) return;
    if (!r.hasPin) {
      r.onSetPin();
      return;
    }
    final change = await showNgChoiceDialog<bool>(
      context,
      title: t.profiles.pinProtectionLabel,
      options: [(true, t.profiles.changePin), (false, t.profiles.removePin)],
    );
    if (change == null) return;
    change ? r.onSetPin() : r.onRemovePin();
  }

  Future<void> _rowMenu(BuildContext context, TvConnectionRow row) async {
    if (row.menu.isEmpty) return;
    final i = await showNgChoiceDialog<int>(
      context,
      title: row.title,
      options: [for (var n = 0; n < row.menu.length; n++) (n, row.menu[n].label)],
    );
    if (i == null) return;
    row.menu[i].onPressed?.call();
  }

  Widget _section(BuildContext context, String text) {
    final tokens = NgTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Text(text, style: NgKit.text(12, 16, tokens.textTertiary, weight: FontWeight.w600)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final r = request;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      // Back pops on its release, for a press this page saw begin, so the release never reaches the page below.
      onKeyEvent: (node, event) => _profileBackGate.handle(event, () => unawaited(Navigator.of(context).maybePop())),
      child: Scaffold(
        backgroundColor: tokens.base,
        body: Stack(
          children: [
            Positioned(
              left: 64,
              top: 28,
              right: 120,
              child: Row(
                children: [
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: FittedBox(child: SizedBox(width: 96, height: 96, child: r.avatar)),
                  ),
                  const SizedBox(width: 14),
                  Flexible(child: NgPageTitle(r.name)),
                ],
              ),
            ),
            const Positioned(right: NgMovieLayout.right, top: 27, child: NgClock()),
            Positioned(
              left: 64,
              top: 92,
              right: 48,
              bottom: 24,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                clipBehavior: Clip.none,
                children: [
                  _section(context, t.profiles.profileNameLabel),
                  NgRow(
                    key: const ValueKey('ng-profile-name'),
                    label: r.name,
                    icon: 'person',
                    autofocus: true,
                    end: r.canRename ? NgRowEnd.chevron() : null,
                    onPressed: r.canRename ? () => unawaited(_rename(context)) : () {},
                  ),
                  _section(context, t.profiles.pinProtectionLabel),
                  NgRow(
                    key: const ValueKey('ng-profile-pin'),
                    label: t.profiles.pinProtectionLabel,
                    icon: 'lock',
                    caption: r.pinEditable ? null : r.pinNote,
                    end: NgRowEnd.value(r.hasPin ? t.ng.s3.srv.pinOn : t.ng.s3.srv.pinOff, chevron: r.pinEditable),
                    onPressed: () => unawaited(_pin(context)),
                  ),
                  if (r.onCopyLink != null) ...[
                    const SizedBox(height: 4),
                    NgRow(
                      key: const ValueKey('ng-profile-link'),
                      label: t.profiles.copyAutomationLink,
                      caption: t.profiles.copyAutomationLinkDescription,
                      icon: 'link',
                      onPressed: r.onCopyLink!,
                    ),
                  ],
                  const SizedBox(height: 4),
                  ValueListenableBuilder<bool>(
                    valueListenable: r.exploreValue,
                    builder: (context, on, _) => NgRow(
                      key: const ValueKey('ng-profile-explore'),
                      label: t.profiles.showExploreForProfile,
                      caption: t.profiles.showExploreForProfileDescription,
                      icon: 'compass',
                      end: NgRowEnd.toggle(on),
                      onPressed: () => r.onExplore(!on),
                    ),
                  ),
                  _section(context, t.profiles.connectionsLabel),
                  r.connections(
                    (context, rows) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (rows.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              t.profiles.noConnectionsHint,
                              key: const ValueKey('ng-profile-no-connections'),
                              style: NgKit.text(13, 18, tokens.textSecondary, weight: FontWeight.w500),
                            ),
                          ),
                        for (final row in rows) ...[
                          NgRow(
                            key: ValueKey('ng-connection-${row.id}'),
                            label: row.title,
                            caption: row.subtitle.isEmpty ? null : row.subtitle,
                            leading: row.badge,
                            end: row.menu.isEmpty ? null : NgRowEnd.chevron(),
                            onPressed: () => unawaited(_rowMenu(context, row)),
                            onMenu: row.menu.isEmpty ? null : () => unawaited(_rowMenu(context, row)),
                          ),
                          const SizedBox(height: 2),
                        ],
                      ],
                    ),
                  ),
                  NgRow(
                    key: const ValueKey('ng-profile-add-connection'),
                    label: t.connections.addConnection,
                    icon: 'plus',
                    onPressed: r.onAddConnection,
                  ),
                  if (r.onDelete != null) ...[
                    const SizedBox(height: 18),
                    NgRow(
                      key: const ValueKey('ng-profile-delete'),
                      label: t.profiles.deleteProfileButton,
                      icon: 'trash',
                      destructive: true,
                      onPressed: r.onDelete!,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
