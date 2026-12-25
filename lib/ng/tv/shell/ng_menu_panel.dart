import 'package:flutter/material.dart';
import '../../../utils/platform_detector.dart';
import 'package:flutter/services.dart';

import '../../../focus/dpad_navigator.dart';
import '../../../widgets/app_icon.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_region.dart';
import '../focus/ng_focus_scope.dart';
import '../focus/ng_focus_target.dart';
import '../theme/ng_tokens.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_overlays.dart';
import '../kit/ng_rows.dart';

/// One row of an [NgMenuPanel].
@immutable
class NgMenuItem {
  const NgMenuItem({
    required this.id,
    required this.label,
    required this.onSelect,
    this.icon,
    this.leading,
    this.trailing,
    this.group,
    this.checked,
    this.current = false,
  });

  final String id;
  final String label;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback onSelect;

  /// The group caption shown above this row when it starts a group (side panel only).
  final String? group;

  /// A checkbox row: the kit checkbox at the right, ticked when true.
  final bool? checked;

  /// The current choice (the active profile): marked, and where focus starts when the panel opens.
  final bool current;

  NgMenuItem copyWith({VoidCallback? onSelect, bool? checked}) => NgMenuItem(
    id: id,
    label: label,
    onSelect: onSelect ?? this.onSelect,
    icon: icon,
    leading: leading,
    trailing: trailing,
    group: group,
    checked: checked ?? this.checked,
    current: current,
  );
}

/// Focus keys of the menu panel.
abstract final class NgMenuPanelKeys {
  static final NgFocusKey region = NgFocusKey('menu-panel');

  static NgFocusKey item(String id) => region.child(id);
}

/// A floating panel of rows. Up and Down move, Select runs the row, Left closes; Back is the shell's (it closes
/// the panel first).
///
/// With a [title] it is the S3 side panel (dlg-05): x 584 to 924 at the right edge, title (608,30), group
/// captions, small rows x 596 to 912 on a 34 pitch, checkbox rows, "Back closes" at (608,493), and the list
/// scrolls inside the panel. Without one it is the small menu beside a control (a library's copies).
class NgMenuPanel extends StatelessWidget {
  const NgMenuPanel({super.key, required this.items, required this.onClose, this.header, this.title});

  final List<NgMenuItem> items;
  final VoidCallback onClose;
  final Widget? header;
  final String? title;

  /// The side panel's width (x 584 to 924).
  static const double sideWidth = 350;

  /// The side sheet's rows: mockup 58 px = 36 dp (the standard right sheet is 560 px = 350 dp).
  static const double rowHeight = 36;

