/// §11 — the newsletter as a physical page.
///
/// Two forms, and the letter itself decides which (4.50.0, ADR-087):
///
///  * [KitLetterPaper] hosts a body that **brings its own letterhead** BARE.
///    It is the letter that was sent, so it is not framed, not tinted and not
///    re-themed — a reader opening it is looking at the object in their inbox.
///  * [KitLetterSheet] is the frame this client draws for a body that has
///    none, which is every `daily` letter written before 4.50.0 and every
///    readings letter. It is the §11 pattern in full.
///
/// Deciding by the ATTRIBUTE rather than by a version is what lets an archive
/// of both shapes render correctly, in either deploy order.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_d_parts.dart' show KitDTap;
import 'kit_lift.dart' show KitLiftFace;
import 'kit_shell.dart' show KitQuill;
import 'kit_text.dart';
import 'kit_underline.dart';

/// The letter's own colors, frozen.
///
/// The sent letter's palette is **baked light hex** in the backend renderer,
/// because no email client resolves a custom property
/// (`harness/letter_palette_check.py` holds that table to `theme.css`). The
/// ground it sits on has to be frozen with it: a `--surface` page behind a
/// light letter puts a near-black gutter around white paper in dark mode, and
/// a theme-flipping body would be a different object from the one that was
/// sent.
/// A `Color` as the `#RRGGBB` a stylesheet takes.
///
/// The letter's ground is spelled ONCE, in [_Paper], and the document wrapper
/// derives its CSS from it — a second hex here would be a copy that renders
/// right today and does not move when the first one does, which is the whole
/// of what `token_contrast_check.py`'s LITERAL direction is for.
String _cssHex(Color c) =>
    '#${((c.r * 255).round() << 16 | (c.g * 255).round() << 8 | (c.b * 255).round()).toRadixString(16).padLeft(6, '0').toUpperCase()}';

class _Paper {
  /// The letter's own page: web's `--bg` by day, at any hour. It does not flip,
  /// for the same reason the letter's inlined colors do not (ADR-087).
  static const ground = AppColors.backgroundLight; // pair-ok: a sent letter's inlined colors are for a light page at any hour
}

/// A complete letter, hosted bare on its own paper — **in a web view**.
///
/// Not `flutter_html`, and the reason is the whole point of ADR-087. A sent
/// letter is HTML **mail**: its layout is nested tables, because tables are the
/// only box model mail clients agree on. flutter_html renders no table without
/// an extension and, with one, the letter's own baseline-aligned cells reach
/// `RenderBox.size accessed in RenderParagraph.computeDryLayout` — it cannot
/// lay this document out. The alternative was to rewrite the letter's HTML
/// until the renderer could take it, which is exactly what a client hosting the
/// letter BARE may not do: the reader would then be looking at something nobody
/// was sent.
///
/// So the letter is handed to the engine that mail clients use. Nothing about
/// it is themed, styled or wrapped here — this widget's whole job is to give it
/// a width and the height it asks for.
class KitLetterPaper extends StatefulWidget {
  final String html;

  /// A key for each passage heading the letter draws (its `<h2>`s with text,
  /// in order — the passages `kitLetterSections` reads), placed where the page
  /// says that heading sits: what lets a reader's Contents follow and jump to
  /// the passages of a letter drawn inside a web view (screens/letters.md
  /// §Composition *A letter*). Null draws no markers.
  final Key Function(int i)? headKey;

  const KitLetterPaper(this.html, {super.key, this.headKey});

