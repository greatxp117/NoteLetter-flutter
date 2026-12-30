// The letter, drawn in the app's own type (screens/letters.md §The full
// letter).
//
// A letterheaded `html_body` (ADR-087) is HTML MAIL: nested tables, inline
// styles, a 640px page built for an inbox. Hosted bare in the app it reads as
// an email inside an app: small type on a phone, the letter's own masthead
// under the app's. The full letter reads the SAME stored body, parsed inert by
// `package:html` (nothing runs, nothing loads), into the parts the backend
// wrote: the librarian's note, each passage card (its source, title, passage,
// *Why this, today*, its link back, its echo), *Added since your last letter*,
// the closing. It draws them as the source page draws a source: §31 numbered
// heads, the reader's serif, the running line following them. Nothing is
// rewritten: every word drawn is a word the letter carries. A letter written
// before the letterhead has no cards and yields no document; it is shown as it
// was sent.

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../../models/newsletter.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_d_covers.dart' show KitSourceCover;
import 'kit_d_letter.dart' show kitLetterCardHeads;
import 'kit_d_parts.dart';
import 'kit_icon.dart';
import 'kit_letter.dart' show KitLetterPiece, kitLetterFlow;
import 'kit_source_link.dart';
import 'kit_text.dart';

// ── The document ────────────────────────────────────────────────────────────

/// A run of a passage's words: bold, italic, or *marked* (the letter's solid
/// fill, stronger than the reader's wash).
class KitLetterSpan {
  final String text;
  final bool bold;
  final bool italic;
  final bool marked;
  const KitLetterSpan(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.marked = false,
  });
}

/// One block of a passage, as the letter wrote it.
sealed class KitLetterBlock {
  const KitLetterBlock();
}

class KitLetterPara extends KitLetterBlock {
  final List<KitLetterSpan> spans;
  const KitLetterPara(this.spans);
}

class KitLetterHeading extends KitLetterBlock {
  final String text;
  const KitLetterHeading(this.text);
}

class KitLetterList extends KitLetterBlock {
  final bool ordered;
  final List<List<KitLetterSpan>> items;
  const KitLetterList(this.items, {this.ordered = false});
}

class KitLetterImage extends KitLetterBlock {
  final String src;
  final String alt;

  /// The figure's own caption, drawn under it. An `alt` alone is not one.
  final String caption;
  const KitLetterImage(this.src, this.alt, {this.caption = ''});
}

/// §17.1 — an extraction marker standing as its own block (*On screen*).
class KitLetterAside extends KitLetterBlock {
  final String label;
  final String text;
  const KitLetterAside(this.label, this.text);
}

class KitLetterRule extends KitLetterBlock {
  const KitLetterRule();
}

/// The passage one card quotes beside it (component-kit §43, *Elsewhere in
/// your library*).
class KitLetterEcho {
  final String quote;
  final String? source;
  final String? docId;
  final String? chunkId;
  const KitLetterEcho({
    required this.quote,
    this.source,
    this.docId,
    this.chunkId,
  });
}

/// One passage card.
class KitLetterCardDoc {
  /// 1-based, its place in the letter.
  final int n;
  final String title;

  /// The source's title (the card's label, else its *Read “…” in context*).
  final String? source;

  /// The card the letter leads with (`§ 01 · Lead`).
  final bool lead;
  final List<KitLetterBlock> blocks;

  /// *Why this, today:* — the librarian's line, without its label.
  final String? why;
  final String? docId;
  final String? chunkId;
  final KitLetterEcho? echo;

  const KitLetterCardDoc({
    required this.n,
    required this.title,
    required this.blocks,
    this.source,
    this.lead = false,
    this.why,
    this.docId,
    this.chunkId,
    this.echo,
  });
}

/// A source *Added since your last letter*.
class KitLetterAdded {
  final String title;
  final String? count;
  final String? docId;
  const KitLetterAdded(this.title, {this.count, this.docId});
}

/// A letterheaded letter's parts, in the order it was written.
class KitLetterDoc {
  final String? folio;
  final String title;
  final String? noteLabel;
  final List<String> note;
  final String? noteSign;
  final List<KitLetterCardDoc> cards;
  final String? addedSentence;
  final List<KitLetterAdded> added;
  final String? addedMore;
  final List<String> closing;

