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

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_lift.dart';
import 'kit_shell.dart' show KitQuill;
import 'kit_text.dart';
import 'kit_icon.dart';

/// The letter's own colours, frozen.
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
  // literal-ok: --paper-50, the letter's own page. It does not flip, for the
  // same reason the letter's inlined colours do not (ADR-087).
  static const ground = Color(0xFFFAFAF7);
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
  /// No stylesheet of ours: every colour, face and metric in a letter is inline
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
/// body.
///
/// Required parts, in order — checkered page ground · centred paper · masthead
/// (title + issue marker) closed by a `--border-strong` rule · standfirst ·
/// body · seal footer above a `--border` top rule. The **actions bar sits
/// outside the sheet** and is therefore not part of this widget.
class KitLetterSheet extends StatelessWidget {
  /// The masthead's title. Set in the versal lockup the letter uses: uppercase
  /// serif with the opening capitals raised.
  final String title;

  /// The trailing issue marker — a subject, a date, a number.
  final String? marker;

  /// The italic serif standfirst under the masthead rule.
  final String? standfirst;

  /// The body, already composed: [RuledSectionLabel]s, [KitLetterProse] and
  /// [KitLetterAttribution] rows.
  final List<Widget> children;

  /// The seal footer's line. Italic serif, beside the mark.
  final String sealText;

  /// The page gutter each side of the paper. False in a D column, which is
  /// already the page's width (web `.dp-letter-body>.letter-page{padding:0}`).
  final bool inset;

  const KitLetterSheet({
    super.key,
    required this.title,
    this.marker,
    this.standfirst,
    this.children = const [],
    required this.sealText,
    this.inset = true,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final compact = MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSpacing.frameSheet),
        child: Container(
          margin: EdgeInsets.symmetric(
            horizontal: !inset
                ? 0
                : compact
                ? AppSpacing.frameGutterCompact
                : AppSpacing.frameGutter,
          ),
          padding: EdgeInsets.fromLTRB(
            compact ? AppSpacing.s5 : AppSpacing.s16,
            compact ? AppSpacing.s8 : AppSpacing.s12 + AppSpacing.s2,
            compact ? AppSpacing.s5 : AppSpacing.s16,
            compact ? AppSpacing.s8 : AppSpacing.s16,
          ),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: AppRadius.mdR,
            boxShadow: AppShadows.s2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── masthead, closed by the strong rule ──────────────────
              Container(
                padding: const EdgeInsets.only(bottom: AppSpacing.s3),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: t.borderStrong)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: KitVersal(title)),
                    if (marker != null && marker!.isNotEmpty) ...[
                      const SizedBox(width: AppSpacing.s3),
                      Flexible(
                        child: Text(
                          marker!.toUpperCase(),
                          textAlign: TextAlign.end,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: KitText.capsLabel(
                            context,
                            fontSize: 11,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 22),
              if (standfirst != null && standfirst!.isNotEmpty) ...[
                Lede(standfirst!, maxWidth: double.infinity),
                const SizedBox(height: AppSpacing.s8 - 4),
              ],
              ...children,
              // ── seal footer ─────────────────────────────────────────
              Container(
                margin: const EdgeInsets.only(top: AppSpacing.s8),
                padding: const EdgeInsets.only(top: AppSpacing.s6),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: t.border)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The seal's mark is the brand's quill (`.seal .mark`), so the letter
                    // and the app bar carry one mark rather than two that drift.
                    KitQuill(size: 22, color: t.seal),
                    const SizedBox(width: AppSpacing.s2 + 2),
                    Expanded(
                      child: Text(
                        sealText,
                        style: KitText.lede(context, fontSize: 13, height: 19),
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

/// The masthead lockup: uppercase serif with the opening capital of each word
/// raised. `A Letter.` sets as `A LETTER.` with the A and the L a fifth larger
/// — the versal the app and the sent letter share.
///
/// **Which letters rise is not a detail.** The sent letter raised the O and the
/// L for a whole release, so every letter read `NOteLETTER` (4.50.1).
///
/// The site's own numbers ride along: the letter sheet and the Letters card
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

  const KitVersal(
    this.text, {
    super.key,
    this.fontSize = 36,
    this.tracking = 0.08,
    this.capScale = 1.2,
    this.height = 1,
    this.maxLines = 2,
  });

  @override
  Widget build(BuildContext context) {
    final base = AppTheme.serif(
      fontSize >= 28 ? SerifRole.display : SerifRole.heading,
      Tokens.of(context),
      fontSize: fontSize,
      height: height,
      letterSpacing: tracking * fontSize,
      color: Tokens.of(context).fg,
    );
    final spans = <TextSpan>[];
    var atWordStart = true;
    for (final ch in text.toUpperCase().split('')) {
      final isLetter = RegExp(r'[A-Z]').hasMatch(ch);
      spans.add(
        TextSpan(
          text: ch,
          // `.versal .cap` — 1.2em, in the line's own weight.
          style: (atWordStart && isLetter)
              ? TextStyle(fontSize: fontSize * capScale)
              : null,
        ),
      );
      if (isLetter) atWordStart = false;
      if (ch == ' ') atWordStart = true;
    }
    return Text.rich(
      TextSpan(style: base, children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// A frame-less letter body, rendered inside [KitLetterSheet].
///
/// Themed, unlike [KitLetterPaper]: this body carries no colours of its own —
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
            fontSize: FontSize(17),
            lineHeight: LineHeight(28 / 17),
            color: t.fg,
          ),
          // §11 — marked text in a letter is a SOLID fill, stronger than the
          // reader's `--highlight` wash, deliberately. Both halves are frozen
          // steps because the pair has to hold in both themes, and the letter's
          // own mark is this exact pair.
          'mark': Style(
            // literal-ok: --brick-500, §11's letter mark fill
            backgroundColor: const Color(0xFF9D352D),
            // literal-ok: --paper-50, the label on that fill
            color: const Color(0xFFFAFAF7),
          ),
          'blockquote': Style(
            margin: Margins.only(left: 0, bottom: 12),
            padding: HtmlPaddings.only(left: 14),
            border: Border(left: BorderSide(color: t.accent, width: 2)),
          ),
          'a': Style(color: t.link),
          'img': Style(width: Width(100, Unit.percent)),
        },
      ),
    );
  }
}

/// A paragraph of the letter's body — serif 17/28, the reading size the sheet
/// sets. `child` rather than a string so a passage can carry marked text and
/// §17 markers.
class KitLetterProse extends StatelessWidget {
  final Widget child;

  const KitLetterProse({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s3),
    child: DefaultTextStyle(
      style: AppTheme.serif(
        SerifRole.reading,
        Tokens.of(context),
        fontSize: 17,
        height: 28 / 17,
        color: Tokens.of(context).fg,
      ),
      child: child,
    ),
  );
}

/// The line under a passage — its source, or the count it is part of.
class KitLetterAttribution extends StatelessWidget {
  final String text;

  const KitLetterAttribution(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s8 - 4),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 12,
        color: Tokens.of(context).fgMuted,
      ),
    ),
  );
}

/// The Letters archive's **letter rows** (letters.md §Composition *Archive* at
/// 4.98.0, ADR-131; web `.archive-list` / `.letter-row`) — one bordered
/// `--surface`, rows split by `--rule`. Not §4.1 source rows: a letter is not
/// a volume.
///
/// [register]: the card becomes a ruled register — no surface, border or
/// radius, a 1px `--fg` rule over the rows (direction D's *Readings sent*,
/// `.dp-letters .d-main .archive-list`).
/// The rule under a row of [KitLetterRowList]; null under the last.
class _LetterRowRule extends InheritedWidget {
  final Color? rule;
  const _LetterRowRule({required this.rule, required super.child});

