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

/// Native CarPlay templates backed by the same profile-scoped Dart catalog.
/// MPNowPlaying/remote commands remain owned by os_media_controls.
final class MusicCarBridge {
  static let shared = MusicCarBridge()
  static let scopeChanged = Notification.Name("PleazyngCompanionProfileChanged")
  static let catalogChanged = Notification.Name("PleazyngCompanionCatalogChanged")
  private var channel: FlutterMethodChannel?
  private(set) var ready = false
  private var epoch = 0
  private var pending = Set<String>()
  private var invalidations: [String: () -> Void] = [:]
  private func invalidateRequests() {
    let callbacks = Array(invalidations.values)
    invalidations.removeAll()
    pending.removeAll()
    callbacks.forEach { $0() }
  }
  private var carVideo: AnyObject?
  private var widgetSnapshot: MusicWidgetSnapshot?
  private(set) var playback: [String: Any] = [:]
  private(set) var connected = false
  weak var scene: MusicCarSceneDelegate?

  func attach(_ messenger: FlutterBinaryMessenger) {
    stopVideo()
    invalidateRequests()
    ready = false
    epoch += 1
    NotificationCenter.default.post(name: Self.scopeChanged, object: self)
    playback = [:]
    updateWidget(nil)
    channel = FlutterMethodChannel(name: "com.pleazyng/music_car", binaryMessenger: messenger)
    channel?.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      switch call.method {
      case "openCarVideo":
        guard #available(iOS 27.0, *), self.ready, self.connected, self.scene?.supportsVideo == true,
          let args = call.arguments as? [String: Any], let id = args["id"] as? String,
          let raw = args["url"] as? String, let url = URL(string: raw), ["https", "http"].contains(url.scheme ?? "")
        else { result(false); return }
        self.stopVideo()
        let video = CarVideoPlayer(
          id: id, url: url, title: args["title"] as? String ?? "Pleazyng",
          offset: args["offset"] as? Int ?? 0, duration: args["duration"] as? Int ?? 0,
          multipart: args["multipart"] as? Bool ?? false)
        self.carVideo = video
        video.open(
          position: args["position"] as? Int ?? 0, playing: args["playing"] as? Bool ?? true,
          ready: { ok in result(ok) }
        ) {
          [weak self, weak video] position, paused, reason, seek in
          guard let self, let video, self.carVideo === video else { return }
          self.channel?.invokeMethod(
            "videoEvent",
            arguments: [
              "id": id, "position": position, "paused": paused, "ended": reason == "completed" || reason == "failed",
              "reason": reason, "seek": seek as Any
            ])
        }
      case "stopCarVideo":
        if #available(iOS 27.0, *), let video = self.carVideo as? CarVideoPlayer, video.id == call.arguments as? String
        {
          let position = video.position
          self.stopVideo()
          result(position)
        } else {
          result(nil)
        }
      case "acceptCarRequest":
        let id = call.arguments as? String ?? ""
        result(self.pending.remove(id) != nil)
      case "ready":
        self.invalidateRequests()
        self.ready = true
        self.epoch += 1
        self.updateWidget(nil)
        if self.connected { self.connection(true) }
        self.scene?.refresh()
        NotificationCenter.default.post(name: Self.scopeChanged, object: self)
        result(nil)
      case "catalogChanged":
        self.scene?.refreshCatalog()
        NotificationCenter.default.post(name: Self.catalogChanged, object: self)
        result(nil)
      case "snapshot":
        if self.ready {
          let previousRevision = self.playback["revision"] as? Int
          self.playback = call.arguments as? [String: Any] ?? [:]
          self.scene?.configurePlayback()
          if previousRevision != self.playback["revision"] as? Int {
            self.scene?.refreshPlaybackList()
          }
          self.updateWidget(MusicWidgetSnapshot(message: call.arguments))
        }
        result(nil)
      case "close":
        self.stopVideo()
        self.invalidateRequests()
        self.ready = false
        self.playback = [:]
        self.epoch += 1
        self.updateWidget(nil)
        self.scene?.refresh()
        NotificationCenter.default.post(name: Self.scopeChanged, object: self)
        result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  private func updateWidget(_ snapshot: MusicWidgetSnapshot?) {
    if let snapshot, let previous = widgetSnapshot,
      snapshot.content == previous.content, previous.isFresh(at: snapshot.capturedAt),
      snapshot.capturedAt.timeIntervalSince(previous.capturedAt) < MusicWidgetSnapshot.lifetime / 2
    {
      return
    }
    widgetSnapshot = snapshot
    MusicWidgetStore.publish(snapshot)
  }

  @MainActor
  func performWidgetTransport(_ command: String, scope: String, revision: Int) async {
    guard ready, widgetSnapshot?.authorizes(command, scope: scope, revision: revision) == true else { return }
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      request("transport", ["command": command, "scope": scope, "revision": revision]) { _ in
        continuation.resume()
      }
    }
  }

  private func stopVideo() {
    if #available(iOS 27.0, *) { (carVideo as? CarVideoPlayer)?.stop() }
    carVideo = nil
  }

  func connection(_ value: Bool) {
    connected = value
    if !value {
      invalidateRequests()
      if #available(iOS 27.0, *), let video = carVideo as? CarVideoPlayer {
        channel?.invokeMethod(
          "videoEvent", arguments: ["id": video.id, "position": video.position, "paused": true, "ended": true])
      }
      stopVideo()
    }
    guard ready else { return }
    channel?.invokeMethod(
      "connection", arguments: ["connected": value, "video": value && scene?.supportsVideo == true])
  }

