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
    case "stop":
      ApplicationMusicPlayer.shared.stop()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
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
      let arguments = call.arguments as? [String: Any],
      let songID = arguments["id"] as? String,
      !songID.isEmpty,
      songID.count <= 128
    else {
      result(
        FlutterError(
          code: "INVALID_OR_UNAUTHORIZED", message: "A granted MusicKit session and song id are required.",
          details: nil))
      return
    }
    do {
      let subscription = try await MusicSubscription.current
      guard subscription.canPlayCatalogContent else {
        result(
          FlutterError(
            code: "SUBSCRIPTION_REQUIRED", message: "An Apple Music subscription is required for catalog playback.",
            details: nil))
        return
      }
      let request = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID(songID))
      let response = try await request.response()
      guard let song = response.items.first else {
        result(
          FlutterError(
            code: "SONG_NOT_FOUND", message: "The selected Apple Music item is no longer available.", details: nil))
        return
      }
      let player = ApplicationMusicPlayer.shared
      player.queue = .init(for: [song])
      try await player.play()
      result(nil)
    } catch {
      result(FlutterError(code: "PLAYBACK_UNAVAILABLE", message: "Apple Music could not start playback.", details: nil))
    }
  }
}
