import '../../../private_network/labels.dart';
import '../../../private_network/screen.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../i18n/strings.g.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_dialogs.dart';
import '../kit/ng_identity.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_rows.dart';
import '../kit/ng_text_input.dart';
import '../theme/ng_tokens.dart';
import 'ng_onb_page.dart';
import 'ng_onb_screens.dart';

/// srv-01: add a connection. Two-line rows (x 48 to 568 from y 162, 54 apart); a row whose callback is null
/// is left out. Focus starts on the first row; Back returns to Servers and connections.
class NgAddConnection extends StatelessWidget {
  const NgAddConnection({
    super.key,
    required this.profileName,
    this.onPlex,
    this.onPlexAddress,
    this.onJellyfin,
    this.onEmby,
    this.onLiveTv,
    this.onFiles,
    this.onBorrow,
    this.borrowFrom,
  });

  final String profileName;
  final VoidCallback? onPlex;
  final VoidCallback? onPlexAddress;
  final VoidCallback? onJellyfin;
  final VoidCallback? onEmby;
  final VoidCallback? onLiveTv;
  final VoidCallback? onFiles;
  final VoidCallback? onBorrow;

  /// "Sam or Guest": who has servers to borrow.
  final String? borrowFrom;

  @override
  Widget build(BuildContext context) {
    final o = t.ng.s3.onb;
    final s = t.ng.s3.srv;
    return NgRowListPage(
      name: 'srv-add-connection',
      title: s.addConnection,
      sub: s.addConnectionLine(name: profileName),
      backHint: s.backServers,
      pitch: 54,
      rows: [
        if (onPlex != null) NgListEntry(icon: 'film', label: s.plexAccount, caption: o.plexCaption, onPressed: onPlex),
        if (onPlexAddress != null)
          NgListEntry(icon: 'link', label: o.plexAddress, caption: o.plexAddressCaption, onPressed: onPlexAddress),
        for (final (name, open) in [('Jellyfin', onJellyfin), ('Emby', onEmby)])
          if (open != null)
            NgListEntry(
              icon: 'server',
              label: t.auth.connectToMediaBrowser(product: name),
              caption: o.mediaBrowserCaption,
              onPressed: open,
            ),
        NgListEntry(
          icon: "link",
          label: privateLabel(context, PrivateLabel.title),
          caption: privateLabel(context, PrivateLabel.subtitle),
          onPressed: () => showPrivateConnections(context),
        ),
        if (onLiveTv != null) NgListEntry(icon: 'live', label: s.liveTv, caption: s.liveTvCaption, onPressed: onLiveTv),
        if (onFiles != null) NgListEntry(icon: 'folder', label: s.files, caption: s.filesCaption, onPressed: onFiles),
        if (onBorrow != null)
          NgListEntry(
            icon: 'users',
            label: s.borrow,
            caption: borrowFrom == null ? s.borrowCaptionAny : s.borrowCaption(names: borrowFrom!),
            onPressed: onBorrow,
          ),
      ],
    );
  }
}

/// A connection a profile can use or borrow.
@immutable
class NgConnectionEntry {
  const NgConnectionEntry({required this.id, required this.name, required this.caption, this.ownerName, this.ownerId});

  final String id;
  final String name;

  /// "Plex · signed in as Alex", "From Sam · Jellyfin".
  final String caption;

  /// Borrowing: whose sign-in it is (the avatar on the row).
  final String? ownerName;
  final String? ownerId;
}

/// What the new-profile page hands back.
typedef NgNewProfileResult = ({String name, int tone, bool kids, Set<String> connections});