  const KitLetterDoc({
    required this.title,
    required this.cards,
    this.folio,
    this.noteLabel,
    this.note = const [],
    this.noteSign,
    this.addedSentence,
    this.added = const [],
    this.addedMore,
    this.closing = const [],
  });
}

// ── Reading it ──────────────────────────────────────────────────────────────

String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// An element's own words with the space a block puts between its parts.
String _words(dom.Node? n) {
  if (n == null) return '';
  final out = StringBuffer();
  for (final c in n.nodes) {
    if (c is dom.Text) {
      out.write(c.data);
    } else if (c is dom.Element) {
      final block = _blockTags.contains(c.localName);
      if (block || c.localName == 'br') out.write(' ');
      out.write(_words(c));
      if (block) out.write(' ');
    }
  }
  return out.toString();
}

const Set<String> _blockTags = {
  'address',
  'article',
  'aside',
  'blockquote',
  'dd',
  'div',
  'dl',
  'dt',
  'figcaption',
  'figure',
  'footer',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'header',
  'hr',
  'li',
  'main',
  'nav',
  'ol',
  'p',
  'pre',
  'section',
  'table',
  'tbody',
  'td',
  'tfoot',
  'th',
  'thead',
  'tr',
  'ul',
};

final RegExp _readerHref = RegExp(r'/reader/([^/?#]+)(?:\?p=([^&#]+))?');

(String?, String?) _ids(String? href) {
  final m = href == null ? null : _readerHref.firstMatch(href);
  if (m == null) return (null, null);
  String? dec(String? s) {
    if (s == null) return null;
    try {
      return Uri.decodeComponent(s);
    } catch (_) {
      return null;
    }
  }

  return (dec(m.group(1)), dec(m.group(2)));
}

dom.Element? _readerLink(dom.Element? e) {
  if (e == null) return null;
  for (final a in e.querySelectorAll('a[href]')) {
    if ((a.attributes['href'] ?? '').contains('/reader/')) return a;
  }
  return null;
}

bool _marked(dom.Element e) {
  final style = (e.attributes['style'] ?? '').toLowerCase();
  return e.localName == 'mark' || style.contains('background');
}

/// A run of inline content as spans, styles carried down.
void _inline(
  dom.Node n,
  List<KitLetterSpan> out, {
  bool bold = false,
  bool italic = false,
  bool marked = false,
}) {
  for (final c in n.nodes) {
    if (c is dom.Text) {
      if (c.data.isEmpty) continue;
      out.add(
        KitLetterSpan(
          c.data.replaceAll(RegExp(r'\s+'), ' '),
          bold: bold,
          italic: italic,
          marked: marked,
        ),
      );
    } else if (c is dom.Element) {
      final tag = c.localName;
      if (tag == 'br') {
        out.add(const KitLetterSpan('\n'));
        continue;
      }
      if (tag == 'img' || tag == 'script' || tag == 'style') continue;
      _inline(
        c,
        out,
        bold: bold || tag == 'strong' || tag == 'b',
        italic: italic || tag == 'em' || tag == 'i',
        marked: marked || _marked(c),
      );
    }
  }
}

/// Spans with their edges trimmed and empty runs dropped; empty → null.
List<KitLetterSpan>? _trimmed(List<KitLetterSpan> spans) {
  final out = [
    for (final s in spans)
      if (s.text.isNotEmpty) s,
  ];
  while (out.isNotEmpty && out.first.text.trim().isEmpty) {
    out.removeAt(0);
  }
  while (out.isNotEmpty && out.last.text.trim().isEmpty) {
    out.removeLast();
  }
  if (out.isEmpty) return null;
  KitLetterSpan re(KitLetterSpan s, String t) =>
      KitLetterSpan(t, bold: s.bold, italic: s.italic, marked: s.marked);
  out[0] = re(out.first, out.first.text.trimLeft());
  out[out.length - 1] = re(out.last, out.last.text.trimRight());
  return out;
}

