import AVFoundation
import MediaPlayer
import UIKit

/// CarPlay owns the external video surface and transitions to audio when the vehicle requires it.
@available(iOS 27.0, *)
final class CarVideoPlayer {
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
    position: Int, playing: Bool,
    ready: @escaping (Bool) -> Void,
    event: @escaping (Int, Bool, String, Int?) -> Void
  ) {
    guard let item = player.currentItem else {
      ready(false)
      return
    }
    opening = ready
    guard configureAudio() else {
      finishOpening(false)
      return
    }
    registerRemoteCommands(event: event)
    observe(item: item, position: position, playing: playing, event: event)
    DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self] in self?.finishOpening(false) }
  }

  private func configureAudio() -> Bool {
    do {
      try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, policy: .longFormVideo)
      try AVAudioSession.sharedInstance().setActive(true)
      return true
    } catch {
      return false
    }
  }

  private func registerRemoteCommands(event: @escaping (Int, Bool, String, Int?) -> Void) {
    let center = session.remoteCommandCenter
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
  }

  private func register(
    _ command: MPRemoteCommand, _ action: @escaping (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus
  ) {
    command.isEnabled = true
    remotes.append((command, command.addTarget(handler: action)))
  }

  private func report(_ reason: String, event: @escaping (Int, Bool, String, Int?) -> Void) {
    guard !stopped, opening == nil else { return }
    if multipart {
      session.nowPlayingInfoCenter.nowPlayingInfo = [
        MPMediaItemPropertyTitle: title,
        MPMediaItemPropertyPlaybackDuration: Double(duration) / 1000,
        MPNowPlayingInfoPropertyElapsedPlaybackTime: Double(offset + position) / 1000,
        MPNowPlayingInfoPropertyPlaybackRate: player.rate
      ]
    }
    event(position, player.timeControlStatus == .paused, reason, nil)
  }

  private func observe(
    item: AVPlayerItem, position: Int, playing: Bool,
    event: @escaping (Int, Bool, String, Int?) -> Void
  ) {
    observeEnd(item: item, event: event)
    observer = player.addPeriodicTimeObserver(
      forInterval: CMTime(seconds: 10, preferredTimescale: 1), queue: .main,
      using: { [weak self] _ in self?.report("progress", event: event) })
    playbackStatus = player.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
      DispatchQueue.main.async { self?.report("progress", event: event) }
    }
    status = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
      DispatchQueue.main.async { self?.handleStatus(observedItem, position: position, playing: playing, event: event) }
    }
  }

  private func observeEnd(item: AVPlayerItem, event: @escaping (Int, Bool, String, Int?) -> Void) {
    for name in [AVPlayerItem.didPlayToEndTimeNotification, AVPlayerItem.failedToPlayToEndTimeNotification] {
      notifications.append(
        NotificationCenter.default.addObserver(forName: name, object: item, queue: .main) { [weak self] _ in
          guard let self else { return }
          if self.opening != nil {
            self.finishOpening(false)
          } else {
            self.report(name == AVPlayerItem.didPlayToEndTimeNotification ? "completed" : "failed", event: event)
          }
        })
    }
  }

  private func handleStatus(
    _ item: AVPlayerItem, position: Int, playing: Bool,
    event: @escaping (Int, Bool, String, Int?) -> Void
  ) {
    guard !stopped else { return }
    if item.status == .failed {
      if opening != nil { finishOpening(false) } else { report("failed", event: event) }
    } else if item.status == .readyToPlay, opening != nil {
      seekToStart(position, playing: playing, event: event)
    }
  }

  private func seekToStart(
    _ position: Int, playing: Bool,
    event: @escaping (Int, Bool, String, Int?) -> Void
  ) {
    player.seek(to: CMTime(value: Int64(position), timescale: 1000)) { [weak self] succeeded in
      DispatchQueue.main.async {
        guard let self, !self.stopped, self.opening != nil else { return }
        if succeeded {
          self.session.becomeActiveIfPossible(completion: nil)
          if playing { self.player.play() }
        }
        self.finishOpening(succeeded)
        if succeeded { self.report("progress", event: event) }
      }
    }
  }

  private func finishOpening(_ succeeded: Bool) {
    let reply = opening
    opening = nil
    reply?(succeeded)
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
