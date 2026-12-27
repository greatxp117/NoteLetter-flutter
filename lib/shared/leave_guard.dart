import 'package:flutter/widgets.dart';

/// Leaving a screen that holds unsaved work (C10 — the Flutter half of B13).
///
/// The reader's manuscript editor keeps every edit in local state until
/// **Save & re-index** is pressed. Nothing asked before throwing that away: the
/// back control navigated on tap, the system back button and the iOS swipe
/// gesture did it without a render, and a `go()` from anywhere replaced the
/// route outright. The only signal was the "Text edited" dock in the
/// manuscript's own footer — which a reader part way through five thousand
/// words is not looking at, and which says nothing at the moment it matters. A
/// reader who retyped a mangled paragraph and pressed Back lost it with no
/// error, no toast and nothing in any log: the app did exactly what it was
/// asked, which is why no gate here could ever have seen it.
///
/// **Guard the ROUTER, not the back button.** Every way out of the reader ends
/// in go_router removing that route — a `pop()` from the back control, a
/// `go()` that replaces the stack, the platform's own back — and `GoRoute.
/// onExit` is the one place all three pass through. A check on `KitBackControl`
/// would guard the control this client happens to draw and miss the two nobody
/// writes code for, which is the guarded-twin shape this workspace keeps
/// finding: the covered path looks like the whole answer.
///
/// **One guard per page, newest last.** Unlike the reference, this client can
/// hold two screens at once: a source opened from a source is PUSHED over it,
/// and the one below keeps its edits. A single slot was the second reader's
/// from the moment it opened, and nobody's once it closed, so the first one's
/// edits went without a word. Each entry leaves with its own screen (its
/// disposer removes only itself), and a route asks only the page it is leaving.
///
/// The guard is asked a QUESTION and answers it, rather than being handed the
/// navigation to run itself. That is where this deliberately parts from the
/// reference: `setNav` there is synchronous, so its guard has to take custody
/// of the move and call `proceed` later, and `ReaderView` renders the dialog
/// because the closure cannot await one. `onExit` is a `Future<bool>`, so the
/// screen holding the edits both asks and answers, and there is no stored
/// continuation to drop on the floor.
class LeaveGuard {
  LeaveGuard._();

  static final List<_Guard> _guards = [];

  /// Registers [ask] — whether the screen may be left NOW, `true` meaning go —
  /// and returns the disposer, which removes this one and no other. [page] is
  /// the key of the page the screen stands on, read when the question comes
  /// ([pageOf]); without it the guard answers for any page.
  static VoidCallback register(Future<bool> Function(BuildContext) ask,
      {LocalKey? Function()? page}) {
    final guard = _Guard(ask, page);
    _guards.add(guard);
    return () => _guards.remove(guard);
  }

  /// The key of the page [context] stands on: go_router's `state.pageKey`.
  static LocalKey? pageOf(BuildContext context) {
    final settings = ModalRoute.settingsOf(context);
    return settings is Page ? settings.key : null;
  }

  /// Whether anything is holding work right now. For the router's own
  /// reporting and for tests; never a substitute for [mayLeave], which is the
  /// only thing that asks the reader.
  static bool get isGuarded => _guards.isNotEmpty;

  /// The router's question, for the page it is about to remove. With no guard
  /// registered on it the answer is always yes, which is what makes this safe
  /// to hang off a route that is usually clean.
  static Future<bool> mayLeave(BuildContext context, {LocalKey? page}) async {
    for (final g in _guards.reversed) {
      final on = g.page;
      if (page == null || on == null || on() == page) return g.ask(context);
    }
    return true;
  }

  /// For tests, and for a screen torn down outside the framework's own order.
  @visibleForTesting
  static void clear() => _guards.clear();
}

class _Guard {
  _Guard(this.ask, this.page);
  final Future<bool> Function(BuildContext context) ask;
  final LocalKey? Function()? page;
}
