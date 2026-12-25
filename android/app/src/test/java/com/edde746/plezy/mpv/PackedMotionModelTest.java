package com.edde746.plezy.mpv;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertThrows;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.zip.CRC32;
import org.junit.Test;
import org.tukaani.xz.LZMA2Options;
import org.tukaani.xz.XZOutputStream;

public class PackedMotionModelTest {
  private static byte[] pack(byte[] bytes, int dictionary) throws IOException {
    ByteArrayOutputStream output = new ByteArrayOutputStream();
    LZMA2Options options = new LZMA2Options(1);
    options.setDictSize(dictionary);
    try (XZOutputStream compressed = new XZOutputStream(output, options)) {
      compressed.write(bytes);
    }
    return output.toByteArray();
  }

  private static byte[] withLzma2DictionaryProperty(byte[] packed, int property) {
    int blockStart = 12;
    int headerSize = ((packed[blockStart] & 0xff) + 1) * 4;
    if (headerSize < 8 || packed[blockStart + 2] != 0x21 || packed[blockStart + 3] != 1) {
      throw new IllegalArgumentException("Expected a single LZMA2 XZ filter");
    }
    packed[blockStart + 4] = (byte) property;
    CRC32 crc = new CRC32();
    crc.update(packed, blockStart, headerSize - 4);
    long checksum = crc.getValue();
    for (int index = 0; index < 4; index++) {
      packed[blockStart + headerSize - 4 + index] = (byte) (checksum >>> (index * 8));
    }
    return packed;
  }

  private static String sha256(byte[] bytes) throws Exception {
    StringBuilder result = new StringBuilder();
    for (byte value : MessageDigest.getInstance("SHA-256").digest(bytes)) {
      result.append(String.format("%02x", value & 0xff));
    }
    return result.toString();
  }

  private static byte[] decode(byte[] packed, byte[] raw, int offset, byte[] model) throws Exception {
    ByteArrayOutputStream output = new ByteArrayOutputStream();
    PackedMotionModel.extract(new ByteArrayInputStream(packed), output,
        packed.length, sha256(packed), raw.length, offset, model.length, sha256(model));
    return output.toByteArray();
  }

  @Test
  public void streamsOnlySelectedSliceAcrossBufferBoundaries() throws Exception {
    byte[] raw = new byte[220_000];
    for (int index = 0; index < raw.length; index++) raw[index] = (byte) (index * 31);
    byte[] model = Arrays.copyOfRange(raw, 65_530, 145_000);
    // A 64 KiB dictionary is enough to cross the decoder's 64 KiB streaming
    // buffer repeatedly without making XZ's encoder reserve a 16 MiB window.
    byte[] packed = pack(raw, 64 * 1024);
    assertArrayEquals(model, decode(packed, raw, 65_530, model));
    assertArrayEquals(Arrays.copyOfRange(raw, 0, 3),
        decode(packed, raw, 0, Arrays.copyOfRange(raw, 0, 3)));
    assertArrayEquals(Arrays.copyOfRange(raw, raw.length - 3, raw.length),
        decode(packed, raw, raw.length - 3, Arrays.copyOfRange(raw, raw.length - 3, raw.length)));
  }

  @Test
  public void rejectsCorruptFooterAfterWritingSlice() throws Exception {
    byte[] raw = new byte[100_000];
    byte[] packed = pack(raw, 64 * 1024);
    packed[packed.length - 4] ^= 1;
    assertThrows(IOException.class, () -> decode(packed, raw, 0, Arrays.copyOf(raw, 100)));
  }

  @Test
  public void rejectsTruncationAndAdditionalCompressedData() throws Exception {
    byte[] raw = new byte[100_000];
    byte[] packed = pack(raw, 64 * 1024);
    assertThrows(IOException.class,
        () -> decode(Arrays.copyOf(packed, packed.length - 5), raw, 0, raw));
    byte[] trailing = Arrays.copyOf(packed, packed.length + 4);
    ByteArrayOutputStream output = new ByteArrayOutputStream();
    assertThrows(IOException.class, () -> PackedMotionModel.extract(
        new ByteArrayInputStream(trailing), output, packed.length, sha256(packed),
        raw.length, 0, raw.length, sha256(raw)));
    // A checksum must still fail if the attacker adjusts only the byte count.
    assertThrows(IOException.class, () -> PackedMotionModel.extract(
        new ByteArrayInputStream(trailing), output, trailing.length, sha256(packed),
        raw.length, 0, raw.length, sha256(raw)));
  }

  @Test
  public void rejectsWrongModelHashAndUnpackedSize() throws Exception {
    byte[] raw = new byte[100_000];
    byte[] packed = pack(raw, 64 * 1024);
    byte[] different = raw.clone();
    different[0] = 1;
    assertThrows(IOException.class, () -> decode(packed, raw, 0, different));
    assertThrows(IOException.class, () -> decode(packed, Arrays.copyOf(raw, raw.length - 1), 0, new byte[20]));
    assertThrows(IOException.class, () -> decode(packed, Arrays.copyOf(raw, raw.length + 1), 0, new byte[20]));
  }

  @Test
  public void rejectsDictionaryExceedingMemoryBudget() throws Exception {
    byte[] raw = new byte[100];
    // Keep test generation small and patch the valid XZ block header to declare
    // a 32 MiB dictionary. The decoder must reject it before allocating one.
    byte[] packed = withLzma2DictionaryProperty(pack(raw, 64 * 1024), 26);
    assertThrows(IOException.class, () -> decode(packed, raw, 0, raw));
  }

  @Test
  public void rejectsInvalidBoundsBeforeReadingAnyInput() throws Exception {
    ByteArrayInputStream source = new ByteArrayInputStream(new byte[10]);
    ByteArrayOutputStream output = new ByteArrayOutputStream();
    String digest = sha256(new byte[1]);
    for (long offset : new long[] {-1, 100, Long.MAX_VALUE}) {
      assertThrows(IOException.class, () -> PackedMotionModel.extract(
          source, output, 10, digest, 100, offset, 10, digest));
    }
    assertThrows(IOException.class, () -> PackedMotionModel.extract(
        source, output, 129L * 1024 * 1024, digest, 100, 0, 10, digest));
    assertEquals(10, source.available());
    assertEquals(0, output.size());
  }
}
