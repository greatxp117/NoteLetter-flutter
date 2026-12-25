import CarPlay
import Flutter
import UIKit

/// Where the car's templates go: CarPlay's `CPInterfaceController`, or a
/// test's stand-in (no simulator here has a car's display).
protocol CarStage: AnyObject {
  var top: CPTemplate? { get }
  func setRoot(_ template: CPTemplate)
  func push(_ template: CPTemplate)
  func pop(to template: CPTemplate)
  func popToRoot()
  func present(_ template: CPTemplate)
  func dismiss()
}

final class CarInterface: CarStage {
  private let controller: CPInterfaceController
  init(_ controller: CPInterfaceController) { self.controller = controller }

  var top: CPTemplate? { controller.topTemplate }
  func setRoot(_ template: CPTemplate) {
    controller.setRootTemplate(template, animated: false, completion: nil)
  }
  func push(_ template: CPTemplate) {
    controller.pushTemplate(template, animated: true, completion: nil)
  }
  func pop(to template: CPTemplate) {
    controller.pop(to: template, animated: true, completion: nil)
  }
  func popToRoot() { controller.popToRootTemplate(animated: true, completion: nil) }
  func present(_ template: CPTemplate) {
    controller.presentTemplate(template, animated: true, completion: nil)
  }
  func dismiss() { controller.dismissTemplate(animated: true, completion: nil) }
}

/// The car's three screens (features/carplay.md): the letters, what is playing,
/// and the letter's passages. The sound, the title, ±15 s and the clock are the
/// app's own player's, through the system's Now Playing, exactly as on the lock
/// screen; what is added here is *Less* and *More* from the source being read,
/// the speed, and the passages.
final class CarScreens: NSObject, CPNowPlayingTemplateObserver {
  static let shared = CarScreens()
  static let channelName = "xp.noteletter/carplay"

  /// How long the car waits for the Dart side to say anything.
  static let answerDeadline: TimeInterval = 20

  /// The Dart side's method, its argument, and where its answer goes: null is
  /// *done*, a String is the sentence to show.
  typealias Ask = (_ method: String, _ argument: Any?, _ answer: @escaping (Any?) -> Void) -> Void

  private var ask: Ask?
  private var stage: CarStage?
  private(set) var state = CarState.opening
  private var heardFromDart = false

  private(set) lazy var letters = CPListTemplate(title: "Letters", sections: [])
  private(set) lazy var passages = CPListTemplate(title: "In this letter", sections: [])
  var nowPlaying: CPNowPlayingTemplate { CPNowPlayingTemplate.shared }

  var connected: Bool { stage != nil }

  // MARK: - The Dart side

  func connect(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "ready":
        // The car may have been here first: it launches the app on its own.
        result(["connected": self.connected])
      case "state":
        self.show(CarState(call.arguments as? [String: Any] ?? [:]))
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    attach { method, argument, answer in
      channel.invokeMethod(method, arguments: argument, result: answer)
    }
  }

  func attach(_ ask: @escaping Ask) { self.ask = ask }

  // MARK: - The car

  func arrive(_ stage: CarStage, deadline: TimeInterval = CarScreens.answerDeadline) {
    self.stage = stage
    heardFromDart = false
    state = .opening
    // Before anything plays: the system may show Now Playing at any moment.
    nowPlaying.add(self)
    drawAll()
    stage.setRoot(letters)
    ask?("connected", nil) { _ in }
    DispatchQueue.main.asyncAfter(deadline: .now() + deadline) { [weak self, weak stage] in
      guard let self, let stage, self.stage === stage, !self.heardFromDart else { return }
      self.state = .unanswered
      self.drawAll()
    }
  }

  func leave() {
    nowPlaying.remove(self)
    stage = nil
    ask?("disconnected", nil) { _ in }
  }

  func show(_ next: CarState) {
    heardFromDart = true
    guard next != state else { return }
    let had = state
    state = next
    guard connected else { return }
    if next.letters != had.letters || next.message != had.message { drawLetters() }
    if next.now != had.now { drawNow() }
    // Sign-out and Close end what was playing: its screens go with it.
    if had.now != nil, next.now == nil, let top = stage?.top, top !== letters {
      stage?.popToRoot()
    }
  }

  // MARK: - Drawing

  private func drawAll() {
    drawLetters()
    drawNow()
  }

