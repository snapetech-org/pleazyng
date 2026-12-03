import plezy_preparation
import Flutter
import UIKit
import AVFoundation
import MediaPlayer
import MusicKit
import CoreImage
import CarPlay
import Intents
#if canImport(GoogleCast)
  import GoogleCast
#endif

/// Re-downloadable media is not user-created document data. Keep the policy
/// confined to our two managed roots, including their legacy support paths.
@main
@objc class AppDelegate: FlutterAppDelegate {
  // One explicit engine survives both the phone scene and CarPlay-only launch.
  // The normal Dart entry point owns authentication and the only music session.
  private(set) var musicEngine: FlutterEngine?

  func ensureMusicEngine() -> FlutterEngine {
    if let engine = musicEngine { return engine }
    let engine = FlutterEngine(
      name: "pleazyng_shared_music", project: nil, allowHeadlessExecution: true, restorationEnabled: true)
    musicEngine = engine
    guard
      engine.run(
        withEntrypoint: "main", libraryURI: nil, initialRoute: nil,
        entrypointArgs: ["--pleazyng-car-host"])
    else {
      musicEngine = nil
      return engine
    }
    registerApplicationPlugins(engine)
    return engine
  }

  private let musicIntentHandler = MusicPlayIntentHandler()
  private let musicNfcBridge = MusicNfcBridge()

  override func application(_ application: UIApplication, handlerFor intent: INIntent) -> Any? {
    if intent is INPlayMediaIntent {
      _ = ensureMusicEngine()
      return musicIntentHandler
    }
    return super.application(application, handlerFor: intent)
  }

  private var deviceAdjustmentChannel: FlutterMethodChannel?
  /// The screen whose brightness the player changed, and the level to restore
  /// on it. Track the display because foldable iPhones can move the app between
  /// screens while playback is active.
  private var brightnessOverride: (screen: UIScreen, original: CGFloat)?
  private var volumeView: MPVolumeView?
  private weak var volumeSlider: UISlider?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    #if !APPLE_STORE_RESTRICTED
      RommAppleBroker.install()
    #endif
    DownloadBackupPolicy.refreshExistingRoots()
    PlezyPreparationPlugin.registerBackgroundTasks { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    // Configure the non-mixing session; activate it only when playback starts.
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playback, mode: .default)
    } catch {
      MpvLog.error("Failed to configure audio session: \(error)")
    }
    // Declares that playback can carry 5.1/7.1 and Dolby content, so the
    // system offers multichannel Spatial Audio on AirPods (#2264). mpv's
    // AVFoundation output only declares it for sources above stereo, and only
    // in builds that compiled the call in; declaring it here does not depend
    // on either.
    do {
      try AVAudioSession.sharedInstance().setSupportsMultichannelContent(true)
    } catch {
      MpvLog.error("Failed to declare multichannel audio content: \(error)")
    }

    application.beginReceivingRemoteControlEvents()
    // Register plugins before delivering didFinishLaunching, including on a
    // CarPlay-only start. Dart enables UI restoration once a phone attaches.
    _ = ensureMusicEngine()

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func registerApplicationPlugins(_ registry: FlutterPluginRegistry) {
    registerBasePlugins(registry)
    registerVideoPlugins(registry)
    registerAudioPlugins(registry)
    registerSystemPlugins(registry)
    registerOptionalPlugins(registry)
  }

  private func registerBasePlugins(_ registry: FlutterPluginRegistry) {
    #if !APPLE_STORE_RESTRICTED
      if let registrar = registry.registrar(forPlugin: "PlezySteamPlugin") {
        PlezySteamPlugin.register(with: registrar)
      }
    #endif
    GeneratedPluginRegistrant.register(with: registry)
    if let registrar = registry.registrar(forPlugin: "PublicationOCRPlugin") {
      PublicationOCRPlugin.register(messenger: registrar.messenger())
    }
    if let registrar = registry.registrar(forPlugin: "MusicCarBridge") {
      MusicCarBridge.shared.attach(registrar.messenger())
    }
    if let registrar = registry.registrar(forPlugin: "MusicNfcBridge") {
      musicNfcBridge.attach(registrar.messenger())
    }
    if let registrar = registry.registrar(forPlugin: "DownloadStorageChannel") {
      let channel = FlutterMethodChannel(name: "com.pleazyng/download_storage", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "excludeFromBackup", let path = call.arguments as? String else {
          result(FlutterMethodNotImplemented)
          return
        }
        do {
          result(try DownloadBackupPolicy.exclude(URL(fileURLWithPath: path)))
        } catch {
          result(
            FlutterError(code: "backup_exclusion", message: "Could not update download backup policy", details: nil))
        }
      }
    }
  }

  private func registerVideoPlugins(_ registry: FlutterPluginRegistry) {
    if let registrar = registry.registrar(forPlugin: "MpvPlayerPlugin") {
      MpvPlayerPlugin.register(with: registrar)
    }

    if let registrar = registry.registrar(forPlugin: "MpvWorkspacePlayerPlugin") {
      MpvPlayerPlugin.registerWorkspace(with: registrar)
    }
    for (slot, pluginName) in [(2, "MpvWorkspace2PlayerPlugin"), (3, "MpvWorkspace3PlayerPlugin")] {
      if let registrar = registry.registrar(forPlugin: pluginName) {
        MpvPlayerPlugin.registerWorkspace(with: registrar, slot: slot)
      }
    }
    if let registrar = registry.registrar(forPlugin: "VideoDecodeCapabilitiesPlugin") {
      VideoDecodeCapabilitiesPlugin.register(with: registrar)
    }
  }

  private func registerAudioPlugins(_ registry: FlutterPluginRegistry) {
    if let registrar = registry.registrar(forPlugin: "MpvAudioPlayerPlugin") {
      MpvAudioPlayerPlugin.register(with: registrar)
    }

    if let registrar = registry.registrar(forPlugin: "MpvAudioOverlapPlugin") {
      MpvAudioPlayerPlugin.registerOverlap(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "MpvAudioGroupOutputPlugin") {
      MpvAudioPlayerPlugin.registerGroupOutput(with: registrar)
    }
  }

  private func registerSystemPlugins(_ registry: FlutterPluginRegistry) {
    if let registrar = registry.registrar(forPlugin: "DeviceAdjustmentChannel") {
      registerDeviceAdjustmentChannel(messenger: registrar.messenger())
    }

    if let registrar = registry.registrar(forPlugin: "AppIconPlugin") {
      AppIconPlugin.register(with: registrar)
    }

    if let registrar = registry.registrar(forPlugin: "DeepLinkPlugin") {
      DeepLinkPlugin.register(with: registrar)
    }
  }

  private func registerOptionalPlugins(_ registry: FlutterPluginRegistry) {
    #if canImport(GoogleCast)
      if let registrar = registry.registrar(forPlugin: "CastMusicQueuePlugin") {
        CastMusicQueuePlugin.register(with: registrar)
      }
    #endif

    if #available(iOS 15.0, *),
      let registrar = registry.registrar(forPlugin: "AppleMusicKitPlugin")
    {
      AppleMusicKitPlugin.register(with: registrar)
    }
  }

}

