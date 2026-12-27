import '../theme/tokens.dart' show AppPart;

/// Which of the library's six parts a page belongs to (component-kit §1.6,
/// ADR-319; web `shell/part.js`): a page wears its part's one bright color.
/// A page that is about the app and not about the library (Settings, Activity,
/// the Guide) has none, and is drawn in ink.
///
/// Everything that reads a source, or adds one, is the Library's, wherever it
/// was opened from.
AppPart? partOfPath(String path) {
  final seg = path.split('/').where((s) => s.isNotEmpty).toList();
  if (seg.isEmpty) return AppPart.home;
  return switch (seg.first) {
    'sources' ||
    'search' ||
    'reader' ||
    'connect' ||
    'share' => AppPart.library,
    'shelves' => AppPart.shelves,
    'ask' => AppPart.ask,
    'letters' => AppPart.letters,
    'study' => AppPart.study,
    _ => null,
  };
}
