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

extension MusicCarSceneDelegate {
  func select(_ row: [String: Any], done: @escaping () -> Void) {
    guard let id = row["id"] as? String, let title = row["title"] as? String, let controller else { done(); return }
    let labels = MusicCarBridge.shared.playback["carLabels"] as? [String: String] ?? [:]
    if row["video"] as? Bool == true {
      startVideo(id, controller: controller, labels: labels, done: done)
    } else if let guestAction = row["guest"] as? String {
      var guestRow = row
      guestRow["action"] = guestAction
      startGuest(guestRow, title: title, controller: controller, labels: labels, done: done)
    } else if row["playable"] as? Bool == true {
      playSelected(row, id: id, title: title, controller: controller, labels: labels)
      done()
    } else {
      show(id: id, title: title)
      done()
    }
  }

  private func startVideo(
    _ id: String, controller: CPInterfaceController, labels: [String: String], done: @escaping () -> Void
  ) {
    guard supportsVideo else { done(); return }
    MusicCarBridge.shared.request("videoStart", ["id": id]) { [weak self] value in
      if !(value as? Bool ?? false), let self, self.controller === controller {
        let close = CPAlertAction(title: labels["close"] ?? "Close", style: .cancel) { _ in
          controller.dismissTemplate(animated: true, completion: nil)
        }
        let alert = CPAlertTemplate(titleVariants: [labels["unavailable"] ?? "Media unavailable"], actions: [close])
        controller.presentTemplate(alert, animated: true, completion: nil)
      }
      done()
    }
  }

  private func startGuest(
    _ row: [String: Any], title: String, controller: CPInterfaceController,
    labels: [String: String], done: @escaping () -> Void
  ) {
    let action = row["guest"] as? String ?? ""
    MusicCarBridge.shared.request("guestAction", row) { [weak self] value in
      guard let self, self.controller === controller else { done(); return }
      if action == "invite", let url = value as? String {
        showInvite(url, title: title, controller: controller)
      } else if value as? Bool == true {
        show(id: "guest", title: title, target: controller.topTemplate as? CPListTemplate)
      } else {
        let retry = CPAlertAction(title: labels["retry"] ?? "Retry", style: .default) { [weak self] _ in
          controller.dismissTemplate(animated: true) { dismissed, _ in
            if dismissed { self?.select(row, done: {}) }
          }
        }
        let close = CPAlertAction(title: labels["close"] ?? "Close", style: .cancel) { _ in
          controller.dismissTemplate(animated: true, completion: nil)
        }
        let alert = CPAlertTemplate(titleVariants: [labels["unavailable"] ?? "Unavailable"], actions: [retry, close])
        controller.presentTemplate(alert, animated: true, completion: nil)
      }
      done()
    }
  }

