import '../kit/ng_dialogs.dart';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import '../../../utils/platform_detector.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../i18n/strings.g.dart';
import '../../../utils/snackbar_helper.dart';
import '../focus/ng_focus_controller.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_region.dart';
import '../focus/ng_focus_scope.dart';
import '../home/ng_home_cards.dart';
import '../kit/ng_headers.dart';
import '../library/ng_library_grid.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_surfaces.dart';
import 'ng_voice_search.dart';

/// Focus keys of one search keyboard under [keyboard] (the scoped search passes [NgSearchKeys.keyboard], so its
/// keys stay `keyboard.child('voice')`, `keyboard.child('k$i')`, `keyboard.child('recent$i')`, ... unchanged).
class NgSearchKeyboardKeys {
  NgSearchKeyboardKeys(this.keyboard);

  final NgFocusKey keyboard;
  late final NgFocusKey field = keyboard.child('field');
  late final NgFocusKey history = keyboard.child('history');
  late final NgFocusKey voice = keyboard.child('voice');
  late final NgFocusKey space = keyboard.child('space');
  late final NgFocusKey delete = keyboard.child('delete');
  late final NgFocusKey clear = keyboard.child('clear');
  NgFocusKey key(int index) => keyboard.child('k$index');
  NgFocusKey recent(int index) => keyboard.child('recent$index');
}

/// The left search panel of S2 search-scoped / search-global: an opaque rounded panel (318 x full height minus 14
/// top and bottom, placed by the caller) with the title, the typed text field with caret, Voice, the a-z 1-0 keys
/// (6 columns, pitch 50 x 39), Space / Delete / Clear and up to 3 recent searches. It walks focus inside itself and
/// calls [onExitRight] when Right leaves its right column (keys col 5, Voice, Clear, any recent).
///
/// Typing on a hardware keyboard stays with the screen that hosts this widget.
class NgSearchKeyboard extends StatefulWidget {
  const NgSearchKeyboard({
    super.key,
    required this.keys,
    required this.title,
    required this.text,
    required this.recents,
    required this.onType,
    required this.onDelete,
    required this.onClear,
    required this.onPickRecent,
    required this.onExitRight,
    this.onExitLeft,
    this.onEdit,
    this.onManageHistory,
  });

  static const String letters = 'abcdefghijklmnopqrstuvwxyz1234567890';
  static const int columns = 6;
  static const int maxRecents = 3;

  final NgSearchKeyboardKeys keys;

  /// "Search Movies" / "Search everything"; also the field's placeholder while [text] is empty.
  final String title;

  /// The typed text.
  final String text;

  /// Recent searches, newest first (the first [maxRecents] are shown).
  final List<String> recents;

  /// One character (' ' for Space).
  final ValueChanged<String> onType;
  final VoidCallback onDelete;
  final VoidCallback onClear;
  final VoidCallback? onManageHistory;
  final ValueChanged<String> onPickRecent;
  final ValueChanged<String>? onEdit;

  /// Right from the right column (keys column 5, Voice, Clear, any recent).
  final VoidCallback onExitRight;

  /// Left from the left edge (keys column 0, Space, Voice, any recent): the page takes it to the rail. Null keeps
  /// the press on the keyboard.
  final VoidCallback? onExitLeft;

  @override
  State<NgSearchKeyboard> createState() => NgSearchKeyboardState();
}

class NgSearchKeyboardState extends State<NgSearchKeyboard> {
  static const Offset _keyPitch = Offset(50, 39);

  late NgFocusKey _lastKey = widget.keys.key(0);

  /// The keyboard key focused last (key 'a' at first): Left from results and Back from results return here.
  NgFocusKey get lastKey => _lastKey;

  void focusLast() {
    final controller = _focus;
    if (controller == null) return;
    if (controller.focus(_lastKey)) return;
    _lastKey = _keys.key(0);
    controller.focus(_lastKey);
  }

  NgSearchKeyboardKeys get _keys => widget.keys;

  List<NgFocusKey> get _actionKeys => [_keys.space, _keys.delete, _keys.clear];

  List<String> get _recents {
    final recents = widget.recents;
    return recents.length <= NgSearchKeyboard.maxRecents ? recents : recents.sublist(0, NgSearchKeyboard.maxRecents);
  }

