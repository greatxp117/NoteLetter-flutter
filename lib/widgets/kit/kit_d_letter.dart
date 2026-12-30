// The stored letter, read for the D surfaces that quote it (web
// `src/kit/d/letter.js`). F-141 built it here for Home, its first consumer.

import 'dart:math' as math;

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../../models/newsletter.dart';
import '../../models/newsletter_settings.dart';
import '../../models/study.dart';
import 'kit_d_format.dart';

// ── The stored letter, read without opening it ──────────────────────────────

/// A stored letter's volume, number and title (web `letterHead`).
class KitLetterHead {
  final String? vol;
  final String? no;
  final String title;
  const KitLetterHead({this.vol, this.no, required this.title});
}

/// The folio is one line: `Vol. I · No. 253 · …`. `No.` is read only where it
/// follows the volume, so a passage that happens to say "No. 5" is never taken
/// for the letter's number.
final RegExp _folio = RegExp(r'Vol\. ([IVXLC]+)(?:\s*·\s*No\. (\d+))?');

/// `{vol, no, title}` (web `letterHead`). Vol and No come from the folio in
/// `text_body`, each dropped when absent — the backend drops `No.` rather than
/// guess it. The title is the subject after *Your NoteLetter — *, else *Your
/// letter*.
KitLetterHead kitLetterHead(Newsletter? letter) {
  final f = _folio.firstMatch(letter?.textBody ?? '');
  final parts = (letter?.subject ?? '').split(' — ');
  final rest = parts.length > 1 ? parts.sublist(1).join(' — ') : '';
  return KitLetterHead(
    vol: f?.group(1),
    no: f?.group(2),
    title: rest.isEmpty ? 'Your letter' : rest,
  );
}

/// One passage of a letterheaded letter, as Home's card quotes it.
class KitLetterSection {
  /// 1-based, the passage's place in the letter.
  final int n;
  final String title;

  /// An excerpt of at most about 280 characters, cut at a word.
  final String text;

  /// The source's title, from the card's *Read “…” in context →* link.
  final String? source;
  final String? docId;

  const KitLetterSection({
    required this.n,
    required this.title,
    required this.text,
    this.source,
    this.docId,
  });
}

const int _excerpt = 280;

/// At most about 280 characters, cut at a word, trailing punctuation dropped,
/// an ellipsis after (web `excerpt`).
String kitLetterExcerpt(String? s) {
  final t = (s ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.length <= _excerpt) return t;
  final cut = t.substring(0, _excerpt);
  final end = math.max(cut.lastIndexOf(' '), _excerpt - 40);
  return '${cut.substring(0, end).replaceAll(RegExp(r'[,;:.\s]+$'), '')}…';
}

/// A passage block's words, each block in it ending a word (web `blockText`,
/// library.md §Built). `Element.text` joins a heading and the paragraph after
/// it with nothing between them — *Chapter TwoBefore the liquidBrown the
/// meat…* — so a block element, and a `<br>`, puts a space on each side of its
/// text. [kitLetterExcerpt] collapses the runs.
const Set<String> _blockTags = {
  'address', 'article', 'aside', 'blockquote', 'br', 'dd', 'div', 'dl', 'dt',
  'figcaption', 'figure', 'footer', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
  'header', 'hr', 'li', 'main', 'nav', 'ol', 'p', 'pre', 'section', 'table',
  'tbody', 'td', 'tfoot', 'th', 'thead', 'tr', 'ul',
};

String kitLetterBlockText(dom.Node? node) {
  if (node == null) return '';
  final out = StringBuffer();
  for (final c in node.nodes) {
    if (c is dom.Text) {
      out.write(c.data);
    } else if (c is dom.Element) {
      final block = _blockTags.contains(c.localName?.toLowerCase());
      if (block) out.write(' ');
      out.write(kitLetterBlockText(c));
      if (block) out.write(' ');
    }
  }
  return out.toString();
}

final RegExp _readerHref = RegExp(r'/reader/([^/?#]+)');
final RegExp _inContext = RegExp(r'Read “(.+)” in context');

