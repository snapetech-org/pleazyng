package com.edde746.os_media_controls

import java.io.ByteArrayInputStream
import java.io.InputStream
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.Test

class ArtworkDecodePolicyTest {
    @Test fun `panoramas and portraits sample by their longest edge`() {
        assertEquals(16, ArtworkDecodePolicy.sampleSize(10000, 500))
        assertEquals(16, ArtworkDecodePolicy.sampleSize(500, 10000))
        assertEquals(512 to 26, ArtworkDecodePolicy.outputSize(10000, 500))
        assertEquals(26 to 512, ArtworkDecodePolicy.outputSize(500, 10000))
        assertEquals(128 to 64, ArtworkDecodePolicy.outputSize(128, 64))
        assertNull(ArtworkDecodePolicy.sampleSize(-1, 100))
        assertNull(ArtworkDecodePolicy.sampleSize(100, 0))
    }

    @Test fun `unknown or lying content lengths cannot bypass encoded byte bound`() {
        val limit = ArtworkDecodePolicy.MAX_ENCODED_BYTES
        var reads = 0
        val endless = object : InputStream() {
            override fun read(): Int = 0
            override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
                reads += length
                return length
            }
        }
        assertNull(ArtworkDecodePolicy.readBounded(endless, 1))
        assertTrue(reads <= limit + 16384)
        reads = 0
        assertNull(ArtworkDecodePolicy.readBounded(endless, limit.toLong() + 1))
        assertEquals(0, reads)
    }

    @Test fun `cancelled input never reads and ordinary input is unchanged`() {
        val data = byteArrayOf(1, 2, 3)
        assertNull(ArtworkDecodePolicy.readBounded(ByteArrayInputStream(data), current = { false }))
        assertArrayEquals(data, ArtworkDecodePolicy.readBounded(ByteArrayInputStream(data)))
    }
}
