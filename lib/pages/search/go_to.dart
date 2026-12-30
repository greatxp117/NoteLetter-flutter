// Search's *Go to* (screens/search.md §Go to; Xavier 2026-12-21: "Search needs
// to be app wide, ie can pull up the page for a shelf or a guide or anything.
// This might mean only using the vector search when needed").
//
// Everything here is local and synchronous: the pages and settings are a
// fixed vocabulary, and the shelves, sources, letters and the Guide are what
// the app already holds. No request is made while the reader types; the
// passages search (fn_search_notes) runs on a pause or on Return, and is held
// back by one strong match (search.md §When the passages search runs).

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../guide/guide.dart';
import '../../models/document.dart';
import '../../models/newsletter.dart';
import '../../models/tag.dart';
import '../../widgets/kit/kit_shell.dart' show KitQuill;

/// What a destination is: the word its row says at its trailing edge.
enum GoToKind {
  page('Page'),
  setting('Setting'),
  guide('Guide'),
  shelf('Shelf'),
  source('Source'),
  letter('Letter');

  final String word;
  const GoToKind(this.word);
}

/// One place Search can take the reader.
@immutable
class GoTo {
  final GoToKind kind;
  final String title;

  /// Other words that name it (*theme* for Appearance).
  final List<String> aliases;

  /// Where it opens — a route — or null for one the caller opens itself
  /// ([payload]: a letter, opened as its sheet).
  final String? route;
  final IconData icon;
  final Object? payload;

  const GoTo(
    this.kind,
    this.title, {
    this.route,
    this.aliases = const [],
    required this.icon,
    this.payload,
  });

  @override
  String toString() => 'GoTo(${kind.name}, $title, $route)';
}

/// The app's pages, in the rail's order, with the words a reader might use.
/// [aiOn] withholds Ask, as the rail does (api/ai.md §What the switch hides).
List<GoTo> goToPages({required bool aiOn}) => [
  const GoTo(
    GoToKind.page,
    'Home',
    route: '/',
    aliases: ['today', 'start'],
    icon: Icons.home_outlined,
  ),
  const GoTo(
    GoToKind.page,
    'Library',
    route: '/sources',
    aliases: ['sources', 'documents', 'everything'],
    icon: Icons.menu_book_outlined,
  ),
  const GoTo(
    GoToKind.page,
    'Add a source',
    route: '/sources/add',
    aliases: ['upload', 'import', 'new source', 'add'],
    icon: Icons.add,
  ),
  const GoTo(
    GoToKind.page,
    'Letters',
    route: '/letters',
    aliases: ['newsletter', 'archive', 'send now'],
    icon: Icons.mail_outlined,
  ),
  const GoTo(
    GoToKind.page,
    'Shelves',
    route: '/shelves',
    aliases: ['tags', 'collections'],
    icon: Icons.shelves,
  ),
  const GoTo(
    GoToKind.page,
    'Shelf map',
    route: '/shelves/map',
    aliases: ['map'],
    icon: Icons.grid_view,
  ),
  if (aiOn)
    const GoTo(
      GoToKind.page,
      'Ask',
      route: '/ask',
      aliases: ['chat', 'question'],
      icon: Icons.chat_bubble_outline,
    ),
  const GoTo(
    GoToKind.page,
    'Study',
    route: '/study',
    aliases: ['programs', 'questions', 'review sessions'],
    icon: Icons.view_agenda_outlined,
  ),
  const GoTo(
    GoToKind.page,
    'For your review',
    route: '/review',
    aliases: ['review', 'inbox', 'suggestions'],
    icon: Icons.inbox_outlined,
  ),
  const GoTo(
    GoToKind.page,
    'Activity',
    route: '/activity',
    aliases: ['history', 'log'],
    icon: Icons.timeline_outlined,
  ),
  const GoTo(
    GoToKind.page,
    'The NoteLetter Guide',
    route: '/guide',
    aliases: ['guide', 'help', 'how it works'],
    icon: Icons.book_outlined,
  ),
  const GoTo(
    GoToKind.page,
    'Write to support',
    route: '/support',
    aliases: ['support', 'help', 'bug', 'feature request', 'contact'],
    icon: Icons.help_outline,
  ),
];

/// Settings and each page of it (settings.md §Phone (native)).
const List<GoTo> goToSettings = [
  GoTo(
    GoToKind.setting,
    'Settings',
    route: '/settings',
    aliases: ['preferences', 'options'],
    icon: Icons.settings_outlined,
  ),
  GoTo(
    GoToKind.setting,
    'Appearance',
    route: '/settings/appearance',
    aliases: ['theme', 'dark mode', 'light mode', 'dark', 'light'],
    icon: Icons.wb_sunny_outlined,
  ),
  GoTo(
    GoToKind.setting,
    'Letter settings',
    route: '/letters/settings',
    aliases: [
      'your letter',
      'delivery',
      'schedule',
      'letter length',
      'read aloud',
    ],
    icon: Icons.mail_outline,
  ),
  GoTo(
    GoToKind.setting,
    'Your letter’s purpose',
    route: '/letters/settings?at=librarian',
    aliases: ['librarian', 'mission', 'purpose'],
    icon: KitQuill.icon,
  ),
  GoTo(
    GoToKind.setting,
    'Notifications',
    route: '/settings/notifications',
    aliases: ['channels', 'alerts'],
    icon: Icons.notifications_none,
  ),
  GoTo(
    GoToKind.setting,
    'Scripture',
    route: '/settings/scripture',
    aliases: ['verse search', 'readings letter', 'bible'],
    icon: Icons.format_quote,
  ),
  GoTo(
    GoToKind.setting,
    'Generative AI',
    route: '/settings/ai',
    aliases: ['ai', 'video reading'],
    icon: Icons.auto_awesome_outlined,
  ),
  GoTo(
    GoToKind.setting,
    'Summaries',
    route: '/settings/summaries',
    aliases: ['summary style'],
    icon: Icons.title,
  ),
  GoTo(
    GoToKind.setting,
    'Connected sources',
    route: '/settings/sources',
    aliases: ['organization', 'google drive', 'dropbox', 'notion', 'onedrive'],
    icon: Icons.cloud_outlined,
  ),
  GoTo(
    GoToKind.setting,
    'Account',
    route: '/settings/account',
    aliases: ['plan', 'sign out', 'log out', 'upgrade'],
    icon: Icons.person_outline,
  ),
];