  /// The letter, wrapped in the minimum a document needs and **nothing else**.
  ///
  /// No stylesheet of ours: every color, face and metric in a letter is inline
  /// (ADR-087 forbids a `<style>` block in the body for a second reason — the
  /// plain-text part is a naive tag strip that a `<style>` block survives). The
  /// viewport meta and the resets are what make a mail sheet fit a phone
  /// instead of scrolling sideways.
  ///
  /// `[data-nl-letterhead] > table { table-layout: fixed }` is web's own host
  /// rule (`.letter-sheet`, app-kit.css): a letter sent before 5.66.0 (ADR-235)
  /// has an outer table `width="100%"` around a 640px paper that says
  /// `max-width: 100%`, which AUTO table layout cannot honour, so the paper
  /// stayed 640 wide and this
  /// host fitted it by scaling the whole page down — every face and margin at
  /// ~0.63 on a phone, the title on one line where the reference wraps it at
  /// its real 38px (letter-reader pair, 2026-10-07). Fixed layout gives the
  /// cell the screen's width and the paper's own max-width then works: the
  /// letter REFLOWS at its true sizes, as on web. Hosting, not rewriting — no
  /// byte of the stored body changes.
  ///
  /// That rule alone was not enough HERE: re-shot with it, this WKWebView
  /// still laid the paper out at 640 and fitted it by scaling (Chromium,
  /// where the reference is photographed, reflows it at 402 with the same
  /// document). WebKit does not let `max-width: 100%` bound a table whose
  /// own width is set. So the paper — the one table inside the outer
  /// table's cell — is held to that cell by the host, at most the 680 a
  /// letter now declares: the same box the reference's rule produces. A newer
  /// letter reflows without either rule; the archive keeps the old shape.
  @visibleForTesting
  static String documentFor(String body) =>
      '''
<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;padding:0;background:${_cssHex(_Paper.ground)};-webkit-text-size-adjust:100%}
img{max-width:100%;height:auto}table{max-width:100%}
[data-nl-letterhead]>table{table-layout:fixed}
[data-nl-letterhead]>table>tbody>tr>td>table{width:100%!important;max-width:680px!important}</style>
</head><body>$body</body></html>''';

  @override
  State<KitLetterPaper> createState() => _KitLetterPaperState();
}

class _KitLetterPaperState extends State<KitLetterPaper> {
  late final WebViewController _controller;

  /// The letter's own height, **measured**, never assumed. Until the page
  /// reports one there is no honest number, so the view holds a minimum rather
  /// than guessing a letter's length.
  double? _height;

  /// Where each passage heading sits, in device pixels from the letter's top
  /// — reported by the page, never estimated.
  List<double> _heads = const [];

