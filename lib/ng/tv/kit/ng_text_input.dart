import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../focus/dpad_navigator.dart';
import '../focus/ng_focus_key.dart';
import '../../../i18n/strings.g.dart';
import '../theme/ng_tokens.dart';
import 'ng_buttons.dart';
import 'ng_glyph.dart';
import 'ng_kit_theme.dart';
import 'ng_pressable.dart';

/// How a text field shows (S3-KIT §2.8).
enum NgFieldMode { rest, focused, editing, error, disabled }

/// The text field drawn for [mode]: an optional [label] (12/600 t3, 5 above), a 40 tall field (radius 12, field
/// fill, 1 dp line at .14, 12 padding), text 16/600 t1 or a [placeholder] in t3 500, and an optional [message]
/// 5 below (12/500 t3; coral with an alert glyph in [NgFieldMode.error]). Focused: the tint and a ring outside.
/// Editing: a 1.5 apricot line inside and an apricot caret (the ring is on a keyboard key). Passwords show dots.
class NgFieldView extends StatelessWidget {
  const NgFieldView({
    super.key,
    required this.text,
    this.mode = NgFieldMode.rest,
    this.label,
    this.placeholder = '',
    this.message,
    this.refused = false,
    this.icon,
    this.obscure = false,
    this.width,
  });

  final String text;
  final NgFieldMode mode;
  final String? label;
  final String placeholder;
  final String? message;