/// §17.1's aside: a box of exactly two divs, a short label over its words.
KitLetterAside? _aside(dom.Element e) {
  final kids = e.children;
  if (kids.length != 2 || kids.any((k) => k.localName != 'div')) return null;
  if (kids.first.children.isNotEmpty) return null;
  final label = _clean(kids.first.text);
  if (label.isEmpty || label.length > 24) return null;
  final text = _clean(_words(kids.last));
  if (text.isEmpty) return null;
  return KitLetterAside(label, text);
}

/// A passage's blocks, as it was written.
List<KitLetterBlock> kitLetterBlocks(dom.Element? body) {
  final out = <KitLetterBlock>[];
  if (body == null) return out;
  var run = <KitLetterSpan>[];
  void flush() {
    final s = _trimmed(run);
    if (s != null) out.add(KitLetterPara(s));
    run = <KitLetterSpan>[];
  }

  void walk(dom.Element e) {
    for (final c in e.nodes) {
      if (c is dom.Text) {
        if (c.data.trim().isNotEmpty || run.isNotEmpty) {
          run.add(KitLetterSpan(c.data.replaceAll(RegExp(r'\s+'), ' ')));
        }
        continue;
      }
      if (c is! dom.Element) continue;
      final tag = c.localName;
      switch (tag) {
        case 'p':
        case 'blockquote':
        case 'pre':
          flush();
          final s = <KitLetterSpan>[];
          _inline(c, s, italic: tag == 'blockquote');
          final t = _trimmed(s);
          if (t != null) out.add(KitLetterPara(t));
        case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
          flush();
          final t = _clean(_words(c));
          if (t.isNotEmpty) out.add(KitLetterHeading(t));
        case 'ul' || 'ol':
          flush();
          final items = <List<KitLetterSpan>>[];
          for (final li in c.children.where((k) => k.localName == 'li')) {
            final s = <KitLetterSpan>[];
            _inline(li, s);
            final t = _trimmed(s);
            if (t != null) items.add(t);
          }
          if (items.isNotEmpty) {
            out.add(KitLetterList(items, ordered: tag == 'ol'));
          }
        case 'figure':
          flush();
          final img = c.querySelector('img');
          final src = img?.attributes['src'] ?? '';
          final cap = _clean(c.querySelector('figcaption')?.text ?? '');
          final alt = img?.attributes['alt'] ?? '';
          if (src.isNotEmpty) {
            out.add(
              KitLetterImage(src, alt.isNotEmpty ? alt : cap, caption: cap),
            );
          }
        case 'img':
          flush();
          final src = c.attributes['src'] ?? '';
          if (src.isNotEmpty) {
            out.add(KitLetterImage(src, c.attributes['alt'] ?? ''));
          }
        case 'hr':
          flush();
          out.add(const KitLetterRule());
        case 'table':
          flush();
          for (final tr in c.querySelectorAll('tr')) {
            final cells = [
              for (final td in tr.children) _clean(_words(td)),
            ].where((s) => s.isNotEmpty).join(' · ');
            if (cells.isNotEmpty) {
              out.add(KitLetterPara([KitLetterSpan(cells)]));
            }
          }
        case 'div' || 'section' || 'article' || 'aside':
          flush();
          final a = _aside(c);
          if (a != null) {
            out.add(a);
          } else {
            walk(c);
            flush();
          }
        case 'script' || 'style':
          break;
        default:
          // Inline content between blocks joins the running paragraph.
          _inline(dom.Element.tag('span')..nodes.add(c.clone(true)), run);
      }
    }
  }

  walk(body);
  flush();
  return out;
}

const String _whyLabel = 'Why this, today:';
const String _echoHead = 'Elsewhere in your library';
const String _addedHead = 'Added since your last letter';
const String _noteHead = 'A note from your librarian';

/// The div among [e]'s descendants (or [e]) that holds exactly [text] and no
/// element: the letter's small labels.
dom.Element? _label(dom.Element e, String text) {
  for (final d in e.querySelectorAll('div')) {
    if (d.children.isEmpty && _clean(d.text) == text) return d;
  }
  return null;
}

