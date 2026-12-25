import Flutter
import UIKit
import FirebaseCore
import FirebaseAuth
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  /// The share extension's App Group and keychain group (F-122): this app's
  /// OWN, never the retired Swift app's `group.xp.NoteLetter` /
  /// `xp.NoteLetter.shared` (ruled 2026-10-18: start fresh).
  static let appGroup = "group.xp.NoteLetter.Flutter"
  static let keychainGroup = "3SA8A2JP3T.xp.NoteLetter.Flutter.shared"

  /// The app's ONE Flutter engine (features/carplay.md §One engine, two
  /// scenes). It belongs to the app and not to a window, because a window is
  /// not always there: a car opens the app with the phone locked, and iOS wakes
  /// it in the background for the camera-roll sweep, with no scene at all. The
  /// phone's window shows it (SceneDelegate.swift) and lets go of it.
  @objc private(set) lazy var engine = FlutterEngine(name: "NoteLetter")

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // F-125 S4: the camera-roll sweep in the background. BGTaskScheduler
    // requires the handler registered before launch finishes, and the upload
    // session must exist before the system can hand this launch an earlier
    // one's completions (ios/Runner/CameraSweep/SweepBackgroundTask.swift,
    // CameraSweepUploader.swift). Neither asks for anything: the task is
    // scheduled only while the sweep is on, by the Dart side.
    SweepBackgroundTask.register()
    _ = CameraSweepUploader.shared.session

    // The Firebase session lives in the SHARED keychain group, so the share
    // extension (ios/Share) signs in as whoever signed in here. It has to be
    // set before anything reads `Auth.auth()` — so Firebase is configured here,
    // natively, before FlutterFire's `Firebase.initializeApp` (which finds the
    // default app already up and uses it). Moving the session to a new group
    // signs every existing user out ONCE, on the first launch of this build.
    if FirebaseApp.app() == nil {
      FirebaseApp.configure()
    }
    do {
      try Auth.auth().useUserAccessGroup(Self.keychainGroup)
    } catch {
      // The extension then sees no session and says "Sign in required";
      // the app itself is unaffected.
      print("NoteLetter: shared keychain group unavailable — \(error)")
    }

    // Before `super`: what the plugins registered here hear of the launch.
    startEngine()

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Runs `main()` and gives it its plugins and our channels. `main` itself
  /// begins on the next turn of the run loop, so nothing it asks for is early.
  private func startEngine() {
    engine.run()
    GeneratedPluginRegistrant.register(with: engine)

    // F-125 S1: the camera-roll sweep's native bridge (ios/Runner/CameraSweep).
    // Registering asks for nothing: the photo prompt fires only when the Dart
    // side calls `requestAccess`, on the user turning the sweep on (spec §1).
    if let registrar = engine.registrar(forPlugin: "NoteLetterCameraSweep") {
      CameraSweepChannel.register(with: registrar.messenger())
      SweepBackgroundTask.connect(registrar.messenger())
    }

    // DEBUG only: where the share extension should send a debug build's
    // traffic. A debug app on the emulator writes the emulator's address into
    // the App Group; a debug app on prod clears it, and the debug extension
    // then refuses (ios/Share/EmulatorConfig.swift). A release build never
    // writes, and a release extension never reads.
    if let registrar = engine.registrar(forPlugin: "NoteLetterShareConfig") {
      let channel = FlutterMethodChannel(
        name: "xp.noteletter/share_config", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        #if DEBUG
        guard call.method == "setEmulator" else { return result(FlutterMethodNotImplemented) }
        let defaults = UserDefaults(suiteName: AppDelegate.appGroup)
        if let config = call.arguments as? [String: Any] {
          defaults?.set(config, forKey: "nl.share.emulator")
        } else {
          defaults?.removeObject(forKey: "nl.share.emulator")
        }
        result(nil)
        #else
        result(nil)
        #endif
      }
    }

    // 5.100.0 (ADR-293): the home-screen widget's reload. The widget reads
    // its own data and reloads hourly; the app asks sooner when it knows the
    // widget is out of date (lib/services/home_widget.dart).
    if let registrar = engine.registrar(forPlugin: "NoteLetterHomeWidget") {
      let channel = FlutterMethodChannel(
        name: "xp.noteletter/widget", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "reload" else { return result(FlutterMethodNotImplemented) }
        WidgetCenter.shared.reloadAllTimelines()
        result(nil)
      }
    }

    if let registrar = engine.registrar(forPlugin: "NoteLetterCarPlay") {
      CarScreens.shared.connect(messenger: registrar.messenger())
    }
  }

  /// F-125 S4: the system woke or relaunched the app because the sweep's
  /// background uploads finished. Without this, an upload that completes while
  /// the app is suspended or dead is never acknowledged.
  override func application(
    _ application: UIApplication,
    handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    guard identifier == CameraSweepUploader.sessionIdentifier else {
      return super.application(
        application, handleEventsForBackgroundURLSession: identifier,
        completionHandler: completionHandler)
    }
    CameraSweepUploader.shared.wokeForEvents(completionHandler)
  }
}
