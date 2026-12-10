import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../focus/focusable_text_field.dart';
import '../i18n/strings.g.dart';
import 'app_icon.dart';
import 'focusable_list_tile.dart';
import 'setting_tile.dart';
import 'settings_builder.dart';
import 'settings_section.dart';

/// A search result carries its query into the destination. The destination
/// owns the editable query, so clearing it restores the complete settings page.
class SettingsSearchRequest extends InheritedWidget {
  const SettingsSearchRequest({super.key, required this.query, required super.child});
  final String query;
  static String? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SettingsSearchRequest>()?.query;
  @override
  bool updateShouldNotify(SettingsSearchRequest oldWidget) => query != oldWidget.query;
}

class SettingsSearchScope extends InheritedWidget {
  const SettingsSearchScope({super.key, required this.query, required super.child});
  final String query;
  static String of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsSearchScope>()?.query ?? '';
  @override
  bool updateShouldNotify(SettingsSearchScope oldWidget) => query != oldWidget.query;
}

/// Explicit terms for async or custom controls whose text is not available
/// until their builder resolves. No capabilities are assumed by search.
class SettingsSearchTerms extends StatelessWidget {
  const SettingsSearchTerms({super.key, required this.terms, required this.child});
  final List<String> terms;
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

bool settingsSearchMatches(Iterable<String> terms, String query) {
  final words = query.trim().toLowerCase().split(RegExp(r'\s+')).where((word) => word.isNotEmpty);
  final text = terms.join(' ').toLowerCase();
  return words.every(text.contains);
}

/// Read labels from the same controls the page renders. This avoids a second
/// copy of platform gates or preference-writing code in filtered pages.
Iterable<String> settingsWidgetSearchTerms(BuildContext context, Widget widget) sync* {
  switch (widget) {
    case SettingsSearchTerms(:final terms, :final child):
      yield* terms;
      yield* settingsWidgetSearchTerms(context, child);
    case SettingsGroup(:final title, :final children):
      if (title != null) yield title;
      for (final child in children) {
        yield* settingsWidgetSearchTerms(context, child);
      }
    case SettingsAdvancedSection(:final children):
      yield t.settings.advanced;
      for (final child in children) {
        yield* settingsWidgetSearchTerms(context, child);
      }
    case SettingSwitchTile(:final title, :final subtitle, :final pref):
      yield* [title, subtitle, pref.key];
    case SettingNavigationTile(:final title, :final subtitle):
      yield* [title, subtitle];
    case SettingNumberTile(:final title, :final description, :final labelText, :final pref):
      yield* [title, description, labelText, pref.key];
    case SettingSelectionTile(:final title, :final description, :final options, :final pref):
      yield* [title, description, pref.key];
      for (final option in options) {
        yield option.title;
        if (option.subtitle case final subtitle?) yield subtitle;
      }
    case SettingChecklistTile(:final title, :final description, :final options):
      yield* [title, description];
      yield* options.map((option) => option.title);
    case SettingRegexTile(:final title, :final subtitle):
      yield* [title, subtitle];
    case SettingSegmentedTile(:final title, :final description):
      yield* [title, description];
    case SettingColorTile(:final title, :final description):
      yield* [title, description];
    case SegmentedSetting(:final title, :final description):
      yield* [title, description];
    case SettingsHelpHint(:final text):
      yield text;
    case FocusableListTile(:final title, :final subtitle):
      if (title != null) yield* settingsWidgetSearchTerms(context, title);
      if (subtitle != null) yield* settingsWidgetSearchTerms(context, subtitle);
    case FocusableSwitchListTile(:final title, :final subtitle):
      if (title != null) yield* settingsWidgetSearchTerms(context, title);
      if (subtitle != null) yield* settingsWidgetSearchTerms(context, subtitle);
    case FocusableCheckboxListTile(:final title, :final subtitle):
      if (title != null) yield* settingsWidgetSearchTerms(context, title);
      if (subtitle != null) yield* settingsWidgetSearchTerms(context, subtitle);
    case ListTile(:final title, :final subtitle):
      if (title != null) yield* settingsWidgetSearchTerms(context, title);
      if (subtitle != null) yield* settingsWidgetSearchTerms(context, subtitle);
    case Text(:final data, :final textSpan):
      yield data ?? textSpan?.toPlainText() ?? '';
    case SettingsBuilder(:final builder):
      yield* settingsWidgetSearchTerms(context, builder(context));
    case final SettingValueBuilder valueBuilder:
      yield* settingsWidgetSearchTerms(context, valueBuilder.buildCurrentValue(context));
    case final ValueListenableBuilder valueBuilder:
      // Flutter's generic builder getter cannot be widened to dynamic: its
      // callback still expects the original T. Dispatch with the original
      // value instead of inserting a runtime function-type cast.
      final dynamic typed = valueBuilder;
      yield* settingsWidgetSearchTerms(
        context,
        typed.builder(context, typed.valueListenable.value, typed.child) as Widget,
      );
    case ListenableBuilder(:final builder, :final child):
      yield* settingsWidgetSearchTerms(context, builder(context, child));
    case Builder(:final builder):
      yield* settingsWidgetSearchTerms(context, builder(context));
    case Padding(:final child) || SizedBox(:final child) || Container(:final child):
      if (child != null) yield* settingsWidgetSearchTerms(context, child);
    case Column(:final children) || Row(:final children) || Wrap(:final children):
      for (final child in children) {
        yield* settingsWidgetSearchTerms(context, child);
      }
    default:
      break;
  }
}

bool settingsWidgetMatches(BuildContext context, Widget widget, String query) =>
    settingsSearchMatches(settingsWidgetSearchTerms(context, widget), query);

class SettingsSearchField extends StatelessWidget {
  const SettingsSearchField({super.key, required this.controller, required this.onChanged, this.autofocus = false});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  @override
  Widget build(BuildContext context) => FocusableTextField(
    controller: controller,
    autofocus: autofocus,
    onChanged: onChanged,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      labelText: '${t.common.search} · ${t.settings.title}',
      prefixIcon: const AppIcon(Symbols.search_rounded),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: t.common.clear,
              icon: const AppIcon(Symbols.close_rounded),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            ),
    ),
  );
}

/// Technical controls stay available behind one explicit disclosure. Search
/// reveals matching groups automatically without changing any stored preference.
class SettingsAdvancedSection extends StatefulWidget {
  const SettingsAdvancedSection({super.key, required this.children});
  final List<Widget> children;
  @override
  State<SettingsAdvancedSection> createState() => _SettingsAdvancedSectionState();
}

class _SettingsAdvancedSectionState extends State<SettingsAdvancedSection> with AutomaticKeepAliveClientMixin {
  bool _expanded = false;
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final query = SettingsSearchScope.of(context);
    final children = query.isEmpty || settingsSearchMatches([t.settings.advanced], query)
        ? widget.children
        : widget.children.where((child) => settingsWidgetMatches(context, child, query)).toList();
    if (children.isEmpty) return const SizedBox.shrink();
    final expanded = _expanded || query.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: expanded,
          child: FocusableListTile(
            leading: const AppIcon(Symbols.tune_rounded),
            title: Text(t.settings.advanced),
            trailing: AppIcon(expanded ? Symbols.expand_less_rounded : Symbols.expand_more_rounded),
            onTap: query.isNotEmpty ? null : () => setState(() => _expanded = !_expanded),
          ),
        ),
        if (expanded) ...children,
      ],
    );
  }
}
