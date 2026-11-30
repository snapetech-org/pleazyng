package com.edde746.plezy.exoplayer

import com.edde746.plezy.mpv.GpuVoPolicy

/** Requests the existing in-app mpv handoff when a native surface cannot
 * honor an explicit output preference. Never strips Profile 5 metadata. */
internal object DvOutputPolicy {
  data class HdrOutput(val supported: Boolean, val conversionMode: String, val sdkInt: Int)

  fun needsClientConversion(
    profile: Int?,
    isDolbyVisionFormat: Boolean,
    dolbyVisionAllowed: Boolean,
    isHdr: Boolean,
    hdrOutput: HdrOutput
  ): Boolean = (!dolbyVisionAllowed && (isDolbyVisionFormat || profile == 5)) ||
    (
      (isHdr || profile == 5) &&
        !hdrOutput.supported &&
        (
          hdrOutput.conversionMode == "player" ||
            (hdrOutput.conversionMode == "auto" && hdrOutput.sdkInt < GpuVoPolicy.PLATFORM_HDR_TO_SDR_MIN_SDK)
          )
      )
}
