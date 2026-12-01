import Flutter
import UIKit
import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import universal_gamepad
import os_media_controls
import wakelock_plus

@objc class PlezyFlutterViewController: FlutterViewController {
  private lazy var tvRemoteChannel = FlutterBasicMessageChannel(
    name: "flutter/gamepadtouchevent",
    binaryMessenger: binaryMessenger,
    codec: FlutterJSONMessageCodec.sharedInstance()
  )

  override var canBecomeFirstResponder: Bool {
    true
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    becomeFirstResponder()
  }

  override func viewWillDisappear(_ animated: Bool) {
    resignFirstResponder()
    super.viewWillDisappear(animated)
  }

  override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    if handlePlayPausePress(presses) {
      return
    }

    super.pressesBegan(presses, with: event)
  }

  override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    if containsPlayPausePress(presses) {
      return
    }

    super.pressesEnded(presses, with: event)
  }

  override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    if containsPlayPausePress(presses) {
      return
    }

    super.pressesCancelled(presses, with: event)
  }

  override func remoteControlReceived(with event: UIEvent?) {
    guard let event = event else {
      super.remoteControlReceived(with: event)
      return
    }

    let subtype = event.subtype
    MpvLog.debug("PlezyTvRemote: remote control event subtype=\(remoteControlSubtypeName(subtype))")
    switch subtype {
    case .remoteControlPlay, .remoteControlPause, .remoteControlTogglePlayPause:
      sendPlayPauseEvent(source: "remote_control", detail: remoteControlSubtypeName(subtype))
    default:
      super.remoteControlReceived(with: event)
    }
  }

  private func handlePlayPausePress(_ presses: Set<UIPress>) -> Bool {
    guard containsPlayPausePress(presses) else { return false }

    sendPlayPauseEvent(source: "presses", detail: "playPause")
    return true
  }

  private func containsPlayPausePress(_ presses: Set<UIPress>) -> Bool {
    presses.contains { press in
      press.type == .playPause
    }
  }

  private func sendPlayPauseEvent(source: String, detail: String) {
    MpvLog.debug("PlezyTvRemote: intercepted play/pause source=\(source) detail=\(detail)")
    tvRemoteChannel.sendMessage(["type": "play_pause", "source": source, "detail": detail])
  }

  private func remoteControlSubtypeName(_ subtype: UIEvent.EventSubtype) -> String {
    switch subtype {
    case .remoteControlPlay:
      return "remoteControlPlay"
    case .remoteControlPause:
      return "remoteControlPause"
    case .remoteControlTogglePlayPause:
      return "remoteControlTogglePlayPause"
    case .remoteControlStop:
      return "remoteControlStop"
    case .remoteControlNextTrack:
      return "remoteControlNextTrack"
    case .remoteControlPreviousTrack:
      return "remoteControlPreviousTrack"
    case .remoteControlBeginSeekingForward:
      return "remoteControlBeginSeekingForward"
    case .remoteControlEndSeekingForward:
      return "remoteControlEndSeekingForward"
    case .remoteControlBeginSeekingBackward:
      return "remoteControlBeginSeekingBackward"
    case .remoteControlEndSeekingBackward:
      return "remoteControlEndSeekingBackward"
    default:
      return "unknown(\(subtype.rawValue))"
    }
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Configure the long-form profile before playback. The media controls
    // plugin claims the session when playback actually starts.
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(
        .playback, mode: .default, policy: .longFormAudio, options: [])
    } catch {
      MpvLog.debug("Failed to configure long-form audio session: \(error)")
      do {
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
      } catch {
        MpvLog.error("Failed to configure audio session: \(error)")
      }
    }

    application.beginReceivingRemoteControlEvents()

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // UIScene creates the storyboard's Flutter engine after application launch.
  // Register plugins against that engine instead of creating a second one.
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    #if !APPLE_STORE_RESTRICTED
      if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PlezySteamPlugin") {
        PlezySteamPlugin.register(with: registrar)
      }
    #endif

    let registry = engineBridge.pluginRegistry
    let registerPlugins: [(String, (FlutterPluginRegistrar) -> Void)] = [
      ("PublicationPdfPlugin", PublicationPdfPlugin.register(with:)),
      ("SharedPreferencesPlugin", SharedPreferencesPlugin.register(with:)),
      ("MpvPlayerPlugin", MpvPlayerPlugin.register(with:)),
      ("MpvWorkspacePlayerPlugin", { MpvPlayerPlugin.registerWorkspace(with: $0, slot: 1) }),
      ("MpvWorkspace2PlayerPlugin", { MpvPlayerPlugin.registerWorkspace(with: $0, slot: 2) }),
      ("MpvWorkspace3PlayerPlugin", { MpvPlayerPlugin.registerWorkspace(with: $0, slot: 3) }),
      ("MpvAudioPlayerPlugin", MpvAudioPlayerPlugin.register(with:)),
      ("PackageInfoPlusPlugin", PackageInfoPlusPlugin.register(with:)),
      ("PathProviderPlugin", PathProviderPlugin.register(with:)),
      ("GamepadPlugin", GamepadPlugin.register(with:)),
      ("DeviceInfoPlusPlugin", DeviceInfoPlusPlugin.register(with:)),
      ("ConnectivityPlusPlugin", ConnectivityPlusPlugin.register(with:)),
      ("OsMediaControlsPlugin", OsMediaControlsPlugin.register(with:)),
      ("WakelockPlusPlugin", WakelockPlusPlugin.register(with:)),
      ("SystemShelfPlugin", SystemShelfPlugin.register(with:)),
      ("CredentialKeyStorePlugin", CredentialKeyStorePlugin.register(with:)),
      ("DeepLinkPlugin", DeepLinkPlugin.register(with:)),
      ("AppIconPlugin", AppIconPlugin.register(with:)),
      ("VideoDecodeCapabilitiesPlugin", VideoDecodeCapabilitiesPlugin.register(with:)),
      ("ExternalPlayerPlugin", ExternalPlayerPlugin.register(with:)),
      ("InAppPurchasePlugin", InAppPurchasePlugin.register(with:)),
      ("SmbTvOSPlugin", SmbTvOSPlugin.register(with:))
    ]
    for (name, register) in registerPlugins {
      if let registrar = registry.registrar(forPlugin: name) {
        register(registrar)
      }
    }
  }
}

