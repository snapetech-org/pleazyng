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

/// The phone attaches to the same engine a CarPlay-only launch prewarmed.
/// Forward every scene callback through Flutter's lifecycle adapter so URL,
/// authentication and background-download plugins retain their existing hooks.
@objc(MusicPhoneSceneDelegate)
final class MusicPhoneSceneDelegate: UIResponder, UIWindowSceneDelegate, FlutterSceneLifeCycleProvider {
  // Share the lifecycle adapter with Flutter's UIKit state-restoration delegate.
  // It is the adapter to which the view registers its engine on attachment.
  lazy var sceneLifeCycleDelegate: FlutterPluginSceneLifeCycleDelegate = {
    (restorationDelegate as? FlutterSceneLifeCycleProvider)?.sceneLifeCycleDelegate
      ?? FlutterPluginSceneLifeCycleDelegate()
  }()
  var window: UIWindow?
  private var companion = false
  private let restorationDelegate: UIWindowSceneDelegate = FlutterSceneDelegate()

  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let windowScene = scene as? UIWindowScene,
      let app = UIApplication.shared.delegate as? AppDelegate
    else { return }
    let engine = app.ensureMusicEngine()
    if let existing = engine.viewController?.viewIfLoaded?.window?.windowScene, existing != windowScene {
      companion = true
      let window = UIWindow(windowScene: windowScene)
      let browser = CompanionCatalogController(folder: "root", title: "Pleazyng")
      window.rootViewController = UINavigationController(rootViewController: browser)
      self.window = window
      window.makeKeyAndVisible()
      return
    }
    let window = UIWindow(windowScene: windowScene)
    let controller = PlezyFlutterViewController(engine: engine, nibName: nil, bundle: nil)
    controller.restorationIdentifier = "PleazyngPrimary"
    window.rootViewController = controller
    self.window = window
    sceneLifeCycleDelegate.scene(scene, willConnectTo: session, options: connectionOptions)
    window.makeKeyAndVisible()
  }

  func stateRestorationActivity(for scene: UIScene) -> NSUserActivity? {
    guard !companion else { return nil }
    return restorationDelegate.stateRestorationActivity?(for: scene) ?? nil
  }

  func scene(_ scene: UIScene, restoreInteractionStateWith stateRestorationActivity: NSUserActivity) {
    guard !companion else { return }
    restorationDelegate.scene?(scene, restoreInteractionStateWith: stateRestorationActivity)
  }

  func sceneDidDisconnect(_ scene: UIScene) {
    if companion { window = nil; companion = false; return }
    sceneLifeCycleDelegate.sceneDidDisconnect(scene)
    if let controller = window?.rootViewController as? FlutterViewController {
      if let app = UIApplication.shared.delegate as? AppDelegate {
        let isMusicController = app.musicEngine?.viewController === controller
        if isMusicController { app.musicEngine?.viewController = nil }
      }
    }
    window = nil
  }
  func sceneWillEnterForeground(_ scene: UIScene) {
    if !companion { sceneLifeCycleDelegate.sceneWillEnterForeground(scene) }
  }
  func sceneDidBecomeActive(_ scene: UIScene) { if !companion { sceneLifeCycleDelegate.sceneDidBecomeActive(scene) } }
  func sceneWillResignActive(_ scene: UIScene) { if !companion { sceneLifeCycleDelegate.sceneWillResignActive(scene) } }
  func sceneDidEnterBackground(_ scene: UIScene) {
    if !companion { sceneLifeCycleDelegate.sceneDidEnterBackground(scene) }
  }
  func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
    guard !companion else { return }
    sceneLifeCycleDelegate.scene(scene, openURLContexts: contexts)
  }
  func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    guard !companion else { return }
    sceneLifeCycleDelegate.scene(scene, continue: userActivity)
  }
  func windowScene(
    _ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) {
    guard !companion else { completionHandler(false); return }
    sceneLifeCycleDelegate.windowScene(
      windowScene, performActionFor: shortcutItem, completionHandler: completionHandler)
  }
}
