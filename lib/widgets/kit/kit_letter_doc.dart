// The letter, drawn in the app's own type (screens/letters.md §The full
// letter; Xavier, 2026-12-21: "make the full more readable, perhaps as a sheet
// with the same style of headings that update").
//
// A letterheaded `html_body` (4.50.0, ADR-087) is HTML MAIL: nested tables,
// inline styles, a 640px page built for an inbox. Hosted bare in the app it
// read as an email inside an app — small type on a phone, the letter's own
// masthead under the app's. The full letter reads the SAME stored body, parsed
// inert by `package:html` (nothing runs, nothing loads), into the parts the
// backend wrote — the librarian's note, each passage card (its source, title,
// passage, *Why this, today*, its link back, its echo), *Added since your last
// letter*, the closing — and draws them as the source page draws a source:
// §31 numbered heads, the reader's serif, the running line following them.
// Nothing is rewritten: every word drawn is a word the letter carries. A
// letter written before the letterhead has no cards and yields no document;
// it is shown as it was sent.

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../../models/newsletter.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_d_letter.dart' show kitLetterCardHeads;
import 'kit_d_parts.dart';
import 'kit_icon.dart';
import 'kit_source_link.dart';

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
  const KitLetterImage(this.src, this.alt);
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
  const KitLetterEcho({required this.quote, this.source, this.docId});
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
          if (src.isNotEmpty) {
            out.add(
              KitLetterImage(
                src,
                cap.isNotEmpty ? cap : (img?.attributes['alt'] ?? ''),
              ),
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
/// element: the letter's mono labels.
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
        echo = KitLetterEcho(
          quote: quote,
          source: src == null || src.isEmpty ? null : src,
          docId: _ids(a?.attributes['href']).$1,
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

TextStyle _sans({
  required double fontSize,
  double? height,
  required Color color,
}) => TextStyle(
  fontFamily: AppTheme.fontSans,
  fontSize: fontSize,
  height: height,
  color: color,
);

/// The letter in the app's own type: the librarian's note, then each passage
/// under its §31 numbered head (keyed by [headKey], so the running line and
/// Contents follow them), *Added since your last letter*, the closing. The
/// masthead, the player and the sheet are the page's.
class KitLetterNative extends StatelessWidget {
  final KitLetterDoc doc;
  final Key Function(int i)? headKey;

  const KitLetterNative(this.doc, {super.key, this.headKey});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final body = AppTheme.serif(
      SerifRole.reading,
      t,
      fontSize: 18,
      height: 30 / 18,
      color: t.fg,
    );
    final quiet = AppTheme.serif(
      SerifRole.aside,
      t,
      fontSize: 16,
      height: 25 / 16,
      fontStyle: FontStyle.italic,
      color: t.fgLede,
    );
    final mono = AppTheme.mono(
      fontSize: 10.5,
      letterSpacing: 0.16 * 10.5,
      color: t.fgSubtle,
    );

    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(s.toUpperCase(), style: mono),
    );

    return Column(
      key: const ValueKey('letter-native'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (doc.note.isNotEmpty)
          Container(
            key: const ValueKey('letter-note'),
            margin: const EdgeInsets.only(bottom: 40),
            padding: const EdgeInsets.only(left: 16),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: t.accent, width: 2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (doc.noteLabel != null) label(doc.noteLabel!),
                for (final p in doc.note)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      p,
                      style: quiet.copyWith(fontSize: 17, height: 27 / 17),
                    ),
                  ),
                if (doc.noteSign != null) Text(doc.noteSign!, style: quiet),
              ],
            ),
          ),
        for (var i = 0; i < doc.cards.length; i++)
          _Card(
            card: doc.cards[i],
            i: i,
            headKey: headKey?.call(i),
            body: body,
            quiet: quiet,
            mono: mono,
          ),
        if (doc.added.isNotEmpty)
          Container(
            key: const ValueKey('letter-added'),
            margin: const EdgeInsets.only(top: 48),
            padding: const EdgeInsets.only(top: 20),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: t.rule)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                label(_addedHead),
                if (doc.addedSentence != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      doc.addedSentence!,
                      style: _sans(
                        fontSize: 14,
                        height: 21 / 14,
                        color: t.fgMuted,
                      ),
                    ),
                  ),
                for (final a in doc.added) _AddedRow(a),
                if (doc.addedMore != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      doc.addedMore!,
                      style: _sans(fontSize: 14, color: t.accentText),
                    ),
                  ),
              ],
            ),
          ),
        if (doc.closing.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 48),
            padding: const EdgeInsets.only(top: 20),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: t.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final p in doc.closing)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(p, style: quiet),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  final KitLetterCardDoc card;
  final int i;
  final Key? headKey;
  final TextStyle body;
  final TextStyle quiet;
  final TextStyle mono;

  const _Card({
    required this.card,
    required this.i,
    required this.body,
    required this.quiet,
    required this.mono,
    this.headKey,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final meta = [if (card.lead) 'Lead', ?card.source].join(' · ');
    return Column(
      key: ValueKey('letter-card-$i'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeyedSubtree(
          key: headKey ?? ValueKey('letter-head-$i'),
          child: KitSecHead(n: i, title: card.title),
        ),
        if (meta.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _SourceLine(
              meta: meta,
              docId: card.docId,
              chunkId: card.chunkId,
            ),
          ),
        for (final b in card.blocks) _block(context, b),
        if (card.why != null)
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: t.surfaceSunken,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Why this, today  ',
                    style: AppTheme.mono(
                      fontSize: 10.5,
                      letterSpacing: 0.12 * 10.5,
                      color: t.accentText,
                    ),
                  ),
                  TextSpan(text: card.why, style: quiet),
                ],
              ),
            ),
          ),
        if (card.echo != null) _Echo(card.echo!),
      ],
    );
  }

  Widget _block(BuildContext context, KitLetterBlock b) {
    final t = Tokens.of(context);
    return switch (b) {
      KitLetterPara(:final spans) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Text.rich(TextSpan(children: _spans(context, spans, body))),
      ),
      KitLetterHeading(:final text) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 10),
        child: Semantics(
          header: true,
          child: Text(
            text,
            style: AppTheme.serif(
              SerifRole.title,
              t,
              fontSize: 19,
              height: 25 / 19,
              color: t.fg,
            ),
          ),
        ),
      ),
      KitLetterList(:final items, :final ordered) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var k = 0; k < items.length; k++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text(
                        ordered ? '${k + 1}.' : '•',
                        style: body.copyWith(color: t.fgMuted),
                      ),
                    ),
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: _spans(context, items[k], body)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      KitLetterImage(:final src, :final alt) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: _Picture(src: src, alt: alt),
      ),
      KitLetterAside(:final label, :final text) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.only(left: 12),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: t.rule, width: 2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label.toUpperCase(), style: mono),
            const SizedBox(height: 3),
            Text(
              text,
              style: _sans(fontSize: 15, height: 22 / 15, color: t.fgMuted),
            ),
          ],
        ),
      ),
      KitLetterRule() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: SizedBox(height: 1, child: ColoredBox(color: t.rule)),
      ),
    };
  }
}