  KeyEventResult _onKey(BuildContext context, int index, KeyEvent event) {
    if (event is KeyUpEvent) {
      return SelectKeyUpSuppressor.consumeIfSuppressed(event) ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final controller = NgFocusScope.of(context);
    if (key == LogicalKeyboardKey.arrowUp) {
      if (index > 0) controller.focus(NgMenuPanelKeys.item(items[index - 1].id));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (index + 1 < items.length) controller.focus(NgMenuPanelKeys.item(items[index + 1].id));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      onClose();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) return KeyEventResult.handled;
    if (event is KeyDownEvent && key.isSelectKey) {
      SelectKeyUpSuppressor.suppressSelectUntilKeyUp();
      items[index].onSelect();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _row(BuildContext context, int i, {required bool side}) =>
      _NgMenuRow(item: items[i], keepVisible: !side, onKey: (event) => _onKey(context, i, event));

  Widget _side(BuildContext context) {
    final children = <Widget>[];
    String? group;
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final starts = item.group != null && item.group != group;
      group = item.group ?? group;
      final row = _row(context, i, side: true);
      children.add(
        starts
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Group caption 12/600 t3 on the title's edge (x 608); 14 above it (none for the first), 4 below.
                  Padding(
                    padding: EdgeInsets.fromLTRB(12, children.isEmpty ? 0 : 12, 12, 4),
                    child: NgGroupLabel(item.group!),
                  ),
                  row,
                ],
              )
            : row,
      );
    }
    return NgSheetFrame(
      title: title!,
      width: sideWidth,
      listTop: 56,
      trailing: PlatformDetector.isDesktopOS()
          ? Material(
              color: Colors.transparent,
              child: SizedBox.square(
                dimension: 28,
                child: CloseButton(
                  onPressed: onClose,
                  style: IconButton.styleFrom(padding: EdgeInsets.zero, iconSize: 20),
                ),
              ),
            )
          : null,
      child: NgSheetList(gap: 2, children: children),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    if (title != null) {
      return AppIconStyle(
        fill: 0,
        weight: 400,
        child: NgFocusRegion(
          regionKey: NgMenuPanelKeys.region,
          initial: items.isEmpty
              ? null
              : NgMenuPanelKeys.item(items.firstWhere((i) => i.current, orElse: () => items.first).id),
          remembered: false,
          child: _side(context),
        ),
      );
    }
    return AppIconStyle(
      fill: 0,
      weight: 400,
      child: NgFocusRegion(
        regionKey: NgMenuPanelKeys.region,
        initial: items.isEmpty ? null : NgMenuPanelKeys.item(items.first.id),
        remembered: false,
        // S3 kit: the floating surface (glass .94 over the page's art, radius 20, the surface line and shadow) with
        // 12 inner padding; small kit rows, 32 tall on a 34 pitch.
        child: NgSurfaceBox(
          // Solid: the toolbar text must not ghost through the small menu.
          over: NgSurfaceOver.page,
          width: tokens.menuPanelWidth,
          padding: const EdgeInsets.all(12),
          // Scrolls when the rows are taller than the space the shell gives it (a long profile list);
          // the focused row keeps itself in view.
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (header != null) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 10), child: header),
                for (var i = 0; i < items.length; i++)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 1), child: _row(context, i, side: false)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NgMenuRow extends StatefulWidget {
  const _NgMenuRow({required this.item, required this.onKey, required this.keepVisible});

  final NgMenuItem item;
  final bool keepVisible;
  final KeyEventResult Function(KeyEvent event) onKey;

  @override
  State<_NgMenuRow> createState() => _NgMenuRowState();
}

class _NgMenuRowState extends State<_NgMenuRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return NgFocusTarget(
      focusKey: NgMenuPanelKeys.item(widget.item.id),
      onKeyEvent: (node, event) => widget.onKey(event),
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (focused && widget.keepVisible) {
          Scrollable.ensureVisible(context, alignment: 0.5, duration: NgTokens.of(context).focusMove);
        }
      },
      child: GestureDetector(
        onTap: widget.item.onSelect,
        child: NgRowView(
          small: true,
          height: NgMenuPanel.rowHeight,
          current: widget.item.current,
          state: _focused ? NgPartState.focus : NgPartState.rest,
          label: widget.item.label,
          // Icons sit in the avatar's 22 box so every label starts on one edge.
          leading:
              widget.item.leading ??
              (widget.item.icon == null
                  ? null
                  : SizedBox(
                      width: 22,
                      child: Center(
                        child: AppIcon(
                          widget.item.icon!,
                          size: 16,
                          color: _focused ? NgTokens.of(context).accentInk : NgTokens.of(context).textTertiary,
                        ),
                      ),
                    )),
          end: widget.item.checked != null
              ? NgSwitchView(on: widget.item.checked!)
              : widget.item.trailing == null
              ? null
              : IconTheme(
                  data: IconThemeData(
                    color: _focused ? NgTokens.of(context).accentInk : NgTokens.of(context).textTertiary,
                  ),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      color: _focused ? NgTokens.of(context).accentInk : NgTokens.of(context).textTertiary,
                    ),
                    child: widget.item.trailing!,
                  ),
                ),
        ),
      ),
    );
  }
}