  NgFocusController? get _focus => NgFocusScope.maybeOf(context);

  late final _editor = TextEditingController(text: widget.text);
  final _editFocus = FocusNode();

  @override
  void dispose() {
    _editFocus.dispose();
    _editor.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(NgSearchKeyboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text && _editor.text != widget.text) {
      _editor.value = TextEditingValue(
        text: widget.text,
        selection: TextSelection.collapsed(offset: widget.text.length),
      );
    }
    if (oldWidget.keys.keyboard != widget.keys.keyboard) _lastKey = widget.keys.key(0);
  }

  // ---- Focus ----

  void _focusKey(NgFocusKey key) {
    _lastKey = key;
    _focus?.focus(key);
  }

  bool _onLetterKey(int index, NgCardKey key) {
    const columns = NgSearchKeyboard.columns;
    final row = index ~/ columns;
    final column = index % columns;
    final lastRow = (NgSearchKeyboard.letters.length - 1) ~/ columns;
    switch (key) {
      case NgCardKey.left:
        if (column > 0) {
          _focusKey(_keys.key(index - 1));
        } else {
          widget.onExitLeft?.call();
        }
        return true;
      case NgCardKey.right:
        if (column < columns - 1) {
          _focusKey(_keys.key(index + 1));
        } else {
          widget.onExitRight();
        }
        return true;
      case NgCardKey.up:
        if (row == 0) {
          if (column < 4 && PlatformDetector.isDesktopOS()) {
            _editFocus.requestFocus();
          } else {
            _focusKey(column < 4 ? _keys.field : _keys.voice);
          }
        } else {
          _focusKey(_keys.key(index - columns));
        }
        return true;
      case NgCardKey.down:
        if (row < lastRow) {
          _focusKey(_keys.key(index + columns));
        } else {
          _focusKey(column < 2 ? _keys.space : (column < 4 ? _keys.delete : _keys.clear));
        }
        return true;
      case NgCardKey.select:
        widget.onType(NgSearchKeyboard.letters[index]);
        return true;
      case NgCardKey.play:
      case NgCardKey.menu:
        return true;
    }
  }

  bool _onActionKey(int index, NgCardKey key) {
    const columns = NgSearchKeyboard.columns;
    final actionKeys = _actionKeys;
    final lastRowStart = ((NgSearchKeyboard.letters.length - 1) ~/ columns) * columns;
    switch (key) {
      case NgCardKey.left:
        if (index > 0) {
          _focusKey(actionKeys[index - 1]);
        } else {
          widget.onExitLeft?.call();
        }
        return true;
      case NgCardKey.right:
        if (index < actionKeys.length - 1) {
          _focusKey(actionKeys[index + 1]);
        } else {
          widget.onExitRight();
        }
        return true;
      case NgCardKey.up:
        _focusKey(_keys.key(lastRowStart + index * 2));
        return true;
      case NgCardKey.down:
        if (_recents.isNotEmpty) _focusKey(widget.onManageHistory == null ? _keys.recent(0) : _keys.history);
        return true;
      case NgCardKey.select:
        switch (index) {
          case 0:
            widget.onType(' ');
          case 1:
            widget.onDelete();
          default:
            widget.onClear();
        }
        return true;
      case NgCardKey.play:
      case NgCardKey.menu:
        return true;
    }
  }

  bool _listening = false;

  /// Asks Android's speech recognizer (only now, on the press) and searches for what it heard; says plainly when
  /// the device has none.
  Future<void> _voice() async {
    if (_listening) return;
    _listening = true;
    try {
      final voice = NgVoiceSearch.instance;
      if (!await voice.isAvailable()) {
        if (mounted) showAppSnackBar(context, t.ng.s3c.voice.unavailable);
        return;
      }
      final heard = await voice.listen();
      if (heard != null && mounted) widget.onPickRecent(heard);
    } finally {
      _listening = false;
    }
  }

  bool _onVoiceKey(NgCardKey key) {
    switch (key) {
      case NgCardKey.down:
        _focusKey(_keys.key(NgSearchKeyboard.columns - 2));
        return true;
      case NgCardKey.right:
        widget.onExitRight();
        return true;
      case NgCardKey.select:
        unawaited(_voice());
        return true;
      case NgCardKey.left:
        _focusKey(_keys.field);
        return true;
      case NgCardKey.up:
      case NgCardKey.play:
      case NgCardKey.menu:
        return true;
    }
  }

