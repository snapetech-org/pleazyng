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

/// A second application scene owns its own navigation, while transport and
/// authorization stay on the existing profile's engine. UIKit supplies the
/// hardware keyboard, VoiceOver, safe-area and resizable-window behavior.
final class CompanionCatalogController: UITableViewController {
  private let folder: String
  private var rows: [[String: Any]] = []
  private var revision = 0

  init(folder: String, title: String) {
    self.folder = folder
    super.init(style: .insetGrouped)
    self.title = title
  }

  required init?(coder: NSCoder) { return nil }

  override func viewDidLoad() {
    super.viewDidLoad()
    NotificationCenter.default.addObserver(
      self, selector: #selector(scopeChanged),
      name: MusicCarBridge.scopeChanged, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(reloadCatalog),
      name: MusicCarBridge.catalogChanged, object: nil)
    refreshControl = UIRefreshControl()
    refreshControl?.addTarget(self, action: #selector(reloadCatalog), for: .valueChanged)
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    reloadCatalog()
  }

  @objc private func scopeChanged() {
    revision += 1
    rows = []
    tableView.reloadData()
    if folder == "root" {
      navigationController?.popToRootViewController(animated: false)
      reloadCatalog()
    }
  }

  @objc private func reloadCatalog() {
    revision += 1
    let current = revision
    MusicCarBridge.shared.request("browse", ["id": folder]) { [weak self] result in
      guard let self, self.revision == current else { return }
      self.rows = (result as? [[String: Any]] ?? []).filter { row in
        guard let id = row["id"] as? String, row["title"] is String else { return false }
        // Guest hosting and vehicle video require their dedicated CarPlay template.
        return !id.hasPrefix("guest") && id != "continueCarVideo" && !id.hasPrefix("carVideo:")
      }
      self.tableView.reloadData()
      self.refreshControl?.endRefreshing()
    }
  }

  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }
  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    let cell =
      tableView.dequeueReusableCell(withIdentifier: "item")
      ?? UITableViewCell(style: .subtitle, reuseIdentifier: "item")
    let row = rows[indexPath.row]
    cell.textLabel?.text = row["title"] as? String
    cell.detailTextLabel?.text = row["subtitle"] as? String
    cell.textLabel?.numberOfLines = 0
    cell.detailTextLabel?.numberOfLines = 0
    cell.textLabel?.adjustsFontForContentSizeCategory = true
    cell.detailTextLabel?.adjustsFontForContentSizeCategory = true
    cell.accessoryType = row["playable"] as? Bool == true ? .none : .disclosureIndicator
    return cell
  }

  override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    guard MusicCarBridge.shared.ready, rows.indices.contains(indexPath.row),
      let id = rows[indexPath.row]["id"] as? String
    else { return }
    let row = rows[indexPath.row]
    if row["playable"] as? Bool == true {
      MusicCarBridge.shared.request("playItem", ["id": id]) { [weak self] value in
        if value as? Bool != true { self?.reloadCatalog() }
      }
    } else {
      navigationController?.pushViewController(
        CompanionCatalogController(folder: id, title: row["title"] as? String ?? ""), animated: true)
    }
  }
}
