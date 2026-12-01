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

/// Siri resolves through the unlocked profile's catalog. Identifiers are
/// ephemeral, profile-qualified catalog references, never server credentials.
/// A cold/locked session reports that the app must open; it cannot bypass PINs.
final class MusicPlayIntentHandler: NSObject, INPlayMediaIntentHandling {
  func resolveMediaItems(
    for intent: INPlayMediaIntent,
    with completion: @escaping ([INPlayMediaMediaItemResolutionResult]) -> Void
  ) {
    DispatchQueue.main.async {
      self.resolve(intent, completion: completion)
    }
  }

  private func resolve(
    _ intent: INPlayMediaIntent,
    completion: @escaping ([INPlayMediaMediaItemResolutionResult]) -> Void
  ) {
    guard MusicCarBridge.shared.ready else {
      completion([INPlayMediaMediaItemResolutionResult(mediaItemResolutionResult: .unsupported())])
      return
    }
    if intent.resumePlayback == true {
      completion([INPlayMediaMediaItemResolutionResult(mediaItemResolutionResult: .notRequired())])
      return
    }
    if let selected = intent.mediaItems?.first, isResolvable(selected) {
      completion(INPlayMediaMediaItemResolutionResult.successes(with: [selected]))
      return
    }
    resolveSearch(intent, completion: completion)
  }

  private func isResolvable(_ item: INMediaItem) -> Bool {
    let prefixes = [
      "item:", "audiobook:", "serverRadio:", "genre:", "downloadMix:",
      "similar:", "favorites:", "station:", "recipe:"
    ]
    return prefixes.contains { item.identifier?.hasPrefix($0) == true }
  }

  private func resolveSearch(
    _ intent: INPlayMediaIntent,
    completion: @escaping ([INPlayMediaMediaItemResolutionResult]) -> Void
  ) {
    let search = intent.mediaSearch
    let genre = search?.genreNames?.count == 1 ? search?.genreNames?.first : nil
    let similar = search?.reference == .currentlyPlaying && search?.sortOrder == .recommended
    guard let name = search?.mediaName ?? genre ?? (similar ? "More like this" : nil),
      !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else {
      completion([INPlayMediaMediaItemResolutionResult(mediaItemResolutionResult: .needsValue())])
      return
    }
    let arguments = searchArguments(intent, name: name, genre: genre, similar: similar)
    MusicCarBridge.shared.request("resolveVoice", arguments) { value in
      let items = Self.mediaItems(value)
      let result: INPlayMediaMediaItemResolutionResult
      if items.count == 1 {
        result = .success(with: items[0])
      } else if items.isEmpty {
        result = .unsupported()
      } else {
        result = .disambiguation(with: items)
      }
      completion([INPlayMediaMediaItemResolutionResult(mediaItemResolutionResult: result)])
    }
  }

  private func searchArguments(
    _ intent: INPlayMediaIntent,
    name: String,
    genre: String?,
    similar: Bool
  ) -> [String: Any] {
    var arguments: [String: Any] = ["query": name]
    if let artist = intent.mediaSearch?.artistName { arguments["artist"] = artist }
    if intent.mediaSearch?.sortOrder == .newest { arguments["latest"] = true }
    if let album = intent.mediaSearch?.albumName { arguments["album"] = album }
    if let kind = mediaKind(intent.mediaSearch?.mediaType) { arguments["kind"] = kind }
    if genre != nil && intent.mediaSearch?.mediaName == nil { arguments["kind"] = "genre" }
    if similar { arguments["similar"] = true }
    return arguments
  }

  private func mediaKind(_ mediaType: INMediaItemType?) -> String? {
    switch mediaType {
    case .song: return "track"
    case .podcastShow: return "show"
    case .podcastEpisode: return "podcast"
    case .audioBook: return "audiobook"
    case .album: return "album"
    case .artist: return "artist"
    case .playlist: return "playlist"
    case .radioStation: return "station"
    default: return nil
    }
    return "track"
  }

  private static func mediaItems(_ value: Any?) -> [INMediaItem] {
    (value as? [[String: Any]] ?? []).compactMap { row in
      guard let id = row["id"] as? String, let title = row["title"] as? String else { return nil }
      let type: INMediaItemType =
        switch row["kind"] as? String {
        case "album": .album
        case "artist": .artist
        case "station": .radioStation
        case "audiobook": .audioBook
        case "podcast": .podcastEpisode
        case "playlist": .playlist
        default: .song
        }
      return INMediaItem(identifier: id, title: title, type: type, artwork: nil, artist: row["subtitle"] as? String)
    }
  }

  func confirm(intent: INPlayMediaIntent, completion: @escaping (INPlayMediaIntentResponse) -> Void) {
    DispatchQueue.main.async {
      completion(
        INPlayMediaIntentResponse(
          code: MusicCarBridge.shared.ready ? .ready : .failureRequiringAppLaunch,
          userActivity: nil))
    }
  }

  func handle(intent: INPlayMediaIntent, completion: @escaping (INPlayMediaIntentResponse) -> Void) {
    DispatchQueue.main.async {
      guard MusicCarBridge.shared.ready else {
        completion(INPlayMediaIntentResponse(code: .failureRequiringAppLaunch, userActivity: nil))
        return
      }
      let finish: (Any?) -> Void = { result in
        completion(INPlayMediaIntentResponse(code: result as? Bool == true ? .success : .failure, userActivity: nil))
      }
      if intent.resumePlayback == true {
        MusicCarBridge.shared.request("play", [:], completion: finish)
      } else if let id = intent.mediaItems?.first?.identifier {
        var args: [String: Any] = ["id": id, "shuffle": intent.playShuffled == true]
        switch intent.playbackRepeatMode {
        case .one: args["repeat"] = "one"
        case .all: args["repeat"] = "all"
        default: break
        }
        switch intent.playbackQueueLocation {
        case .next: args["queue"] = "next"
        case .later: args["queue"] = "later"
        default: break
        }
        MusicCarBridge.shared.request("playItem", args, completion: finish)
      } else {
        completion(INPlayMediaIntentResponse(code: .failure, userActivity: nil))
      }
    }
  }
}