private enum PublicationPdfPlugin {
  private static let worker = DispatchQueue(label: "app.pleazyng.publication-pdf", qos: .userInitiated)

  static func register(with registrar: FlutterPluginRegistrar) {
    FlutterMethodChannel(name: "app.pleazyng/publication_pdf", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in
        let method = call.method
        guard method == "pageCount" || method == "renderPage" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard let args = call.arguments as? [String: Any],
          let path = args["path"] as? String, path.hasPrefix("/")
        else {
          result(FlutterError(code: "invalid_pdf", message: nil, details: nil))
          return
        }
        let index = args["page"] as? Int
        worker.async {
          let value: Any? = autoreleasepool {
            guard let pdf = CGPDFDocument(URL(fileURLWithPath: path) as CFURL),
              pdf.isUnlocked, (1...10000).contains(pdf.numberOfPages)
            else { return nil }
            if method == "pageCount" { return pdf.numberOfPages }
            guard let number = index, let page = pdf.page(at: number) else { return nil }
            return render(page)
          }
          DispatchQueue.main.async {
            result(value ?? FlutterError(code: "invalid_pdf", message: nil, details: nil))
          }
        }
      }
  }

  private static func render(_ page: CGPDFPage) -> FlutterStandardTypedData? {
    let box = page.getBoxRect(.cropBox)
    guard box.width.isFinite, box.height.isFinite, box.width > 0, box.height > 0 else { return nil }
    let quarterTurn = page.rotationAngle % 180 != 0
    let width = quarterTurn ? box.height : box.width
    let height = quarterTurn ? box.width : box.height
    let scale = min(1920 / width, 1440 / height)
    guard scale.isFinite else { return nil }
    let pixelWidth = max(1, Int((width * scale).rounded(.down)))
    let pixelHeight = max(1, Int((height * scale).rounded(.down)))
    guard
      let canvas = CGContext(
        data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
      )
    else { return nil }
    let bounds = CGRect(x: 0, y: 0, width: CGFloat(pixelWidth), height: CGFloat(pixelHeight))
    canvas.setFillColor(gray: 1, alpha: 1)
    canvas.fill(bounds)
    canvas.concatenate(page.getDrawingTransform(.cropBox, rect: bounds, rotate: 0, preserveAspectRatio: true))
    canvas.drawPDFPage(page)
    guard let image = canvas.makeImage(), let data = CFDataCreateMutable(nil, 0),
      let encoder = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(encoder, image, nil)
    guard CGImageDestinationFinalize(encoder) else { return nil }
    return FlutterStandardTypedData(bytes: data as Data)
  }
}
