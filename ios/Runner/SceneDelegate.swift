import Flutter
import UIKit

/// The phone's (or iPad's) window (features/carplay.md §One engine, two
/// scenes). It shows the app's ONE engine, which `AppDelegate` started at
/// launch: a car's scene may already be using it, and the system may drop this
/// scene and connect it again while a letter plays on.
final class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let windowScene = scene as? UIWindowScene,
      let app = UIApplication.shared.delegate as? AppDelegate {
      // An engine draws into one view controller at a time; a scene the system
      // dropped may still hold the last one.
      app.engine.viewController = nil
      let controller = FlutterViewController(engine: app.engine, nibName: nil, bundle: nil)
      // The launch screen until the first frame, as the storyboard drew it.
      controller.loadDefaultSplashScreenView()
      let window = UIWindow(windowScene: windowScene)
      window.rootViewController = controller
      self.window = window
      window.makeKeyAndVisible()
    }
    // After the window: this is what hands the scene's link to the engine.
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}
