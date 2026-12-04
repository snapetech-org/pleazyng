import AVFoundation
#if os(tvOS)
  import AVKit
#endif
import VideoToolbox
import Darwin
#if os(macOS)
  import AppKit
  import FlutterMacOS
#else
  import UIKit
  import Flutter
#endif

/// AVPlayer owns decode, timing and presentation. Keeping the AVPlayerLayer
/// attached to a Flutter platform view preserves the native display pipeline.
private final class AVVideoSession {
  let item: AVPlayerItem
  let player: AVPlayer
  let layer: AVPlayerLayer
  var speed: Float = 1
  var ended = false
  private var failed = false
  private var playbackError: NSError?
  private var observers: [NSObjectProtocol] = []
  #if os(tvOS)
    private weak var displayWindow: UIWindow?
    private var appliedCriteria: AVDisplayCriteria?
    private var displayCriteriaTask: Task<Void, Never>?
  #endif

  init(url: URL) {
    item = AVPlayerItem(url: url)
    player = AVPlayer(playerItem: item)
    layer = AVPlayerLayer(player: player)
    layer.videoGravity = .resizeAspect
    let center = NotificationCenter.default
    observers.append(
      center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) {
        [weak self] _ in self?.ended = true
      })
    observers.append(
      center.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] note in
        self?.failed = true
        self?.playbackError = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? NSError
      })
  }

  #if os(tvOS)
    /// A Flutter platform view uses AVPlayerLayer directly. AVKit's automatic
    /// content matching normally belongs to AVPlayerViewController.
    func attachDisplayWindow(_ window: UIWindow?) {
      if displayWindow === window { return }
      detachDisplayWindow()
      guard let window, window.avDisplayManager.isDisplayCriteriaMatchingEnabled else { return }
      displayWindow = window
      let asset = item.asset
      displayCriteriaTask = Task { @MainActor [weak self, weak window] in
        guard let criteria = try? await asset.load(.preferredDisplayCriteria),
          !Task.isCancelled, let self, let window, self.displayWindow === window
        else { return }
        let manager = window.avDisplayManager
        guard manager.isDisplayCriteriaMatchingEnabled else { return }
        manager.preferredDisplayCriteria = criteria
        // AVDisplayManager copies the supplied value.
        self.appliedCriteria = manager.preferredDisplayCriteria
      }
    }

    func detachDisplayWindow() {
      displayCriteriaTask?.cancel()
      displayCriteriaTask = nil
      if let manager = displayWindow?.avDisplayManager {
        clearPreferredDisplayCriteriaIfApplied(on: manager)
      }
      displayWindow = nil
      appliedCriteria = nil
    }

    private func clearPreferredDisplayCriteriaIfApplied(on manager: AVDisplayManager) {
      guard let criteria = appliedCriteria else { return }
      guard manager.preferredDisplayCriteria === criteria else { return }
      manager.preferredDisplayCriteria = nil
    }
  #endif

  deinit {
    for token in observers { NotificationCenter.default.removeObserver(token) }
    player.pause()
    layer.player = nil
  }

  private static func videoDecoderRejected(_ error: NSError?) -> Bool {
    var current = error
    for _ in 0..<5 {
      guard let failure = current else { return false }
      let isUnsupportedVideo =
        failure.code == Int(kVTVideoDecoderUnsupportedDataFormatErr)
        || failure.code == Int(kVTCouldNotFindVideoDecoderErr)
      if failure.domain == NSOSStatusErrorDomain && isUnsupportedVideo {
        return true
      }
      current = failure.userInfo[NSUnderlyingErrorKey] as? NSError
    }
    return false
  }

  func state() -> [String: Any] {
    func ms(_ time: CMTime) -> Int {
      let seconds = time.seconds
      return seconds.isFinite && seconds > 0 ? Int(seconds * 1000) : 0
    }
    let playbackFailed = failed || item.status == .failed
    return [
      "ready": item.status == .readyToPlay, "failed": playbackFailed,
      "videoDecoderRejected": playbackFailed
        && (Self.videoDecoderRejected(playbackError) || Self.videoDecoderRejected(item.error as NSError?)),
      "width": item.presentationSize.width, "height": item.presentationSize.height,
      "playing": player.timeControlStatus == .playing,
      "buffering": player.timeControlStatus == .waitingToPlayAtSpecifiedRate,
      "position": ms(player.currentTime()), "duration": ms(item.duration),
      "frame": layer.isReadyForDisplay, "ended": ended
    ]
  }

  func tracks() -> [[String: Any]] {
    var rows: [[String: Any]] = []
    for (type, characteristic): (String, AVMediaCharacteristic) in [("audio", .audible), ("subtitle", .legible)] {
      guard let group = item.asset.mediaSelectionGroup(forMediaCharacteristic: characteristic) else { continue }
      let selected = item.currentMediaSelection.selectedMediaOption(in: group)
      for (index, option) in group.options.enumerated() {
        rows.append([
          "id": String(index), "type": type, "title": option.displayName,
          "language": option.extendedLanguageTag ?? option.locale?.identifier ?? "und",
          "selected": option == selected
        ])
      }
    }
    return rows
  }
}

