import CarPlay
import Flutter
import XCTest

/// The car's screens over CarPlay's own templates, with a stand-in for the
/// car (features/carplay.md). No simulator here has a car's display and the
/// entitlement is Apple's to grant, so what this proves is what the app hands
/// CarPlay: the rows, the buttons, the words, and what each press asks for.
final class CarScreensTests: XCTestCase {
  private final class Stage: CarStage {
    var stack: [CPTemplate] = []
    var presented: [CPTemplate] = []
    var top: CPTemplate? { stack.last }
    func setRoot(_ template: CPTemplate) { stack = [template] }
    func push(_ template: CPTemplate) { stack.append(template) }
    func pop(to template: CPTemplate) {
      while let last = stack.last, last !== template { stack.removeLast() }
    }
    func popToRoot() { stack = Array(stack.prefix(1)) }
    func present(_ template: CPTemplate) { presented.append(template) }
    func dismiss() { presented.removeLast() }
  }

  private var screens: CarScreens!
  private var stage: Stage!
  private var asked: [(String, Any?)] = []
  private var answers: [String: Any] = [:]

  override func setUp() {
    screens = CarScreens()
    stage = Stage()
    asked = []
    answers = [:]
    screens.attach { [unowned self] method, argument, answer in
      asked.append((method, argument))
      answer(answers[method])
    }
  }

  override func tearDown() { screens.leave() }

  private let ready: [String: Any] = [
    "letters": [
      ["id": "n2", "title": "On Quiet Rooms", "date": "Thursday, December 24", "playing": true],
      ["id": "n1", "title": "The Long Way", "date": "Wednesday, December 23", "playing": false],
    ],
    "now": [
      "passages": [
        ["source": "Walden", "title": "Solitude"],
        ["source": "Letters to a Young Poet", "title": "Love the questions"],
      ],
      "at": 1, "choice": "high", "canChoose": true,
    ],
  ]

  private func rows(_ list: CPListTemplate) -> [CPListItem] {
    list.sections.flatMap { $0.items }.compactMap { $0 as? CPListItem }
  }

  private func press(_ row: CPListItem) -> Bool {
    var done = false
    row.handler?(row) { done = true }
    return done
  }

  func testTheLettersWithTheirDatesAndTheOnePlaying() {
    screens.arrive(stage)
    XCTAssertEqual(asked.map(\.0), ["connected"])
    XCTAssertTrue(stage.top === screens.letters)
    XCTAssertEqual(screens.letters.emptyViewTitleVariants, ["Opening your letters…"])

    screens.show(CarState(ready))
    let list = rows(screens.letters)
    XCTAssertEqual(list.map(\.text), ["On Quiet Rooms", "The Long Way"])
    XCTAssertEqual(list.map(\.detailText), ["Thursday, December 24", "Wednesday, December 23"])
    XCTAssertEqual(list.map(\.isPlaying), [true, false])
  }

  func testPlayingALetterOpensNowPlayingOnceItPlays() {
    screens.arrive(stage)
    screens.show(CarState(ready))
    XCTAssertTrue(press(rows(screens.letters)[1]), "the row stops spinning")
    XCTAssertEqual(asked.last?.0, "play")
    XCTAssertEqual(asked.last?.1 as? String, "n1")
    XCTAssertTrue(stage.top === screens.nowPlaying)
    // Pressed again from the list under it, it is not pushed twice.
    XCTAssertTrue(press(rows(screens.letters)[0]))
    XCTAssertEqual(stage.stack.count, 2)
  }

  func testARefusalIsSaidAndNothingOpens() {
    answers["play"] = "This letter could not be played."
    screens.arrive(stage)
    screens.show(CarState(ready))
    XCTAssertTrue(press(rows(screens.letters)[0]))
    XCTAssertTrue(stage.top === screens.letters)
    let alert = stage.presented.last as? CPAlertTemplate
    XCTAssertEqual(alert?.titleVariants, ["This letter could not be played."])
    XCTAssertEqual(alert?.actions.map(\.title), ["OK"])
  }