KitLetterCardDoc _card(dom.Element h2, int n) {
  final title = _clean(h2.text);
  final card = h2.parent;
  final body = h2.nextElementSibling;
  String? source;
  var lead = false;
  final first = card?.children.isNotEmpty == true ? card!.children.first : null;
  if (first != null && !identical(first, h2)) {
    final spans = first.querySelectorAll('span');
    lead = first.text.contains('Lead');
    if (spans.length >= 2) {
      final s = _clean(spans.last.text);
      if (s.isNotEmpty) source = s;
    }
  }
  String? why;
  String? docId;
  String? chunkId;
  KitLetterEcho? echo;
  for (var e = body?.nextElementSibling; e != null; e = e.nextElementSibling) {
    final words = _clean(_words(e));
    if (words.startsWith(_whyLabel)) {
      final w = _clean(words.substring(_whyLabel.length));
      if (w.isNotEmpty) why = w;
      continue;
    }
    if (words.startsWith(_echoHead)) {
      final a = _readerLink(e);
      final divs = a?.querySelectorAll('div') ?? const <dom.Element>[];
      final quote = divs.isNotEmpty ? _clean(divs.first.text) : '';
      final src = divs.length > 1
          ? _clean(divs.last.text).replaceAll(RegExp(r'\s*→$'), '')
          : null;
      if (quote.isNotEmpty) {
        final (id, passage) = _ids(a?.attributes['href']);
        echo = KitLetterEcho(
          quote: quote,
          source: src == null || src.isEmpty ? null : src,
          docId: id,
          chunkId: passage,
        );
      }
      continue;
    }
    final a = _readerLink(e);
    if (a != null && docId == null) {
      (docId, chunkId) = _ids(a.attributes['href']);
      source ??= RegExp(r'Read “(.+)” in context').firstMatch(a.text)?.group(1);
    }
  }
  return KitLetterCardDoc(
    n: n,
    title: title,
    source: source,
    lead: lead,
    blocks: kitLetterBlocks(body),
    why: why,
    docId: docId,
    chunkId: chunkId,
    echo: echo,
  );
}

/// The letter's document, or null for a body that brings no letterhead (it is
/// shown as it was sent).
KitLetterDoc? kitLetterDoc(Newsletter? letter) {
  final html = letter?.htmlBody ?? '';
  if (!html.contains('data-nl-letterhead')) return null;
  return kitLetterDocOf(html);
}

/// [kitLetterDoc] over a body (the tests' seam).
KitLetterDoc? kitLetterDocOf(String html) {
  final doc = html_parser.parse(html);
  final root = doc.querySelector('[data-nl-letterhead]') ?? doc.body;
  if (root == null) return null;

  String? folio;
  for (final d in root.querySelectorAll('div')) {
    if (d.children.isEmpty && _clean(d.text).startsWith('Vol. ')) {
      folio = _clean(d.text);
      break;
    }
  }
  final title = _clean(root.querySelector('h1')?.text ?? '');

  // The librarian's note: the lede and the paragraphs beside it.
  String? noteLabel;
  final note = <String>[];
  String? noteSign;
  final lede = root.querySelector('[data-nl-lede]');
  final noteBox = lede?.parent;
  if (noteBox != null) {
    for (final c in noteBox.children) {
      final t = _clean(_words(c));
      if (t.isEmpty) continue;
      if (c.localName == 'p') {
        note.add(t);
      } else if (t == _noteHead || (noteLabel == null && note.isEmpty)) {
        noteLabel = t;
      } else if (t.startsWith('—')) {
        noteSign = t;
      }
    }
  }

  final heads = kitLetterCardHeads(doc);
  final cards = <KitLetterCardDoc>[
    for (var i = 0; i < heads.length; i++)
      if (_clean(heads[i].text).isNotEmpty) _card(heads[i], i + 1),
  ];

  // Added since your last letter.
  String? addedSentence;
  final added = <KitLetterAdded>[];
  String? addedMore;
  final addedLabel = _label(root, _addedHead);
  final addedBox = addedLabel?.parent;
  if (addedBox != null) {
    final p = addedBox.querySelector('p');
    if (p != null) addedSentence = _clean(p.text);
    for (final tr in addedBox.querySelectorAll('tr')) {
      final a = tr.querySelector('a[href]');
      final cells = tr.children;
      if (a == null) continue;
      added.add(
        KitLetterAdded(
          _clean(a.text),
          count: cells.length > 1 ? _clean(cells.last.text) : null,
          docId: _ids(a.attributes['href']).$1,
        ),
      );
    }
    for (final a in addedBox.querySelectorAll('a[href]')) {
      if (a.parent?.localName == 'td') continue;
      addedMore = _clean(a.text).replaceAll(RegExp(r'\s*→$'), '');
    }
  }

  // The closing: the paragraphs beside the colophon at the letter's foot.
  final closing = <String>[];
  for (final d in root.querySelectorAll('div')) {
    if (d.children.isEmpty && _clean(d.text).startsWith('NoteLetter Press')) {
      for (final p in d.parent?.children ?? const <dom.Element>[]) {
        if (p.localName == 'p') {
          final t = _clean(_words(p));
          if (t.isNotEmpty) closing.add(t);
        }
      }
      break;
    }
  }

  if (cards.isEmpty) return null;
  return KitLetterDoc(
    folio: folio,
    title: title,
    noteLabel: noteLabel,
    note: note,
    noteSign: noteSign,
    cards: cards,
    addedSentence: addedSentence,
    added: added,
    addedMore: addedMore,
    closing: closing,
  );
}