#if os(macOS)
  private final class AVVideoView: NSView {
    private let video: AVPlayerLayer?
    init(video: AVPlayerLayer?) {
      self.video = video
      super.init(frame: .zero)
      wantsLayer = true
      if let video { layer?.addSublayer(video) }
    }
    required init?(coder: NSCoder) { nil }
    override func layout() {
      super.layout()
      video?.frame = bounds
    }
  }
#else
  private final class AVVideoView: UIView, FlutterPlatformView {
    private let video: AVPlayerLayer?
    #if os(tvOS)
      private weak var session: AVVideoSession?
    #endif
    init(frame: CGRect, session: AVVideoSession?) {
      let video = session?.layer
      self.video = video
      #if os(tvOS)
        self.session = session
      #endif
      super.init(frame: frame)
      if let video { layer.addSublayer(video) }
      isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { nil }
    override func layoutSubviews() {
      super.layoutSubviews()
      video?.frame = bounds
    }
    #if os(tvOS)
      override func didMoveToWindow() {
        super.didMoveToWindow()
        session?.attachDisplayWindow(window)
      }
    #endif
    func view() -> UIView { self }
  }
#endif

final class SystemVideoPlugin: NSObject, FlutterPlatformViewFactory {
  private var sessions: [Int64: AVVideoSession] = [:]

  static func register(with registrar: FlutterPluginRegistrar) {
    #if os(macOS)
      let messenger = registrar.messenger
    #else
      let messenger = registrar.messenger()
    #endif
    let factory = SystemVideoPlugin()
    registrar.register(factory, withId: "org.snapetech.pleazyng/avplayer")
    let channel = FlutterMethodChannel(name: "org.snapetech.pleazyng/system_video", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in factory.handle(call, result: result) }
  }

  #if os(macOS)
    func create(withViewIdentifier viewId: Int64, arguments args: Any?) -> NSView {
      AVVideoView(video: (args as? NSNumber).flatMap { sessions[$0.int64Value]?.layer })
    }
  #else
    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
      AVVideoView(frame: frame, session: (args as? NSNumber).flatMap { sessions[$0.int64Value] })
    }
  #endif

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }

  private static func dolbyVisionCompatibilityIds() -> [Int] {
    guard AVPlayer.eligibleForHDRPlayback else { return [] }
    #if !os(macOS)
      guard AVPlayer.availableHDRModes.contains(.dolbyVision) else { return [] }
    #endif
    func accepts(_ codec: String) -> Bool {
      AVURLAsset.isPlayableExtendedMIMEType("video/mp4; codecs=\"\(codec)\"")
    }

    var ids: [Int] = []
    if accepts("dvh1.05.06") || accepts("dvh1.05.04") { ids.append(0) }
    // Apple's backward-compatible P8 formats use a Main 10 hvc1 sample
    // entry with supplemental DV metadata. The OS gate distinguishes P8.1
    // from systems that recognize only the underlying HEVC or HDR10 stream.
    if accepts("dvh1.08.06") || accepts("hvc1.2.4.L120.B0") {
      ids.append(4)
      #if os(tvOS)
        ids.append(1)
      #else
        if #available(iOS 27.0, macOS 27.0, *) { ids.append(1) }
      #endif
    }
    return ids
  }

  private static func experimentalDolbyVisionRuntimeAvailable() -> Bool {
    guard #available(iOS 18.0, tvOS 18.0, macOS 15.0, *) else { return false }
    guard let frameworks = Bundle.main.privateFrameworksURL else { return false }
    let binary = frameworks.appendingPathComponent("PlezyNGDVRuntime.framework/PlezyNGDVRuntime")
    guard let handle = dlopen(binary.path, RTLD_NOW | RTLD_LOCAL) else { return false }
    defer { dlclose(handle) }
    guard let version = dlsym(handle, "PlezyNGDVRuntimeVersion"),
      dlsym(handle, "PlezyNGCreateDVBackend") != nil
    else { return false }
    typealias Version = @convention(c) () -> Int32
    return unsafeBitCast(version, to: Version.self)() == 1
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "dolbyVisionCompatibilityIds": result(Self.dolbyVisionCompatibilityIds()); return
    case "experimentalDolbyVisionRuntimeAvailable": result(Self.experimentalDolbyVisionRuntimeAvailable()); return
    case "decoderInventory": result(Self.decoderInventory()); return
    default: break
    }
    guard let args = call.arguments as? [String: Any], let id = (args["id"] as? NSNumber)?.int64Value else {
      result(FlutterError(code: "id", message: "Missing session", details: nil))
      return
    }
    if call.method == "dispose" {
      #if os(tvOS)
        sessions[id]?.detachDisplayWindow()
      #endif
      sessions.removeValue(forKey: id)
      result(nil)
      return
    }
    if call.method == "create", let raw = args["uri"] as? String, let url = URL(string: raw) {
      sessions[id] = AVVideoSession(url: url)
      result(nil)
      return
    }
    guard let session = sessions[id] else {
      result(FlutterError(code: "session", message: "Closed video session", details: nil))
      return
    }
    handleSessionCommand(call.method, args: args, session: session, result: result)
  }

  private static func decoderInventory() -> [String: [String]] {
    let formats: [String: (mimeCodec: String, decoder: CMVideoCodecType)] = [
      "h264": ("avc1.4D4029", kCMVideoCodecType_H264),
      "hevc": ("hvc1.1.6.L120.B0", kCMVideoCodecType_HEVC),
      "av1": ("av01.0.08M.08", kCMVideoCodecType_AV1)
    ]
    let playable = formats.filter {
      AVURLAsset.isPlayableExtendedMIMEType("video/mp4; codecs=\"\($0.value.mimeCodec)\"")
    }
    return [
      "video": playable.keys.sorted(),
      "hardware": playable.filter { VTIsHardwareDecodeSupported($0.value.decoder) }.keys.sorted(),
      "containers": ["mp4", "m4v", "mov"]
    ]
  }

  private func handleSessionCommand(
    _ method: String, args: [String: Any], session: AVVideoSession, result: @escaping FlutterResult
  ) {
    let value = args["value"] as? NSNumber
    switch method {
    case "state": result(session.state()); return
    case "tracks": result(session.tracks()); return
    case "play": session.player.playImmediately(atRate: session.speed)
    case "pause": session.player.pause()
    case "rate":
      session.speed = value?.floatValue ?? 1
      if session.player.rate != 0 { session.player.rate = session.speed }
    case "volume": session.player.volume = value?.floatValue ?? 1
    case "seek":
      session.ended = false
      let target = CMTime(value: value?.int64Value ?? 0, timescale: 1000)
      session.player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { finished in
        DispatchQueue.main.async {
          result(finished ? nil : FlutterError(code: "seek", message: "Seek superseded", details: nil))
        }
      }
      return
    case "audio", "subtitle":
      result(Self.selectTrack(args["value"] as? String, audio: method == "audio", session: session))
      return
    default: result(FlutterMethodNotImplemented); return
    }
    result(nil)
  }

  private static func selectTrack(_ key: String?, audio: Bool, session: AVVideoSession) -> FlutterError? {
    let kind: AVMediaCharacteristic = audio ? .audible : .legible
    guard let group = session.item.asset.mediaSelectionGroup(forMediaCharacteristic: kind) else { return nil }
    if key == "no" {
      session.item.select(nil, in: group)
    } else if let index = Int(key ?? ""), group.options.indices.contains(index) {
      session.item.select(group.options[index], in: group)
    } else {
      return FlutterError(code: "track", message: "Track unavailable", details: nil)
    }
    return nil
  }
}
