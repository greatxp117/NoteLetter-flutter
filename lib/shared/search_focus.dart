import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// The shell's Search verb — the phone's bar's Search (§30.1; the app
/// header's pill until ADR-309) and the rail's Search (`component-kit.md`
/// §30: it "opens quick search").
///
/// This client has no quick-search overlay, so the verb opens Search itself
/// **with its field focused**: web's overlay takes focus as it opens, and a
/// pill that reads as a search box must start the typing, not only the page
/// (2026-12-06). Before, the pill only navigated, and the reader tapped the
/// field a second time to get a keyboard.
///
/// The request outlives the navigation that carries it: a Search arriving
/// takes it as it builds ([take]), and a Search already on screen — the pill
/// tapped from Search — hears it ([addListener]) and focuses at once, where
/// `go('/search')` alone changes nothing.
class SearchFocus extends ChangeNotifier {
  SearchFocus._();

  static final instance = SearchFocus._();

  bool _pending = false;

  /// Opens Search with its field focused.
  static void open(BuildContext context) {
    instance._pending = true;
    instance.notifyListeners();
    context.go('/search');
  }

  /// True once per request: the field that takes it focuses.
  bool take() {
    final p = _pending;
    _pending = false;
    return p;
  }
}