// ── Drawing it ──────────────────────────────────────────────────────────────

/// `@media (max-width: 620px)`: the note's inset and the covers' width on a
/// phone.
bool _small(BuildContext context) => MediaQuery.sizeOf(context).width <= 620;

/// What a passage's part is called: *On screen*, *Elsewhere in your library*.
TextStyle _named(BuildContext context) =>
    KitText.label(context, color: Tokens.of(context).fgSubtle);

/// The letter in the app's own type: the librarian's note on the letter's own
/// sheet of color, the one filled thing on the page; then each passage beside
/// the cover of what it is from, under its §31 numbered head (keyed by
/// [headKey], so the running line and Contents follow them); *Added since your
/// last letter*; the closing. The masthead, the player and the sheet are the
/// page's.
class KitLetterNative extends StatelessWidget {
  final KitLetterDoc doc;
  final Key Function(int i)? headKey;

  const KitLetterNative(this.doc, {super.key, this.headKey});

  @override
  Widget build(BuildContext context) {
    final noted = doc.note.isNotEmpty;
    return Column(
      key: const ValueKey('letter-native'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (noted) ...[
          GroundScope(ground: AppGround.letter, child: _Note(doc)),
          SizedBox(height: _small(context) ? 40 : 48),
        ],
        for (final (i, card) in doc.cards.indexed) ...[
          if (i > 0) const SizedBox(height: 44),
          _Card(
            card: card,
            i: i,
            headKey: headKey?.call(i),
            ruled: noted || i > 0,
          ),
        ],
        if (doc.added.isNotEmpty) ...[
          const SizedBox(height: 48),
          _Added(doc),
        ],
        if (doc.closing.isNotEmpty) ...[
          const SizedBox(height: 48),
          _Closing(doc.closing),
        ],
      ],
    );
  }
}

/// `.lf-note` — what the librarian says of the letter, on the letter's color.
class _Note extends StatelessWidget {
  final KitLetterDoc doc;
  const _Note(this.doc);

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('letter-note'),
    padding: _small(context)
        ? const EdgeInsets.fromLTRB(22, 20, 22, 18)
        : const EdgeInsets.fromLTRB(28, 24, 28, 22),
    decoration: BoxDecoration(
      color: Tokens.of(context).ground,
      borderRadius: AppRadius.xlR,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (doc.noteLabel != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(doc.noteLabel!, style: _named(context)),
          ),
        for (final p in doc.note)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(p, style: KitText.said(context, fontSize: 16.5)),
          ),
        if (doc.noteSign != null)
          Text(
            doc.noteSign!,
            style: KitText.said(context, fontSize: 16, height: 25 / 16),
          ),
      ],
    ),
  );
}

/// `.lf-card` — one passage: the cover of its source (100 wide with the words
/// 28 past it, 74 and 18 on a phone; none where the letter names no source),
/// and its words. A rule stands 26 over every one but a letter's first line.
class _Card extends StatelessWidget {
  final KitLetterCardDoc card;
  final int i;
  final Key? headKey;
  final bool ruled;