List<InlineSpan> _spans(
  BuildContext context,
  List<KitLetterSpan> spans,
  TextStyle base,
) {
  final t = Tokens.of(context);
  return [
    for (final s in spans)
      TextSpan(
        text: s.text,
        style: base.copyWith(
          fontWeight: s.bold || s.marked ? FontWeight.w600 : null,
          fontStyle: s.italic ? FontStyle.italic : null,
          // The letter's mark is a solid fill, stronger than the reader's
          // wash (screens/letters.md §A letter).
          color: s.marked ? t.accentFg : null,
          background: s.marked ? (Paint()..color = t.accent) : null,
        ),
      ),
  ];
}

/// `{Lead · }{source}` in mono caps, a link to the passage in its source when
/// the card names one.
class _SourceLine extends StatelessWidget {
  final String meta;
  final String? docId;
  final String? chunkId;
  const _SourceLine({required this.meta, this.docId, this.chunkId});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget line(bool hover) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            meta,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.serif(
              SerifRole.aside,
              t,
              fontSize: 15,
              height: 20 / 15,
              fontStyle: FontStyle.italic,
              color: hover ? t.fg : t.fgMuted,
            ),
          ),
        ),
        if (docId != null) ...[
          const SizedBox(width: 6),
          KitIcon(Icons.arrow_forward, size: 13, color: t.fgMuted),
        ],
      ],
    );
    final id = docId;
    if (id == null) return line(false);
    return KitSourceLink(
      docId: id,
      query: chunkId == null ? null : 'p=${Uri.encodeQueryComponent(chunkId!)}',
      builder: (context, open) => KitDTap(
        label: 'Read it in context: $meta',
        onTap: open,
        builder: (context, hover, focus) => line(hover),
      ),
    );
  }
}

class _Echo extends StatelessWidget {
  final KitLetterEcho echo;
  const _Echo(this.echo);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final quote = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _echoHead.toUpperCase(),
          style: AppTheme.mono(
            fontSize: 10.5,
            letterSpacing: 0.16 * 10.5,
            color: t.fgSubtle,
          ),
        ),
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
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${echo.source} →',
              style: _sans(fontSize: 13.5, color: t.fgMuted),
            ),
          ),
      ],
    );
    final box = Container(
      key: const ValueKey('letter-echo'),
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: t.border, width: 2)),
      ),
      child: quote,
    );
    final id = echo.docId;
    if (id == null) return box;
    return KitSourceLink(
      docId: id,
      builder: (context, open) => KitDTap(
        label: 'Elsewhere in your library: ${echo.source ?? ''}',
        onTap: open,
        builder: (context, hover, focus) => box,
      ),
    );
  }
}

class _AddedRow extends StatelessWidget {
  final KitLetterAdded a;
  const _AddedRow(this.a);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget row(bool hover) => Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.rule)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              a.title,
              style: AppTheme.serif(
                SerifRole.reading,
                t,
                fontSize: 16.5,
                height: 22 / 16.5,
                color: t.fg,
              ).copyWith(decoration: hover ? TextDecoration.underline : null),
            ),
          ),
          if (a.count != null) ...[
            const SizedBox(width: 10),
            Text(
              a.count!.toUpperCase(),
              style: AppTheme.mono(
                fontSize: 10,
                letterSpacing: 0.12 * 10,
                color: t.fgSubtle,
              ),
            ),
          ],
        ],
      ),
    );
    final id = a.docId;
    if (id == null) return row(false);
    return KitSourceLink(
      docId: id,
      builder: (context, open) => KitDTap(
        label: a.title,
        onTap: open,
        builder: (context, hover, focus) => row(hover),
      ),
    );
  }
}

/// A picture the letter carries: a stored URL, or a `data:` image it inlined.
class _Picture extends StatelessWidget {
  final String src;
  final String alt;
  const _Picture({required this.src, required this.alt});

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
        ClipRRect(borderRadius: BorderRadius.circular(8), child: image),
        if (alt.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              alt,
              style: _sans(fontSize: 13, height: 19 / 13, color: t.fgSubtle),
            ),
          ),
      ],
    );
  }
}
