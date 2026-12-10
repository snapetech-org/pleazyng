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

/// MusicKit connector for catalog metadata and app-scoped Apple Music playback.
@available(iOS 15.0, *)
final class AppleMusicKitPlugin: NSObject, FlutterPlugin {
  @MainActor private var playbackGeneration = 0
  @MainActor private var requestedPlayback = "stopped"
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.plezy/apple_music_kit",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(AppleMusicKitPlugin(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    Task { @MainActor in
      await handleMusicKitCall(call, result: result)
    }
  }

  @MainActor
  private func handleMusicKitCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) async {
    switch call.method {
    case "isAvailable":
      result(true)
    case "isAuthorized":
      result(MusicAuthorization.currentStatus == .authorized)
    case "requestAuthorization":
      let status = await MusicAuthorization.request()
      result(status == .authorized ? "authorized" : "denied")
    case "search":
      await search(call, result: result)
    case "canPlayCatalogContent":
      await canPlayCatalogContent(result: result)
    case "play":
      await playCatalogItem(call, result: result)
    case "playQueue":
      await playCatalogItem(call, result: result)
    case "pause":
      requestedPlayback = "paused"
      playbackGeneration += 1
      ApplicationMusicPlayer.shared.pause()
      result(nil)
    case "resume", "next", "previous":
      guard MusicAuthorization.currentStatus == .authorized else {
        retirePlayback()
        result(FlutterError(code: "INVALID_OR_UNAUTHORIZED", message: "Music access is required.", details: nil))
        return
      }
      let generation = playbackGeneration
      if call.method == "resume" { requestedPlayback = "playing" }
      do {
        let player = ApplicationMusicPlayer.shared
        if call.method == "next" {
          try await player.skipToNextEntry()
        } else if call.method == "previous" {
          try await player.skipToPreviousEntry()
        } else {
          try await player.play()
        }
        settlePlayback(player, after: generation)
        result(nil)
      } catch {
        settlePlayback(ApplicationMusicPlayer.shared, after: generation)
        result(FlutterError(code: "PLAYBACK_UNAVAILABLE", message: "Playback control failed.", details: nil))
      }
    case "seek":
      guard let arguments = call.arguments as? [String: Any],
        let seconds = arguments["seconds"] as? Double, seconds.isFinite, seconds >= 0
      else {
        result(FlutterError(code: "INVALID_POSITION", message: "A valid playback position is required.", details: nil))
        return
      }
      ApplicationMusicPlayer.shared.playbackTime = seconds
      result(nil)
    case "state":
      guard MusicAuthorization.currentStatus == .authorized else {
        retirePlayback()
        result(FlutterError(code: "INVALID_OR_UNAUTHORIZED", message: "Music access was revoked.", details: nil))
        return
      }
      let player = ApplicationMusicPlayer.shared
      let status: String
      switch player.state.playbackStatus {
      case .playing: status = "playing"
      case .paused: status = "paused"
      case .interrupted: status = "interrupted"
      case .seekingBackward: status = "seekingBackward"
      case .seekingForward: status = "seekingForward"
      case .stopped: status = "stopped"
      @unknown default: status = "stopped"
      }
      var state: [String: Any] = [
        "status": status,
        "position": max(0, player.playbackTime)
      ]
      if case .song(let song)? = player.queue.currentEntry?.item {
        state["id"] = song.id.rawValue
        state["duration"] = song.duration ?? 0
      }
      result(state)
    case "stop":
      retirePlayback()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @MainActor
  private func retirePlayback() {
    requestedPlayback = "stopped"
    playbackGeneration += 1
    ApplicationMusicPlayer.shared.stop()
    ApplicationMusicPlayer.shared.queue = .init(for: [Song]())
  }

  @MainActor
  private func settlePlayback(_ player: ApplicationMusicPlayer, after generation: Int) {
    // MusicKit commands suspend on the main actor. A stop/profile switch can
    // therefore run before play/skip completes; reapply the current intent so
    // the old command cannot resurrect audio afterwards. Skipping a paused
    // queue must also preserve its paused state.
    if generation != playbackGeneration && requestedPlayback == "stopped" {
      player.stop()
      player.queue = .init(for: [Song]())
    } else if requestedPlayback == "paused" {
      player.pause()
    }
  }

  @MainActor
  private func search(_ call: FlutterMethodCall, result: @escaping FlutterResult) async {
    guard MusicAuthorization.currentStatus == .authorized,
      let arguments = call.arguments as? [String: Any],
      let query = arguments["query"] as? String,
      !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      query.count <= 160
    else {
      result(
        FlutterError(
          code: "INVALID_OR_UNAUTHORIZED", message: "A granted MusicKit session and search query are required.",
          details: nil))
      return
    }
    do {
      var request = MusicCatalogSearchRequest(term: query, types: [Song.self])
      request.limit = 20
      let response = try await request.response()
      result(
        response.songs.map { song in
          [
            "id": song.id.rawValue,
            "title": song.title,
            "artist": song.artistName,
            "album": song.albumTitle ?? ""
          ] as [String: Any]
        })
    } catch {
      result(FlutterError(code: "CATALOG_UNAVAILABLE", message: "Apple Music catalog search failed.", details: nil))
    }
  }

  @MainActor
  private func canPlayCatalogContent(result: @escaping FlutterResult) async {
    guard MusicAuthorization.currentStatus == .authorized else {
      result(false)
      return
    }
    do {
      let subscription = try await MusicSubscription.current
      result(subscription.canPlayCatalogContent)
    } catch {
      result(
        FlutterError(
          code: "SUBSCRIPTION_UNAVAILABLE", message: "Apple Music subscription status is unavailable.", details: nil))
    }
  }

  @MainActor
  private func playCatalogItem(_ call: FlutterMethodCall, result: @escaping FlutterResult) async {
    guard MusicAuthorization.currentStatus == .authorized,
      let arguments = call.arguments as? [String: Any]
    else {
      result(
        FlutterError(
          code: "INVALID_OR_UNAUTHORIZED", message: "A granted MusicKit session and song id are required.",
          details: nil))
      return
    }
    let ids = (arguments["ids"] as? [String]) ?? (arguments["id"] as? String).map { [$0] } ?? []
    let start = arguments["start"] as? Int ?? 0
    guard !ids.isEmpty, ids.count <= 200, ids.allSatisfy({ !$0.isEmpty && $0.count <= 128 }),
      start >= 0, start < ids.count
    else {
      result(FlutterError(code: "INVALID_QUEUE", message: "A valid song queue is required.", details: nil))
      return
    }
    requestedPlayback = "playing"
    playbackGeneration += 1
    let generation = playbackGeneration
    do {
      let subscription = try await MusicSubscription.current
      guard subscription.canPlayCatalogContent else {
        result(
          FlutterError(
            code: "SUBSCRIPTION_REQUIRED", message: "An Apple Music subscription is required for catalog playback.",
            details: nil))
        return
      }
      var request = MusicCatalogResourceRequest<Song>(matching: \.id, memberOf: ids.map { MusicItemID($0) })
      request.limit = 200
      let response = try await request.response()
      let byID = Dictionary(uniqueKeysWithValues: response.items.map { ($0.id.rawValue, $0) })
      let songs = ids.compactMap { byID[$0] }
      guard songs.count == ids.count else {
        result(
          FlutterError(
            code: "SONG_NOT_FOUND", message: "The selected Apple Music item is no longer available.", details: nil))
        return
      }
      guard generation == playbackGeneration, MusicAuthorization.currentStatus == .authorized else {
        result(nil)
        return
      }
      let player = ApplicationMusicPlayer.shared
      player.queue = .init(for: songs, startingAt: songs[start])
      try await player.play()
      // Stop/profile changes can interleave while MusicKit prepares audio.
      settlePlayback(player, after: generation)
      result(nil)
    } catch {
      settlePlayback(ApplicationMusicPlayer.shared, after: generation)
      result(FlutterError(code: "PLAYBACK_UNAVAILABLE", message: "Apple Music could not start playback.", details: nil))
    }
  }
}