/// srv-02: a new profile. Left column: the name field (330 wide at (51, 132); OK opens the input dialog), seven
/// avatar tones (40 at a 50 pitch from (48, 226); Left/Right pick one, the chosen one has a t2 ring), Kids profile
/// and PIN rows (x 48 to 402 from y 282). Right column: the connections this profile can use (checkbox rows x 458 to
/// 912 from y 154, 56 apart) and a note. Create profile and Cancel at (51, 410). Back leaves without saving,
/// asking first if a name was typed.
class NgNewProfile extends StatefulWidget {
  const NgNewProfile({
    super.key,
    required this.connections,
    required this.onCreate,
    required this.onCancel,
    this.initialConnections = const {},
    this.onPin,
    this.pinValue,
    this.initialName = '',
    this.initialTone = 0,
    this.nameController,
    this.choosesLook = true,
    this.busy = false,
  });

  final List<NgConnectionEntry> connections;
  final Set<String> initialConnections;
  final ValueChanged<NgNewProfileResult> onCreate;
  final VoidCallback onCancel;

  /// Opens the PIN setter; [pinValue] is its value ("Off").
  final VoidCallback? onPin;
  final String? pinValue;
  final String initialName;
  final int initialTone;

  /// The screen's own name controller (else the page keeps its own).
  final TextEditingController? nameController;

  /// The picture tones and the Kids switch; off where the profile store has neither.
  final bool choosesLook;
  final bool busy;

  static const int toneCount = 7;

  @override
  State<NgNewProfile> createState() => _NgNewProfileState();
}

class _NgNewProfileState extends State<NgNewProfile> {
  late final TextEditingController _name = widget.nameController ?? TextEditingController(text: widget.initialName);
  late int _tone = widget.initialTone;
  bool _kids = false;
  late final Set<String> _connections = {...widget.initialConnections};
  bool _toneFocused = false;

  @override
  void dispose() {
    if (widget.nameController == null) _name.dispose();
    super.dispose();
  }

  Future<void> _editName() async {
    final text = await showNgInputDialog(context, title: t.ng.s3.srv.name, initial: _name.text);
    if (text != null && mounted) setState(() => _name.text = text.trim());
  }

  Future<void> _leave() async {
    if (_name.text.trim().isEmpty || _name.text == widget.initialName) {
      widget.onCancel();
      return;
    }
    final s = t.ng.s3.srv;
    final discard = await showNgConfirm(
      context,
      title: s.discardTitle,
      keepLabel: s.keepEditing,
      confirmLabel: s.discard,
      destructive: true,
    );
    if (discard) widget.onCancel();
  }