private extension AppDelegate {
  private func registerDeviceAdjustmentChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "com.plezy/device_adjustment", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      DispatchQueue.main.async {
        self?.handleDeviceAdjustmentCall(call, result: result)
      }
    }
    deviceAdjustmentChannel = channel
  }

  private func handleDeviceAdjustmentCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getBrightness":
      result(activeScreen.map { Double($0.brightness) })
    case "setBrightness":
      guard let value = normalizedArgument(call.arguments, result: result) else { return }
      guard let screen = activeScreen else {
        result(FlutterError(code: "DEVICE_ADJUSTMENT_UNAVAILABLE", message: "No active screen", details: nil))
        return
      }
      if let override = brightnessOverride, override.screen !== screen {
        override.screen.brightness = override.original
        brightnessOverride = nil
      }
      if brightnessOverride == nil {
        brightnessOverride = (screen, screen.brightness)
      }
      screen.brightness = CGFloat(value)
      result(nil)
    case "restoreBrightness":
      if let override = brightnessOverride {
        override.screen.brightness = override.original
        brightnessOverride = nil
      }
      result(nil)
    case "getMediaVolume":
      result(Double(AVAudioSession.sharedInstance().outputVolume))
    case "setMediaVolume":
      guard let value = normalizedArgument(call.arguments, result: result) else { return }
      if setMediaVolume(value) {
        result(nil)
      } else {
        result(
          FlutterError(code: "DEVICE_ADJUSTMENT_UNAVAILABLE", message: "System volume slider unavailable", details: nil)
        )
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func normalizedArgument(_ arguments: Any?, result: @escaping FlutterResult) -> Double? {
    guard let value = arguments as? NSNumber else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "Expected a numeric value", details: nil))
      return nil
    }
    let doubleValue = value.doubleValue
    guard doubleValue.isFinite else {
      result(FlutterError(code: "INVALID_ARGUMENT", message: "Expected a finite numeric value", details: nil))
      return nil
    }
    return min(1.0, max(0.0, doubleValue))
  }

  private func setMediaVolume(_ value: Double) -> Bool {
    guard let slider = ensureVolumeSlider() else { return false }
    slider.setValue(Float(value), animated: false)
    slider.sendActions(for: .valueChanged)
    slider.sendActions(for: .touchUpInside)
    return true
  }

  private func ensureVolumeSlider() -> UISlider? {
    if let volumeSlider = volumeSlider { return volumeSlider }

    let volumeView = self.volumeView ?? MPVolumeView(frame: CGRect(x: -1000, y: -1000, width: 1, height: 1))
    volumeView.showsRouteButton = false
    volumeView.showsVolumeSlider = true
    volumeView.alpha = 0.01
    volumeView.isUserInteractionEnabled = false

    if volumeView.superview == nil {
      activeWindow?.addSubview(volumeView)
    }
    volumeView.layoutIfNeeded()

    self.volumeView = volumeView
    let slider = findVolumeSlider(in: volumeView)
    volumeSlider = slider
    return slider
  }

  private func findVolumeSlider(in view: UIView) -> UISlider? {
    if let slider = view as? UISlider { return slider }
    for subview in view.subviews {
      if let slider = findVolumeSlider(in: subview) { return slider }
    }
    return nil
  }

  /// The display showing the app. `UIScreen.main` may still refer to the
  /// outer display while a foldable iPhone shows the app on its inner display.
  private var activeScreen: UIScreen? {
    activeWindow?.windowScene?.screen
  }

  private var activeWindow: UIWindow? {
    if let primary = musicEngine?.viewController?.viewIfLoaded?.window { return primary }
    if #available(iOS 13.0, *) {
      for scene in UIApplication.shared.connectedScenes {
        guard let windowScene = scene as? UIWindowScene else { continue }
        if let keyWindow = windowScene.windows.first(where: { $0.isKeyWindow }) {
          return keyWindow
        }
      }
      for scene in UIApplication.shared.connectedScenes {
        guard let windowScene = scene as? UIWindowScene, let window = windowScene.windows.first else { continue }
        return window
      }
      return nil
    }

    return UIApplication.shared.windows.first(where: { $0.isKeyWindow }) ?? UIApplication.shared.windows.first
  }
}
