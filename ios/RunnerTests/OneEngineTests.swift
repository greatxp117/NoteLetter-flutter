import Flutter
import UIKit
import XCTest

/// One engine, whatever opened the app (features/carplay.md §One engine, two
/// scenes). The window's scene is let go of, as iOS does with a phone locked
/// away, and the Dart side goes on answering; then a window comes back to the
/// same engine. And `main()` runs to the end with no window at all, which is
/// what a car or the camera-roll sweep's background launch gives it.
final class OneEngineTests: XCTestCase {
  private var engine: FlutterEngine? {
    (UIApplication.shared.delegate as? NSObject)?.value(forKey: "engine") as? FlutterEngine
  }

  func testTheWindowShowsTheAppsOwnEngine() throws {
    let engine = try XCTUnwrap(self.engine)
    let scene = try XCTUnwrap(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let shown = scene.windows.compactMap { $0.rootViewController as? FlutterViewController }.first
    XCTAssertTrue(try XCTUnwrap(shown).engine === engine)
    XCTAssertTrue(engine.viewController === shown)
  }

  /// A second engine, never given a view: what `main()` does in a launch with
  /// no scene. It counts as run once it has attached to the sweep's channel,
  /// which is made inside `runApp`.
  func testMainRunsToTheEndWithNoWindow() {
    let headless = FlutterEngine(name: "headless")
    let attached = expectation(description: "the camera-roll sweep attached")
    let car = expectation(description: "the car's channel said it is ready")
    XCTAssertTrue(headless.run())
    register(headless)
    FlutterMethodChannel(
      name: "xp.noteletter/camera_sweep/background", binaryMessenger: headless.binaryMessenger
    ).setMethodCallHandler { call, result in
      if call.method == "attach" { attached.fulfill() }
      result(nil)
    }
    FlutterMethodChannel(
      name: "xp.noteletter/carplay", binaryMessenger: headless.binaryMessenger
    ).setMethodCallHandler { call, result in
      if call.method == "ready" { car.fulfill() }
      result(["connected": false])
    }
    wait(for: [car, attached], timeout: 40)
    XCTAssertNil(headless.viewController)
    headless.destroyContext()
  }

  private func register(_ engine: FlutterEngine) {
    let registrant: AnyObject? = NSClassFromString("GeneratedPluginRegistrant")
    _ = registrant?.perform(NSSelectorFromString("registerWithRegistry:"), with: engine)
  }
}
