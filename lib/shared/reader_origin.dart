/// Where the Reader was opened FROM (4.65.0, ADR-101).
///
/// The Reader is the one screen every other screen links INTO, and its back
/// control therefore names the screen it was opened from and returns there. It
/// said `Library` and went to `/sources` whatever opened it, which was wrong on
/// six of the seven paths in — and wrong out loud, since the one control that
/// names a destination named the wrong one.
///
/// The origin travels as `?from=` on the Reader's own address, so it survives a
/// reload and a shared link. On this client the Reader is also PUSHED from a
/// citation, so the platform back gesture arrives in the same place.
library;

import '../models/document.dart';
import '../models/tag.dart';
import 'cloud_providers.dart';

/// The label for every route a screen can open the Reader from. **Closed**: a
/// route with no entry here gets [readerOriginDefault] rather than a name
/// guessed from its path. Both directions are gated
/// (`test/contract/reader_origin_test.dart`), because a one-way map is half a
/// vocabulary — the `docKind()`/`KIND_ORDER` shape that dropped every podcast
/// out of the Sources view.
const Map<String, String> readerOriginLabels = <String, String>{
  '/': 'Home',
  '/sources': 'Library',
  // Add a source's Just added (direction D) — web's backOrigin label.
  '/sources/add': 'Add a source',
  '/search': 'Search',
  '/ask': 'Ask',
  '/activity': 'Activity',
  '/letters': 'Letters',
  '/shelves': 'Shelves',
  // The shelf map (5.25.0, ADR-177) — `Shelf map`, web's backOrigin table.
  '/shelves/map': 'Shelf map',
  '/study': 'Deep study',
  // A proposal's Open source (UI-only at 5.110.0, screens/review.md
  // §Proposals). The Reader it pushes pops back to the review's sheet; the
  // name is what that back control says, and a cold `?from=/review` returns
  // to the inbox.
  '/review': 'For your review',
};

/// Another source whose title is not known (5.58.0, ADR-212): it is outside
/// the documents window, or the window has not answered yet.
const String readerOriginSourceLabel = 'Source';

/// What the Reader shows when it knows nothing about where the reader came
/// from: a cold open — a newsletter link, a notification, a shared URL — and
/// every `from` this file refuses. It is 1.0.0's behaviour, and the honest one.
const ReaderOrigin readerOriginDefault = ReaderOrigin('Library', '/sources');

class ReaderOrigin {
  final String label;
  final String path;

  const ReaderOrigin(this.label, this.path);
}

/// A settings page opened from a page that links to it (kit §28, *A setting has
/// one home*): [path] carrying where it was opened from, for [namedOrigin], and
/// the place in it to open [at].
String settingsFrom(String path, String from, {String? at}) =>
    Uri(path: path, queryParameters: {'from': from, 'at': ?at}).toString();

/// The page a settings page was opened from, or null when `from` names none of
/// the app's own (web `namedOrigin`): that page then names its own parent.
ReaderOrigin? namedOrigin(String? from,
    {List<Tag> tags = const [], List<Document> documents = const []}) {
  final o = readerOrigin(from, tags: tags, documents: documents);
  return o.path == from ? o : null;
}

/// Resolve a `?from=` into a label and a destination.
///
/// A value is honoured only when it is one of the app's OWN addresses, matched
/// whole: a foreign origin (`https://…`, `//host`), a path this app does not
/// have, a query or fragment riding inside a segment, and anything with a
/// trailing slash are all dropped rather than guessed at.
///
/// [tags] names a shelf origin with the shelf's own title when the caller has
/// the shelves loaded; a shelf that is gone or still loading falls back to the
/// index's name, because the reader still came from there.
///
/// [documents] names a SOURCE origin — `/reader/{docId}`, the Reader opened
/// from another source's Notion page link (5.58.0, ADR-212) — by that
/// source's title while the documents subscription holds it, and
/// [readerOriginSourceLabel] when it does not; the destination stands either
/// way, as a shelf's does. One level: that source's own way back is not
/// carried (a pushed Reader pops back to the source page itself, which still
/// knows its own).
ReaderOrigin readerOrigin(String? from,
    {List<Tag> tags = const [], List<Document> documents = const []}) {
  if (from == null || from.isEmpty) return readerOriginDefault;
  if (!from.startsWith('/') || from.startsWith('//')) return readerOriginDefault;
  if (from.contains('?') || from.contains('#')) return readerOriginDefault;
  if (from.length > 1 && from.endsWith('/')) return readerOriginDefault;

  final label = readerOriginLabels[from];
  if (label != null) return ReaderOrigin(label, from);

  // Ask carries two id-bearing forms, and both are the same screen to a reader:
  // the conversation they left (ADR-101) and the shelf-scoped screen they
  // started one from (ADR-098).
  final ask = RegExp(r'^/ask/(shelf|thread)/([A-Za-z0-9_.~:@+-]+)$');
  if (ask.hasMatch(from)) return ReaderOrigin(readerOriginLabels['/ask']!, from);

  // A shelf is named by the shelf, not by the index — it is the one origin the
  // reader thinks of by name.
  final shelf = RegExp(r'^/shelves/([A-Za-z0-9_.~:@+-]+)$').firstMatch(from);
  if (shelf != null) {
    final id = shelf.group(1);
    for (final tag in tags) {
      if (tag.id == id && tag.title.isNotEmpty) {
        return ReaderOrigin(tag.title, from);
      }
    }
    return ReaderOrigin(readerOriginLabels['/shelves']!, from);
  }

  // A connected service's own page (5.59.0, ADR-213) is named by the service
  // (web `backOrigin`: `providerName`). `/sources/add` is matched whole above.
  final service = RegExp(r'^/sources/([a-z_]+)$').firstMatch(from);
  if (service != null) {
    final name = cloudProviders[service.group(1)]?.name;
    if (name != null) return ReaderOrigin(name, from);
    return readerOriginDefault;
  }

  // Another source (ADR-212).
  final source = RegExp(r'^/reader/([A-Za-z0-9_.~:@+-]+)$').firstMatch(from);
  if (source != null) {
    final id = source.group(1);
    for (final d in documents) {
      if (d.id == id && d.title.isNotEmpty) return ReaderOrigin(d.title, from);
    }
    return ReaderOrigin(readerOriginSourceLabel, from);
  }

  return readerOriginDefault;
}
