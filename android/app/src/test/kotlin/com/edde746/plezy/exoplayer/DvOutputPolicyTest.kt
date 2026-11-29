package com.edde746.plezy.exoplayer

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import com.edde746.plezy.exoplayer.DvOutputPolicy.HdrOutput

class DvOutputPolicyTest {
  @Test
  fun `disabled DV hands every native DV profile to the converting player`() {
    for (profile in listOf(null, 5, 7, 8)) {
      assertTrue(DvOutputPolicy.needsClientConversion(profile, true, false, true, HdrOutput(true, "auto", 28)))
      assertFalse(DvOutputPolicy.needsClientConversion(profile, true, true, true, HdrOutput(true, "auto", 28)))
    }
  }

  @Test
  fun `P5 mislabeled HEVC still needs reshaping but compatible base layers stay native`() {
    assertTrue(DvOutputPolicy.needsClientConversion(5, false, false, true, HdrOutput(true, "auto", 28)))
    for (profile in listOf(null, 7, 8)) {
      assertFalse(DvOutputPolicy.needsClientConversion(profile, false, false, true, HdrOutput(true, "auto", 28)))
    }
  }

  @Test
  fun `explicit player tone mapping on SDR displays hands off HDR only`() {
    val playerSdr = HdrOutput(false, "player", 28)
    assertTrue(DvOutputPolicy.needsClientConversion(8, false, true, true, playerSdr))
    assertTrue(DvOutputPolicy.needsClientConversion(null, false, true, true, playerSdr))
    assertFalse(DvOutputPolicy.needsClientConversion(null, false, true, false, playerSdr))
    assertFalse(DvOutputPolicy.needsClientConversion(8, false, true, true, HdrOutput(true, "player", 28)))
    for (mode in listOf("auto", "device")) {
      assertFalse(DvOutputPolicy.needsClientConversion(8, false, true, true, HdrOutput(false, mode, 28)))
    }
  }

  @Test
  fun `automatic conversion uses the player on older SDR Android devices`() {
    val olderSdr = HdrOutput(false, "auto", 27)
    assertTrue(DvOutputPolicy.needsClientConversion(8, false, true, true, olderSdr))
    assertTrue(DvOutputPolicy.needsClientConversion(5, true, true, false, olderSdr))
    assertFalse(DvOutputPolicy.needsClientConversion(8, false, true, true, HdrOutput(true, "auto", 27)))
    assertFalse(DvOutputPolicy.needsClientConversion(8, false, true, true, HdrOutput(false, "device", 27)))
  }
}
