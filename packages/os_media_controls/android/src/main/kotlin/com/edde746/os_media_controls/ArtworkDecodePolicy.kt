package com.edde746.os_media_controls

import java.io.ByteArrayOutputStream
import java.io.InputStream
import kotlin.math.max
import kotlin.math.roundToInt

/** Bounds encoded input and decoded notification pixels before allocation. */
internal object ArtworkDecodePolicy {
    const val MAX_ENCODED_BYTES = 8 * 1024 * 1024
    const val MAX_DIMENSION = 512

    fun sampleSize(width: Int, height: Int): Int? {
        if (width <= 0 || height <= 0) return null
        var sample = 1
        val longest = max(width, height)
        // Sample by the LONGEST edge; the shorter edge can be a single pixel.
        // A final aspect-preserving scale covers non-power-of-two dimensions.
        while (longest.toLong() / (sample.toLong() * 2) >= MAX_DIMENSION) sample *= 2
        return sample
    }

    fun outputSize(width: Int, height: Int): Pair<Int, Int> {
        val ratio = minOf(1.0, MAX_DIMENSION.toDouble() / max(width, height).coerceAtLeast(1))
        return max(1, (width * ratio).roundToInt()) to max(1, (height * ratio).roundToInt())
    }

    fun readBounded(input: InputStream, expectedLength: Long = -1, current: () -> Boolean = { true }): ByteArray? {
        if (expectedLength > MAX_ENCODED_BYTES) return null
        val output = ByteArrayOutputStream()
        val chunk = ByteArray(16 * 1024)
        while (current()) {
            val count = input.read(chunk)
            if (count < 0) return output.toByteArray()
            if (count > MAX_ENCODED_BYTES - output.size()) return null
            output.write(chunk, 0, count)
        }
        return null
    }
}