  static Color? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_LetterRowRule>()?.rule;

  @override
  bool updateShouldNotify(_LetterRowRule old) => old.rule != rule;
}

class KitLetterRowList extends StatelessWidget {
  final List<Widget> rows;
  final bool register;

  const KitLetterRowList({
    super.key,
    required this.rows,
    this.register = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      decoration: register
          ? BoxDecoration(
              border: Border(top: BorderSide(color: t.fg)),
            )
          : BoxDecoration(
              color: t.surface,
              border: Border.all(color: t.border),
              borderRadius: AppRadius.mdR,
            ),
      clipBehavior: register ? Clip.none : Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The rule is each row's own (§49, F-227): a row that lifts takes
          // it up with it and lets it give way to the edge.
          for (var i = 0; i < rows.length; i++)
            _LetterRowRule(
              rule: i == rows.length - 1 ? null : t.rule,
              child: rows[i],
            ),
        ],
      ),
    );
  }
}

/// One `.letter-row`: `№ {n}` (mono 12 `--accent-text`), the subject (serif
/// 16/600) over its lede (italic serif 13 `--fg-lede`, one line), the figures
/// (mono 11 `--fg-subtle`), a date (sans 13 `--fg-muted`) and a pill badge
/// (mono 9 caps; settled on the positive chip, open on the accent soft). Below
/// the compact width the row keeps the number, the text and the badge, and the
/// lede steps to 12. [onTap] null: an informational row (ADR-011).
///
/// **The readings letter's row is this row** (`.letter-row.rl-row`, web
/// `ReadingsArchiveRow`), with two parts only it fills: [kind], the `.lr-kind`
/// tag after the title (a book glyph and `READINGS`, on the accent chip), and
/// [refs], which sets the second line as `.lr-refs` — the day's citations in
/// mono 10.5 at `--fg-subtle`, wrapping on a phone — rather than as a lede.
/// Until 2026-10-05 this client filed readings letters as §4.1 source rows.
class KitLetterRow extends StatefulWidget {
  final int number;
  final String title;
  final String lede;
  final String? figures;
  final String date;
  final String badge;
  final bool settled;
  final VoidCallback? onTap;

  /// `.lr-kind` — a tag after the title naming which letter this is.
  final String? kind;

  /// Set [lede] as `.lr-refs` (citations), not as the italic serif lede.
  final bool refs;