  static const _minHeight = 420.0;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // The letter's ground, frozen light, behind the document itself — so the
      // moment before it paints is paper rather than a flash of white or of
      // the app's dark surface.
      ..setBackgroundColor(_Paper.ground)
      // The one channel this page has, and it carries one number: how tall the
      // letter turned out to be.
      ..addJavaScriptChannel(
        'LetterHeight',
        onMessageReceived: (m) {
          final h = double.tryParse(m.message);
          if (h != null && h > 0 && mounted) setState(() => _height = h);
        },
      )
      // The second channel, only for a host that follows the passages: one
      // list of numbers, where each passage heading turned out to be.
      ..addJavaScriptChannel(
        'LetterHeads',
        onMessageReceived: (m) {
          if (widget.headKey == null || !mounted) return;
          final tops = <double>[];
          for (final v in m.message.split(',')) {
            final d = double.tryParse(v);
            if (d != null) tops.add(d);
          }
          setState(() => _heads = tops);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          // A letter is a document, not a browser. Its own body is the only
          // thing this view ever loads; every link in it — the reader links
          // INV-21 puts on each card, the unsubscribe footer — is a navigation
          // AWAY, and it is refused here rather than replacing the letter with a
          // web page inside the app.
          onNavigationRequest: (r) => r.url.startsWith('about:')
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageFinished: (_) => _measure(),
        ),
      )
      ..loadHtmlString(KitLetterPaper.documentFor(widget.html));
  }

  /// Ask the page how tall it is. Called when it finishes loading, and again
  /// after a beat: web fonts and the seal land after `onPageFinished` and each
  /// changes the answer.
  void _measure() {
    for (final ms in [0, 250, 1000]) {
      Future<void>.delayed(Duration(milliseconds: ms), () {
        if (mounted) _controller.runJavaScript(_measureJs);
      });
    }
  }

  /// Fit the letter to the screen the way a phone mail client does, and
  /// report how tall it ends up.
  ///
  /// A letter is meant to reflow (5.66.0, ADR-235), and the host rules above
  /// reflow an older one. This is the floor under both: when something in a
  /// body is still wider than the screen, `width=device-width` does not rescue
  /// it, because `max-width:100%` has nothing left to give below a body's
  /// min-content width. It simply hangs off the right edge, which is how the
  /// first render of this looked.
  ///
  /// So the page is laid out at **its own measured width** and scaled down to
  /// the screen — exactly what mobile Safari and Mail do with a desktop-width
  /// message. The width is read from the document rather than hardcoded from
  /// the renderer: a letter that changes width keeps fitting, and no number
  /// from the backend is copied into this client to go stale.
  ///
  /// The height comes back pre-scaled, because the widget is sized in device
  /// pixels and the page is now measuring itself in its own.
  static const _measureJs = '''(function(){
  var dw = window.__nlDeviceWidth || (window.__nlDeviceWidth = window.innerWidth);
  // scrollWidth drops the RIGHT padding of content that overflows, so a
  // sheet with an outer margin was fitted with its left margin kept and its
  // right one lost — the paper hung against the screen's right edge. Mirror
  // the left margin onto the right: the page's width is the element reaching
  // furthest right, plus that SAME element's left inset (the wrapper that
  // holds it starts at 0, so a global minimum would mirror nothing).
  var right = 0, inset = 0;
  document.querySelectorAll('body *').forEach(function(e){
    var r = e.getBoundingClientRect();
    if (r.width > 0 && r.right > right) { right = r.right; inset = Math.max(0, r.left); }
  });
  var need = Math.max(document.documentElement.scrollWidth, Math.ceil(right + inset), dw);
  if (need > dw) {
    document.querySelector('meta[name=viewport]')
      .setAttribute('content', 'width=' + need);
  }
  var scale = Math.min(1, dw / need);
  LetterHeight.postMessage(
    String(Math.ceil(document.body.scrollHeight * scale)));
  // The passage headings (the card <h2>s with text, as letterSections reads
  // them: a passage's own <h2> in a letter sent before 5.74.0 is not a card),
  // where each sits on the scaled page.
  if (typeof LetterHeads !== 'undefined') {
    var tops = [];
    var bodies = [];
    document.querySelectorAll('h2').forEach(function(h){
      if (bodies.some(function(b){ return b.contains(h); })) return;
      if (h.nextElementSibling) bodies.push(h.nextElementSibling);
      if ((h.textContent || '').trim()) {
        tops.push(Math.round((h.getBoundingClientRect().top + window.scrollY) * scale));
      }
    });
    LetterHeads.postMessage(tops.join(','));
  }
})();''';

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _Paper.ground,
      width: double.infinity,
      height: _height ?? _minHeight,
      // The letter scrolls with the screen, not inside itself: it sits in the
      // page's own scroll container at its measured height, so there is one
      // scroll and the actions bar above it stays reachable.
      child: Stack(
        children: [
          Positioned.fill(
            child: WebViewWidget(
              controller: _controller,
              gestureRecognizers: const {},
            ),
          ),
          if (widget.headKey != null)
            for (var i = 0; i < _heads.length; i++)
              Positioned(
                top: _heads[i],
                left: 0,
                child: SizedBox(key: widget.headKey!(i), width: 1, height: 1),
              ),
        ],
      ),
    );
  }
}

/// The §11 letter sheet: the frame this client draws around a **frame-less**
/// body — a daily letter with no letterhead of its own, and the readings letter.
///
/// A centered paper (640 at most, `--surface`, `--r-md`, `--shadow-2`) with its
/// masthead (the title and the issue [marker] on one baseline) closed by a
/// `--border-strong` rule, a [standfirst], the body, and a seal above a
/// `--border` rule. It keeps its italics: it is the letter as it was sent. The
/// **actions sit outside the sheet**, so they are not part of this.
class KitLetterSheet extends StatelessWidget {
  /// The masthead's title, set in the versal lockup the letter uses: uppercase
  /// serif with the opening capitals raised.
  final String title;

