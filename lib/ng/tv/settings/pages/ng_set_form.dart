import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../i18n/strings.g.dart';
import '../../../../navigation/tv_screen_hooks.dart';
import '../../kit/ng_buttons.dart';
import '../../kit/ng_dialogs.dart';
import '../../kit/ng_kit_theme.dart';
import '../../kit/ng_rows.dart';
import '../../kit/ng_text_input.dart';
import '../../onboarding/ng_onb_forms.dart';
import '../../theme/ng_tokens.dart';
import '../ng_settings.dart';
import '../ng_settings_rows.dart';
import 'ng_checklist_sheet.dart';

/// A settings form (set-19, the add or edit playlist page): a label over each field, switches and choices as rows,
/// then the save pill and Cancel. A text field opens the input dialog and keeps the text in Keith's controller.
/// Keith's screen decides which fields exist, checks them and saves; this paints them in order.
Widget? ngForm(BuildContext context, TvSettingsFormRequest r) {
  if (NgSettingsScope.maybeOf(context) == null) return null;
  return NgForm(request: r);
}

/// The parts of a form for a page that frames them itself: the fields in order, the message (or null) and the
/// pills.
typedef NgFormFrame = Widget Function(BuildContext context, List<Widget> fields, Widget? message, Widget pills);

class NgForm extends StatefulWidget {
  const NgForm({super.key, required this.request, this.frame, this.check = 0});

  final TvSettingsFormRequest request;

  /// Null draws the form as a page of the settings pane.
  final NgFormFrame? frame;

  /// When this changes the form goes to its first refused field.
  final int check;

  @override
  State<NgForm> createState() => _NgFormState();
}

class _NgFormState extends State<NgForm> {
  final FocusNode _primary = FocusNode(debugLabel: 'form: primary');

  /// One node per text field, so focus stays on a field when its error goes away.
  final Map<TextEditingController, FocusNode> _fields = {};
  bool _more = false;

  /// Where Down goes from an opened "More options" row: nowhere special.
  final FocusNode _none = FocusNode(canRequestFocus: false, skipTraversal: true);

  TvSettingsFormText? _firstRefused;

  TvSettingsFormRequest get request => widget.request;

  /// The settings pane insets its fields; a page with its own frame aligns them with its title.
  double get _inset => widget.frame == null ? 12 : 0;

