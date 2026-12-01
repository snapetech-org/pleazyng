package com.edde746.plezy

import android.graphics.Bitmap
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions
import com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions
import com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class PublicationOcrPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
  private val busy = AtomicBoolean()
  private var channel: MethodChannel? = null
  private var worker = Executors.newSingleThreadExecutor()

  override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    if (worker.isShutdown) worker = Executors.newSingleThreadExecutor()
    channel = MethodChannel(binding.binaryMessenger, "com.pleazyng/publication_ocr")
    channel?.setMethodCallHandler(this)
  }

  override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
    channel?.setMethodCallHandler(null)
    channel = null
    worker.shutdown()
  }

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    if (call.method != "recognize") {
      result.notImplemented()
      return
    }
    val width = call.argument<Int>("width")
    val height = call.argument<Int>("height")
    val pixels = call.argument<ByteArray>("pixels")
    if (width == null || height == null || pixels == null ||
        width !in 1..2500 || height !in 1..2500 || width * height > 5_000_000 ||
        pixels.size != width * height * 4 || !busy.compareAndSet(false, true)) {
      result.success(null)
      return
    }
    val locale = call.argument<String>("language")?.take(40).orEmpty()
    worker.execute {
      var bitmap: Bitmap? = null
      var recognizer: TextRecognizer? = null
      try {
        val image = Bitmap.createBitmap(toPublicationArgb(pixels), width, height, Bitmap.Config.ARGB_8888)
        bitmap = image
        val client = createRecognizer(locale)
        recognizer = client
        client.process(InputImage.fromBitmap(image, 0)).addOnCompleteListener { task ->
          try {
            result.success(if (task.isSuccessful) task.result?.text?.take(250_000) else null)
          } finally {
            client.close()
            image.recycle()
            busy.set(false)
          }
        }
      } catch (_: Exception) {
        recognizer?.close()
        bitmap?.recycle()
        busy.set(false)
        result.success(null)
      }
    }
  }

  private fun createRecognizer(language: String): TextRecognizer = when (
    language.substringBefore('-').substringBefore('_').lowercase(Locale.ROOT).ifEmpty { Locale.getDefault().language }
  ) {
    "zh", "chi", "zho" -> TextRecognition.getClient(ChineseTextRecognizerOptions.Builder().build())
    "ja", "jpn" -> TextRecognition.getClient(JapaneseTextRecognizerOptions.Builder().build())
    "ko", "kor" -> TextRecognition.getClient(KoreanTextRecognizerOptions.Builder().build())
    "hi", "hin", "mr", "mar", "ne", "nep", "sa", "san" ->
      TextRecognition.getClient(DevanagariTextRecognizerOptions.Builder().build())
    else -> TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
  }
}

internal fun toPublicationArgb(bgra: ByteArray): IntArray {
  require(bgra.size % 4 == 0)
  return IntArray(bgra.size / 4) { index ->
    val offset = index * 4
    (0xff shl 24) or ((bgra[offset + 2].toInt() and 0xff) shl 16) or
      ((bgra[offset + 1].toInt() and 0xff) shl 8) or (bgra[offset].toInt() and 0xff)
  }
}