  /// The trailing issue marker — a subject, a date, a number.
  final String? marker;

  /// The italic serif standfirst under the masthead rule.
  final String? standfirst;

  /// The body, already composed.
  final List<Widget> children;

  /// The seal's line, italic serif beside the mark. Null draws no seal: what
  /// the page beside the letter says is not said again on it.
  final String? sealText;

  /// The page gutter each side of the paper. False in a D column, which is
  /// already the page's width (web `.dp-letter-body>.letter-page{padding:0}`).
  final bool inset;

  /// The [marker] keeps to one line, whatever the title needs (`.rl-paper`).
  final bool markerWhole;

  const KitLetterSheet({
    super.key,
    required this.title,
    this.marker,
    this.standfirst,
    this.children = const [],
    this.sealText,
    this.inset = true,
    this.markerWhole = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final narrow = MediaQuery.sizeOf(context).width <= 680;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpacing.frameSheet),
        child: Container(
          width: double.infinity,
          margin: EdgeInsets.symmetric(
            horizontal: !inset
                ? 0
                : narrow
                ? AppSpacing.frameGutterCompact
                : AppSpacing.frameGutter,
          ),
          padding: narrow
              ? const EdgeInsets.fromLTRB(26, 32, 26, 40)
              : const EdgeInsets.fromLTRB(64, 56, 64, 64),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: AppRadius.mdR,
            boxShadow: AppShadows.s2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: t.borderStrong)),
                ),
                child: _Masthead(
                  title: title,
                  marker: marker,
                  markerWhole: markerWhole,
                  fontSize: narrow ? 28 : 36,
                ),
              ),
              const SizedBox(height: 22),
              if (standfirst != null && standfirst!.isNotEmpty) ...[
                Text(
                  standfirst!,
                  style: AppTheme.serif(
                    SerifRole.aside,
                    t,
                    fontSize: 18,
                    height: 28 / 18,
                    fontStyle: FontStyle.italic,
                    color: t.fgLede,
                  ),
                ),
                const SizedBox(height: 28),
              ],
              ...children,
              if (sealText case final seal?)
                Container(
                  margin: const EdgeInsets.only(top: 32),
                  padding: const EdgeInsets.only(top: 24),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: t.border)),
                  ),
                  child: Row(
                    children: [
                      // The page's one bright quill is its line's (§54).
                      KitQuill(size: 22, color: t.fgSubtle),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          seal,
                          style: AppTheme.serif(
                            SerifRole.aside,
                            t,
                            fontSize: 13,
                            height: 24 / 13,
                            fontStyle: FontStyle.italic,
                            color: t.fgMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How wide a line runs in this theme: its longest word, and whole.
({double least, double whole}) _spanWidths(
  BuildContext context,
  InlineSpan span,
) {
  final p = TextPainter(
    text: span,
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final w = (least: p.minIntrinsicWidth, whole: p.maxIntrinsicWidth);
  p.dispose();
  return w;
}

({double least, double whole}) _widths(
  BuildContext context,
  String text,
  TextStyle style,
) => _spanWidths(context, TextSpan(text: text, style: style));

/// The sheet's masthead: the title and its marker on one baseline, apart. Where
/// they do not fit side by side both give way, each by its share, and neither
/// below its longest word.
class _Masthead extends StatelessWidget {
  final String title;
  final String? marker;
  final bool markerWhole;
  final double fontSize;
  const _Masthead({
    required this.title,
    required this.marker,
    required this.markerWhole,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final head = KitVersal(title, fontSize: fontSize);
    final said = marker;
    if (said == null || said.isEmpty) {
      return Align(alignment: Alignment.centerLeft, child: head);
    }
    final style = KitText.label(context);
    return LayoutBuilder(
      builder: (context, c) {
        final h = _spanWidths(
          context,
          KitVersal.spanOf(context, title, fontSize: fontSize),
        );
        final m = _widths(context, said, style);
        final both = h.whole + m.whole;
        // A marker that never breaks goes under the title where the two do not
        // both fit (web `.rl-paper .masthead`).
        if (markerWhole && both + 12 > c.maxWidth) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              head,
              const SizedBox(height: 6),
              Text(said, maxLines: 1, softWrap: false, style: style),
            ],
          );
        }
        final least = markerWhole ? m.whole : m.least;
        final share = h.whole * math.min(1, c.maxWidth / both);
        final width = math.min(
          math.max(h.least, math.min(share, c.maxWidth - least)),
          c.maxWidth,
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SizedBox(width: width.ceilToDouble(), child: head),
            Flexible(
              child: Text(
                said,
                maxLines: markerWhole ? 1 : null,
                softWrap: !markerWhole,
                overflow: TextOverflow.visible,
                style: style,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The masthead lockup: uppercase serif with the opening capital of each word
/// raised. `A Letter.` sets as `A LETTER.` with the A and the L a fifth larger
/// — the versal the app and the sent letter share.
///
/// **Which letters rise is not a detail.** The sent letter raised the O and the
/// L for a whole release, so every letter read `NOteLETTER` (4.50.1).
///
/// The site's own numbers ride along: the letter sheet and the readings card
/// track 0.08em with the capital at 1.2em; the Library hero's masthead
/// (`.letter-hero .masthead-title.versal`) tracks 0.09em, raises its capitals
/// to 1.22em and sets one line at 1.1 (F-71).
class KitVersal extends StatelessWidget {
  final String text;
  final double fontSize;
  final double tracking;
  final double capScale;
  final double height;
  final int maxLines;

  /// The line in pixels, for both sizes of letter (a host that states one in
  /// pixels); null: [height] of each.
  final double? line;

  const KitVersal(
    this.text, {
    super.key,
    this.fontSize = 36,
    this.tracking = 0.08,
    this.capScale = 1.2,
    this.height = 1,
    this.maxLines = 2,
    this.line,
  });

  /// The lockup as a span, for the masthead that measures it.
  static TextSpan spanOf(
    BuildContext context,
    String text, {
    double fontSize = 36,
    double tracking = 0.08,
    double capScale = 1.2,
    double height = 1,
    double? line,
  }) {
    final t = Tokens.of(context);
    final spans = <TextSpan>[];
    var atWordStart = true;
    for (final ch in text.toUpperCase().split('')) {
      final isLetter = RegExp(r'[A-Z]').hasMatch(ch);
      spans.add(
        TextSpan(
          text: ch,
          // `.versal .cap` — 1.2em, in the line's own weight.
          style: (atWordStart && isLetter)
              ? TextStyle(
                  fontSize: fontSize * capScale,
                  height: line == null ? null : line / (fontSize * capScale),
                )
              : null,
        ),
      );
      if (isLetter) atWordStart = false;
      if (ch == ' ') atWordStart = true;
    }
    return TextSpan(
      style: AppTheme.serif(
        fontSize >= 28 ? SerifRole.display : SerifRole.heading,
        t,
        fontSize: fontSize,
        height: line == null ? height : line / fontSize,
        letterSpacing: tracking * fontSize,
        color: t.fg,
        // The two sizes share a line as the page of text sets it: half of what
        // is left over each, and a word's capital no lower than its letters.
      ).copyWith(leadingDistribution: TextLeadingDistribution.even),
      children: spans,
    );
  }

  @override
  Widget build(BuildContext context) => Text.rich(
    spanOf(
      context,
      text,
      fontSize: fontSize,
      tracking: tracking,
      capScale: capScale,
      height: height,
      line: line,
    ),
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
  );
}

/// A frame-less letter body, rendered inside [KitLetterSheet].
///
/// Themed, unlike [KitLetterPaper]: this body carries no colors of its own —
/// it is the card list a pre-4.50.0 build wrote — so it takes the app's, and
/// flips with the theme like the sheet around it.
class KitLetterBody extends StatelessWidget {
  final String html;

  const KitLetterBody(this.html, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return AppTheme.htmlSerif(
      t,
      child: Html(
        data: html,
        extensions: AppTheme.htmlExtensions,
        style: {
          ...AppTheme.htmlStyles(t),
          'body': Style(
            margin: Margins.zero,
            padding: HtmlPaddings.zero,
            fontFamily: AppTheme.fontSerif,
            fontSize: FontSize(16),
            lineHeight: LineHeight(1.65),
            color: t.fg,
          ),
          'p': Style(margin: Margins.only(bottom: 16)),
          for (final h in const ['h1', 'h2', 'h3'])
            h: Style(
              fontFamily: AppTheme.fontSans,
              lineHeight: LineHeight(1.25),
              margin: Margins.only(
                top: 1.4,
                bottom: 0.4,
                unit: Unit.em,
              ),
            ),
          // §11 — marked text in a letter is a SOLID fill, stronger than the
          // reader's `--highlight` wash, deliberately, and a letter shown as it
          // was sent keeps the email's own pair, in both themes.
          'mark': Style(
            // literal-ok: --brick-500, §11's letter mark fill
            backgroundColor: const Color(0xFF9D352D),
            // literal-ok: --paper-50, the label on that fill
            color: const Color(0xFFFAFAF7),
          ),
          'blockquote': Style(
            margin: Margins.only(left: 0, bottom: 12),
            padding: HtmlPaddings.only(left: 14),
            border: Border(left: BorderSide(color: t.border, width: 2)),
          ),
          'a': Style(color: t.accentText),
          'img': Style(width: Width(100, Unit.percent)),
        },
      ),
    );
  }
}

/// A block of a letter this client sets itself, and the room it asks for above
/// and below ([kitLetterFlow]).
typedef KitLetterPiece = ({Widget child, double top, double bottom});

/// The blocks one under another. Where two margins meet the larger is drawn, as
/// a page of text sets them; the first's top and the last's bottom are the
/// sheet's own.
List<Widget> kitLetterFlow(List<KitLetterPiece> blocks) => [
  for (final (i, b) in blocks.indexed) ...[
    if (i > 0) SizedBox(height: math.max(blocks[i - 1].bottom, b.top)),
    b.child,
  ],
];

/// A paragraph of the letter's body — serif 17/28, the reading size the sheet
/// sets. `child` rather than a string so a passage can carry marked text and
/// §17 markers.
class KitLetterProse extends StatelessWidget {
  final Widget child;

  const KitLetterProse({super.key, required this.child});

  /// As a block: 12 above and below.
  static KitLetterPiece block(Widget child) =>
      (child: KitLetterProse(child: child), top: 0, bottom: 12);

  @override
  Widget build(BuildContext context) => DefaultTextStyle(
    style: KitText.bodyReading(context, fontSize: 17, height: 28),
    child: child,
  );
}

/// The line under a passage — its source, or the count it is part of (sans 12
/// `--fg-muted`).
class KitLetterAttribution extends StatelessWidget {
  final String text;

  const KitLetterAttribution(this.text, {super.key});

  static KitLetterPiece block(String text) =>
      (child: KitLetterAttribution(text), top: 12, bottom: 28);

  @override
  Widget build(BuildContext context) =>
      Text(text, style: KitText.small(context, height: 24));
}

/// `.rl-day` — the day a readings letter is for: a `--positive` dot, the day's
/// [name] (serif reading 16 `--fg-lede`) and its [cycle] at the trailing edge
/// (the small label, `--fg-subtle`; under the name where the two do not fit),
/// over a `--rule`.
class KitLetterDay extends StatelessWidget {
  final String name;
  final String cycle;
  const KitLetterDay(this.name, {super.key, this.cycle = ''});

  static KitLetterPiece block(String name, {String cycle = ''}) =>
      (child: KitLetterDay(name, cycle: cycle), top: 0, bottom: 18);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final named = KitText.bodyReading(
      context,
      fontSize: 16,
      height: 24,
      color: t.fgLede,
    );
    final counted = KitText.labelSmall(context, color: t.fgSubtle);
    final day = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.only(top: 10, right: 10),
          decoration: BoxDecoration(color: t.positive, shape: BoxShape.circle),
        ),
        Flexible(child: Text(name, style: named)),
      ],
    );
    return Container(
      padding: const EdgeInsets.only(bottom: 13),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.rule)),
      ),
      child: cycle.isEmpty
          ? day
          : LayoutBuilder(
              builder: (context, c) {
                final beside =
                    18 +
                        _widths(context, name, named).whole +
                        10 +
                        _widths(context, cycle, counted).whole <=
                    c.maxWidth;
                final word = Text(cycle, style: counted);
                return beside
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(child: day),
                          const SizedBox(width: 10),
                          word,
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          day,
                          const SizedBox(height: 10),
                          Align(alignment: Alignment.centerRight, child: word),
                        ],
                      );
              },
            ),
    );
  }
}

