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
      guard MusicCarBridge.shared.ready else {
        completion([INPlayMediaMediaItemResolutionResult(mediaItemResolutionResult: .unsupported())])
        return
      }
      if intent.resumePlayback == true {
        completion([INPlayMediaMediaItemResolutionResult(mediaItemResolutionResult: .notRequired())])
        return
      }
      if let selected = intent.mediaItems?.first,
        (selected.identifier?.hasPrefix("item:") == true || selected.identifier?.hasPrefix("audiobook:") == true
          || selected.identifier?.hasPrefix("serverRadio:") == true
          || selected.identifier?.hasPrefix("genre:") == true || selected.identifier?.hasPrefix("downloadMix:") == true
          || selected.identifier?.hasPrefix("similar:") == true
          || selected.identifier?.hasPrefix("favorites:") == true
          || selected.identifier?.hasPrefix("station:") == true || selected.identifier?.hasPrefix("recipe:") == true)
      {
        // The play command revalidates this identifier against the active map.
        completion(INPlayMediaMediaItemResolutionResult.successes(with: [selected]))
        return
      }
      let search = intent.mediaSearch
      let genre = search?.genreNames?.count == 1 ? search?.genreNames?.first : nil
      let similar = search?.reference == .currentlyPlaying && search?.sortOrder == .recommended
      guard let name = search?.mediaName ?? genre ?? (similar ? "More like this" : nil),
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else {
        completion([INPlayMediaMediaItemResolutionResult(mediaItemResolutionResult: .needsValue())])
        return
      }
      var args: [String: Any] = ["query": name]
      if let artist = intent.mediaSearch?.artistName { args["artist"] = artist }
      if intent.mediaSearch?.sortOrder == .newest { args["latest"] = true }
      if let album = intent.mediaSearch?.albumName { args["album"] = album }
      switch intent.mediaSearch?.mediaType {
      case .song: args["kind"] = "track"
      case .podcastShow: args["kind"] = "show"
      case .podcastEpisode: args["kind"] = "podcast"
      case .audioBook: args["kind"] = "audiobook"
      case .album: args["kind"] = "album"
      case .artist: args["kind"] = "artist"
      case .playlist: args["kind"] = "playlist"
      case .radioStation: args["kind"] = "station"
      default: break
      }
      if genre != nil && search?.mediaName == nil { args["kind"] = "genre" }
      if similar { args["similar"] = true }
      MusicCarBridge.shared.request("resolveVoice", args) { value in
        let items: [INMediaItem] = (value as? [[String: Any]] ?? []).compactMap { row in
          guard let id = row["id"] as? String, let title = row["title"] as? String else { return nil }
          let type: INMediaItemType =
            row["kind"] as? String == "album"
            ? .album
            : row["kind"] as? String == "artist"
              ? .artist
              : row["kind"] as? String == "station"
                ? .radioStation
                : row["kind"] as? String == "audiobook"
                  ? .audioBook
                  : row["kind"] as? String == "podcast"
                    ? .podcastEpisode
                    : row["kind"] as? String == "playlist" ? .playlist : .song
          return INMediaItem(
            identifier: id, title: title, type: type, artwork: nil,
            artist: row["subtitle"] as? String)
        }
        if items.count == 1 {
          completion(INPlayMediaMediaItemResolutionResult.successes(with: items))
        } else if items.isEmpty {
          completion([INPlayMediaMediaItemResolutionResult(mediaItemResolutionResult: .unsupported())])
        } else {
          completion([INPlayMediaMediaItemResolutionResult(mediaItemResolutionResult: .disambiguation(with: items))])
        }
      }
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