  /// [message] says what is wrong with the text, also while the field is focused.
  final bool refused;
  final String? icon;
  final bool obscure;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final disabled = mode == NgFieldMode.disabled;
    final focused = mode == NgFieldMode.focused;
    final wrong = refused || mode == NgFieldMode.error;
    final Color fill;
    BorderSide side;
    if (disabled) {
      fill = const Color(0x08F5F7FA);
      side = const BorderSide(color: Color(0x0FF5F7FA));
    } else if (focused) {
      fill = Color.alphaBlend(tokens.focus.fill, NgKit.field);
      side = BorderSide(color: tokens.accent, width: 2.5, strokeAlign: BorderSide.strokeAlignOutside);
    } else if (mode == NgFieldMode.editing) {
      fill = NgKit.field;
      side = BorderSide(color: tokens.accent, width: 1.5);
    } else if (mode == NgFieldMode.error) {
      fill = NgKit.field;
      side = const BorderSide(color: NgKit.error, width: 1.5);
    } else {
      fill = NgKit.field;
      side = const BorderSide(color: NgKit.fieldLine);
    }
    final shown = obscure ? '•' * text.length : text;
    final field = NgBox(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: ShapeDecoration(
        color: fill,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: side),
        shadows: focused ? NgKit.lift : const [],
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            NgGlyph(icon!, size: 16, color: disabled ? NgKit.disabledText : tokens.textTertiary),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              text.isEmpty ? placeholder : shown,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: NgKit.text(
                16,
                20,
                disabled
                    ? NgKit.disabledText
                    : text.isEmpty
                    ? tokens.textTertiary
                    : tokens.textPrimary,
                weight: text.isEmpty ? FontWeight.w500 : FontWeight.w600,
              ),
            ),
          ),
          if (mode == NgFieldMode.editing) ...[
            const SizedBox(width: 2),
            Container(width: 2, height: 20, color: tokens.accent),
          ],
        ],
      ),
    );
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) ...[
            Text(label!, style: NgKit.text(12, 16, tokens.textTertiary, weight: FontWeight.w600)),
            const SizedBox(height: 5),
          ],
          field,
          if (message != null) ...[
            const SizedBox(height: 5),
            Row(
              children: [
                if (wrong) ...[const NgGlyph('alert', size: 13, color: NgKit.error), const SizedBox(width: 5)],
                Flexible(
                  child: Text(
                    message!,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: NgKit.text(12, 16, wrong ? NgKit.error : tokens.textTertiary, weight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A focusable text field. OK (or a tap) asks its owner to open the keyboard ([onOpenKeyboard]); a connected
/// hardware keyboard types straight into [controller] without opening it.
class NgTextField extends StatelessWidget {
  const NgTextField({
    super.key,
    required this.controller,
    required this.onOpenKeyboard,
    this.editing = false,
    this.label,
    this.placeholder = '',
    this.error,
    this.helper,
    this.icon,
    this.obscure = false,
    this.enabled = true,
    this.width,
    this.focusKey,
    this.focusNode,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final VoidCallback onOpenKeyboard;

  /// The keyboard is open for this field (the edit line shows).
  final bool editing;
  final String? label;
  final String placeholder;
  final String? error;
  final String? helper;
  final String? icon;
  final bool obscure;
  final bool enabled;
  final double? width;
  final NgFocusKey? focusKey;
  final FocusNode? focusNode;
  final bool autofocus;

  KeyEventResult _hardwareType(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (!event.isPhysicalKeyboardEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      final t = controller.text;
      if (t.isNotEmpty) controller.text = t.substring(0, t.length - 1);
      return KeyEventResult.handled;
    }
    final ch = event.character;
    if (ch != null && ch.isNotEmpty && ch.codeUnitAt(0) >= 0x20 && !event.logicalKey.isReservedControlKey) {
      controller.text = controller.text + ch;
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => NgPressable(
      focusKey: focusKey,
      focusNode: focusNode,
      autofocus: autofocus,
      enabled: enabled,
      onPressed: onOpenKeyboard,
      onKeyEvent: _hardwareType,
      semanticLabel: label ?? placeholder,
      builder: (context, state) => NgFieldView(
        text: controller.text,
        label: label,
        placeholder: placeholder,
        icon: icon,
        obscure: obscure,
        width: width,
        message: error ?? helper,
        refused: error != null,
        mode: !enabled
            ? NgFieldMode.disabled
            : editing
            ? NgFieldMode.editing
            : state.ringed
            ? NgFieldMode.focused
            : error != null
            ? NgFieldMode.error
            : NgFieldMode.rest,
      ),
    ),
  );
}

/// A keyboard key drawn for its state: rest fill and inner line, radius 10, 16/600 (function keys 14 with a
/// glyph); focused: tint and a ring outside, no scale; [chosen] (Shift locked): the chosen fill.
class NgKeyView extends StatelessWidget {
  const NgKeyView({
    super.key,
    required this.size,
    this.label,
    this.glyph,
    this.state = NgPartState.rest,
    this.fontSize = 16,
    this.radius = 10,
  });

  final Size size;
  final String? label;
  final String? glyph;
  final NgPartState state;
  final double fontSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final s = state;
    final fill = ngControlFill(s, tokens: tokens, rest: tokens.restFill);
    final color = s.disabled ? NgKit.disabledText : tokens.textPrimary;
    return Container(
      width: size.width,
      height: size.height,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: s.ringed
              ? BorderSide(color: tokens.accent, width: 2.5, strokeAlign: BorderSide.strokeAlignOutside)
              : BorderSide(color: s.disabled ? NgKit.disabledLine : tokens.innerLine),
        ),
        shadows: s.focused && !s.pressed ? NgKit.lift : const [],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (glyph != null) NgGlyph(glyph!, size: 16, color: s.ringed ? tokens.accent : color),
          if (glyph != null && label != null) const SizedBox(width: 7),
          if (label != null)
            Text(
              label!,
              maxLines: 1,
              softWrap: false,
              style: NgKit.text(fontSize, 18, color, weight: s.ringed ? FontWeight.w700 : FontWeight.w600),
            ),
        ],
      ),
    );
  }
}

/// What a keyboard key does.
enum _KeyKind { char, chip, shift, symbols, space, delete, next, done, cancel }

class _Key {
  _Key(this.kind, this.rect, {this.text = '', this.label = '', this.glyph});

  final _KeyKind kind;
  final Rect rect;
  final String text;
  final String label;
  final String? glyph;
  int row = 0;
}

/// The form keyboard (S3-KIT §2.8): 10 columns of 44 x 33 keys at a 50 x 39 pitch (494 wide), rows digits,
/// q to p, a to l and "-", z to m and ". @ /"; a function row (Shift 94, #+= 94, Space 194, Delete 94); under it
/// "Next field" (when [onNextField] is set) and Done. An optional row of [shortcuts] (28 tall chips) sits above
/// the digits. No Cancel: Back closes the keyboard ([onClose]) and keeps the text.
///
/// The whole keyboard is one focus stop with its own ring position: the arrows move across keys and never leave
/// the panel (Left from the first column does nothing), Down from Shift or #+= goes to Next field (Done when there
/// is none), Down from Space or Delete to Done, Up from a digit to the nearest shortcut. It opens on the key used
/// last ([NgKeyboardMemory]) and keeps the ring on a key after OK. Shift is one-shot; a second OK locks it.
/// Remote Play/Pause = Done (or Next field); Rewind = Delete. A hardware keyboard types straight in.
class NgFormKeyboard extends StatefulWidget {
  const NgFormKeyboard({
    super.key,
    required this.controller,
    required this.onDone,
    required this.onClose,
    this.onNextField,
    this.shortcuts = const [],
    this.doneLabel,
    this.nextLabel,
    this.focusNode,
    this.autofocus = true,
    this.initialKey,
    this.debugShift = false,
    this.debugSymbols = false,
    this.doneGlyph = 'check',
    this.onCancel,
    this.cancelLabel,
  });

  /// The Done pill's glyph (none for Save in dialogs).
  final String? doneGlyph;

  /// Adds a Cancel pill after Done (the input dialog, dlg-04).
  final VoidCallback? onCancel;
  final String? cancelLabel;

  final TextEditingController controller;
  final VoidCallback onDone;
  final VoidCallback onClose;
  final VoidCallback? onNextField;
  final List<String> shortcuts;

  /// "Done" when null.
  final String? doneLabel;

  /// "Next field" when null.
  final String? nextLabel;
  final FocusNode? focusNode;
  final bool autofocus;

  /// The key the ring starts on; [NgKeyboardMemory.lastKey] when null.
  final String? initialKey;
  final bool debugShift;
  final bool debugSymbols;

  static const List<String> letters = ['1234567890', 'qwertyuiop', 'asdfghjkl-', 'zxcvbnm.@/'];
  static const List<String> symbols = ['1234567890', '!#\$%&*()+=', ':;\'"?,_~\\|', '<>[]{}^`.@'];

  /// The keyboard's size for [shortcuts] (chips row) and whether there is a Next field pill: 494 wide.
  static double heightFor({required bool shortcuts}) => (shortcuts ? 36 : 0) + 5 * 39 - 6 + 10 + 36;

  @override
  State<NgFormKeyboard> createState() => _NgFormKeyboardState();
}

/// The key last used on the form keyboard, kept for the session.
abstract final class NgKeyboardMemory {
  static String lastKey = 'q';
}

class _NgFormKeyboardState extends State<NgFormKeyboard> {
  FocusNode? _ownNode;
  late List<_Key> _keys;
  int _ring = 0;
  bool _focused = false;
  bool _pressed = false;
  late bool _shift = widget.debugShift;
  bool _shiftLocked = false;
  late bool _symbols = widget.debugSymbols;
  DateTime? _lastShift;

  FocusNode get _node => widget.focusNode ?? (_ownNode ??= FocusNode(debugLabel: 'NgFormKeyboard'));

  @override
  void initState() {
    super.initState();
    _layout();
    final start = widget.initialKey ?? NgKeyboardMemory.lastKey;
    final i = _keys.indexWhere((k) => k.label == start || k.text == start);
    _ring = i < 0 ? _keys.indexWhere((k) => k.text == 'q') : i;
  }

  @override
  void didUpdateWidget(NgFormKeyboard old) {
    super.didUpdateWidget(old);
    if (old.shortcuts.length != widget.shortcuts.length || (old.onNextField == null) != (widget.onNextField == null)) {
      final current = _keys[_ring];
      _layout();
      final i = _keys.indexWhere((k) => k.kind == current.kind && k.text == current.text);
      _ring = math.max(0, i);
    }
  }

  @override
  void dispose() {
    _ownNode?.dispose();
    super.dispose();
  }

  double _chipWidth(String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: NgKit.text(13, 16, const Color(0xFFFFFFFF), weight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = painter.width;
    painter.dispose();
    return (w + 24).roundToDouble();
  }

  double _pillWidth(String label, String? glyph) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: NgKit.text(14, 18, const Color(0xFFFFFFFF), weight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = painter.width;
    painter.dispose();
    return w + 32 + (glyph == null ? 0 : 23);
  }

  void _layout() {
    final keys = <_Key>[];
    var y = 0.0;
    var row = 0;
    if (widget.shortcuts.isNotEmpty) {
      var x = 0.0;
      for (final c in widget.shortcuts) {
        final w = _chipWidth(c);
        keys.add(_Key(_KeyKind.chip, Rect.fromLTWH(x, y, w, 28), text: c, label: c)..row = row);
        x += w + 6;
      }
      y += 36;
      row++;
    }
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 10; c++) {
        keys.add(
          _Key(_KeyKind.char, Rect.fromLTWH(c * 50.0, y + r * 39, 44, 33), text: NgFormKeyboard.letters[r][c])
            ..row = row + r,
        );
      }
    }
    row += 4;
    final fy = y + 4 * 39;
    var fx = 0.0;
    for (final (kind, label, glyph, w) in [
      (_KeyKind.shift, t.ng.s3.kit.keyShift, 'shift', 94.0),
      (_KeyKind.symbols, t.ng.s3.kit.keySymbols, null, 94.0),
      (_KeyKind.space, t.ng.s3.kit.keySpace, 'space', 194.0),
      (_KeyKind.delete, t.ng.s3.kit.keyDelete, 'back', 94.0),
    ]) {
      keys.add(_Key(kind, Rect.fromLTWH(fx, fy, w, 33), label: label, glyph: glyph)..row = row);
      fx += w + 6;
    }
    row++;
    final py = fy + 33 + 10;
    var px = 0.0;
    if (widget.onNextField != null) {
      final next = widget.nextLabel ?? t.ng.s3.kit.nextField;
      final w = _pillWidth(next, 'down');
      keys.add(_Key(_KeyKind.next, Rect.fromLTWH(px, py, w, 36), label: next, glyph: 'down')..row = row);
      px += w + ngPillGap;
    }
    final done = widget.doneLabel ?? t.ng.s3.kit.done;
    final doneGlyph = widget.doneGlyph;
    final doneWidth = _pillWidth(done, doneGlyph);
    keys.add(_Key(_KeyKind.done, Rect.fromLTWH(px, py, doneWidth, 36), label: done, glyph: doneGlyph)..row = row);
    if (widget.onCancel != null) {
      final cancel = widget.cancelLabel ?? t.ng.s3.kit.cancel;
      px += doneWidth + ngPillGap;
      keys.add(_Key(_KeyKind.cancel, Rect.fromLTWH(px, py, _pillWidth(cancel, null), 36), label: cancel)..row = row);
    }
    _keys = keys;
  }

  String _charFor(_Key key, int index) {
    if (key.kind != _KeyKind.char) return key.text;
    final firstChar = _keys.indexWhere((k) => k.kind == _KeyKind.char);
    final offset = index - firstChar;
    final r = offset ~/ 10;
    final c = offset % 10;
    final ch = (_symbols ? NgFormKeyboard.symbols : NgFormKeyboard.letters)[r][c];
    return _shift && !_symbols ? ch.toUpperCase() : ch;
  }

  int _nearestInRow(int row, double x) {
    var best = -1;
    var bestDistance = double.infinity;
    for (var i = 0; i < _keys.length; i++) {
      final k = _keys[i];
      if (k.row != row) continue;
      final d = (k.rect.center.dx - x).abs();
      if (d < bestDistance) {
        best = i;
        bestDistance = d;
      }
    }
    return best;
  }

  void _move(TraversalDirection direction) {
    final key = _keys[_ring];
    final lastRow = _keys.last.row;
    var next = _ring;
    switch (direction) {
      case TraversalDirection.left:
        if (_ring > 0 && _keys[_ring - 1].row == key.row) next = _ring - 1;
      case TraversalDirection.right:
        if (_ring < _keys.length - 1 && _keys[_ring + 1].row == key.row) next = _ring + 1;
      case TraversalDirection.up:
        if (key.row > 0) next = _nearestInRow(key.row - 1, key.rect.center.dx);
      case TraversalDirection.down:
        if (key.kind == _KeyKind.shift || key.kind == _KeyKind.symbols) {
          next = _keys.indexWhere((k) => k.kind == (widget.onNextField != null ? _KeyKind.next : _KeyKind.done));
        } else if (key.kind == _KeyKind.space || key.kind == _KeyKind.delete) {
          next = _keys.indexWhere((k) => k.kind == (widget.onCancel != null ? _KeyKind.cancel : _KeyKind.done));
        } else if (key.row < lastRow) {
          next = _nearestInRow(key.row + 1, key.rect.center.dx);
        }
    }
    if (next >= 0 && next != _ring) setState(() => _ring = next);
  }

  void _activate(int index) {
    final key = _keys[index];
    final text = widget.controller.text;
    switch (key.kind) {
      case _KeyKind.char:
        widget.controller.text = text + _charFor(key, index);
        NgKeyboardMemory.lastKey = key.text;
        if (_shift && !_shiftLocked) setState(() => _shift = false);
      case _KeyKind.chip:
        widget.controller.text = text + key.text;
      case _KeyKind.shift:
        final now = DateTime.now();
        setState(() {
          if (_shift &&
              !_shiftLocked &&
              _lastShift != null &&
              now.difference(_lastShift!) < const Duration(seconds: 2)) {
            _shiftLocked = true;
          } else if (_shift) {
            _shift = false;
            _shiftLocked = false;
          } else {
            _shift = true;
          }
          _lastShift = now;
        });
      case _KeyKind.symbols:
        setState(() => _symbols = !_symbols);
      case _KeyKind.space:
        widget.controller.text = '$text ';
      case _KeyKind.delete:
        if (text.isNotEmpty) widget.controller.text = text.substring(0, text.length - 1);
      case _KeyKind.next:
        widget.onNextField?.call();
      case _KeyKind.done:
        widget.onDone();
      case _KeyKind.cancel:
        widget.onCancel?.call();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final down = event is KeyDownEvent || event is KeyRepeatEvent;
    if (key.isBackKey) {
      if (event is KeyDownEvent) widget.onClose();
      return KeyEventResult.handled;
    }
    if (key.isSelectKey && !event.isPhysicalKeyboardEnter) {
      if (event is KeyDownEvent) setState(() => _pressed = true);
      if (event is KeyUpEvent && _pressed) {
        setState(() => _pressed = false);
        _activate(_ring);
      }
      return KeyEventResult.handled;
    }
    if (!down) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowLeft) {
      _move(TraversalDirection.left);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _move(TraversalDirection.right);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _move(TraversalDirection.up);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _move(TraversalDirection.down);
    } else if (key == LogicalKeyboardKey.mediaPlayPause || key == LogicalKeyboardKey.mediaPlay) {
      (widget.onNextField ?? widget.onDone)();
    } else if (key == LogicalKeyboardKey.mediaRewind || key == LogicalKeyboardKey.backspace) {
      final t = widget.controller.text;
      if (t.isNotEmpty) widget.controller.text = t.substring(0, t.length - 1);
    } else if (event.isPhysicalKeyboardEnter) {
      widget.onDone();
    } else if (event.character != null && event.character!.isNotEmpty && event.character!.codeUnitAt(0) >= 0x20) {
      widget.controller.text = widget.controller.text + event.character!;
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final width = 494.0;
    final height = _keys.map((k) => k.rect.bottom).reduce(math.max);
    return Focus(
      focusNode: _node,
      autofocus: widget.autofocus,
      onKeyEvent: _onKey,
      onFocusChange: (f) => setState(() => _focused = f),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < _keys.length; i++) Positioned.fromRect(rect: _keys[i].rect, child: _buildKey(i)),
          ],
        ),
      ),
    );
  }

  Widget _buildKey(int i) {
    final key = _keys[i];
    final ringed = _focused && i == _ring;
    final state = NgPartState(
      focused: ringed,
      pressed: ringed && _pressed,
      chosen: (key.kind == _KeyKind.shift && _shiftLocked) || (key.kind == _KeyKind.symbols && _symbols),
    );
    return GestureDetector(
      onTap: () {
        setState(() => _ring = i);
        _activate(i);
      },
      child: switch (key.kind) {
        _KeyKind.char => NgKeyView(size: key.rect.size, label: _charFor(key, i), state: state),
        _KeyKind.chip => NgKeyView(size: key.rect.size, label: key.label, state: state, fontSize: 13, radius: 14),
        _KeyKind.next || _KeyKind.done || _KeyKind.cancel => OverflowBox(
          alignment: Alignment.centerLeft,
          maxWidth: double.infinity,
          child: NgPillView(label: key.label, icon: key.glyph, state: state),
        ),
        _ => NgKeyView(
          size: key.rect.size,
          label: key.kind == _KeyKind.symbols && _symbols ? t.ng.s3.kit.keyLetters : key.label,
          glyph: key.glyph,
          state: state,
          fontSize: 14,
        ),
      },
    );
  }
}

// ignore: unused-code
/// The opaque panel a form keyboard sits in: #0E1014, radius 20, 18 padding, 530 wide.
class NgKeyboardPanel extends StatelessWidget {
  const NgKeyboardPanel({super.key, required this.child, this.width = 530});

  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => NgBox(
    width: width,
    padding: const EdgeInsets.all(18),
    decoration: ShapeDecoration(
      color: NgTokens.of(context).surfaceFor(NgKit.dialogSurface),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: NgKit.surfaceLine),
      ),
      shadows: NgKit.surfaceShadow,
    ),
    child: child,
  );
}