/// `.section-rule.rl-rule` — a reading's rule: its [label] (`--fg-muted`), a
/// hairline that fills the line, and its [ref] (the small label).
class KitReadingRule extends StatelessWidget {
  final String label;
  final String ref;
  const KitReadingRule(this.label, {super.key, required this.ref});

  /// [key]: where a reader's *Passages* finds the reading.
  static KitLetterPiece block(String label, {required String ref, Key? key}) =>
      (child: KitReadingRule(label, key: key, ref: ref), top: 28, bottom: 14);

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Row(
      children: [
        Flexible(flex: 0, child: Text(label, style: KitText.label(context))),
        const SizedBox(width: 12),
        Expanded(
          child: Container(height: 1, color: Tokens.of(context).border),
        ),
        const SizedBox(width: 12),
        Text(
          ref,
          maxLines: 1,
          softWrap: false,
          style: KitText.labelSmall(context),
        ),
      ],
    ),
  );
}

/// `.rl-none` — what a readings letter says where it has no passage to show
/// (sans 13 `--fg-subtle`).
class KitLetterNone extends StatelessWidget {
  final String text;
  const KitLetterNone(this.text, {super.key});

  static KitLetterPiece block(String text) =>
      (child: KitLetterNone(text), top: 12, bottom: 18);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: KitText.ui(context, color: Tokens.of(context).fgSubtle, height: 24),
  );
}