  const _Card({
    required this.card,
    required this.i,
    required this.ruled,
    this.headKey,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final small = _small(context);
    final meta = [if (card.lead) 'Lead', ?card.source].join(' · ');
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeyedSubtree(
          key: headKey ?? ValueKey('letter-head-$i'),
          child: KitLetterCardHead(n: i, title: card.title),
        ),
        const SizedBox(height: 8),
        ...kitLetterFlow([
          if (meta.isNotEmpty)
            (
              child: _SourceLine(
                meta: meta,
                docId: card.docId,
                chunkId: card.chunkId,
              ),
              top: 0,
              bottom: 16,
            ),
          for (final b in card.blocks) _block(context, b),
          if (card.why != null) (child: _Why(card.why!), top: 6, bottom: 0),
          if (card.echo != null) (child: _Echo(card.echo!), top: 16, bottom: 0),
        ]),
      ],
    );
    return Container(
      key: ValueKey('letter-card-$i'),
      padding: EdgeInsets.only(top: ruled ? 26 : 0),
      decoration: ruled
          ? BoxDecoration(border: Border(top: BorderSide(color: t.border)))
          : null,
      child: card.docId == null
          ? words
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: small ? 74 : 100,
                  child: KitSourceCover(
                    id: card.docId,
                    title: card.source ?? card.title,
                  ),
                ),
                SizedBox(width: small ? 18 : 28),
                Expanded(child: words),
              ],
            ),
    );
  }
}

/// A passage's §31 head inside the letter: [KitSecHead]'s numeral and title,
/// with no rule and no room of its own; the card brings both.
class KitLetterCardHead extends StatelessWidget {
  /// Zero-based, as [KitSecHead.n].
  final int n;
  final String title;
  const KitLetterCardHead({super.key, required this.n, required this.title});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        ExcludeSemantics(
          child: Text(
            '§ ${KitD.numeral(n)}',
            style: AppTheme.serif(
              SerifRole.figure,
              t,
              fontSize: 32,
              height: 1,
              letterSpacing: -0.02 * 32,
              color: t.fgMuted,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: AppTheme.serif(
                SerifRole.heading,
                t,
                fontSize: 28,
                height: 1.1,
                color: t.fg,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// `.lf-p`, `.lf-list li`: the passage itself, serif 18/30.
TextStyle _reading(BuildContext context) =>
    KitText.bodyReading(context, fontSize: 18, height: 30);

KitLetterPiece _block(BuildContext context, KitLetterBlock b) => switch (b) {
  KitLetterPara(:final spans) => (
    child: _Words(spans),
    top: 0,
    bottom: 16,
  ),
  KitLetterHeading(:final text) => (
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: AppTheme.serif(
          SerifRole.title,
          Tokens.of(context),
          fontSize: 19,
          height: 25 / 19,
          color: Tokens.of(context).fg,
        ),
      ),
    ),
    top: 6,
    bottom: 10,
  ),
  KitLetterList(:final items, :final ordered) => (
    child: _List(items, ordered: ordered),
    top: 0,
    bottom: 16,
  ),
  KitLetterImage(:final src, :final alt, :final caption) => (
    child: _Picture(src: src, alt: alt, caption: caption),
    top: 0,
    bottom: 18,
  ),
  KitLetterAside(:final label, :final text) => (
    child: _Aside(label, text),
    top: 0,
    bottom: 16,
  ),
  KitLetterRule() => (
    child: SizedBox(
      height: 1,
      child: ColoredBox(color: Tokens.of(context).rule),
    ),
    top: 14,
    bottom: 14,
  ),
};

/// A paragraph's words, or a list item's, with their bold, their italic and the
/// letter's mark: a solid fill, stronger than the reader's wash
/// (screens/letters.md §A letter). The fill is as tall as the letters and not
/// as their line, so a mark over two lines is two strips.
class _Words extends StatelessWidget {
  final List<KitLetterSpan> spans;
  const _Words(this.spans);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final reading = _reading(context);
    return Text.rich(
      strutStyle: StrutStyle.fromTextStyle(reading),
      TextSpan(
        style: reading,
        children: [
          for (final s in spans)
            TextSpan(
              text: s.text,
              style: TextStyle(
                fontWeight: s.bold
                    ? FontWeight.w700
                    : (s.marked ? FontWeight.w600 : null),
                fontStyle: s.italic ? FontStyle.italic : null,
                color: s.marked ? t.accentFg : null,
                height: s.marked ? kTextHeightNone : null,
                background: s.marked ? (Paint()..color = t.accent) : null,
              ),
            ),
        ],
      ),
    );
  }
}

/// `.lf-list`: the items 6 apart, their marks in the 26 before the words.
class _List extends StatelessWidget {
  final List<List<KitLetterSpan>> items;
  final bool ordered;
  const _List(this.items, {required this.ordered});

  @override
  Widget build(BuildContext context) {
    final muted = Tokens.of(context).fgMuted;
    final number = _reading(context).copyWith(color: muted);
    // The disc keeps its place beside words the reader has made larger.
    final k = MediaQuery.textScalerOf(context).scale(18) / 18;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, item) in items.indexed) ...[
          if (i > 0) const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 26,
                child: ordered
                    ? Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          '${i + 1}.',
                          textAlign: TextAlign.end,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                          style: number,
                        ),
                      )
                    // A browser's disc: 6 across, 13 before the words, its
                    // middle 7 over their baseline.
                    : Container(
                        height: 6 * k,
                        margin: EdgeInsets.fromLTRB(7, 12.5 * k, 19 - 6 * k, 0),
                        decoration: BoxDecoration(
                          color: muted,
                          shape: BoxShape.circle,
                        ),
                      ),
              ),
              Expanded(child: _Words(item)),
            ],
          ),
        ],
      ],
    );
  }
}