/// The `<h2>`s that title a passage card (web `letterCardHeads`). A letter sent
/// before 5.74.0 can hold a passage's own `<h2>` inside the block after its
/// card's title (4 of 44 of Xavier's letters), and that one is not a card: it
/// has no source and no place in the count.
List<dom.Element> kitLetterCardHeads(dom.Document doc) {
  final bodies = <dom.Element>[];
  final out = <dom.Element>[];
  bool inside(dom.Element e, dom.Element body) {
    for (dom.Node? n = e; n != null; n = n.parentNode) {
      if (identical(n, body)) return true;
    }
    return false;
  }

  for (final h in doc.querySelectorAll('h2')) {
    if (bodies.any((b) => inside(h, b))) continue;
    final next = h.nextElementSibling;
    if (next != null) bodies.add(next);
    out.add(h);
  }
  return out;
}

/// The passages of a letterheaded letter (web `letterSections`). Each passage
/// card in `html_body` is an `<h2>` (its title), the passage block after it,
/// and the *Read “…” in context →* link back to the reader (INV-21) — the only
/// places a passage's source and document id are written. Our own server
/// render, parsed INERT: `package:html` builds a tree and runs nothing, loads
/// nothing, and only TEXT leaves this function. A letter written before the
/// letterhead has no such cards and yields no passages.
List<KitLetterSection> kitLetterSections(Newsletter? letter) {
  final html = letter?.htmlBody ?? '';
  if (!html.contains('data-nl-letterhead')) return const [];
  final doc = html_parser.parse(html);
  final out = <KitLetterSection>[];
  final heads = kitLetterCardHeads(doc);
  for (var i = 0; i < heads.length; i++) {
    final h = heads[i];
    final title = h.text.trim();
    // Web maps first and filters after, so `n` keeps the passage's place.
    if (title.isEmpty) continue;
    final card = h.parent;
    final body = h.nextElementSibling;
    dom.Element? link;
    if (card != null) {
      for (final a in card.querySelectorAll('a[href]')) {
        if ((a.attributes['href'] ?? '').contains('/reader/')) {
          link = a;
          break;
        }
      }
    }
    final m = link == null
        ? null
        : _readerHref.firstMatch(link.attributes['href'] ?? '');
    final src = link == null ? null : _inContext.firstMatch(link.text);
    String? docId;
    if (m != null) {
      try {
        docId = Uri.decodeComponent(m.group(1)!);
      } catch (_) {
        docId = null;
      }
    }
    out.add(
      KitLetterSection(
        n: i + 1,
        title: title,
        text: kitLetterExcerpt(kitLetterBlockText(body)),
        source: src?.group(1),
        docId: docId,
      ),
    );
  }
  return out;
}

final RegExp _readerLink = RegExp(
  r'<a\b[^>]*\bhref="([^"]*/reader/[^"]*)"[^>]*>([\s\S]*?)</a>',
  caseSensitive: false,
);
final RegExp _tag = RegExp(r'<[^>]*>');
final RegExp _readInContext = RegExp(r'^\s*Read\b[\s\S]*\bin context\b');
final Expando<List<String>> _drew = Expando<List<String>>();

/// The sources a letter's passages came from, in its order, each once (web
/// `letterDocIds`): read off its *Read “…” in context* links, the only place it
/// names one (its echoes, and what was added since, link to the reader too, and
/// are not what it drew from). A letter's row reads thirty of these at once, so
/// it is a scan, not a parse, kept per letter. A readings letter's record names
/// them itself, under each reading.
List<String> kitLetterDocIds(Newsletter? letter) {
  if (letter == null) return const [];
  final known = _drew[letter];
  if (known != null) return known;
  final ids = <String>{};
  if (letter.readings.isNotEmpty) {
    for (final r in letter.readings) {
      for (final p in r.passages) {
        final id = p.documentId;
        if (id.isNotEmpty) ids.add(id);
      }
    }
  } else {
    for (final a in _readerLink.allMatches(letter.htmlBody)) {
      if (!_readInContext.hasMatch(a.group(2)!.replaceAll(_tag, ''))) continue;
      final m = _readerHref.firstMatch(a.group(1)!);
      if (m == null) continue;
      try {
        ids.add(Uri.decodeComponent(m.group(1)!));
      } catch (_) {}
    }
  }
  return _drew[letter] = ids.toList(growable: false);
}

/// Everything Home's letter card draws (web `letterParts`).
class KitLetterParts {
  final String? vol;
  final String? no;
  final String title;
  final List<KitLetterSection> sections;
  final String lede;