  KeyEventResult _toneKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final delta = event.logicalKey == LogicalKeyboardKey.arrowLeft
        ? -1
        : event.logicalKey == LogicalKeyboardKey.arrowRight
        ? 1
        : 0;
    if (delta == 0) return KeyEventResult.ignored;
    final next = _tone + delta;
    // Past the last tone, Right goes on to the connections.
    if (next < 0 || next >= NgNewProfile.toneCount) return KeyEventResult.ignored;
    setState(() => _tone = next);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final s = t.ng.s3.srv;
    final name = _name.text.trim();
    final label = name.isEmpty ? '?' : name;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      // The connections column runs to the right edge and lists more rows on a taller canvas.
      child: LayoutBuilder(
        builder: (context, constraints) {
          final canvas = ngCanvasOf(constraints);
          final shown = math.min(widget.connections.length, 3 + math.max(0, (canvas.height - 540) ~/ 56));
          final rowWidth = math.min(canvas.width - 506, 520.0);
          return NgOnbPage(
            name: 'srv-new-profile',
            title: s.newProfile,
            hints: [(t.ng.s3.kit.keyOk, s.opensKeyboard), (t.ng.s3.kit.keyBack, s.backLeavesAsks)],
            children: [
              Positioned(
                left: 51,
                top: 132,
                child: ListenableBuilder(
                  listenable: _name,
                  builder: (context, _) => NgTextField(
                    controller: _name,
                    label: s.name,
                    placeholder: s.namePlaceholder,
                    width: 330,
                    autofocus: true,
                    onOpenKeyboard: () => unawaited(_editName()),
                  ),
                ),
              ),
              if (widget.choosesLook) Positioned(left: 48, top: 204, child: Text(s.picture, style: _glabel(tokens))),
              if (widget.choosesLook)
                Positioned(
                  left: 48,
                  top: 226,
                  child: Focus(
                    onKeyEvent: _toneKey,
                    onFocusChange: (f) => setState(() => _toneFocused = f),
                    child: Semantics(
                      label: s.picture,
                      child: Row(
                        children: [
                          for (var i = 0; i < NgNewProfile.toneCount; i++)
                            Padding(
                              padding: EdgeInsets.only(left: i == 0 ? 0 : 10),
                              child: _toneFocused && i == _tone
                                  ? NgAvatar(name: label, size: 40, tone: NgKit.avatarTones[i], ring: true)
                                  : DecoratedBox(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        boxShadow: i == _tone
                                            ? [
                                                BoxShadow(color: tokens.textSecondary, spreadRadius: 4),
                                                BoxShadow(color: tokens.base, spreadRadius: 2),
                                              ]
                                            : null,
                                      ),
                                      child: NgAvatar(name: label, size: 40, tone: NgKit.avatarTones[i]),
                                    ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 48,
                top: widget.choosesLook ? 282 : 204,
                width: 354,
                child: Column(
                  children: [
                    if (widget.choosesLook)
                      NgRow(
                        label: s.kidsProfile,
                        caption: s.kidsCaption,
                        width: 354,
                        end: NgRowEnd.toggle(_kids),
                        onPressed: () => setState(() => _kids = !_kids),
                      ),
                    if (widget.choosesLook) const SizedBox(height: 2),
                    NgRow(
                      label: s.pin,
                      width: 354,
                      end: widget.pinValue == null ? NgRowEnd.chevron() : NgRowEnd.value(widget.pinValue!),
                      enabled: widget.onPin != null,
                      onPressed: widget.onPin,
                    ),
                  ],
                ),
              ),
              if (widget.connections.isNotEmpty) ...[
                Positioned(left: 470, top: 132, child: Text(s.connectionsCanUse, style: _glabel(tokens))),
                for (var i = 0; i < shown; i++)
                  Positioned(left: 458, top: 154 + i * 56.0, child: _connectionRow(widget.connections[i], rowWidth)),
                Positioned(
                  left: 470,
                  top: 160 + shown * 56.0,
                  width: rowWidth - 24,
                  child: Text(s.borrowsNote, style: NgKit.text(12, 16, tokens.textTertiary, weight: FontWeight.w500)),
                ),
              ],
              Positioned(
                left: 51,
                top: 410,
                child: ListenableBuilder(
                  listenable: _name,
                  builder: (context, _) => NgPillRow(
                    inset: 0,
                    children: [
                      NgPill(
                        label: s.createProfile,
                        icon: 'check',
                        enabled: _name.text.trim().isNotEmpty,
                        busy: widget.busy,
                        onPressed: () => widget.onCreate((
                          name: _name.text.trim(),
                          tone: _tone,
                          kids: _kids,
                          connections: {..._connections},
                        )),
                      ),
                      NgPill(label: t.ng.s3.kit.cancel, onPressed: () => unawaited(_leave())),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _connectionRow(NgConnectionEntry c, double width) => NgRow(
    label: c.name,
    caption: c.caption,
    icon: 'server',
    width: width,
    end: NgRowEnd.checkbox(_connections.contains(c.id)),
    onPressed: () => setState(() => _connections.contains(c.id) ? _connections.remove(c.id) : _connections.add(c.id)),
  );
}

TextStyle _glabel(NgTokens tokens) => NgKit.text(12, 16, tokens.textTertiary, weight: FontWeight.w600);

/// srv-03: borrow a connection. Checkbox rows with the owner's avatar (x 48 to 568 from y 162, 58 apart), the
/// "Only these libraries from …" value row at y 344 for the first ticked connection, Save and Cancel at (51, 410).
class NgBorrowConnection extends StatefulWidget {
  const NgBorrowConnection({
    super.key,
    required this.profileName,
    required this.connections,
    required this.onSave,
    required this.onCancel,
    this.initial = const {},
    this.librariesFor,
    this.onPickLibraries,
    this.singleChoice = false,
    this.busy = false,
  });

  final String profileName;
  final List<NgConnectionEntry> connections;

  /// One connection at a time: ticking one clears the others.
  final bool singleChoice;
  final bool busy;
  final Set<String> initial;
  final ValueChanged<Set<String>> onSave;
  final VoidCallback onCancel;

  /// The value of the libraries row ("Movies, TV Shows") for a connection.
  final String Function(NgConnectionEntry c)? librariesFor;

  /// Opens the library checklist for a connection.
  final ValueChanged<NgConnectionEntry>? onPickLibraries;

  @override
  State<NgBorrowConnection> createState() => _NgBorrowConnectionState();
}

class _NgBorrowConnectionState extends State<NgBorrowConnection> {
  late final Set<String> _ticked = {...widget.initial};

  Widget _row(NgConnectionEntry c, bool first) => NgRow(
    label: c.name,
    caption: c.caption,
    width: 520,
    autofocus: first,
    leading: c.ownerName == null
        ? null
        : NgAvatar(name: c.ownerName!, size: 32, tone: ngAvatarTone(c.ownerId ?? c.ownerName!)),
    end: NgRowEnd.checkbox(_ticked.contains(c.id)),
    onPressed: () => setState(() {
      if (_ticked.remove(c.id)) return;
      if (widget.singleChoice) _ticked.clear();
      _ticked.add(c.id);
    }),
  );

  @override
  Widget build(BuildContext context) {
    final s = t.ng.s3.srv;
    final rows = widget.connections;
    final first = widget.connections.where((c) => _ticked.contains(c.id)).firstOrNull;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onCancel();
      },
      // Three rows on the 960 x 540 board, more on a taller canvas; past that the list scrolls.
      child: LayoutBuilder(
        builder: (context, constraints) {
          final room = 3 + math.max(0, (ngCanvasOf(constraints).height - 540) ~/ 58);
          final shown = math.min(rows.length, room);
          final below = 162 + shown * 58.0 + 8;
          return NgOnbPage(
            name: 'srv-borrow',
            title: s.borrowTitle,
            sub: s.borrowLine(name: widget.profileName),
            hints: [(t.ng.s3.kit.keyOk, s.ticksOrClears), (t.ng.s3.kit.keyBack, s.leavesWithoutSaving)],
            children: [
              Positioned(
                left: 48,
                top: 162,
                width: 520,
                height: shown * 58.0 - 4,
                child: SingleChildScrollView(
                  clipBehavior: Clip.none,
                  child: Column(
                    children: [
                      for (var i = 0; i < rows.length; i++)
                        Padding(
                          padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
                          child: _row(rows[i], i == 0),
                        ),
                    ],
                  ),
                ),
              ),
              if (first != null && widget.librariesFor != null)
                Positioned(
                  left: 48,
                  top: below,
                  child: NgRow(
                    label: s.onlyLibraries(name: first.name),
                    width: 520,
                    end: NgRowEnd.value(widget.librariesFor!(first)),
                    onPressed: widget.onPickLibraries == null ? null : () => widget.onPickLibraries!(first),
                  ),
                ),
              Positioned(
                left: 51,
                top: below + 66,
                child: NgPillRow(
                  inset: 0,
                  children: [
                    NgPill(
                      label: t.ng.s3.kit.save,
                      icon: 'check',
                      busy: widget.busy,
                      enabled: _ticked.isNotEmpty || !widget.singleChoice,
                      onPressed: () => widget.onSave({..._ticked}),
                    ),
                    NgPill(label: t.ng.s3.kit.cancel, onPressed: widget.onCancel),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Another TV found on the network.
@immutable
class NgHouseholdDevice {
  const NgHouseholdDevice({required this.name, required this.caption, this.inStep = false, this.onPressed});

  final String name;

  /// "Copied 4 profiles · today, 7:12 PM", or "Asks for the code shown on this TV".
  final String caption;

  /// In step: a sage dot and "In step"; else "Send it a copy".
  final bool inStep;
  final VoidCallback? onPressed;
}

// ignore: unused-code
/// srv-06: household sharing. Rows x 48 to 568 from y 162 (Share from this TV, This TV is called, Also share
/// settings), "Found on this network" and the found TVs from y 330, and the code card (x 612 to 912, y 162 to 340)
/// with a four-digit code, shown only while sharing is on and never focusable.
class NgHouseholdSharing extends StatelessWidget {
  const NgHouseholdSharing({
    super.key,
    required this.sharing,
    required this.onSharing,
    required this.tvName,
    required this.onRename,
    required this.shareSettings,
    required this.onShareSettings,
    this.devices = const [],
    this.code,
  });

  final bool sharing;
  final ValueChanged<bool> onSharing;
  final String tvName;
  final VoidCallback onRename;
  final bool shareSettings;
  final ValueChanged<bool> onShareSettings;
  final List<NgHouseholdDevice> devices;

  /// The code for a new TV; the card shows while sharing and a code is known.
  final String? code;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final s = t.ng.s3.srv;
    Widget status(NgHouseholdDevice d) => d.inStep
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(color: NgKit.done, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(s.inStep, style: NgKit.text(13, 18, tokens.textSecondary, weight: FontWeight.w500)),
              const SizedBox(width: 6),
              NgRowEnd.chevron(),
            ],
          )
        : NgRowEnd.value(s.sendCopy);
    return NgOnbPage(
      name: 'srv-household',
      title: s.householdTitle,
      sub: s.householdLine,
      hints: [(t.ng.s3.kit.keyBack, s.backProfiles)],
      children: [
        Positioned(
          left: 48,
          top: 162,
          width: 520,
          child: Column(
            children: [
              NgRow(
                label: s.shareFromTv,
                width: 520,
                autofocus: true,
                end: NgRowEnd.toggle(sharing),
                onPressed: () => onSharing(!sharing),
              ),
              const SizedBox(height: 2),
              NgRow(label: s.tvCalled, width: 520, end: NgRowEnd.value(tvName), onPressed: onRename),
              const SizedBox(height: 2),
              NgRow(
                label: s.shareSettings,
                caption: s.shareSettingsCaption,
                width: 520,
                end: NgRowEnd.toggle(shareSettings),
                onPressed: () => onShareSettings(!shareSettings),
              ),
            ],
          ),
        ),
        if (devices.isNotEmpty) ...[
          Positioned(left: 60, top: 308, child: Text(t.ng.s3.onb.foundOnNetwork, style: _glabel(tokens))),
          Positioned(
            left: 48,
            top: 330,
            width: 520,
            child: Column(
              children: [
                for (var i = 0; i < devices.length && i < 3; i++) ...[
                  if (i > 0) const SizedBox(height: 2),
                  NgRow(
                    label: devices[i].name,
                    caption: devices[i].caption,
                    width: 520,
                    end: NgRowEnd.custom(status(devices[i])),
                    onPressed: devices[i].onPressed,
                  ),
                ],
              ],
            ),
          ),
        ],
        if (sharing && code != null)
          Positioned(
            left: 612,
            top: 162,
            width: 300,
            height: 178,
            child: NgBox(
              padding: const EdgeInsets.fromLTRB(22, 16, 20, 0),
              decoration: ShapeDecoration(
                color: NgKit.sideCard,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: tokens.innerLine),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.codeForNewTv, style: _glabel(tokens)),
                  const SizedBox(height: 10),
                  NgCodeBoxes(code: code!, boxSize: const Size(50, 62), gap: 8, fontSize: 38),
                  const SizedBox(height: 16),
                  Text(s.codeNote, style: NgKit.text(12, 16, tokens.textTertiary, weight: FontWeight.w500)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
