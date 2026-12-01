package com.edde746.plezy.exoplayer

import com.edde746.plezy.mpv.GpuVoPolicy

/** Requests the existing in-app mpv handoff when a native surface cannot
 * honor an explicit output preference or receives Profile 5 as ordinary video. */
internal object DvOutputPolicy {
  private const val PROFILE_IPT_PQ = 5

  data class HdrOutput(val supported: Boolean, val conversionMode: String, val sdkInt: Int)

  data class DisplayFormats(val dolbyVision: Boolean, val pq: Boolean, val hlg: Boolean) {
    fun supports(profile: Int?, isDolbyVisionFormat: Boolean, isPq: Boolean, isHlg: Boolean): Boolean {
      val dolbyVisionMatches = isDolbyVisionFormat && dolbyVision
      val hlgMatches = isHlg && hlg
      val pqMatches = (isPq || profile == PROFILE_IPT_PQ) && pq
      return dolbyVisionMatches || hlgMatches || pqMatches
    }
  }

  fun needsClientConversion(
    profile: Int?,
    isDolbyVisionFormat: Boolean,
    dolbyVisionAllowed: Boolean,
    isHdr: Boolean,
    hdrOutput: HdrOutput
  ): Boolean = (profile == PROFILE_IPT_PQ && !isDolbyVisionFormat) ||
    (!dolbyVisionAllowed && isDolbyVisionFormat) ||
    (
      (isHdr || profile == PROFILE_IPT_PQ) &&
        !hdrOutput.supported &&
        (
          hdrOutput.conversionMode == "player" ||
            (hdrOutput.conversionMode == "auto" && hdrOutput.sdkInt < GpuVoPolicy.PLATFORM_HDR_TO_SDR_MIN_SDK)
          )
      )
}
