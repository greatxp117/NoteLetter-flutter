import Foundation

/// What the car shows, as the Dart side says it (lib/services/carplay.dart;
/// features/carplay.md §What the car shows). Every word here was written
/// there: this side draws it and answers nothing of its own.
struct CarState: Equatable {
  struct Message: Equatable {
    let title: String
    let detail: String
  }

  struct Letter: Equatable {
    let id: String
    let title: String
    let date: String
    let playing: Bool
  }

  struct Passage: Equatable {
    let source: String
    let title: String
  }

  /// The letter in the player. `at` is the passage being read, -1 before the
  /// first; `choice` is its source's priority, *high*, *low* or neither.
  struct Now: Equatable {
    let passages: [Passage]
    let at: Int
    let choice: String?
    let canChoose: Bool
  }

  /// In place of the letters, when there are none to show.
  var message: Message?
  var letters: [Letter] = []
  var now: Now?

  static let opening = CarState(message: Message(title: "Opening your letters…", detail: ""))
  /// The Dart side never answered (`CarScreens.answerDeadline`).
  static let unanswered = CarState(
    message: Message(title: "Your letters could not be opened.", detail: ""))

  init(message: Message? = nil, letters: [Letter] = [], now: Now? = nil) {
    self.message = message
    self.letters = letters
    self.now = now
  }

  init(_ map: [String: Any]) {
    if let m = map["message"] as? [String: Any] {
      message = Message(title: m["title"] as? String ?? "", detail: m["detail"] as? String ?? "")
    }
    letters = (map["letters"] as? [[String: Any]] ?? []).compactMap {
      guard let id = $0["id"] as? String else { return nil }
      return Letter(
        id: id, title: $0["title"] as? String ?? "", date: $0["date"] as? String ?? "",
        playing: $0["playing"] as? Bool ?? false)
    }
    if let n = map["now"] as? [String: Any] {
      now = Now(
        passages: (n["passages"] as? [[String: Any]] ?? []).map {
          Passage(source: $0["source"] as? String ?? "", title: $0["title"] as? String ?? "")
        },
        at: n["at"] as? Int ?? -1,
        choice: n["choice"] as? String,
        canChoose: n["canChoose"] as? Bool ?? false)
    }
  }
}