  @override
  void didUpdateWidget(NgForm old) {
    super.didUpdateWidget(old);
    if (old.check == widget.check) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final node = _fields[_firstRefused?.controller];
      final field = node?.context;
      if (!mounted || field == null || !field.mounted) return;
      node!.requestFocus();
      unawaited(Scrollable.ensureVisible(field, alignment: .3, duration: NgTokens.of(context).focusMove));
    });
  }

  @override
  void dispose() {
    _none.dispose();
    _primary.dispose();
    for (final node in _fields.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _edit(BuildContext context, TvSettingsFormText f) async {
    final multi = f.lines;
    final initial = multi
        ? f.controller.text.split(RegExp(r'\s+')).where((v) => v.isNotEmpty).join(' ')
        : f.controller.text;
    final text = await showNgInputDialog(
      context,
      title: f.label,
      initial: initial,
      placeholder: f.placeholder,
      obscure: f.obscure,
      required: false,
      shortcuts: f.obscure ? const [] : ngMediaBrowserShortcuts,
    );
    if (text == null || !mounted) return;
    final value = multi ? text.split(RegExp(r'\s+')).where((v) => v.isNotEmpty).join('\n') : text.trim();
    f.controller.text = value;
    f.onChanged?.call(value);
  }

  /// Ticks are kept here while the panel is open: Keith's set only reaches the panel with the next build.
  Future<void> _tick(BuildContext context, TvSettingsFormMulti f) async {
    final selected = {...f.selected};
    late final ValueNotifier<TvChecklist> state;
    TvChecklist list() => TvChecklist(
      title: f.label,
      closeLabel: t.ng.done,
      items: [
        for (final (value, label) in f.options)
          TvChecklistItem(
            label: label,
            checked: selected.contains(value),
            onChanged: (on) {
              on ? selected.add(value) : selected.remove(value);
              f.onToggle?.call(value, on);
              state.value = list();
            },
          ),
      ],
    );
    state = ValueNotifier(list());
    await ngChecklist(context, state);
    // The panel still draws its last frames while it slides out.
    WidgetsBinding.instance.addPostFrameCallback((_) => state.dispose());
  }

  Widget _input(BuildContext context, TvSettingsFormText f) => Padding(
    padding: EdgeInsets.fromLTRB(_inset, 6, _inset, 4),
    child: NgTextField(
      controller: f.controller,
      focusNode: _fields.putIfAbsent(f.controller, () => FocusNode(debugLabel: 'form: ${f.label}')),
      // The settings pane keeps focus where it was; a page of its own starts at its first field.
      autofocus: widget.frame != null && identical(f, request.fields.firstOrNull),
      placeholder: f.placeholder ?? '',
      obscure: f.obscure,
      enabled: !request.busy,
      error: f.error,
      helper: widget.frame == null ? f.helper : null,
      onOpenKeyboard: () => unawaited(_edit(context, f)),
    ),
  );

  Widget _text(BuildContext context, TvSettingsFormText f) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (widget.frame == null)
        NgSettingsLabel(f.label)
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 10, 0, 0),
          child: Text(f.label, style: NgKit.text(13, 17, NgTokens.of(context).textSecondary, weight: FontWeight.w600)),
        ),
      _input(context, f),
      // A page of its own has room for the whole help text; the pane keeps it on one line.
      if (widget.frame != null && f.helper != null && f.error == null) _note(context, f.helper!),
    ],
  );

  Widget _note(BuildContext context, String text) => Padding(
    padding: widget.frame == null ? const EdgeInsets.fromLTRB(12, 8, 12, 2) : const EdgeInsets.fromLTRB(2, 2, 2, 4),
    child: Text(
      text,
      style: widget.frame == null
          ? NgKit.text(12, 16, NgTokens.of(context).textTertiary, weight: FontWeight.w500)
          : NgKit.text(13, 18, NgTokens.of(context).textSecondary, weight: FontWeight.w500),
    ),
  );

  Widget _gap(Widget row) =>
      widget.frame == null ? row : Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: row);

  /// The widgets of the [last] field send Down to the first pill.
  List<Widget> _field(BuildContext context, TvSettingsFormField f, {bool last = false}) {
    if (last && f is! TvSettingsFormMore) {
      return [
        NgDownTo(
          target: _primary,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _field(context, f)),
        ),
      ];
    }
    switch (f) {
      case TvSettingsFormText():
        // In the settings pane the label and the field are rows of their own.
        return widget.frame == null ? [NgSettingsLabel(f.label), _input(context, f)] : [_text(context, f)];
      case TvSettingsFormPair():
        return [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _text(context, f.first)),
              SizedBox(width: widget.frame == null ? 0 : 14),
              Expanded(child: _text(context, f.second)),
            ],
          ),
        ];
      case TvSettingsFormChoice():
        return [
          _gap(
            NgRow(
              label: f.label,
              caption: f.caption,
              end: NgRowEnd.value(
                [
                      for (final (value, label) in f.options)
                        if (value == f.value) label,
                    ].firstOrNull ??
                    '',
              ),
              enabled: f.onChanged != null,
              onPressed: f.onChanged == null
                  ? null
                  : () => unawaited(() async {
                      final picked = await showNgChoiceDialog<String>(
                        context,
                        title: f.label,
                        options: [for (final (value, label) in f.options) (value, label)],
                        current: f.value,
                      );
                      if (picked != null) f.onChanged!(picked);
                    }()),
            ),
          ),
        ];
      case TvSettingsFormMulti():
        return [
          _gap(
            NgRow(
              label: f.label,
              end: NgRowEnd.value(
                [
                  for (final (value, label) in f.options)
                    if (f.selected.contains(value)) label,
                ].join(', '),
              ),
              enabled: f.onToggle != null,
              onPressed: () => unawaited(_tick(context, f)),
            ),
          ),
        ];
      case TvSettingsFormMore():
        final open = _more || _refusedIn(f.fields) != null;
        return [
          NgDownTo(
            target: last && !open ? _primary : _none,
            child: _gap(
              NgRow(
                label: t.ng.s3.set.subtitleStyle.moreOptions,
                caption: open ? null : _summary(f.fields),
                end: open ? null : NgRowEnd.chevron(),
                onPressed: () => setState(() => _more = !open),
              ),
            ),
          ),
          if (open)
            for (final (i, field) in f.fields.indexed)
              ..._field(context, field, last: last && i == f.fields.length - 1),
        ];
      case TvSettingsFormSwitch():
        return [
          _gap(
            NgSwitchRow(
              label: f.label,
              caption: f.caption,
              value: f.value,
              enabled: f.onChanged != null,
              onChanged: (v) => f.onChanged?.call(v),
            ),
          ),
        ];
      case TvSettingsFormButton():
        return [
          _gap(
            NgPageRow(
              label: f.label,
              caption: f.caption,
              chevron: true,
              enabled: f.onPressed != null,
              onPressed: f.onPressed,
            ),
          ),
        ];
      case TvSettingsFormNote():
        return [_note(context, f.text)];
      case TvSettingsFormHeading():
        return [NgSettingsLabel(f.text)];
    }
  }

  static TvSettingsFormText? _refusedIn(List<TvSettingsFormField> fields) {
    for (final f in fields) {
      final found = switch (f) {
        TvSettingsFormText() => f.error == null ? null : f,
        TvSettingsFormPair() => _refusedIn([f.first, f.second]),
        TvSettingsFormMore() => _refusedIn(f.fields),
        _ => null,
      };
      if (found != null) return found;
    }
    return null;
  }

  /// What is folded away, as the row's second line.
  static String _summary(List<TvSettingsFormField> fields) => [
    for (final f in fields)
      ...switch (f) {
        TvSettingsFormText() => [f.label],
        TvSettingsFormPair() => [f.first.label, f.second.label],
        TvSettingsFormSwitch() => [f.label],
        TvSettingsFormChoice() => [f.label],
        TvSettingsFormHeading() => [f.text],
        _ => const <String>[],
      },
  ].take(4).join(', ');

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final message = request.message;
    _firstRefused = _refusedIn(request.fields);
    final line = message == null
        ? null
        : Padding(
            padding: EdgeInsets.fromLTRB(_inset, 6, _inset, 4),
            child: Text(
              message,
              style: NgKit.text(
                14,
                20,
                request.messageIsError ? NgKit.error : tokens.textSecondary,
                weight: FontWeight.w600,
              ),
            ),
          );
    final fields = [
      for (var i = 0; i < request.fields.length; i++)
        ..._field(context, request.fields[i], last: i == request.fields.length - 1),
    ];
    final pills = Padding(
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 6),
      child: NgPillRow(
        inset: _inset,
        children: [
          NgPill(
            focusNode: _primary,
            label: request.primaryLabel,
            icon: 'check',
            busy: request.busy,
            enabled: request.onPrimary != null,
            onPressed: request.onPrimary,
          ),
          NgPill(label: t.ng.s3.kit.cancel, onPressed: () => Navigator.of(context).maybePop()),
        ],
      ),
    );
    final frame = widget.frame;
    if (frame != null) return frame(context, fields, line, pills);
    return NgSettingsPage(title: request.title, children: [?line, ...fields, pills]);
  }
}