  /// `chunk_ids.length`, or null when the record carries none — unmeasured,
  /// never 0 (ADR-109).
  final int? count;

  /// The letter's reading time ([letterMinutes]: its `reading_minutes`, else a
  /// minute a passage), or null with [count].
  final int? minutes;

  /// `generated_at`.
  final int? at;

  const KitLetterParts({
    this.vol,
    this.no,
    required this.title,
    required this.sections,
    required this.lede,
    this.count,
    this.minutes,
    this.at,
  });
}

/// Web `letterParts`; null for no letter.
KitLetterParts? kitLetterParts(Newsletter? letter) {
  if (letter == null) return null;
  final h = kitLetterHead(letter);
  return KitLetterParts(
    vol: h.vol,
    no: h.no,
    title: h.title,
    sections: kitLetterSections(letter),
    lede: letter.ledeOf(240),
    count: letter.chunkIdsKnown ? letter.chunkIds.length : null,
    minutes: letter.chunkIdsKnown
        ? letterMinutes(letter, letter.chunkIds.length)
        : null,
    at: letter.generatedAt,
  );
}

/// The letter read, as Home holds it (web `{letter: undefined | null | record,
/// error}`): [answered] false is in flight; answered with no [letter] is an
/// ANSWER (none built yet); [error] is the only failure.
class KitLetterRead {
  final bool answered;
  final Newsletter? letter;
  final String? error;
  const KitLetterRead({this.answered = false, this.letter, this.error});
}

/// The letter's schedule as Home reads it (web `useLetterSchedule`). A failed
/// read is [KitLetterSchedule.failed]: every claim about the schedule is null,
/// so the next-letter line and the letter chips withdraw while the panel shows
/// the failure. Null (no instance) is a read still out.
class KitLetterSchedule {
  /// Delivery is ON (`enabled: true`); null when the read failed.
  final bool? on;

  /// *8:00 AM*, or null.
  final String? time;

  /// *Today, 8:00 AM* / *Tomorrow, 8:00 AM* / *Monday, 8:00 AM* while on.
  final String? next;

  const KitLetterSchedule({this.on, this.time, this.next});

  static const KitLetterSchedule failed = KitLetterSchedule();

  factory KitLetterSchedule.of(NewsletterSettings s, {DateTime? now}) {
    final on = s.enabled;
    return KitLetterSchedule(
      on: on,
      time: kitClock(s.deliveryTime),
      next: on
          ? kitNextAt(
              s.deliveryTime,
              frequency: s.frequency.isEmpty ? 'daily' : s.frequency,
              now: now,
            )
          : null,
    );
  }
}

/// The library's state, read once from the documents read (screens/library.md
/// §Composition): [loading] and [failed] are not states of the library at all
/// — they claim nothing (INV-24).
enum KitLibState { loading, failed, empty, reading, ready }

/// The standfirst's first sentence: what the letter is (web `letterSentence`).
/// With no letter yet it says only what the other reads support.
String? kitLetterSentence(
  KitLetterRead st,
  KitLetterParts? parts, {
  KitLibState libState = KitLibState.reading,
  KitLetterSchedule? sched,
  DateTime? now,
}) {
  if (st.error != null) return 'Couldn’t load your latest letter.';
  if (!st.answered) return null;
  if (parts == null) {
    if (libState == KitLibState.ready) return 'No letters yet.';
    if (libState != KitLibState.reading) return null;
    if (sched != null && sched.on == false) {
      return 'NoteLetter is reading your library.';
    }
    final next = sched?.next;
    if (next != null && !next.startsWith('Tomorrow')) {
      return 'NoteLetter is reading your library. Your next letter will use '
          'what’s been read so far.';
    }
    return 'NoteLetter is reading your library. Tomorrow’s letter will use '
        'what’s been read so far.';
  }
  final n = parts.count;
  final what = n == null
      ? ''
      : ' (${kitSay(n)} ${n == 1 ? 'passage' : 'passages'} from your '
          'library)';
  return kitIsToday(parts.at, now)
      ? 'Today’s letter, “${parts.title},” is ready$what.'
      : 'Your latest letter, “${parts.title},” is from '
            '${kitLongDay(parts.at ?? 0)}$what.';
}

