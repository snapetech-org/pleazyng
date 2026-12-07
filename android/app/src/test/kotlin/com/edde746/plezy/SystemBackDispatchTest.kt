package com.edde746.plezy

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SystemBackDispatchTest {
  @Test
  fun legacyBackKeysStayDeliverableBeforeAndroid16() {
    // Android TV 14 (API 34) reported a dead remote Back button in #331.
    for (sdk in 33..35) assertFalse(systemDispatchesBackToCallback(sdk, targetSdk = 36))
  }

  @Test
  fun android16CallbackOwnsBackForApi36Targets() {
    assertTrue(systemDispatchesBackToCallback(36, targetSdk = 36))
    assertTrue(systemDispatchesBackToCallback(37, targetSdk = 37))
  }

  @Test
  fun olderTargetsKeepLegacyBackOnAndroid16() {
    assertFalse(systemDispatchesBackToCallback(36, targetSdk = 35))
  }
}