/// `.lf-aside`: a §17 marker's words behind a rule, under what they are.
class _Aside extends StatelessWidget {
  final String label;
  final String text;
  const _Aside(this.label, this.text);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: t.rule, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _named(context)),
          const SizedBox(height: 4),
          Text(
            text,
            style: AppTheme.sans(
              fontSize: 15,
              height: 22 / 15,
              color: t.fgMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// `{Lead · }{source}` (serif aside 15/20), a link to the passage in its source
/// when the card names one.
class _SourceLine extends StatelessWidget {
  final String meta;
  final String? docId;
  final String? chunkId;
  const _SourceLine({required this.meta, this.docId, this.chunkId});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget line(bool hover) {
      final ink = hover ? t.fg : t.fgMuted;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              meta,
              style: AppTheme.serif(
                SerifRole.aside,
                t,
                fontSize: 15,
                height: 20 / 15,
                fontStyle: FontStyle.italic,
                color: ink,
              ),
            ),
          ),
          if (docId != null) ...[
            const SizedBox(width: 6),
            KitIcon(Icons.arrow_forward, size: 14, color: ink),
          ],
        ],
      );
    }

    final id = docId;
    if (id == null) return line(false);
    return KitSourceLink(
      docId: id,
      query: _at(chunkId),
      builder: (context, open) => KitDTap(
        label: 'Read it in context: $meta',
        onTap: open,
        builder: (context, hover, focus) => line(hover),
      ),
    );
  }
}

/// The passage a link opens its source at.
String? _at(String? chunkId) =>
    chunkId == null ? null : 'p=${Uri.encodeQueryComponent(chunkId)}';

/// `.lf-why` — the librarian's reason, on the sunken ground.
class _Why extends StatelessWidget {
  final String why;
  const _Why(this.why);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: AppRadius.controlR(32),
      ),
      child: Text.rich(
        TextSpan(
          style: KitText.said(context, fontSize: 15, height: 1.5),
          children: [
            TextSpan(
              text: 'Why this, today',
              style: KitText.label(context, color: t.accentText),
            ),
            // The space between them, and the name's own 6 after it.
            const TextSpan(text: ' ', style: TextStyle(letterSpacing: 6)),
            TextSpan(text: why),
          ],
        ),
      ),
    );
  }
}