  const KitLetterRow({
    super.key,
    required this.number,
    required this.title,
    required this.lede,
    this.figures,
    required this.date,
    required this.badge,
    required this.settled,
    this.onTap,
    this.kind,
    this.refs = false,
  });

  @override
  State<KitLetterRow> createState() => _KitLetterRowState();
}

class _KitLetterRowState extends State<KitLetterRow> {
  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final compact = MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
    final gap = SizedBox(width: compact ? 12 : 18);
    final rule = _LetterRowRule.of(context);
    final row = Container(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 14)
          : const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
      child: Row(
        children: [
          SizedBox(
            width: compact ? 44 : 58,
            child: Text(
              '№ ${widget.number}',
              maxLines: 1,
              softWrap: false,
              style: AppTheme.mono(
                fontSize: 12,
                letterSpacing: 0.03 * 12,
                color: t.accentText,
              ),
            ),
          ),
          gap,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.kind == null)
                  Text(
                    widget.title,
                    style: AppTheme.serif(
                      SerifRole.title,
                      t,
                      fontSize: 16,
                      height: 1.15,
                      color: t.fg,
                    ),
                  )
                else
                  // `.rl-row .lr-title { display: flex; gap: 9px }`.
                  Wrap(
                    spacing: 9,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        widget.title,
                        style: AppTheme.serif(
                          SerifRole.title,
                          t,
                          fontSize: 16,
                          height: 1.15,
                          color: t.fg,
                        ),
                      ),
                      _KindTag(widget.kind!),
                    ],
                  ),
                if (widget.lede.isNotEmpty && widget.refs) ...[
                  const SizedBox(height: 4),
                  // `.lr-refs`, and `white-space: normal` below 900 on the
                  // reference — a phone wraps the citations rather than
                  // cutting the last one off.
                  Text(
                    widget.lede,
                    maxLines: compact ? null : 1,
                    overflow: compact ? null : TextOverflow.ellipsis,
                    style: AppTheme.mono(
                      fontSize: 10.5,
                      letterSpacing: 0.02 * 10.5,
                      color: t.fgSubtle,
                    ),
                  ),
                ] else if (widget.lede.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    widget.lede,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.serif(
                      SerifRole.aside,
                      t,
                      fontSize: compact ? 12 : 13,
                      fontStyle: FontStyle.italic,
                      color: t.fgLede,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!compact && widget.figures != null) ...[
            gap,
            Text(
              widget.figures!,
              style: AppTheme.mono(fontSize: 11, color: t.fgSubtle),
            ),
          ],
          if (!compact) ...[
            gap,
            SizedBox(
              width: 70,
              child: Text(
                widget.date,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontFamily: AppTheme.fontSans,
                  fontSize: 13,
                  color: t.fgMuted,
                ),
              ),
            ),
          ],
          gap,
          KitLetterBadge(widget.badge, settled: widget.settled),
        ],
      ),
    );
    // §49's row face (`.letter-row`, F-227): a surface card with the edge
    // while it is up, its rule giving way. Its own padding is its room.
    if (widget.onTap == null) {
      return rule == null
          ? row
          : CustomPaint(
              painter: KitLiftShadowPainter(
                  shadows: const [],
                  radius: BorderRadius.zero,
                  rule: rule,
                  lift: 0),
              child: row,
            );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: KitLift(
          face: KitLiftFace.row,
          radius: AppRadius.smR,
          rule: rule,
          child: row,
        ),
      ),
    );
  }
}

/// `.lr-badge` — a letter's pill: mono 9/0.08em caps, `3px 9px`, settled on
/// the positive chip, open on the accent soft. [lineBox]: the line it sits
/// in — a D letter row sets it in the body's 24px line (`.dp-lrow` inherits
/// `font`), so the pill stands 30 tall there.
class KitLetterBadge extends StatelessWidget {
  final String text;
  final bool settled;
  final double? lineBox;

  const KitLetterBadge(
    this.text, {
    super.key,
    required this.settled,
    this.lineBox,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final style = KitText.capsLabel(
      context,
      fontSize: 9,
      letterSpacing: 0.08,
      color: settled ? t.positiveChipFg : t.accentChipFg,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: settled ? t.positiveChipBg : t.accentSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text.toUpperCase(),
        maxLines: 1,
        softWrap: false,
        style: lineBox == null ? style : style.copyWith(height: lineBox! / 9),
      ),
    );
  }
}

/// `.lr-kind` — mono 9/0.12em caps on the accent chip trio, `--r-xs`,
/// `3px 6px`, an 11px book glyph 5px before the word.
class _KindTag extends StatelessWidget {
  final String label;

  const _KindTag(this.label);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: t.accentChipBg,
        border: Border.all(color: t.accentChipBorder),
        borderRadius: AppRadius.xsR,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KitIcon(Icons.menu_book_outlined, size: 11, color: t.accentChipFg),
          const SizedBox(width: 5),
          Text(
            label.toUpperCase(),
            style: KitText.capsLabel(
              context,
              fontSize: 9,
              letterSpacing: 0.12,
              color: t.accentChipFg,
            ),
          ),
        ],
      ),
    );
  }
}