  func testAnUnreachableDartSideIsSaid() {
    screens.attach { _, _, answer in answer(FlutterMethodNotImplemented) }
    screens.arrive(stage)
    screens.show(CarState(ready))
    XCTAssertTrue(press(rows(screens.letters)[0]))
    XCTAssertEqual(
      (stage.presented.last as? CPAlertTemplate)?.titleVariants, ["NoteLetter could not do that."])
  }

  func testLessMoreAndTheSpeed() {
    screens.arrive(stage)
    screens.show(CarState(ready))
    let buttons = screens.nowPlaying.nowPlayingButtons
    XCTAssertEqual(buttons.count, 3)
    let less = buttons[0] as? CPNowPlayingImageButton
    let more = buttons[1] as? CPNowPlayingImageButton
    XCTAssertTrue(buttons[2] is CPNowPlayingPlaybackRateButton)
    XCTAssertEqual(less?.image?.accessibilityLabel, "Less from this source")
    XCTAssertEqual(more?.image?.accessibilityLabel, "More from this source")
    XCTAssertEqual(less?.isSelected, false)
    XCTAssertEqual(more?.isSelected, true)
  }

  func testNoChoiceIsOfferedOnASourceThatIsGoneOrNotALetter() {
    screens.arrive(stage)
    screens.show(CarState(["now": ["passages": [], "at": -1, "canChoose": false]]))
    XCTAssertEqual(screens.nowPlaying.nowPlayingButtons.count, 1)
    XCTAssertFalse(screens.nowPlaying.isUpNextButtonEnabled)
  }

  func testThePassagesOpenFromUpNextAndPlayFromTheRow() {
    screens.arrive(stage)
    screens.show(CarState(ready))
    XCTAssertTrue(screens.nowPlaying.isUpNextButtonEnabled)
    XCTAssertEqual(screens.nowPlaying.upNextTitle, "Passages")
    stage.push(screens.nowPlaying)
    screens.nowPlayingTemplateUpNextButtonTapped(screens.nowPlaying)
    XCTAssertTrue(stage.top === screens.passages)
    let list = rows(screens.passages)
    XCTAssertEqual(list.map(\.text), ["Walden", "Letters to a Young Poet"])
    XCTAssertEqual(list.map(\.isPlaying), [false, true])
    XCTAssertTrue(press(list[0]))
    XCTAssertEqual(asked.last?.0, "passage")
    XCTAssertEqual(asked.last?.1 as? Int, 0)
    XCTAssertTrue(stage.top === screens.nowPlaying)
  }

  func testAMessageStandsInForTheLetters() {
    screens.arrive(stage)
    screens.show(CarState(["message": ["title": "Read aloud is off.", "detail": "Turned on in Letter settings."]]))
    XCTAssertTrue(rows(screens.letters).isEmpty)
    XCTAssertEqual(screens.letters.emptyViewTitleVariants, ["Read aloud is off."])
    XCTAssertEqual(screens.letters.emptyViewSubtitleVariants, ["Turned on in Letter settings."])
  }

  func testSigningOutTakesWhatWasPlayingWithIt() {
    screens.arrive(stage)
    screens.show(CarState(ready))
    stage.push(screens.nowPlaying)
    screens.show(CarState(["message": ["title": "NoteLetter is signed out.", "detail": ""]]))
    XCTAssertEqual(stage.stack.count, 1)
    XCTAssertTrue(rows(screens.passages).isEmpty)
  }

  func testACarThatHearsNothingSaysSo() {
    screens.arrive(stage, deadline: 0.05)
    let waited = expectation(description: "the deadline")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { waited.fulfill() }
    wait(for: [waited], timeout: 5)
    XCTAssertEqual(screens.letters.emptyViewTitleVariants, ["Your letters could not be opened."])
    // An answer after that is still shown.
    screens.show(CarState(ready))
    XCTAssertEqual(rows(screens.letters).count, 2)
  }

  func testNoMoreRowsThanTheCarTakes() {
    screens.arrive(stage)
    let many = (0..<600).map { ["id": "n\($0)", "title": "L", "date": ""] }
    screens.show(CarState(["letters": many]))
    XCTAssertLessThanOrEqual(rows(screens.letters).count, CPListTemplate.maximumItemCount)
    XCTAssertFalse(rows(screens.letters).isEmpty)
  }
}