/// Lower case, punctuation as space, runs of space as one: the form a query
/// and a name are compared in. Curly quotes and dashes are punctuation.
String goToFold(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{N}]+", unicode: true), ' ')
    .trim();

/// How well [query] names [g]: 100 its whole name (or an alias, 90), 80 the
/// start of its name (an alias's, 70), 60 every query word starting a word of
/// its name (50 of an alias), else 0. Already folded.
int goToScore(String query, GoTo g) {
  if (query.isEmpty) return 0;
  int score(String name, int whole, int start, int words) {
    final n = goToFold(name);
    if (n == query) return whole;
    if (n.startsWith(query)) return start;
    final ws = n.split(' ');
    final qs = query.split(' ');
    if (qs.every((q) => ws.any((w) => w.startsWith(q)))) return words;
    return 0;
  }

  var best = score(g.title, 100, 80, 60);
  for (final a in g.aliases) {
    final s = score(a, 90, 70, 50);
    if (s > best) best = s;
  }
  return best;
}

/// The rows for [query], best first, at most [limit]; within a score, the
/// order [all] lists them (pages, settings, the Guide, then the library).
List<GoTo> goToMatches(String query, List<GoTo> all, {int limit = 8}) {
  final q = goToFold(query);
  if (q.isEmpty) return const [];
  final scored = <(int, int, GoTo)>[
    for (final (i, g) in all.indexed)
      if (goToScore(q, g) case final s when s > 0) (s, i, g),
  ]..sort((a, b) => a.$1 != b.$1 ? b.$1 - a.$1 : a.$2 - b.$2);
  return [for (final e in scored.take(limit)) e.$3];
}

/// One destination the query names outright: the only match scoring 80 or
/// more (a whole name or alias, or the start of a name). Then the passages
/// search does not run on a pause — the reader came to go there — though
/// Return still runs it.
GoTo? goToStrong(String query, List<GoTo> all) {
  final q = goToFold(query);
  if (q.isEmpty) return null;
  GoTo? only;
  for (final g in all) {
    if (goToScore(q, g) >= 80) {
      if (only != null) return null;
      only = g;
    }
  }
  return only;
}

/// Whether a pause runs the passages search on its own: two words or more,
/// and no strong match. One word is usually a name, and Return still asks.
bool goToSearchesOnPause(String query, List<GoTo> all) {
  final words = goToFold(query).split(' ').where((w) => w.isNotEmpty);
  return words.length >= 2 && goToStrong(query, all) == null;
}

/// The Guide's sections, and each named entry under the section that holds
/// it, so *trouble with a letter* finds Troubleshooting (`/guide?at={id}`).
List<GoTo> goToGuide(Guide g) {
  String at(String id) => '/guide?at=$id';
  final label = {for (final s in g.sections) s.id: s.label};
  GoTo entry(String section, String name) => GoTo(
    GoToKind.guide,
    name,
    route: at(section),
    aliases: [?label[section]],
    icon: Icons.book_outlined,
  );
  return [
    for (final s in g.sections)
      GoTo(GoToKind.guide, s.label, route: at(s.id), icon: Icons.book_outlined),
    for (final t in g.types) entry('types', t.name),
    for (final e in g.ways) entry('ways', e.name),
    for (final e in g.cases) entry('cases', e.name),
    for (final e in g.algorithm) entry('algorithm', e.name),
    for (final e in g.trouble) entry('trouble', e.name),
  ];
}

/// The shelves the app holds, each its own page.
List<GoTo> goToShelves(Iterable<Tag> shelves) => [
  for (final t in shelves)
    if (t.title.trim().isNotEmpty)
      GoTo(
        GoToKind.shelf,
        t.title,
        route: '/shelves/${t.id}',
        icon: Icons.shelves,
      ),
];

/// The sources the app holds, by title, each opening in the reader.
List<GoTo> goToSources(Iterable<Document> docs) => [
  for (final d in docs)
    if (d.title.trim().isNotEmpty)
      GoTo(
        GoToKind.source,
        d.title,
        route: '/reader/${d.id}',
        icon: Icons.description_outlined,
      ),
];

/// The letters the app holds (the archive Home and Letters read), by title;
/// the caller opens one as its sheet ([GoTo.payload]).
List<GoTo> goToLetters(
  Iterable<Newsletter> letters,
  String Function(Newsletter) title,
) => [
  for (final n in letters)
    if (n.isBuiltLetter)
      GoTo(GoToKind.letter, title(n), icon: Icons.mail_outlined, payload: n),
];
