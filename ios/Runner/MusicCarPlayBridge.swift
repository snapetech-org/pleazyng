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
      self.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "openCarVideo": openCarVideo(call.arguments, result: result)
    case "stopCarVideo": stopCarVideo(call.arguments, result: result)
    case "acceptCarRequest": result(pending.remove(call.arguments as? String ?? "") != nil)
    case "ready": markReady(result: result)
    case "catalogChanged": refreshCatalog(result: result)
    case "snapshot": updateSnapshot(call.arguments, result: result)
    case "close": close(result: result)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func openCarVideo(_ arguments: Any?, result: @escaping FlutterResult) {
    guard #available(iOS 27.0, *), ready, connected, scene?.supportsVideo == true,
      let args = arguments as? [String: Any], let id = args["id"] as? String,
      let raw = args["url"] as? String, let url = URL(string: raw), ["https", "http"].contains(url.scheme ?? "")
    else { result(false); return }
    stopVideo()
    let video = CarVideoPlayer(
      id: id, url: url, title: args["title"] as? String ?? "Pleazyng",
      offset: args["offset"] as? Int ?? 0, duration: args["duration"] as? Int ?? 0,
      multipart: args["multipart"] as? Bool ?? false)
    carVideo = video
    video.open(
      position: args["position"] as? Int ?? 0,
      playing: args["playing"] as? Bool ?? true,
      ready: { succeeded in result(succeeded) },
      event: { [weak self, weak video] position, paused, reason, seek in
        guard let self, let video, self.carVideo === video else { return }
        self.channel?.invokeMethod(
          "videoEvent",
          arguments: [
            "id": id, "position": position, "paused": paused, "ended": reason == "completed" || reason == "failed",
            "reason": reason, "seek": seek as Any
          ])
      })
  }

  private func stopCarVideo(_ argument: Any?, result: @escaping FlutterResult) {
    guard #available(iOS 27.0, *), let video = carVideo as? CarVideoPlayer, video.id == argument as? String else {
      result(nil)
      return
    }
    let position = video.position
    stopVideo()
    result(position)
  }

  private func markReady(result: @escaping FlutterResult) {
    invalidateRequests()
    ready = true
    epoch += 1
    updateWidget(nil)
    if connected { connection(true) }
    scene?.refresh()
    NotificationCenter.default.post(name: Self.scopeChanged, object: self)
    result(nil)
  }

  private func refreshCatalog(result: @escaping FlutterResult) {
    scene?.refreshCatalog()
    NotificationCenter.default.post(name: Self.catalogChanged, object: self)
    result(nil)
  }

  private func updateSnapshot(_ message: Any?, result: @escaping FlutterResult) {
    if ready {
      let previousRevision = playback["revision"] as? Int
      playback = message as? [String: Any] ?? [:]
      scene?.configurePlayback()
      if previousRevision != playback["revision"] as? Int { scene?.refreshPlaybackList() }
      updateWidget(MusicWidgetSnapshot(message: message))
    }
    result(nil)
  }

  private func close(result: @escaping FlutterResult) {
    stopVideo()
    invalidateRequests()
    ready = false
    playback = [:]
    epoch += 1
    updateWidget(nil)
    scene?.refresh()
    NotificationCenter.default.post(name: Self.scopeChanged, object: self)
    result(nil)
  }

  private func updateWidget(_ snapshot: MusicWidgetSnapshot?) {
    let snapshotIsUnchanged: Bool
    if let snapshot, let previous = widgetSnapshot {
      snapshotIsUnchanged =
        snapshot.content == previous.content && previous.isFresh(at: snapshot.capturedAt)
        && snapshot.capturedAt.timeIntervalSince(previous.capturedAt) < MusicWidgetSnapshot.lifetime / 2
    } else {
      snapshotIsUnchanged = false
    }
    if snapshotIsUnchanged { return }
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
