import '../../../services/settings_service.dart';

/// What "When I press Play" does on a title with several copies (set-04). 3D is never chosen by itself.
enum NgPlayChoice { bestAvailable, lastChoice }

/// The clock on Home and in the library: follow the system, or force 12 or 24 hours.
enum NgClockFormat { system, h12, h24 }

/// PleazyNG's own settings (the NG prefs layer): board rows with no Keith pref. They are [Pref]s stored in the same
/// settings store as [NgLibraryPrefs]'s, so the settings rows bind to them like any other pref. The getters fall back
/// to the default before the store is ready (tests, early start).
///
/// Honoured today: [titleLogos] (Home spotlight), [qualityBadges] (poster badges), [reduceTransparency] and
/// [strongFocus] (NgTokens), [clock] (Home clock). [playChoice] is stored for the detail page's Play tile (hook
/// needed on the detail page; see MERGE-REQUEST-B).
abstract final class NgPrefs {
  static const titleLogosPref = BoolPref('ng_title_logos', defaultValue: true);
  static const qualityBadgesPref = BoolPref('ng_quality_badges', defaultValue: true);
  static const reduceTransparencyPref = BoolPref('ng_reduce_transparency', defaultValue: false);
  static const strongFocusPref = BoolPref('ng_strong_focus', defaultValue: false);
  static const clockPref = EnumPref<NgClockFormat>(
    'ng_clock_format',
    values: NgClockFormat.values,
    defaultValue: NgClockFormat.system,
  );
  static const playChoicePref = EnumPref<NgPlayChoice>(
    'ng_play_choice',
    values: NgPlayChoice.values,
    defaultValue: NgPlayChoice.bestAvailable,
  );

  /// The rail's More row is open (the file and book shelves, Podcasts, Saved picks, Games, Connectors).
  static const railMoreExpandedPref = BoolPref('ng_rail_more_expanded', defaultValue: false);

  static T _read<T>(Pref<T> pref, T fallback) => SettingsService.instanceOrNull?.read(pref) ?? fallback;

  static bool get titleLogos => _read(titleLogosPref, true);
  static bool get qualityBadges => _read(qualityBadgesPref, true);
  static bool get reduceTransparency => _read(reduceTransparencyPref, false);
  static bool get strongFocus => _read(strongFocusPref, false);
  static NgClockFormat get clock => _read(clockPref, NgClockFormat.system);
  static bool get railMoreExpanded => _read(railMoreExpandedPref, false);
  static NgPlayChoice get playChoice => _read(playChoicePref, NgPlayChoice.bestAvailable);
}
