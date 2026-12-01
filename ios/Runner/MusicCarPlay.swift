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

typealias MusicCarSceneProtocols = CPTemplateApplicationSceneDelegate & CPNowPlayingTemplateObserver
  & CPTabBarTemplateDelegate & CPSearchTemplateDelegate & CPSessionConfigurationDelegate

@objc(MusicCarSceneDelegate)
final class MusicCarSceneDelegate: UIResponder, MusicCarSceneProtocols {
  var controller: CPInterfaceController?
  var artworkGeneration = 0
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
  var rootInstalled = false

  func enterNowPlaying() {
    guard let controller, controller.topTemplate !== CPNowPlayingTemplate.shared else { return }
    let template = CPNowPlayingTemplate.shared
    if controller.templates.contains(where: { $0 === template }) {
      controller.pop(to: template, animated: true, completion: nil)
    } else if controller.templates.count >= 5 {
      controller.popTemplate(animated: false) { succeeded, _ in
        if succeeded { controller.pushTemplate(template, animated: true, completion: nil) }
      }
    } else {
      controller.pushTemplate(template, animated: true, completion: nil)
    }
  }

  func restoreInitialPlayback() {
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

  var tabs: [ObjectIdentifier: String] = [:]
  let pages = NSMapTable<CPListTemplate, NSString>.weakToStrongObjects()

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

  func loadArtwork(_ rows: [(String, CPListItem)], generation: Int, scale: CGFloat) {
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
          if let image = self.image(from: value, scale: scale) {
            item?.setImage(image)
          }
          active -= 1
          pump()
        }
      }
    }
    pump()
  }

  private func image(from value: Any?, scale: CGFloat) -> UIImage? {
    guard let data = value as? FlutterStandardTypedData, data.data.count <= 512 * 1024 else { return nil }
    return UIImage(data: data.data, scale: scale)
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

}
