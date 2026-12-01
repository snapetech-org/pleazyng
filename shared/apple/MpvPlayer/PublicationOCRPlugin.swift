import CoreGraphics
import Foundation
import Vision

#if os(macOS)
  import FlutterMacOS
#else
  import Flutter
#endif

enum PublicationOCRPlugin {
  private static let worker = DispatchQueue(label: "org.pleazyng.publication-ocr", qos: .userInitiated)
  private static var busy = false

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "com.pleazyng/publication_ocr", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "recognize" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard !busy, let arguments = call.arguments as? [String: Any],
        let width = arguments["width"] as? Int, let height = arguments["height"] as? Int,
        (1...2500).contains(width), (1...2500).contains(height), width * height <= 5_000_000,
        let pixels = arguments["pixels"] as? FlutterStandardTypedData, pixels.data.count == width * height * 4
      else {
        result(nil)
        return
      }
      busy = true
      worker.async {
        let text = recognize(pixels.data, width: width, height: height)
        DispatchQueue.main.async {
          busy = false
          result(text)
        }
      }
    }
  }

  private static func recognize(_ pixels: Data, width: Int, height: Int) -> String? {
    let bitmap = CGBitmapInfo.byteOrder32Little.union(
      CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue))
    guard let provider = CGDataProvider(data: pixels as CFData),
      let image = CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap,
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    else { return nil }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    if #available(iOS 16, macOS 13, *) {
      request.automaticallyDetectsLanguage = true
    }
    do {
      try VNImageRequestHandler(cgImage: image).perform([request])
      let lines = (request.results ?? []).prefix(1000).compactMap {
        $0.topCandidates(1).first?.string
      }
      return String(lines.joined(separator: "\n").prefix(250_000))
    } catch {
      return nil
    }
  }
}