/// PIN dots (S3-KIT §2.16): [total] dots of [size], [gap] apart; empty a 1.5 t3 outline, filled t1; [wrong] all
/// coral outlines. The digits are never shown.
class NgPinDots extends StatelessWidget {
  const NgPinDots({super.key, required this.filled, this.total = 4, this.wrong = false, this.size = 16, this.gap = 14});

  final int filled;
  final int total;
  final bool wrong;
  final double size;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < total; i++) ...[
          if (i > 0) SizedBox(width: gap),
          Container(
            width: size,
            height: size,
            decoration: ShapeDecoration(
              color: !wrong && i < filled ? tokens.textPrimary : null,
              shape: CircleBorder(
                side: wrong
                    ? const BorderSide(color: NgKit.error, width: 1.5)
                    : i < filled
                    ? BorderSide.none
                    : BorderSide(color: tokens.textTertiary, width: 1.5),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The PIN pad drawn with [focusedKey] ringed: 3 x 4 keys of [keySize], [gap] apart (1 to 9, then 0 and Delete
/// in the last row, the first cell empty), digits 18/600.
class NgPinPadView extends StatelessWidget {
  const NgPinPadView({
    super.key,
    this.focusedKey,
    this.keySize = const Size(56, 40),
    this.gap = 6,
    this.pressed = false,
  });

  /// '0'..'9' or 'del'.
  final String? focusedKey;
  final Size keySize;
  final double gap;
  final bool pressed;

  static const List<String> keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', 'del'];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: keySize.width * 3 + gap * 2,
      height: keySize.height * 4 + gap * 3,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < keys.length; i++)
            if (keys[i].isNotEmpty)
              Positioned(
                left: (i % 3) * (keySize.width + gap),
                top: (i ~/ 3) * (keySize.height + gap),
                child: NgKeyView(
                  size: keySize,
                  label: keys[i] == 'del' ? null : keys[i],
                  glyph: keys[i] == 'del' ? 'back' : null,
                  fontSize: 18,
                  state: NgPartState(focused: keys[i] == focusedKey, pressed: pressed && keys[i] == focusedKey),
                ),
              ),
        ],
      ),
    );
  }
}

