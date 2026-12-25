package com.edde746.plezy.games

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class NativeInputPathTest {
  @Test
  fun pathLimitMatchesNativeUtf8ByteBoundary() {
    val maximum = listOf("😀".repeat(63), "😀".repeat(63), "😀".repeat(63), "😀".repeat(63), "😀".repeat(3))
      .joinToString("/")
    val overLimit = "$maximum😀"

    assertTrue(maximum.length < 1024) // UTF-16 code units alone miss this boundary.
    assertTrue(maximum.toByteArray(Charsets.UTF_8).size == 1024)
    assertTrue(nativeInputPathFits(maximum)) // /system/ plus this path is 1032 bytes.
    assertFalse(nativeInputPathFits(overLimit))
  }
}