/// Questions waiting in Deep study (web `studyDue`): the newest session's ONE
/// reading (`screens/library.md` §Data, 5.49.0) — Home's desk sentence, its
/// ledger row and its study band, and Study's *Today*, all read this, so none
/// of them can disagree. Every count is QUESTIONS, never items: [fresh] /
/// [review] are the questions of `kind: new` / `kind: review` items (an
/// exam-ramp review is a review); an item of any other kind counts toward
/// [total] only. [started] is at least one response.
class KitStudyDue {
  final int left;
  final String programTitle;
  final String? id;
  final int total;
  final int answered;
  final int fresh;
  final int review;
  final int? at;
  const KitStudyDue(
    this.left,
    this.programTitle, {
    this.id,
    int? total,
    this.answered = 0,
    this.fresh = 0,
    this.review = 0,
    this.at,
  }) : total = total ?? left;

  bool get started => answered > 0;
}

/// The session those surfaces read: the newest one that has been made (web
/// `newestMade`). A row exists as `generating`, with no questions, from the
/// moment it is requested.
StudySession? kitNewestMade(List<StudySession> sessions) =>
    sessions.where((s) => s.status != 'generating').firstOrNull;

/// The newest session that was DELIVERED (`sent`, or `email_failed` — in-app
/// delivery is real delivery, INV-17) and its questions not yet graded. Null
/// when nothing waits.
KitStudyDue? kitStudyDue(StudySession? session) {
  if (session == null ||
      (session.status != 'sent' && session.status != 'email_failed')) {
    return null;
  }
  var total = 0, fresh = 0, review = 0;
  for (final it in session.items) {
    final n = it.questions.length;
    total += n;
    if (it.kind == 'new') {
      fresh += n;
    } else if (it.kind == 'review') {
      review += n;
    }
  }
  final answered = session.responses.length;
  final left = math.max(0, total - answered);
  if (left <= 0) return null;
  return KitStudyDue(
    left,
    session.programTitle.isEmpty ? 'Deep study' : session.programTitle,
    id: session.id,
    total: total,
    answered: answered,
    fresh: fresh,
    review: review,
    at: session.generatedAt,
  );
}

/// The study band's eyebrow (web `sentPhrase`, `screens/library.md`
/// §Composition item 4): when the session was sent, on this device's clock —
/// its time today (*sent 7:00 AM*), *sent yesterday*, else its short date
/// (*sent Mon, Nov 2*). Null without a `generated_at`: the eyebrow is then
/// *Deep study* alone.
String? kitSentPhrase(int? ms, [DateTime? now]) {
  if (ms == null) return null;
  final n = now ?? DateTime.now();
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  if (kitIsToday(ms, n)) {
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return 'sent ${kitClock('$hh:$mm')}';
  }
  if (kitIsToday(ms, DateTime(n.year, n.month, n.day - 1))) {
    return 'sent yesterday';
  }
  return 'sent ${kitShortDay(ms)}';
}

/// The band's line of counts (web `studyBandLine`), as (lead, rest): the lead
/// figure is drawn bold. Figures, never words; the noun agrees with the
/// total; a measured 0 is drawn.
(String, String) kitStudyBandLine(KitStudyDue due) {
  final q = due.total == 1 ? 'question' : 'questions';
  return due.started
      ? (
          '${due.left}',
          ' of ${due.total} $q left, ${due.answered} already answered',
        )
      : (
          '${due.total}',
          ' $q waiting: ${due.fresh} new, ${due.review} due for review',
        );
}

/// The standfirst's second sentence: what is waiting (web `deskSentence`).
/// [review] is a MEASURED count or null — an unmeasured count says nothing
/// here; [atLimit]: the review read hit its limit, so the count is a floor.
String? kitDeskSentence({KitStudyDue? due, int? review, bool atLimit = false}) {
  final bits = <String>[];
  if (due != null) {
    bits.add(
      '${kitSay(due.left)} '
      '${due.left == 1 ? 'question waits' : 'questions wait'} in Deep study',
    );
  }
  if (review != null && review != 0) {
    bits.add(
      '${atLimit ? '${kitThousands(review)}+' : kitSay(review)} '
      '${review == 1 && !atLimit ? 'thing is' : 'things are'} set aside for '
      'your review',
    );
  }
  return bits.isEmpty ? null : '${kitCap(bits.join(', and '))}.';
}