/// An interactive PIN pad: one focus stop moving a ring over the keys; digits from the remote or a keyboard type
/// directly. [onDigit] and [onDelete] report input; the owner keeps the PIN and checks it.
class NgPinPad extends StatefulWidget {
  const NgPinPad({
    super.key,
    required this.onDigit,
    required this.onDelete,
    this.onBack,
    this.focusNode,
    this.autofocus = true,
    this.initialKey = '5',
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;
  final VoidCallback? onBack;
  final FocusNode? focusNode;
  final bool autofocus;
  final String initialKey;

  @override
  State<NgPinPad> createState() => NgPinPadState();
}

/// The state of an [NgPinPad]; [ringTo] moves the ring (after a wrong PIN it goes back to 1).
class NgPinPadState extends State<NgPinPad> {
  late int _ring = NgPinPadView.keys.indexOf(widget.initialKey);
  bool _focused = false;
  bool _pressed = false;
  FocusNode? _own;

  FocusNode get _node => widget.focusNode ?? (_own ??= FocusNode(debugLabel: 'NgPinPad'));

  void ringTo(String key) => setState(() => _ring = NgPinPadView.keys.indexOf(key));

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  void _activate() {
    final key = NgPinPadView.keys[_ring];
    if (key == 'del') {
      widget.onDelete();
    } else if (key.isNotEmpty) {
      widget.onDigit(key);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key.isBackKey) {
      if (event is KeyDownEvent && widget.onBack != null) {
        widget.onBack!();
        return KeyEventResult.handled;
      }
      return widget.onBack == null ? KeyEventResult.ignored : KeyEventResult.handled;
    }
    if (key.isSelectKey) {
      if (event is KeyDownEvent) setState(() => _pressed = true);
      if (event is KeyUpEvent && _pressed) {
        setState(() => _pressed = false);
        _activate();
      }
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final ch = event.character;
    if (ch != null && RegExp(r'^[0-9]$').hasMatch(ch)) {
      widget.onDigit(ch);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete) {
      widget.onDelete();
      return KeyEventResult.handled;
    }
    final r = _ring ~/ 3;
    final c = _ring % 3;
    int? next;
    if (key == LogicalKeyboardKey.arrowLeft && c > 0) next = _ring - 1;
    if (key == LogicalKeyboardKey.arrowRight && c < 2) next = _ring + 1;
    if (key == LogicalKeyboardKey.arrowUp && r > 0) next = _ring - 3;
    if (key == LogicalKeyboardKey.arrowDown && r < 3) next = _ring + 3;
    if (next != null && NgPinPadView.keys[next].isNotEmpty) setState(() => _ring = next!);
    return key.isDpadDirection ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _node,
    autofocus: widget.autofocus,
    onKeyEvent: _onKey,
    onFocusChange: (f) => setState(() => _focused = f),
    child: NgPinPadView(focusedKey: _focused ? NgPinPadView.keys[_ring] : null, pressed: _pressed),
  );
}

// ignore: unused-code
/// Helper for owners of a PIN: shows [NgPinDots] wrong for 600 ms, then empty.
class NgPinShake {
  NgPinShake(this.onChanged);

  final VoidCallback onChanged;
  bool wrong = false;
  Timer? _timer;

  void flash() {
    wrong = true;
    onChanged();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 600), () {
      wrong = false;
      onChanged();
    });
  }

  void dispose() => _timer?.cancel();
}