/// `.rl-seeall` — the readings letter's way to everything that answers its day:
/// sans 13.5, underlined in `--link-decor`, on a line of its own.
class KitLetterMore extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const KitLetterMore(this.label, {super.key, required this.onTap});

  static KitLetterPiece block(String label, {required VoidCallback onTap}) =>
      (child: KitLetterMore(label, onTap: onTap), top: 0, bottom: 0);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: KitDTap(
        label: label,
        lift: KitLiftFace.type,
        onTap: onTap,
        builder: (context, hover, focus) => Container(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          foregroundDecoration: focus
              ? BoxDecoration(
                  border: Border.all(color: t.accent, width: 2),
                  borderRadius: AppRadius.xsR,
                )
              : null,
          child: KitUnderline(
            color: t.linkDecor,
            thickness: hover ? 2 : 1,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: AppTheme.fontSans,
                fontSize: 13.5,
                height: 18 / 13.5,
                color: t.link,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.lr-badge` — what became of a letter. One that is [settled] is a quiet word
/// (the small label, `--fg-muted`); one still to land, or that did not, is a
/// pill in the darker ink (600 `--fg` on `--hover-strong`, `3px 9px`).
class KitLetterBadge extends StatelessWidget {
  final String text;
  final bool settled;

  const KitLetterBadge(this.text, {super.key, required this.settled});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final word = Text(
      text,
      maxLines: 1,
      softWrap: false,
      style: settled
          ? KitText.labelSmall(context)
          : KitText.labelSmall(context, color: t.fg)
                .copyWith(fontWeight: FontWeight.w600),
    );
    if (settled) return word;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: t.hoverStrong,
        borderRadius: BorderRadius.circular(999),
      ),
      child: word,
    );
  }
}