/// `.lf-echo` — a passage from elsewhere in the library that answers this one:
/// the quote in its writer's italic, and its source, the way to it.
class _Echo extends StatelessWidget {
  final KitLetterEcho echo;
  const _Echo(this.echo);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final id = echo.docId;
    Widget box(bool hover) => Container(
      key: const ValueKey('letter-echo'),
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: t.border, width: 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_echoHead, style: _named(context)),
          const SizedBox(height: 6),
          Text(
            echo.quote,
            style: AppTheme.serif(
              SerifRole.aside,
              t,
              fontSize: 16,
              height: 25 / 16,
              fontStyle: FontStyle.italic,
              color: t.fgMuted,
            ),
          ),
          if (echo.source != null)
            Padding(
              // 6, and where the sans sits in the 24 its line inherits.
              padding: const EdgeInsets.only(top: 10, bottom: 1),
              child: Text(
                id == null ? echo.source! : '${echo.source} →',
                style: AppTheme.sans(
                  fontSize: 13.5,
                  height: 19 / 13.5,
                  color: hover ? t.fg : t.fgMuted,
                ),
              ),
            ),
        ],
      ),
    );
    if (id == null) return box(false);
    return KitSourceLink(
      docId: id,
      query: _at(echo.chunkId),
      builder: (context, open) => KitDTap(
        label: 'Elsewhere in your library: ${echo.source ?? ''}',
        onTap: open,
        builder: (context, hover, focus) => box(hover),
      ),
    );
  }
}

/// `.lf-added` — what reached the library since the last letter.
class _Added extends StatelessWidget {
  final KitLetterDoc doc;
  const _Added(this.doc);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      key: const ValueKey('letter-added'),
      padding: const EdgeInsets.only(top: 20),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(_addedHead, style: _named(context)),
          ),
          if (doc.addedSentence != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                doc.addedSentence!,
                style: AppTheme.sans(
                  fontSize: 14,
                  height: 1.5,
                  color: t.fgMuted,
                ),
              ),
            ),
          const SizedBox(height: 12),
          for (final a in doc.added) _AddedRow(a),
          if (doc.addedMore != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                doc.addedMore!,
                style: KitText.meta(context).copyWith(color: t.accentText),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddedRow extends StatelessWidget {
  final KitLetterAdded a;
  const _AddedRow(this.a);

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              a.title,
              style: KitText.bodyReading(context, fontSize: 16.5, height: 22),
            ),
          ),
          if (a.count != null) ...[
            const SizedBox(width: 12),
            Text(
              a.count!,
              style: KitText.small(context, color: Tokens.of(context).fgSubtle),
            ),
          ],
        ],
      ),
    );
    final id = a.docId;
    if (id == null) return row;
    return KitSourceLink(
      docId: id,
      builder: (context, open) => KitDTap(
        label: a.title,
        onTap: open,
        builder: (context, hover, focus) => row,
      ),
    );
  }
}

/// `.lf-end` — how the letter ends.
class _Closing extends StatelessWidget {
  final List<String> lines;
  const _Closing(this.lines);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: 20),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: Tokens.of(context).border)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(p, style: KitText.said(context, fontSize: 15.5)),
          ),
      ],
    ),
  );
}

/// A picture the letter carries: a stored URL, or a `data:` image it inlined.
class _Picture extends StatelessWidget {
  final String src;
  final String alt;
  final String caption;
  const _Picture({
    required this.src,
    required this.alt,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget? image;
    if (src.startsWith('https://')) {
      image = Image.network(
        src,
        fit: BoxFit.contain,
        semanticLabel: alt.isEmpty ? null : alt,
        errorBuilder: (context, e, s) => const SizedBox.shrink(),
      );
    } else if (src.startsWith('data:image/')) {
      final data = Uri.tryParse(src)?.data;
      final bytes = data?.contentAsBytes();
      if (bytes != null && bytes.length > 64) {
        image = Image.memory(
          bytes,
          fit: BoxFit.contain,
          semanticLabel: alt.isEmpty ? null : alt,
          errorBuilder: (context, e, s) => const SizedBox.shrink(),
        );
      }
    }
    if (image == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(borderRadius: AppRadius.xsR, child: image),
        if (caption.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              caption,
              style: KitText.ui(context, color: t.fgSubtle, height: 19),
            ),
          ),
      ],
    );
  }
}
