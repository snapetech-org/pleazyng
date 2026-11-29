package com.edde746.plezy.exoplayer

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DvOutputPolicyTest {
  @Test
  fun `disabled DV hands every native DV profile to the converting player`() {
    for (profile in listOf(null, 5, 7, 8)) {
      assertTrue(DvOutputPolicy.needsClientConversion(profile, true, false, true, true, "auto", 28))
      assertFalse(DvOutputPolicy.needsClientConversion(profile, true, true, true, true, "auto", 28))
    }
  }

  @Test
  fun `P5 mislabeled HEVC still needs reshaping but compatible base layers stay native`() {
    assertTrue(DvOutputPolicy.needsClientConversion(5, false, false, true, true, "auto", 28))
    for (profile in listOf(null, 7, 8)) {
      assertFalse(DvOutputPolicy.needsClientConversion(profile, false, false, true, true, "auto", 28))
    }
  }

  @Test
  fun `explicit player tone mapping on SDR displays hands off HDR only`() {
    assertTrue(DvOutputPolicy.needsClientConversion(8, false, true, true, false, "player", 28))
    assertTrue(DvOutputPolicy.needsClientConversion(null, false, true, true, false, "player", 28))
    assertFalse(DvOutputPolicy.needsClientConversion(null, false, true, false, false, "player", 28))
    assertFalse(DvOutputPolicy.needsClientConversion(8, false, true, true, true, "player", 28))
    for (mode in listOf("auto", "device")) {
      assertFalse(DvOutputPolicy.needsClientConversion(8, false, true, true, false, mode, 28))
    }
  }

  @Test
  fun `automatic conversion uses the player on older SDR Android devices`() {
    assertTrue(DvOutputPolicy.needsClientConversion(8, false, true, true, false, "auto", 27))
    assertTrue(DvOutputPolicy.needsClientConversion(5, true, true, false, false, "auto", 27))
    assertFalse(DvOutputPolicy.needsClientConversion(8, false, true, true, true, "auto", 27))
    assertFalse(DvOutputPolicy.needsClientConversion(8, false, true, true, false, "device", 27))
  }
}