  private func showInvite(_ url: String, title: String, controller: CPInterfaceController) {
    guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return }
    filter.setValue(Data(url.utf8), forKey: "inputMessage")
    filter.setValue("M", forKey: "inputCorrectionLevel")
    guard let code = filter.outputImage else { return }
    let bordered = code.composited(over: CIImage(color: .white).cropped(to: code.extent.insetBy(dx: -4, dy: -4)))
    let output = bordered.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
    guard let barcodeImage = CIContext().createCGImage(output, from: output.extent) else { return }
    let qrItem = CPListImageRowItem(text: title, images: [UIImage(cgImage: barcodeImage)])
    let page = CPListTemplate(title: title, sections: [CPListSection(items: [qrItem])])
    controller.pushTemplate(page, animated: true, completion: nil)
  }

  private func playSelected(
    _ row: [String: Any], id: String, title: String, controller: CPInterfaceController, labels: [String: String]
  ) {
    let needsQueueChoice =
      row["queuedSpoken"] as? Bool == true
      || (["podcast", "audiobook"].contains(row["kind"] as? String ?? "")
        && row["quickResume"] as? Bool != true)
    if needsQueueChoice {
      showQueueChoices(row, title: title, controller: controller, labels: labels)
    } else {
      playItem(row, id: id, controller: controller, labels: labels)
    }
  }

  private func showQueueChoices(
    _ row: [String: Any], title: String, controller: CPInterfaceController, labels: [String: String]
  ) {
    let queued = row["queuedSpoken"] as? Bool == true
    var actions = [queueAction(labels["playNow"] ?? "Play now", row, controller, labels, nil)]
    if queued {
      actions.append(queueAction(labels["remove"] ?? "Remove", row, controller, labels, "remove"))
    } else {
      actions.append(queueAction(labels["next"] ?? "Play next", row, controller, labels, "next"))
      actions.append(queueAction(labels["later"] ?? "Add to queue", row, controller, labels, "later"))
    }
    actions.append(
      CPAlertAction(title: labels["close"] ?? "Close", style: .cancel) { _ in
        controller.dismissTemplate(animated: true, completion: nil)
      })
    controller.presentTemplate(
      CPActionSheetTemplate(title: title, message: nil, actions: actions), animated: true, completion: nil)
  }

  private func queueAction(
    _ title: String, _ row: [String: Any], _ controller: CPInterfaceController,
    _ labels: [String: String], _ queue: String?
  ) -> CPAlertAction {
    CPAlertAction(title: title, style: .default) { [weak self] _ in
      controller.dismissTemplate(animated: true) { dismissed, _ in
        guard dismissed, let id = row["id"] as? String else { return }
        self?.playItem(row, id: id, controller: controller, labels: labels, queue: queue)
      }
    }
  }

  private func playItem(
    _ row: [String: Any], id: String, controller: CPInterfaceController,
    labels: [String: String], queue: String? = nil
  ) {
    var arguments: [String: Any] = ["id": id]
    if let queue { arguments["queue"] = queue }
    MusicCarBridge.shared.request("playItem", arguments) { [weak self] value in
      guard let self, self.controller === controller else { return }
      guard value as? Bool == true else {
        let close = CPAlertAction(title: labels["close"] ?? "Close", style: .cancel) { _ in
          controller.dismissTemplate(animated: true, completion: nil)
        }
        let alert = CPAlertTemplate(titleVariants: [labels["unavailable"] ?? "Media unavailable"], actions: [close])
        controller.presentTemplate(alert, animated: true, completion: nil)
        return
      }
      if row["quiet"] as? Bool == true, let list = controller.topTemplate as? CPListTemplate {
        show(id: "rating", title: list.title ?? "", target: list)
      } else if queue == nil {
        enterNowPlaying()
      }
    }
  }

  func show(id: String, title: String, root: Bool = false, target: CPListTemplate? = nil, offset: Int = 0) {
    artworkGeneration += 1
    let generation = artworkGeneration
    let previous = controller?.topTemplate
    MusicCarBridge.shared.request("browse", ["id": id]) { [weak self] value in
      guard let self, generation == self.artworkGeneration, let controller = self.controller else { return }
      guard self.requestIsCurrent(root: root, previous: previous, target: target, controller: controller) else {
        return
      }
      let request = BrowseRequest(
        id: id, title: title, root: root, target: target, offset: offset,
        generation: generation, controller: controller)
      self.renderBrowse(value, request: request)
    }
  }

  private struct BrowseRequest {
    let id: String
    let title: String
    let root: Bool
    let target: CPListTemplate?
    let offset: Int
    let generation: Int
    let controller: CPInterfaceController
  }

  private func requestIsCurrent(
    root: Bool, previous: CPTemplate?, target: CPListTemplate?, controller: CPInterfaceController
  ) -> Bool {
    if root || controller.topTemplate === previous { return true }
    guard let target, let tabBar = controller.rootTemplate as? CPTabBarTemplate else { return false }
    return tabBar.templates.contains { $0 === target }
  }

  private func renderBrowse(_ value: Any?, request: BrowseRequest) {
    let labels = MusicCarBridge.shared.playback["carLabels"] as? [String: String] ?? [:]
    if request.root, let rows = value as? [[String: Any]], !rows.isEmpty {
      installTabs(rows, labels: labels, controller: request.controller)
      return
    }
    showRows(value, request: request, labels: labels)
  }

  private func installTabs(_ rows: [[String: Any]], labels: [String: String], controller: CPInterfaceController) {
    tabs.removeAll()
    let icons = ["home": "house", "music": "music.note", "spoken": "waveform", "downloads": "arrow.down.circle"]
    let lists = rows.prefix(CPTabBarTemplate.maximumTabCount).compactMap { makeTab($0, icons: icons, labels: labels) }
    guard !lists.isEmpty else { return }
    let bar = CPTabBarTemplate(templates: lists)
    bar.delegate = self
    controller.setRootTemplate(bar, animated: false) { [weak self] succeeded, _ in
      guard succeeded, let self, let first = lists.first else { return }
      self.rootInstalled = true
      self.tabBarTemplate(bar, didSelect: bar.selectedTemplate ?? first)
      self.restoreInitialPlayback()
    }
  }

  private func makeTab(_ row: [String: Any], icons: [String: String], labels: [String: String]) -> CPListTemplate? {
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
    list.tabImage = UIImage(systemName: icons[id] ?? "list.bullet")
    list.emptyViewTitleVariants = [labels["loading"] ?? "Loading…"]
    tabs[ObjectIdentifier(list)] = id
    return list
  }

  private func showRows(_ value: Any?, request: BrowseRequest, labels: [String: String]) {
    let rows = value as? [[String: Any]] ?? []
    let limit = max(1, CPListTemplate.maximumItemCount)
    let hasMore = rows.count - request.offset > limit && limit > 1
    let pageSize = hasMore ? limit - 1 : limit
    let prepared = makeItems(rows.dropFirst(request.offset).prefix(pageSize), labels: labels)
    var displayed = prepared.items
    if hasMore {
      displayed.append(
        moreItem(id: request.id, title: request.title, offset: request.offset + pageSize, labels: labels))
    }
    if !(value is [[String: Any]]) {
      displayed = [retryItem(id: request.id, title: request.title, root: request.root, labels: labels)]
    }
    let template = CPListTemplate(title: request.title, sections: [CPListSection(items: displayed)])
    template.emptyViewTitleVariants = [labels["empty"] ?? "No items"]
    installList(
      template, id: request.id, root: request.root, target: request.target, controller: request.controller)
    loadArtwork(
      prepared.artwork, generation: request.generation,
      scale: request.controller.carTraitCollection.displayScale)
  }

  private struct PreparedItems {
    let items: [CPListItem]
    let artwork: [(String, CPListItem)]
  }

  private func makeItems(_ rows: ArraySlice<[String: Any]>, labels: [String: String]) -> PreparedItems {
    var artwork: [(String, CPListItem)] = []
    let items = rows.compactMap { row -> CPListItem? in
      guard let id = row["id"] as? String, let title = row["title"] as? String else { return nil }
      let item = CPListItem(text: title, detailText: row["subtitle"] as? String)
      configureVideo(row, item: item)
      if row["artwork"] as? Bool == true { artwork.append((id, item)) }
      item.handler = { [weak self] _, done in
        guard let self else { done(); return }
        self.select(row, done: done)
      }
      return item
    }
    return PreparedItems(items: items, artwork: artwork)
  }

  private func configureVideo(_ row: [String: Any], item: CPListItem) {
    #if compiler(>=6.3)
      if #available(iOS 27.0, *), supportsVideo, row["video"] as? Bool == true {
        item.playbackConfiguration = CPPlaybackConfiguration(
          preferredPresentation: .video, playbackAction: .play,
          elapsedTime: CMTime(value: Int64(row["elapsed"] as? Int ?? 0), timescale: 1000),
          duration: CMTime(value: Int64(row["duration"] as? Int ?? 0), timescale: 1000))
      }
    #endif
  }

  private func moreItem(id: String, title: String, offset: Int, labels: [String: String]) -> CPListItem {
    let item = CPListItem(text: labels["more"] ?? "More", detailText: nil)
    item.handler = { [weak self] _, done in
      let target =
        (self?.controller?.topTemplate as? CPListTemplate)
        ?? (self?.controller?.topTemplate as? CPTabBarTemplate)?.selectedTemplate as? CPListTemplate
      self?.show(id: id, title: title, target: target, offset: offset)
      done()
    }
    return item
  }

  private func retryItem(id: String, title: String, root: Bool, labels: [String: String]) -> CPListItem {
    let item = CPListItem(text: labels["retry"] ?? "Retry", detailText: labels["unavailable"] ?? "Library unavailable")
    item.handler = { [weak self] _, done in
      self?.show(id: id, title: title, root: root, target: self?.controller?.topTemplate as? CPListTemplate)
      done()
    }
    return item
  }

  private func installList(
    _ template: CPListTemplate, id: String, root: Bool, target: CPListTemplate?, controller: CPInterfaceController
  ) {
    pages.setObject(id as NSString, forKey: target ?? template)
    if let target {
      target.emptyViewTitleVariants = template.emptyViewTitleVariants
      target.updateSections(template.sections)
    } else if root {
      controller.setRootTemplate(template, animated: false, completion: nil)
    } else if isPaged(id), let current = controller.topTemplate as? CPListTemplate {
      pages.setObject(id as NSString, forKey: current)
      current.updateSections(template.sections)
    } else {
      controller.pushTemplate(template, animated: true, completion: nil)
    }
  }

  private func isPaged(_ id: String) -> Bool {
    id.hasPrefix("page:") || id.hasPrefix("audiobookPage:") || id.hasPrefix("downloadBookPage:")
  }

}
