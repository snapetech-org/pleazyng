package com.edde746.plezy

/**
 * Whether Android routes Back to a registered OnBackInvokedCallback instead of
 * delivering it as a KEYCODE_BACK key event.
 *
 * The manifest does not set `android:enableOnBackInvokedCallback`, so Android
 * 13 to 15 keep the legacy path: Back arrives as a key that must reach Flutter
 * (or Activity.onBackPressed) even though Flutter has registered its callback.
 * Callback dispatch is the default only on Android 16 (API 36) for apps that
 * target API 36 or later.
 */
internal fun systemDispatchesBackToCallback(sdkInt: Int, targetSdk: Int): Boolean = sdkInt >= 36 && targetSdk >= 36
