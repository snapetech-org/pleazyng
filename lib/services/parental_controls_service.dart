import 'package:flutter/material.dart';

import '../i18n/strings.g.dart';
import '../models/parental_rating.dart';
import '../screens/profile/pin_entry_dialog.dart';
import '../services/settings_service.dart';
import '../utils/app_logger.dart';
import '../profiles/profile.dart';

class ParentalControlsService {
  ParentalControlsService._();

  static const unlockWindow = Duration(minutes: 15);

  static DateTime? _unlockedUntil;
  static int _unlockGeneration = 0;

  static SettingsService get _settings => SettingsService.instance;

  static bool get isEnabled => _settings.read(SettingsService.parentalControlsEnabled);

  static ParentalRatingLimit get ratingLimit => _settings.read(SettingsService.parentalControlsMaxRating);

  static bool get blockUnrated => _settings.read(SettingsService.parentalControlsBlockUnrated);

  static void lockNow() {
    _unlockGeneration++;
    _unlockedUntil = null;
  }

  @visibleForTesting
  static void unlockForTesting() => _unlockedUntil = DateTime.now().add(unlockWindow);

  static bool get isUnlocked {
    final until = _unlockedUntil;
    if (until == null) return false;
    if (DateTime.now().isBefore(until)) return true;
    _unlockedUntil = null;
    return false;
  }

  static bool isRestrictedRating(String? contentRating) =>
      !parentalRatingAllowed(rating: contentRating, limit: ratingLimit, blockUnrated: blockUnrated);

  static Future<bool> ensurePlaybackAllowed(BuildContext context, {String? contentRating}) async {
    if (!isEnabled || !isRestrictedRating(contentRating)) return true;
    return _ensureUnlocked(context);
  }

  static Future<bool> ensureChannelAllowed(BuildContext context, {required bool locked}) async {
    if (!isEnabled || !locked) return true;
    return _ensureUnlocked(context);
  }

  static Future<bool> _ensureUnlocked(BuildContext context) async {
    if (isUnlocked) return true;
    final generation = _unlockGeneration;
    final allowed = await requestPin(context);
    if (!allowed || generation != _unlockGeneration) return false;
    _unlockedUntil = DateTime.now().add(unlockWindow);
    return true;
  }

  static Future<bool> requestPin(BuildContext context) async {
    final hash = _settings.read(SettingsService.parentalControlsPinHash);
    if (hash == null || hash.isEmpty) {
      appLogger.e('Parental controls are enabled without a PIN; denying restricted access');
      return false;
    }
    String? error;
    while (true) {
      if (!context.mounted) return false;
      final pin = await showPinEntryDialog(context, t.parentalControls.pinEntryTitle, errorMessage: error);
      if (pin == null) return false;
      if (await verifyPin(pin, hash)) return true;
      error = t.parentalControls.incorrectPin;
    }
  }
}
