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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PlezySteamPlugin") {
      PlezySteamPlugin.register(with: registrar)
    }

    let pluginRegistry = engineBridge.pluginRegistry

    if let r = pluginRegistry.registrar(forPlugin: "PublicationPdfPlugin") {
      PublicationPdfPlugin.register(with: r)
    }

    if let r = pluginRegistry.registrar(forPlugin: "SharedPreferencesPlugin") {
      SharedPreferencesPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "MpvPlayerPlugin") {
      MpvPlayerPlugin.register(with: r)
    }
    for (slot, pluginName) in [
      (1, "MpvWorkspacePlayerPlugin"), (2, "MpvWorkspace2PlayerPlugin"),
      (3, "MpvWorkspace3PlayerPlugin"),
    ] {
      if let r = pluginRegistry.registrar(forPlugin: pluginName) {
        MpvPlayerPlugin.registerWorkspace(with: r, slot: slot)
      }
    }
    if let r = pluginRegistry.registrar(forPlugin: "MpvAudioPlayerPlugin") {
      MpvAudioPlayerPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "PackageInfoPlusPlugin") {
      PackageInfoPlusPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "PathProviderPlugin") {
      PathProviderPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "GamepadPlugin") {
      GamepadPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "DeviceInfoPlusPlugin") {
      DeviceInfoPlusPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "ConnectivityPlusPlugin") {
      ConnectivityPlusPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "OsMediaControlsPlugin") {
      OsMediaControlsPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "WakelockPlusPlugin") {
      WakelockPlusPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "SystemShelfPlugin") {
      SystemShelfPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "CredentialKeyStorePlugin") {
      CredentialKeyStorePlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "DeepLinkPlugin") {
      DeepLinkPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "AppIconPlugin") {
      AppIconPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "VideoDecodeCapabilitiesPlugin") {
      VideoDecodeCapabilitiesPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "ExternalPlayerPlugin") {
      ExternalPlayerPlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "InAppPurchasePlugin") {
      InAppPurchasePlugin.register(with: r)
    }
    if let r = pluginRegistry.registrar(forPlugin: "SmbTvOSPlugin") {
      SmbTvOSPlugin.register(with: r)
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
              let path = args["path"] as? String, path.hasPrefix("/") else {
          result(FlutterError(code: "invalid_pdf", message: nil, details: nil))
          return
        }
        let index = args["page"] as? Int
        worker.async {
          let value: Any? = autoreleasepool {
            guard let pdf = CGPDFDocument(URL(fileURLWithPath: path) as CFURL),
                  pdf.isUnlocked, (1...10000).contains(pdf.numberOfPages) else { return nil }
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
    let w = max(1, Int((width * scale).rounded(.down)))
    let h = max(1, Int((height * scale).rounded(.down)))
    guard let canvas = CGContext(
      data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else { return nil }
    let bounds = CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h))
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