  func request(_ method: String, _ args: [String: Any], completion: @escaping (Any?) -> Void) {
    guard ready, let channel else { completion(nil); return }
    let expected = epoch
    let guarded = [
      "transport", "playItem", "playSearch", "play", "pause", "next", "previous", "guestAction", "videoStart"
    ].contains(method)
    let id = UUID().uuidString
    var arguments = args
    if guarded {
      pending.insert(id)
      arguments["carRequest"] = id
    }
    var finished = false
    let finish: (Any?) -> Void = { [weak self] value in
      guard !finished else { return }
      finished = true
      self?.pending.remove(id)
      self?.invalidations.removeValue(forKey: id)
      completion(self?.epoch == expected ? value : nil)
    }
    if guarded { invalidations[id] = { finish(nil) } }
    DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
      guard !finished else { return }
      // Dart claims a live request immediately before changing the player.
      // An accepted operation finishes with its actual result.
      if !guarded || self?.pending.contains(id) == true || self?.epoch != expected { finish(nil) }
    }
    channel.invokeMethod(method, arguments: arguments, result: finish)
  }
}

/// CarPlay owns the external video surface and transitions to audio when the vehicle requires it.
@available(iOS 27.0, *)
private final class CarVideoPlayer {
  let id: String
  private let player: AVPlayer
  private let session: MPNowPlayingSession
  private var status: NSKeyValueObservation?
  private var playbackStatus: NSKeyValueObservation?
  private var observer: Any?
  private var notifications: [NSObjectProtocol] = []
  private var remotes: [(MPRemoteCommand, Any)] = []
  private var opening: ((Bool) -> Void)?
  private var stopped = false
  var position: Int {
    let seconds = player.currentTime().seconds
    return seconds.isFinite ? max(0, Int(seconds * 1000)) : 0
  }

  private let offset: Int
  private let duration: Int
  private let multipart: Bool
  private let title: String
  init(id: String, url: URL, title: String, offset: Int, duration: Int, multipart: Bool) {
    self.offset = offset
    self.duration = duration
    self.multipart = multipart
    self.title = title
    self.id = id
    let item = AVPlayerItem(url: url)
    let metadata = AVMutableMetadataItem()
    metadata.identifier = .commonIdentifierTitle
    metadata.value = title as NSString
    metadata.extendedLanguageTag = "und"
    item.externalMetadata = [metadata]
    player = AVPlayer(playerItem: item)
    player.allowsExternalPlayback = true
    session = MPNowPlayingSession(players: [player])
    session.automaticallyPublishesNowPlayingInfo = !multipart
  }