  private func drawLetters() {
    // A car may show as few as twelve rows, and says so here.
    let rows = state.letters.prefix(CPListTemplate.maximumItemCount).map { letter -> CPListItem in
      let row = CPListItem(text: letter.title, detailText: letter.date)
      row.isPlaying = letter.playing
      row.playingIndicatorLocation = .trailing
      row.handler = { [weak self] _, done in self?.play(letter.id, done) ?? done() }
      return row
    }
    letters.emptyViewTitleVariants = state.message.map { [$0.title] } ?? []
    letters.emptyViewSubtitleVariants = state.message.map { $0.detail.isEmpty ? [] : [$0.detail] } ?? []
    letters.updateSections(rows.isEmpty ? [] : [CPListSection(items: rows)])
  }

  private func drawNow() {
    let now = state.now
    var buttons: [CPNowPlayingButton] = []
    if let now, now.canChoose {
      buttons.append(choose("low", "hand.thumbsdown", "Less from this source", now))
      buttons.append(choose("high", "hand.thumbsup", "More from this source", now))
    }
    buttons.append(CPNowPlayingPlaybackRateButton { [weak self] _ in self?.send("rate") })
    nowPlaying.updateNowPlayingButtons(buttons)

    let list = now?.passages ?? []
    nowPlaying.upNextTitle = "Passages"
    nowPlaying.isUpNextButtonEnabled = list.count > 1
    let rows = list.prefix(CPListTemplate.maximumItemCount).enumerated().map { i, p -> CPListItem in
      let row = CPListItem(text: p.source, detailText: p.title)
      row.isPlaying = i == now?.at
      row.playingIndicatorLocation = .trailing
      row.handler = { [weak self] _, done in
        self?.send("passage", i) { ok in
          done()
          if ok, let self { self.stage?.pop(to: self.nowPlaying) }
        } ?? done()
      }
      return row
    }
    passages.updateSections(rows.isEmpty ? [] : [CPListSection(items: rows)])
  }

  /// One of the two choices, filled in once the source holds it.
  private func choose(
    _ choice: String, _ symbol: String, _ label: String, _ now: CarState.Now
  ) -> CPNowPlayingButton {
    let lit = now.choice == choice
    let image = UIImage(systemName: lit ? symbol + ".fill" : symbol) ?? UIImage()
    image.accessibilityLabel = label
    let button = CPNowPlayingImageButton(image: image) { [weak self] _ in
      self?.send("choose", choice)
    }
    button.isSelected = lit
    return button
  }

  // MARK: - Pressing

  private func play(_ id: String, _ done: @escaping () -> Void) {
    // The row spins until `done`: a letter not yet narrated takes a while.
    send("play", id) { [weak self] ok in
      done()
      guard ok, let self, let stage = self.stage, stage.top !== self.nowPlaying else { return }
      stage.push(self.nowPlaying)
    }
  }

  private func send(_ method: String, _ argument: Any? = nil, then: ((Bool) -> Void)? = nil) {
    guard let ask else {
      say("NoteLetter could not do that.")
      then?(false)
      return
    }
    ask(method, argument) { [weak self] answer in
      if let sentence = answer as? String {
        self?.say(sentence)
        then?(false)
      } else if answer is FlutterError || (answer as AnyObject?) === FlutterMethodNotImplemented {
        self?.say("NoteLetter could not do that.")
        then?(false)
      } else {
        then?(true)
      }
    }
  }

  private func say(_ sentence: String) {
    guard let stage else { return }
    stage.present(CPAlertTemplate(titleVariants: [sentence], actions: [
      CPAlertAction(title: "OK", style: .default) { [weak self] _ in self?.stage?.dismiss() },
    ]))
  }

  // MARK: - CPNowPlayingTemplateObserver

  func nowPlayingTemplateUpNextButtonTapped(_ nowPlayingTemplate: CPNowPlayingTemplate) {
    guard let stage, stage.top !== passages else { return }
    stage.push(passages)
  }
}

/// The car's scene. It holds nothing: the engine is the app's, and the screens
/// outlive a drive.
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
  func templateApplicationScene(
    _ scene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController
  ) {
    CarScreens.shared.arrive(CarInterface(interfaceController))
  }

  func templateApplicationScene(
    _ scene: CPTemplateApplicationScene,
    didDisconnectInterfaceController interfaceController: CPInterfaceController
  ) {
    CarScreens.shared.leave()
  }
}
