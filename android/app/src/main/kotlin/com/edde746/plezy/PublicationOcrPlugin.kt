package com.edde746.plezy

import android.graphics.Bitmap
import android.graphics.Color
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

private const val MAX_DIMENSION = 2500
private const val MAX_PIXELS = 5_000_000
private const val MAX_LANGUAGE_TAG = 40
private const val MAX_RESULT_LENGTH = 250_000
private const val BYTES_PER_PIXEL = 4
private const val CHANNEL_BLUE = 0
private const val CHANNEL_GREEN = 1
private const val CHANNEL_RED = 2

class PublicationOcrPlugin :
  FlutterPlugin,
  MethodChannel.MethodCallHandler {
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
    val locale = call.argument<String>("language")?.take(MAX_LANGUAGE_TAG).orEmpty()
    if (width == null || height == null || pixels == null) {
      result.success(null)
    } else {
      recognize(width, height, pixels, locale, result)
    }
  }

  private fun recognize(
    width: Int,
    height: Int,
    pixels: ByteArray,
    locale: String,
    result: MethodChannel.Result
  ) {
    if (!isValidImage(width, height, pixels.size) || !busy.compareAndSet(false, true)) {
      result.success(null)
      return
    }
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
            result.success(if (task.isSuccessful) task.result?.text?.take(MAX_RESULT_LENGTH) else null)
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

private fun isValidImage(width: Int, height: Int, bytes: Int): Boolean {
  if (width !in 1..MAX_DIMENSION || height !in 1..MAX_DIMENSION) return false
  val pixels = width * height
  return pixels <= MAX_PIXELS && bytes == pixels * BYTES_PER_PIXEL
}

internal fun toPublicationArgb(bgra: ByteArray): IntArray {
  require(bgra.size % BYTES_PER_PIXEL == 0)
  return IntArray(bgra.size / BYTES_PER_PIXEL) { index ->
    val offset = index * BYTES_PER_PIXEL
    Color.rgb(
      bgra[offset + CHANNEL_RED].toUByte().toInt(),
      bgra[offset + CHANNEL_GREEN].toUByte().toInt(),
      bgra[offset + CHANNEL_BLUE].toUByte().toInt()
    )
  }
}