  func open(
    position: Int, playing: Bool, ready: @escaping (Bool) -> Void, event: @escaping (Int, Bool, String, Int?) -> Void
  ) {
    guard let item = player.currentItem else { ready(false); return }
    opening = ready
    do {
      try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, policy: .longFormVideo)
      try AVAudioSession.sharedInstance().setActive(true)
    } catch { finishOpening(false); return }
    let center = session.remoteCommandCenter
    func register(
      _ command: MPRemoteCommand, _ action: @escaping (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus
    ) {
      command.isEnabled = true
      remotes.append((command, command.addTarget(handler: action)))
    }
    register(center.playCommand) { [weak self] _ in
      self?.player.play(); return .success
    }
    register(center.pauseCommand) { [weak self] _ in
      self?.player.pause(); return .success
    }
    register(center.changePlaybackPositionCommand) { [weak self] command in
      guard let self, let command = command as? MPChangePlaybackPositionCommandEvent, command.positionTime.isFinite
      else { return .commandFailed }
      if self.multipart {
        let milliseconds = Int(min(Double(self.duration), max(0, command.positionTime * 1000)))
        event(self.position, self.player.timeControlStatus == .paused, "seek", milliseconds)
      } else {
        self.player.seek(to: CMTime(seconds: command.positionTime, preferredTimescale: 1000))
      }
      return .success
    }
    func report(_ reason: String) {
      guard !stopped, opening == nil else { return }
      if multipart {
        session.nowPlayingInfoCenter.nowPlayingInfo = [
          MPMediaItemPropertyTitle: title,
          MPMediaItemPropertyPlaybackDuration: Double(duration) / 1000,
          MPNowPlayingInfoPropertyElapsedPlaybackTime: Double(offset + self.position) / 1000,
          MPNowPlayingInfoPropertyPlaybackRate: player.rate
        ]
      }
      event(self.position, player.timeControlStatus == .paused, reason, nil)
    }
    for name in [AVPlayerItem.didPlayToEndTimeNotification, AVPlayerItem.failedToPlayToEndTimeNotification] {
      notifications.append(
        NotificationCenter.default.addObserver(forName: name, object: item, queue: .main) { [weak self] _ in
          guard let self else { return }
          if self.opening != nil {
            self.finishOpening(false)
          } else {
            report(name == AVPlayerItem.didPlayToEndTimeNotification ? "completed" : "failed")
          }
        })
    }
    observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 10, preferredTimescale: 1), queue: .main) {
      _ in report("progress")
    }
    playbackStatus = player.observe(\.timeControlStatus, options: [.new]) { _, _ in
      DispatchQueue.main.async { report("progress") }
    }
    status = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
      DispatchQueue.main.async {
        guard let self, !self.stopped else { return }
        if item.status == .failed {
          if self.opening != nil { self.finishOpening(false) } else { report("failed") }
        } else if item.status == .readyToPlay && self.opening != nil {
          self.player.seek(to: CMTime(value: Int64(position), timescale: 1000)) { [weak self] ok in
            DispatchQueue.main.async {
              guard let self, !self.stopped, self.opening != nil else { return }
              if ok {
                self.session.becomeActiveIfPossible(completion: nil)
                if playing { self.player.play() }
              }
              self.finishOpening(ok)
              if ok { report("progress") }
            }
          }
        }
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self] in self?.finishOpening(false) }
  }

  private func finishOpening(_ ok: Bool) {
    let reply = opening
    opening = nil
    reply?(ok)
  }

  func stop() {
    stopped = true
    status = nil
    playbackStatus = nil
    for notification in notifications { NotificationCenter.default.removeObserver(notification) }
    notifications.removeAll()
    if let observer { player.removeTimeObserver(observer) }
    observer = nil
    for (command, token) in remotes { command.removeTarget(token) }
    remotes.removeAll()
    player.pause()
    player.replaceCurrentItem(with: nil)
    finishOpening(false)
  }
}
