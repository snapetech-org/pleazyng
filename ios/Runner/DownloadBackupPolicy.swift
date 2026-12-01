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

/// Re-downloadable media is not user-created document data. Keep the policy
/// confined to our two managed roots, including their legacy support paths.
enum DownloadBackupPolicy {
  static var managedRoots: [URL] {
    let manager = FileManager.default
    return [FileManager.SearchPathDirectory.documentDirectory, .applicationSupportDirectory]
      .flatMap { manager.urls(for: $0, in: .userDomainMask) }
      .flatMap { base in ["downloads", "artwork"].map { base.appendingPathComponent($0, isDirectory: true) } }
  }

  @discardableResult
  static func exclude(_ directory: URL, allowedRoots: [URL] = managedRoots) throws -> Bool {
    guard directory.isFileURL else { return false }
    let target = directory.standardizedFileURL.resolvingSymlinksInPath()
    guard allowedRoots.contains(where: { $0.standardizedFileURL.resolvingSymlinksInPath() == target }) else {
      return false
    }
    let attributes = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    guard attributes.isDirectory == true, attributes.isSymbolicLink != true else { return false }
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    var writableURL = directory
    try writableURL.setResourceValues(values)
    return true
  }

  static func refreshExistingRoots() {
    for root in managedRoots where FileManager.default.fileExists(atPath: root.path) {
      do {
        try exclude(root)
      } catch {
        MpvLog.error("Could not exclude downloaded content from backup: \(error)")
      }
    }
  }
}
