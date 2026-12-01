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

@objc(MusicCarSceneDelegate)
final class MusicCarSceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate, CPNowPlayingTemplateObserver,
  CPTabBarTemplateDelegate, CPSearchTemplateDelegate, CPSessionConfigurationDelegate
{
  private var controller: CPInterfaceController?
  private var artworkGeneration = 0
  private var searchGeneration = 0
  private lazy var configuration = CPSessionConfiguration(delegate: self)
  var supportsVideo: Bool {
    #if compiler(>=6.3)
      if #available(iOS 27.0, *) {
        return Bundle.main.object(forInfoDictionaryKey: "PleazyngCarVideoEnabled") as? String == "YES"
          && configuration.supportsVideoPlayback
      }
    #endif
    return false
  }
  private var initialPlayback = false
  private var rootInstalled = false

  private func enterNowPlaying() {
    guard let controller, controller.topTemplate !== CPNowPlayingTemplate.shared else { return }
    let template = CPNowPlayingTemplate.shared
    if controller.templates.contains(where: { $0 === template }) {
      controller.pop(to: template, animated: true, completion: nil)
    } else if controller.templates.count >= 5 {
      controller.popTemplate(animated: false) { ok, _ in
        if ok { controller.pushTemplate(template, animated: true, completion: nil) }
      }
    } else {
      controller.pushTemplate(template, animated: true, completion: nil)
    }
  }

  private func restoreInitialPlayback() {
    guard initialPlayback, rootInstalled, let playing = MusicCarBridge.shared.playback["playing"] as? Bool else {
      return
    }
    initialPlayback = false
    if playing { enterNowPlaying() }
  }

  func templateApplicationScene(
    _ templateApplicationScene: CPTemplateApplicationScene,
    didConnect interfaceController: CPInterfaceController
  ) {
    _ = (UIApplication.shared.delegate as? AppDelegate)?.ensureMusicEngine()
    initialPlayback = true
    rootInstalled = false
    controller = interfaceController
    CPNowPlayingTemplate.shared.add(self)
    configurePlayback()
    MusicCarBridge.shared.scene = self
    MusicCarBridge.shared.connection(true)
    refresh()
  }

  func templateApplicationScene(
    _ templateApplicationScene: CPTemplateApplicationScene,
    didDisconnect interfaceController: CPInterfaceController
  ) {
    artworkGeneration += 1
    CPNowPlayingTemplate.shared.remove(self)
    searchGeneration += 1
    rootInstalled = false
    initialPlayback = false
    tabs.removeAll()
    MusicCarBridge.shared.connection(false)
    MusicCarBridge.shared.scene = nil
    controller = nil
  }

  private var tabs: [ObjectIdentifier: String] = [:]
  private let pages = NSMapTable<CPListTemplate, NSString>.weakToStrongObjects()

  func refreshPlaybackList() {
    guard let controller else { return }
    let list =
      controller.topTemplate as? CPListTemplate ?? (controller.topTemplate as? CPTabBarTemplate)?.selectedTemplate
      as? CPListTemplate
    guard let list, let id = pages.object(forKey: list) as String?,
      ["home", "queue", "chapters", "bookmarks", "spoken"].contains(id)
    else { return }
    show(id: id, title: list.title ?? "Pleazyng", target: list)
  }

  func refreshCatalog() {
    guard MusicCarBridge.shared.ready, let controller, let bar = controller.rootTemplate as? CPTabBarTemplate
    else { refresh(); return }
    MusicCarBridge.shared.request("browse", ["id": "root"]) { [weak self, weak bar] value in
      guard let self, let bar, controller.rootTemplate === bar, MusicCarBridge.shared.ready else { return }
      let ids = (value as? [[String: Any]])?.compactMap { $0["id"] as? String }
      let tabIds = bar.templates.compactMap { self.tabs[ObjectIdentifier($0)] }
      guard ids == tabIds else { self.refresh(); return }
      if let list = controller.topTemplate as? CPListTemplate, let id = self.pages.object(forKey: list) {
        self.show(id: id as String, title: list.title ?? "Pleazyng", target: list)
      } else if controller.topTemplate === bar, let selected = bar.selectedTemplate {
        self.tabBarTemplate(bar, didSelect: selected)
      }
    }
  }

  func configurePlayback() {
    let bridge = MusicCarBridge.shared
    let snapshot = bridge.playback
    let template = CPNowPlayingTemplate.shared
    let actions = snapshot["actions"] as? [String: String] ?? [:]
    let spoken = snapshot["spoken"] as? Bool == true
    template.isUpNextButtonEnabled =
      bridge.ready && (spoken || snapshot["hasQueue"] as? Bool == true)
    let labels = snapshot["carLabels"] as? [String: String] ?? [:]
    template.upNextTitle = labels[spoken ? "upNext" : "queue"] ?? "Up Next"
    let symbols = [
      "rating": "star", "favorite": snapshot["favorite"] as? Bool == true ? "heart.fill" : "heart",
      "shuffle": "shuffle",
      "repeat": snapshot["repeatMode"] as? String == "one" ? "repeat.1" : "repeat",
      "radio": "dot.radiowaves.left.and.right", "bookmark": "bookmark", "speed": "speedometer",
      "back15": "gobackward.15", "forward30": "goforward.30"
    ]
    let order =
      spoken ? ["back15", "forward30", "speed", "bookmark"] : ["favorite", "rating", "shuffle", "repeat", "radio"]
    let buttons: [CPNowPlayingButton] = order.compactMap { action in
      guard bridge.ready, let label = actions[action], let symbol = symbols[action],
        let image = UIImage(systemName: symbol), let scope = snapshot["scope"], let revision = snapshot["revision"]
      else { return nil }
      image.accessibilityLabel = label
      let button = CPNowPlayingImageButton(image: image) { [weak self] _ in
        if action == "rating" { self?.show(id: "rating", title: label); return }
        bridge.request("transport", ["scope": scope, "revision": revision, "command": action]) { _ in }
      }
      button.isSelected =
        (action == "favorite" && snapshot["favorite"] as? Bool == true)
        || (action == "shuffle" && snapshot["shuffled"] as? Bool == true)
        || (action == "repeat" && snapshot["repeatMode"] as? String != "off")
      return button
    }
    template.updateNowPlayingButtons(buttons)
    restoreInitialPlayback()
  }

  func nowPlayingTemplateUpNextButtonTapped(_ nowPlayingTemplate: CPNowPlayingTemplate) {
    let spoken = MusicCarBridge.shared.playback["spoken"] as? Bool == true
    show(id: spoken ? "spokenControls" : "queue", title: nowPlayingTemplate.upNextTitle)
  }

  func tabBarTemplate(_ tabBarTemplate: CPTabBarTemplate, didSelect selectedTemplate: CPTemplate) {
    guard let list = selectedTemplate as? CPListTemplate, let id = tabs[ObjectIdentifier(list)] else { return }
    show(id: id, title: list.title ?? "Pleazyng", target: list)
  }

  func refresh() {
    artworkGeneration += 1
    guard let controller else { return }
    if !MusicCarBridge.shared.ready {
      searchGeneration += 1
      rootInstalled = false
      tabs.removeAll()
      configurePlayback()
      let item = CPListItem(
        text: NSLocalizedString("Open Pleazyng to unlock your music", comment: "CarPlay locked profile"),
        detailText: nil)
      item.isEnabled = false
      controller.setRootTemplate(
        CPListTemplate(title: "Pleazyng", sections: [CPListSection(items: [item])]), animated: false, completion: nil)
      return
    }
    show(id: "root", title: "Pleazyng", root: true)
  }

  private func loadArtwork(_ rows: [(String, CPListItem)], generation: Int, scale: CGFloat) {
    // CPListItem.setImage accepts a display-ready image. Bound both the
    // bridge payload and concurrent work; no media URL enters the native list.
    let size = min(
      256,
      max(
        32,
        Int(
          ceil(
            max(
              CPListItem.maximumImageSize.width, CPListItem.maximumImageSize.height) * scale))))
    weak var scene = self
    var cursor = 0
    var active = 0
    func pump() {
      guard let scene, generation == scene.artworkGeneration, scene.controller != nil else { return }
      while active < 3, cursor < rows.count {
        let (id, item) = rows[cursor]
        cursor += 1
        active += 1
        MusicCarBridge.shared.request("artwork", ["id": id, "size": size]) { [weak scene, weak item] value in
          guard let scene, generation == scene.artworkGeneration, scene.controller != nil else { return }
          if let data = value as? FlutterStandardTypedData, data.data.count <= 512 * 1024,
            let image = UIImage(data: data.data, scale: scale)
          {
            item?.setImage(image)
          }
          active -= 1
          pump()
        }
      }
    }
    pump()
  }

  func searchTemplate(
    _ searchTemplate: CPSearchTemplate, updatedSearchText searchText: String,
    completionHandler: @escaping ([CPListItem]) -> Void
  ) {
    searchGeneration += 1
    let generation = searchGeneration
    let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { completionHandler([]); return }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self, weak searchTemplate] in
      guard let self, let searchTemplate, self.searchGeneration == generation,
        self.controller?.topTemplate === searchTemplate
      else { completionHandler([]); return }
      MusicCarBridge.shared.request("search", ["query": query]) { [weak self] value in
        guard self?.searchGeneration == generation, self?.controller?.topTemplate === searchTemplate,
          let rows = value as? [[String: Any]]
        else { completionHandler([]); return }
        completionHandler(
          rows.prefix(CPListTemplate.maximumItemCount).map { row in
            let item = CPListItem(text: row["title"] as? String, detailText: row["subtitle"] as? String)
            item.userInfo = row
            return item
          })
      }
    }
  }

  func searchTemplate(
    _ searchTemplate: CPSearchTemplate, selectedResult item: CPListItem,
    completionHandler: @escaping () -> Void
  ) {
    guard let row = item.userInfo as? [String: Any] else { completionHandler(); return }
    select(row, done: completionHandler)
  }

  private func select(_ row: [String: Any], done: @escaping () -> Void) {
    guard let id = row["id"] as? String, let title = row["title"] as? String, let controller else { done(); return }
    let labels = MusicCarBridge.shared.playback["carLabels"] as? [String: String] ?? [:]
    if row["video"] as? Bool == true {
      guard supportsVideo else { done(); return }
      MusicCarBridge.shared.request("videoStart", ["id": id]) { [weak self] value in
        if !(value as? Bool ?? false), let self, self.controller === controller {
          let close = CPAlertAction(title: labels["close"] ?? "Close", style: .cancel) { _ in
            controller.dismissTemplate(animated: true, completion: nil)
          }
          controller.presentTemplate(
            CPAlertTemplate(titleVariants: [labels["unavailable"] ?? "Media unavailable"], actions: [close]),
            animated: true, completion: nil)
        }
        done()
      }
      return
    }
    if let action = row["guest"] as? String {
      var arguments = row
      arguments["action"] = action
      MusicCarBridge.shared.request("guestAction", arguments) { [weak self] value in
        guard let self, self.controller === controller else { done(); return }
        if action == "invite", let url = value as? String,
          let filter = CIFilter(name: "CIQRCodeGenerator")
        {
          filter.setValue(Data(url.utf8), forKey: "inputMessage")
          filter.setValue("M", forKey: "inputCorrectionLevel")
          if let code = filter.outputImage {
            let bordered = code.composited(
              over: CIImage(color: .white).cropped(to: code.extent.insetBy(dx: -4, dy: -4)))
            let output = bordered.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
            if let cg = CIContext().createCGImage(output, from: output.extent) {
              let image = UIImage(cgImage: cg)
              let qr = CPListImageRowItem(text: title, images: [image])
              let page = CPListTemplate(title: title, sections: [CPListSection(items: [qr])])
              controller.pushTemplate(page, animated: true, completion: nil)
            }
          }
        } else if value as? Bool == true {
          self.show(id: "guest", title: title, target: controller.topTemplate as? CPListTemplate)
        } else {
          let retry = CPAlertAction(title: labels["retry"] ?? "Retry", style: .default) { _ in
            controller.dismissTemplate(animated: true) { ok, _ in if ok { self.select(row, done: {}) } }
          }
          let close = CPAlertAction(title: labels["close"] ?? "Close", style: .cancel) { _ in
            controller.dismissTemplate(animated: true, completion: nil)
          }
          controller.presentTemplate(
            CPAlertTemplate(titleVariants: [labels["unavailable"] ?? "Unavailable"], actions: [retry, close]),
            animated: true, completion: nil)
        }
        done()
      }
      return
    }
    guard row["playable"] as? Bool == true else { show(id: id, title: title); done(); return }
    func play(_ queue: String? = nil) {
      var arguments: [String: Any] = ["id": id]
      if let queue { arguments["queue"] = queue }
      MusicCarBridge.shared.request("playItem", arguments) { [weak self] value in
        guard let self, self.controller === controller else { return }
        if value as? Bool == true {
          if row["quiet"] as? Bool == true, let list = controller.topTemplate as? CPListTemplate {
            self.show(id: "rating", title: list.title ?? "", target: list)
          } else if queue == nil {
            self.enterNowPlaying()
          }
        } else {
          let alert = CPAlertTemplate(
            titleVariants: [labels["unavailable"] ?? "Media unavailable"],
            actions: [
              CPAlertAction(title: labels["retry"] ?? "Retry", style: .default) { _ in
                controller.dismissTemplate(animated: true) { ok, _ in if ok { play(queue) } }
              },
              CPAlertAction(title: labels["close"] ?? "Close", style: .cancel) { _ in
                controller.dismissTemplate(animated: true, completion: nil)
              }
            ])
          controller.presentTemplate(alert, animated: true, completion: nil)
        }
      }
    }
    let queued = row["queuedSpoken"] as? Bool == true
    if queued || ["podcast", "audiobook"].contains(row["kind"] as? String ?? "") && row["quickResume"] as? Bool != true
    {
      func action(_ name: String, _ queue: String?) -> CPAlertAction {
        CPAlertAction(title: name, style: .default) { _ in
          controller.dismissTemplate(animated: true) { ok, _ in if ok { play(queue) } }
        }
      }
      var actions = [action(labels["playNow"] ?? "Play now", nil)]
      if queued {
        actions.append(action(labels["remove"] ?? "Remove", "remove"))
      } else {
        actions.append(action(labels["next"] ?? "Play next", "next"))
        actions.append(action(labels["later"] ?? "Add to queue", "later"))
      }
      let sheet = CPActionSheetTemplate(
        title: title, message: nil,
        actions: actions + [
          CPAlertAction(title: labels["close"] ?? "Close", style: .cancel) { _ in
            controller.dismissTemplate(animated: true, completion: nil)
          }
        ])
      controller.presentTemplate(sheet, animated: true, completion: nil)
    } else {
      play()
    }
    done()
  }

  private func show(id: String, title: String, root: Bool = false, target: CPListTemplate? = nil, offset: Int = 0) {
    artworkGeneration += 1
    let generation = artworkGeneration
    let previous = controller?.topTemplate
    MusicCarBridge.shared.request("browse", ["id": id]) { [weak self] value in
      guard let self, generation == self.artworkGeneration, let controller = self.controller else { return }
      guard
        root || controller.topTemplate === previous
          || (target != nil
            && (controller.rootTemplate as? CPTabBarTemplate)?.templates.contains(where: { $0 === target }) == true)
      else { return }
      let labels = MusicCarBridge.shared.playback["carLabels"] as? [String: String] ?? [:]
      if root, let rows = value as? [[String: Any]], !rows.isEmpty {
        self.tabs.removeAll()
        let symbols = ["home": "house", "music": "music.note", "spoken": "waveform", "downloads": "arrow.down.circle"]
        let lists: [CPListTemplate] = rows.prefix(CPTabBarTemplate.maximumTabCount).compactMap { row in
          guard let id = row["id"] as? String, let name = row["title"] as? String else { return nil }
          let list = CPListTemplate(title: name, sections: [])
          if #available(iOS 27.0, *), let icon = UIImage(systemName: "magnifyingglass") {
            icon.accessibilityLabel = labels["search"] ?? "Search"
            list.trailingNavigationBarButtons = [
              CPBarButton(image: icon) { [weak self] _ in
                let search = CPSearchTemplate()
                search.delegate = self
                self?.controller?.pushTemplate(search, animated: true, completion: nil)
              }
            ]
          }
          list.tabTitle = name
          list.tabImage = UIImage(systemName: symbols[id] ?? "list.bullet")
          list.emptyViewTitleVariants = [labels["loading"] ?? "Loading…"]
          self.tabs[ObjectIdentifier(list)] = id
          return list
        }
        guard !lists.isEmpty else { return }
        let bar = CPTabBarTemplate(templates: lists)
        bar.delegate = self
        controller.setRootTemplate(bar, animated: false) { [weak self] ok, _ in
          if ok, let self, let first = lists.first {
            self.rootInstalled = true
            self.tabBarTemplate(bar, didSelect: bar.selectedTemplate ?? first)
            self.restoreInitialPlayback()
          }
        }
        return
      }
      let rows = value as? [[String: Any]] ?? []
      var artworkRows: [(String, CPListItem)] = []
      let limit = max(1, CPListTemplate.maximumItemCount)
      let hasMore = rows.count - offset > limit && limit > 1
      let pageSize = hasMore ? limit - 1 : limit
      let items: [CPListItem] = rows.dropFirst(offset).prefix(pageSize).compactMap { row in
        guard let id = row["id"] as? String, let title = row["title"] as? String else { return nil }
        let item = CPListItem(text: title, detailText: row["subtitle"] as? String)
        #if compiler(>=6.3)
          if #available(iOS 27.0, *), self.supportsVideo, row["video"] as? Bool == true {
            item.playbackConfiguration = CPPlaybackConfiguration(
              preferredPresentation: .video, playbackAction: .play,
              elapsedTime: CMTime(value: Int64(row["elapsed"] as? Int ?? 0), timescale: 1000),
              duration: CMTime(value: Int64(row["duration"] as? Int ?? 0), timescale: 1000))
          }
        #endif
        if row["artwork"] as? Bool == true { artworkRows.append((id, item)) }
        item.handler = { [weak self] _, done in
          guard let self else { done(); return }
          self.select(row, done: done)
        }
        return item
      }
      var displayed = items
      if hasMore {
        let more = CPListItem(text: labels["more"] ?? "More", detailText: nil)
        more.handler = { [weak self] _, done in
          self?.show(
            id: id, title: title,
            target: (self?.controller?.topTemplate as? CPListTemplate)
              ?? (self?.controller?.topTemplate as? CPTabBarTemplate)?.selectedTemplate as? CPListTemplate,
            offset: offset + pageSize)
          done()
        }
        displayed.append(more)
      }
      if !(value is [[String: Any]]) {
        let retry = CPListItem(
          text: labels["retry"] ?? "Retry", detailText: labels["unavailable"] ?? "Library unavailable")
        retry.handler = { [weak self] _, done in
          self?.show(id: id, title: title, root: root, target: self?.controller?.topTemplate as? CPListTemplate)
          done()
        }
        displayed = [retry]
      }
      let template = CPListTemplate(title: title, sections: [CPListSection(items: displayed)])
      template.emptyViewTitleVariants = [labels["empty"] ?? "No items"]
      self.pages.setObject(id as NSString, forKey: target ?? template)
      if let target {
        target.emptyViewTitleVariants = [labels["empty"] ?? "No items"]
        target.updateSections(template.sections)
      } else if root {
        controller.setRootTemplate(template, animated: false, completion: nil)
      } else if id.hasPrefix("page:") || id.hasPrefix("audiobookPage:") || id.hasPrefix("downloadBookPage:")
        || controller.templates.count >= 5, let current = controller.topTemplate as? CPListTemplate
      {
        // Pagination updates the current level instead of exhausting CarPlay's
        // template stack after a few pages of a large music library.
        self.pages.setObject(id as NSString, forKey: current)
        current.updateSections(template.sections)
      } else {
        controller.pushTemplate(template, animated: true, completion: nil)
      }
      self.loadArtwork(artworkRows, generation: generation, scale: controller.carTraitCollection.displayScale)
    }
  }
}