  bool _onRecentKey(int index, NgCardKey key) {
    final recents = _recents;
    switch (key) {
      case NgCardKey.up:
        _focusKey(
          index == 0 ? (widget.onManageHistory == null ? _keys.space : _keys.history) : _keys.recent(index - 1),
        );
        return true;
      case NgCardKey.down:
        if (index + 1 < recents.length) _focusKey(_keys.recent(index + 1));
        return true;
      case NgCardKey.right:
        widget.onExitRight();
        return true;
      case NgCardKey.select:
        if (index < recents.length) widget.onPickRecent(recents[index]);
        return true;
      case NgCardKey.left:
        widget.onExitLeft?.call();
        return true;
      case NgCardKey.play:
      case NgCardKey.menu:
        return true;
    }
  }

  // ---- Build ----

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    const letters = NgSearchKeyboard.letters;
    const columns = NgSearchKeyboard.columns;
    final actionKeys = _actionKeys;
    final recents = _recents;
    // G13: the card wraps its content (the S3 boards end the card on the last recent search, 14 from the bottom): the
    // keys end at 381, and each recent adds its row.
    final contentHeight = recents.isEmpty ? 353.0 : 372.0 + (recents.length - 1) * 30 + 28 + 14;
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(height: contentHeight, child: _card(context, tokens, letters, columns, actionKeys, recents)),
    );
  }

  Widget _card(
    BuildContext context,
    NgTokens tokens,
    String letters,
    int columns,
    List<NgFocusKey> actionKeys,
    List<String> recents,
  ) {
    return DecoratedBox(
      key: const ValueKey('ng-search-panel'),
      // S5 (search-1080): no card; the field, keys and recents sit straight on the page.
      decoration: const BoxDecoration(),
      child: NgFocusRegion(
        regionKey: _keys.keyboard,
        initial: _keys.key(0),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 12,
              top: 20,
              child: PlatformDetector.isDesktopOS()
                  ? SizedBox(
                      width: 196,
                      height: 36,
                      child: Material(
                        color: tokens.restFill,
                        borderRadius: BorderRadius.circular(tokens.keyRadius),
                        child: TextField(
                          key: const ValueKey('ng-search-field'),
                          controller: _editor,
                          focusNode: _editFocus,
                          style: tokens.text(14, 18, tokens.textPrimary),
                          decoration: InputDecoration(
                            hintText: widget.title,
                            hintStyle: tokens.text(14, 18, tokens.textSecondary),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            border: InputBorder.none,
                          ),
                          onChanged: widget.onEdit ?? widget.onPickRecent,
                          onSubmitted: widget.onPickRecent,
                        ),
                      ),
                    )
                  : NgFocusableBuilder(
                      focusKey: _keys.field,
                      onFocused: () => _lastKey = _keys.field,
                      onKey: (key) {
                        switch (key) {
                          case NgCardKey.select:
                            unawaited(_edit());
                          case NgCardKey.down:
                            _focusKey(_keys.key(0));
                          case NgCardKey.right:
                            _focusKey(_keys.voice);
                          case NgCardKey.left:
                            widget.onExitLeft?.call();
                          default:
                            break;
                        }
                        return true;
                      },
                      builder: (_, focused) => _field(tokens, focused),
                    ),
            ),
            Positioned(
              left: 216,
              top: 20,
              child: NgFocusableBuilder(
                focusKey: _keys.voice,
                onKey: _onVoiceKey,
                onFocused: () => _lastKey = _keys.voice,
                builder: (context, focused) =>
                    NgPillButton(label: t.ng.voice, focused: focused, icon: Symbols.mic_rounded),
              ),
            ),
            for (var i = 0; i < letters.length; i++)
              Positioned(
                left: 12 + (i % columns) * _keyPitch.dx,
                top: 70 + (i ~/ columns) * _keyPitch.dy,
                child: NgFocusableBuilder(
                  focusKey: _keys.key(i),
                  onKey: (key) => _onLetterKey(i, key),
                  onFocused: () => _lastKey = _keys.key(i),
                  builder: (context, focused) => NgKey(focused: focused, child: Text(letters[i])),
                ),
              ),
            for (var i = 0; i < 3; i++)
              Positioned(
                left: 12 + i * 100,
                top: 304,
                child: NgFocusableBuilder(
                  focusKey: actionKeys[i],
                  onKey: (key) => _onActionKey(i, key),
                  onFocused: () => _lastKey = actionKeys[i],
                  builder: (context, focused) => NgKey(
                    focused: focused,
                    size: const Size(94, 33),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (i < 2) ...[
                            Icon(
                              i == 0 ? Symbols.space_bar_rounded : Symbols.backspace_rounded,
                              size: 18,
                              weight: 400,
                              fill: 0,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(switch (i) {
                            0 => t.ng.space,
                            1 => t.ng.deleteKey,
                            _ => t.ng.clear,
                          }),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // R13: nothing to show before the first search, so no label and no "No recent searches" line.
            if (recents.isNotEmpty) ...[
              Positioned(
                left: 12,
                top: 348,
                width: 294,
                child: widget.onManageHistory == null
                    ? NgGroupLabel(t.ng.recentSearches)
                    : NgFocusableBuilder(
                        focusKey: _keys.history,
                        onFocused: () => _lastKey = _keys.history,
                        onKey: (key) {
                          switch (key) {
                            case NgCardKey.up:
                              _focusKey(_keys.space);
                            case NgCardKey.down:
                              _focusKey(_keys.recent(0));
                            case NgCardKey.right:
                              widget.onExitRight();
                            case NgCardKey.left:
                              widget.onExitLeft?.call();
                            case NgCardKey.select || NgCardKey.menu:
                              _focusKey(_keys.space);
                              widget.onManageHistory?.call();
                            default:
                              break;
                          }
                          return true;
                        },
                        builder: (_, focused) => NgListRow(
                          focused: focused,
                          label: [t.ng.recentSearches, t.common.edit].join(' · '),
                          icon: Symbols.history_rounded,
                          height: 24,
                        ),
                      ),
              ),
              for (var i = 0; i < recents.length; i++)
                Positioned(
                  left: 12,
                  top: 372 + i * 30,
                  width: 294,
                  child: NgFocusableBuilder(
                    focusKey: _keys.recent(i),
                    onKey: (key) => _onRecentKey(i, key),
                    onFocused: () => _lastKey = _keys.recent(i),
                    builder: (context, focused) =>
                        NgListRow(focused: focused, label: recents[i], icon: Symbols.history_rounded, height: 28),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _edit() async {
    final value = await showNgInputDialog(
      context,
      title: widget.title,
      initial: widget.text,
      required: false,
      saveLabel: t.common.search,
    );
    if (mounted && value != null) widget.onPickRecent(value);
  }

  Widget _field(NgTokens tokens, bool focused) {
    final empty = widget.text.isEmpty;
    return Container(
      key: const ValueKey('ng-search-field'),
      width: 196,
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: tokens.restFill,
        borderRadius: BorderRadius.circular(tokens.keyRadius),
        border: Border.all(color: focused ? tokens.textPrimary : tokens.innerLine),
      ),
      child: Row(
        children: [
          Icon(
            focused ? Symbols.keyboard_rounded : Symbols.search_rounded,
            size: 18,
            weight: 400,
            fill: 0,
            color: tokens.textSecondary,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              empty ? widget.title : widget.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
              style: tokens.text(15, 20, empty ? tokens.textTertiary : tokens.textPrimary, weight: FontWeight.w500),
            ),
          ),
          if (!empty) Container(width: 1.5, height: 18, color: tokens.accent),
        ],
      ),
    );
  }
}

/// Typing on a hardware keyboard or a remote with letters.
KeyEventResult ngSearchInput(KeyEvent event, {required ValueChanged<String> onType, required VoidCallback onDelete}) {
  if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
  // The native editor owns composition, selection, shortcuts and deletion.
  if (FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null) {
    return KeyEventResult.ignored;
  }
  if (event.logicalKey == LogicalKeyboardKey.backspace) {
    onDelete();
    return KeyEventResult.handled;
  }
  final character = event.character;
  if (character != null &&
      character.isNotEmpty &&
      !HardwareKeyboard.instance.isControlPressed &&
      !HardwareKeyboard.instance.isMetaPressed &&
      !RegExp(r'[\x00-\x1f\x7f]').hasMatch(character)) {
    onType(character.toLowerCase());
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}
