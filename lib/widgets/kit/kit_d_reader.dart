import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_html/flutter_html.dart';

import '../../models/document.dart';
import '../../models/tag.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_busy_mark.dart';
import 'kit_controls.dart';
import 'kit_lift.dart';
import 'kit_d_covers.dart';
import 'kit_d_frame.dart';
import 'kit_d_parts.dart';
import 'kit_failure.dart';
import 'kit_markers.dart';
import 'kit_shelf_chips.dart' show KitShelvesRead;
import 'kit_text.dart';
import '../../shared/shelf_pick.dart' show ShelvesRead, noShelfWord;
import 'kit_icon.dart';

// ── Direction D: the source page's own parts (`screens/reader.md`
// §Composition; web `pages/ReaderView.jsx` and the D block at the head of
// `styles/app-source.css`) ─────────────────────────────────────────────────
//
// They are the reader's alone — no other page draws an identity block, a
// reading-progress rule or a wrapping section — but a page file never styles
// its own type (ADR-041), so they live here, beside Home's and the Library's
// (kit_d_home.dart, kit_d_library.dart).

/// A source's shelf word on the reader (web `shelfWord`, F-196): its first
/// shelf's title. Without one, the DOCUMENT says whether it is shelved and the
/// tags read only names the shelf, so a source with `tag_ids` while that read
/// is [refused] is a dash, like any figure nobody read (INV-24) — *Unshelved*
/// only for a source on no shelf.
String kitShelfWord(Document doc, Tag? shelf, {bool refused = false}) =>
    shelf?.title ?? noShelfWord(doc, refused);

/// The sheet's **identity block**: a 52px §33 cover in the shelf's cloth (the
/// unshelved cloth without one), the kind and shelf as a label
/// (`{kind} · {shelf}`, `--fg-muted`), the title in serif `title`
/// 17/22 on two lines at most; a `--rule` 18 under it. It is where a cover
/// tapped in a listing lands. The running head does not draw it (the
/// masthead above says it), so inside the dropped sheet it is nothing.
class KitReaderIdentity extends StatelessWidget {
  final Document doc;

  /// The document's first shelf; null is *Unshelved* and the unshelved cloth
  /// the listings draw.
  final Tag? shelf;

  const KitReaderIdentity({super.key, required this.doc, this.shelf});

  @override
  Widget build(BuildContext context) {
    if (KitSheetScope.maybeOf(context)?.dock ?? false) {
      return const SizedBox.shrink();
    }
    final t = Tokens.of(context);
    final title = doc.title.isEmpty ? 'Untitled' : doc.title;
    final kind = kitTypeLabel(doc.type);
    return Container(
      key: const ValueKey('rx-identity'),
      padding: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.rule)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: KitCover(doc: doc, shelf: shelf?.color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$kind · ${kitShelfWord(doc, shelf, refused: KitShelvesRead.of(context).read == ShelvesRead.failed)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitText.label(context),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.serif(
                    SerifRole.title,
                    t,
                    tracked: true,
                    fontSize: 17,
                    height: 22 / 17,
                    color: t.fg,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The sheet's first label after the identity block (*In this volume*): 22
/// under the block on the page, flush at the top of the dropped running head,
/// where the block is not drawn.
class KitReaderSheetLabel extends StatelessWidget {
  final String text;
  const KitReaderSheetLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final dock = KitSheetScope.maybeOf(context)?.dock ?? false;
    return KitDLabel(text, first: dock, top: 22);
  }
}

/// The running head's line while the source is read: *In this volume* in
/// `--fg-muted` (web `.d-peek-t.d-peek-wait`).
class KitPeekWait extends StatelessWidget {
  final String text;
  const KitPeekWait(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: AppTheme.serif(
      SerifRole.title,
      Tokens.of(context),
      fontSize: 16.5,
      height: 22 / 16.5,
      color: Tokens.of(context).fgMuted,
    ),
  );
}

/// The byline in the masthead's byline slot (`screens/reader.md` §Header):
/// author · publish date · source host · reading time, each optional; with
/// none of them the slot keeps its room. The standfirst's italic serif — 20/30
/// `--fg-lede` (17/26 on a phone), 14 under the title; the author in `--fg`
/// 500, the host in `--accent-text` with its external glyph, the only part
/// that links (to `source_url`). A part holds together: one that does not fit
/// its line goes to the next, with the dot before it.
class KitReaderByline extends StatelessWidget {
  final String? author;
  final String? published;
  final String? host;
  final VoidCallback? onSource;
  final String? readingTime;

  const KitReaderByline({
    super.key,
    this.author,
    this.published,
    this.host,
    this.onSource,
    this.readingTime,
  });

  bool get isEmpty =>
      author == null &&
      published == null &&
      host == null &&
      readingTime == null;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // A phone's byline, and a short screen's (its masthead is the phone's
    // tightened, §26): 17/26, 8 under the title there.
    final phone = KitD.phoneMast(context);
    final top = KitD.short(context) ? 8.0 : 14.0;
    if (isEmpty) return SizedBox(height: top);
    final base = AppTheme.serif(
      SerifRole.aside,
      t,
      fontSize: phone ? 17 : 20,
      height: (phone ? 26 : 30) / (phone ? 17 : 20),
      fontStyle: FontStyle.italic,
      color: t.fgLede,
    );
    final parts = <Widget>[];
    void add(InlineSpan s) {
      final said = Text.rich(TextSpan(style: base, children: [s]));
      parts.add(parts.isEmpty
          ? said
          : Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child:
                        Text('·', style: base.copyWith(color: t.fgSubtle)),
                  ),
                ),
                Flexible(child: said),
              ],
            ));
    }

    if (author != null) {
      add(
        TextSpan(
          text: author,
          style: base.copyWith(
              color: t.fg, fontWeight: SerifRole.name.weight(t)),
        ),
      );
    }
    if (published != null) add(TextSpan(text: published));
    if (host != null) {
      add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: KitDTap(
            onTap: onSource ?? () {},
            label: host,
            builder: (context, hover, focus) => Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: host),
                  const TextSpan(text: ' '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: KitIcon(
                      Icons.open_in_new,
                      size: 11,
                      color: t.accentText,
                    ),
                  ),
                ],
              ),
              style: base.copyWith(
                color: t.accentText,
                decoration: hover ? TextDecoration.underline : null,
              ),
            ),
          ),
        ),
      );
    }
    if (readingTime != null) add(TextSpan(text: readingTime));
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Wrap(children: parts),
    );
  }
}

/// What stands under the byline: the §Source freshness banner or note, 16
/// under it (web `.rx-d .ed-mast > .import-reconnect { margin-top: 16px }`).
class KitReaderMastNote extends StatelessWidget {
  final Widget child;
  const KitReaderMastNote({super.key, required this.child});

  @override
  Widget build(BuildContext context) => child;

  /// The masthead's 16 above its notice (web `.rx-d .ed-mast > .proc-note`),
  /// 10 on a short screen, whose masthead is the phone's tightened (§26). The
  /// notice draws it (`SourceFreshness(top:)`), so a source with no notice
  /// adds nothing under its byline — until 2026-12-14 this widget padded 4
  /// under every byline, notice or not.
  static double gap(BuildContext context) => KitD.short(context) ? 10 : 16;
}

/// Stats, then **Finish** (§Finishing a document): *Mark finished* / *Mark
/// unfinished* as a full-width SECONDARY button — the page's one brick button
/// is its action — with its note in sans 14/1.45 `--fg-lede` under it
/// and its §14.2 refusal beside it. 16 under what precedes it.
class KitReaderFinish extends StatelessWidget {
  final String label;
  final String note;
  final VoidCallback? onPressed;
  final String? error;
  final bool busy;

  const KitReaderFinish({
    super.key,
    required this.label,
    required this.note,
    this.onPressed,
    this.error,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KitButton(
            label,
            variant: KitButtonVariant.secondary,
            center: true,
            busy: busy,
            onPressed: onPressed,
          ),
          const SizedBox(height: 8),
          KitPretty(
            child: Text(
              note,
              style: KitText.said(context, fontSize: 14, height: 1.45),
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            KitFailureInline(error!),
          ],
        ],
      ),
    );
  }
}

/// The opt-in detailed reading stats (`screens/reader.md` §Detailed reading
/// stats), in the sheet under the catalogue card: a rule, the eyebrow and its
/// note, then the four figures as independent facts — **never** a bar, a
/// percentage or parts summing to the total, because they overlap. *Not yet
/// reached you*, the one exclusive figure, is set apart in `--fg-subtle`.
class KitReadingBreakdown extends StatelessWidget {
  final int read;
  final int searched;
  final int lettered;
  final int untouched;

  const KitReadingBreakdown({
    super.key,
    required this.read,
    required this.searched,
    required this.lettered,
    required this.untouched,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget fig(int n, String what, {bool none = false}) => Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$n ',
            style: AppTheme.serif(
              SerifRole.title,
              t,
              fontSize: 16,
              color: none ? t.fgSubtle : t.fg,
            ),
          ),
          TextSpan(text: what),
        ],
      ),
      style: TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 13,
        color: none ? t.fgSubtle : t.fgMuted,
      ),
    );
    return Semantics(
      container: true,
      label: 'Detailed reading stats',
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.only(top: 14),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: t.rule)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const KitLabel('How these passages reached you'),
            const SizedBox(height: 4),
            Text(
              'These can overlap. A passage can reach you more than one way.',
              style: TextStyle(
                fontFamily: AppTheme.fontSans,
                fontSize: 12,
                height: 1.5,
                color: t.fgSubtle,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 26,
              runSpacing: 6,
              children: [
                fig(read, 'read in the reader'),
                fig(searched, 'opened from a search'),
                fig(lettered, 'arrived in a letter'),
                fig(untouched, 'you haven’t seen yet', none: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The Summary's lede: the panel's note voice (sans 450, `--fg-lede`) at the
/// size D gives the first section, 22/34 at most 60ch (19/30 on a phone).
class KitSummaryLede extends StatelessWidget {
  final String text;
  const KitSummaryLede(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final phone = KitD.phone(context);
    final style = KitText.said(
      context,
      fontSize: phone ? 19 : 22,
      height: phone ? 30 / 19 : 34 / 22,
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 60 * KitText.ch(context, style)),
        child: Text(text, style: style),
      ),
    );
  }
}

/// The running head's **reading-progress rule** (`screens/reader.md`
/// §Composition, Phone): 2px of accent along the line's foot that fills as
/// the page scrolls — the scroll's own fraction, from the page's primary
/// scroller. Nothing under it: web draws no track (`.d-peek-prog`). Placed by
/// [KitDSheet.foot].
class KitReadProgress extends StatelessWidget {
  final ScrollController controller;
  const KitReadProgress({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(1),
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            var f = 0.0;
            if (controller.hasClients) {
              final p = controller.position;
              if (p.hasContentDimensions && p.maxScrollExtent > 0) {
                f = (p.pixels / p.maxScrollExtent).clamp(0.0, 1.0);
              }
            }
            return Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                key: const ValueKey('rx-progress'),
                widthFactor: f,
                heightFactor: 1,
                child: ColoredBox(color: t.accent),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// One section of the source page's column (§31's SecHead that **wraps** its
/// body — web `SecD` over the kit's `SecHeadLine`): the head line, then the
/// body, at most 940 wide. A section not reached yet ([mounted] false)
/// reserves half the window and draws nothing in it — a RESERVE, not an
/// empty state — so the sections below are far enough apart to mount in turn.
/// [sectionKey] is the section's [KitSections.keyOf] key: the whole section
/// is what Contents measures and jumps to.
class KitReaderSection extends StatelessWidget {
  final GlobalKey sectionKey;
  final int n;
  final String title;
  final bool mounted;
  final Widget Function(BuildContext context) builder;

  const KitReaderSection({
    super.key,
    required this.sectionKey,
    required this.n,
    required this.title,
    required this.mounted,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    final reserve = MediaQuery.sizeOf(context).height * 0.5;
    return Padding(
      padding: EdgeInsets.only(top: n == 0 ? 0 : KitSecHead.gap(context)),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: title,
        child: Column(
          key: sectionKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KitSecHead(n: n, title: title, margin: false),
            Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 940,
                  minHeight: mounted ? 0 : reserve,
                ),
                child: mounted ? builder(context) : const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where a History row came from, when it is not the reader's own reading
/// (`.history-origin`; reader.md §History, F-191): a small label in
/// `--fg-subtle`, on a hairline pill (`--border`, inset), 2 down to sit on
/// the label's line.
class KitOriginTag extends StatelessWidget {
  final String label;

  const KitOriginTag(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: t.border),
      ),
      child: Text(label,
          style: KitText.labelSmall(context, color: Tokens.of(context).fgSubtle)),
    );
  }
}

/// A passage foot's quiet control (web `.ms-readmark`, `.ms-fav`; reader.md
/// §Reading state, §Favorite a passage): an optional 13px [glyph] 4 before
/// the word, sans 12/16 in [color] (`--fg-muted` under a fine pointer), 6
/// above and below; held at the token while [busy], the quill writing the
/// ellipsis after the word. [toggled] is Favorite's pressed state.
///
/// §49's ghost face (F-227): it draws nothing at rest, and its words touch
/// its own sides, so it gains 8 of side room and gives it straight back —
/// while it is up its box shows past the words (the tint, the edge, the lift
/// shadow) and nothing at rest moves.
class KitReadFootAction extends StatefulWidget {
  final String label;
  final IconData? glyph;
  final Color? glyphColor;
  final Color color;
  final bool busy;
  final bool? toggled;
  final VoidCallback onTap;

  const KitReadFootAction(
    this.label, {
    super.key,
    required this.color,
    required this.onTap,
    this.glyph,
    this.glyphColor,
    this.busy = false,
    this.toggled,
  });

  /// `.ms-fav` / `.ms-readmark`: `padding: 6px var(--s-2); margin-inline:
  /// calc(-1 * var(--s-2))`.
  static const double room = AppSpacing.s2;

  @override
  State<KitReadFootAction> createState() => _KitReadFootActionState();
}

class _KitReadFootActionState extends State<KitReadFootAction> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final on = !widget.busy;
    final fg = _hover && on ? t.fgMuted : widget.color;
    final g = widget.glyph;
    return Semantics(
      button: true,
      toggled: widget.toggled,
      enabled: on,
      child: Opacity(
        opacity: widget.busy ? AppSpacing.heldOpacity : 1,
        // The room outside the detector, so the hitbox reaches it too.
        child: KitSideRoom(
          room: KitReadFootAction.room,
          child: FocusableActionDetector(
            enabled: on,
            mouseCursor:
                on ? SystemMouseCursors.click : SystemMouseCursors.basic,
            onShowHoverHighlight: (v) => setState(() => _hover = v),
            onShowFocusHighlight: (v) => setState(() => _focus = v),
            actions: {
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  if (on) widget.onTap();
                  return null;
                },
              ),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: on ? widget.onTap : null,
              child: KitLift(
                face: KitLiftFace.ghost,
                radius: AppRadius.smR,
                enabled: on,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KitReadFootAction.room,
                    vertical: 6,
                  ),
                  // Foreground: a focus ring never moves the words.
                  foregroundDecoration: _focus
                      ? BoxDecoration(
                          borderRadius: AppRadius.smR,
                          border: Border.all(color: t.accent, width: 2),
                        )
                      : null,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (g != null) ...[
                        KitIcon(g, size: 13, color: widget.glyphColor ?? fg),
                        const SizedBox(width: AppSpacing.s1),
                      ],
                      Text(
                        widget.label,
                        style: KitText.small(context, color: fg, height: 16),
                      ),
                      if (widget.busy) KitBusyMark(size: 12, color: fg),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where a browser hangs a list's disc on an item's first line, worked out
/// from the face's ascent and descent as the browser does it.
class KitListDisc {
  /// Its diameter.
  final double size;

  /// From its left edge to the words.
  final double before;

  /// From the top of the line to its top.
  final double top;

  const KitListDisc._(this.size, this.before, this.top);

  factory KitListDisc.of(
      {required double fontSize, required double line, required bool serif}) {
    final (up, down) = serif ? (1.036, .335) : (1.005, .295);
    final ascent = (up * fontSize).round();
    final descent = (down * fontSize).round();
    final reach = ascent * 2 ~/ 3;
    return KitListDisc._(
      ((reach + 1) ~/ 2).toDouble(),
      reach + 7,
      (line - ascent - descent) / 2 + 3 * (ascent - reach) ~/ 2,
    );
  }
}

/// The mark of an html list's item, where a browser hangs it ([KitListDisc]):
/// a disc, or a [ring] for a list inside a list. The glyphs are Geist's, whose
/// round shapes start .045 of an em into an advance of .844, are .754 across
/// and stand with their middle .357 over the baseline; flutter_html sets the
/// mark's box against the item's edge and its top at the first line's. A
/// ring's line stands half outside its disc.
Marker kitListMark({
  required double fontSize,
  required double line,
  required bool serif,
  bool ring = false,
}) {
  final disc = KitListDisc.of(fontSize: fontSize, line: line, serif: serif);
  final edge = ring ? 1.0 : 0.0;
  final across = disc.size + edge;
  final size = across / .754;
  final baseline = disc.top + disc.size / 2 + .357 * size;
  return Marker(
    content: Content(ring ? '○' : '●'),
    style: Style(
      fontFamily: AppTheme.fontSans,
      fontWeight: FontWeight.w400,
      fontSize: FontSize(size),
      // Half of a letter's spacing stands on each side of it.
      letterSpacing: 2 * (disc.before + edge / 2 - across - .045 * size),
      // Geist gives 1.005 of its 1.3 to what stands over the baseline, and
      // half of what the line is taller than that stands above it.
      lineHeight: LineHeight(2 * baseline / size - .71),
    ),
  );
}

/// One item of a bulleted list: the words [indent] in, and the disc before
/// them in the words' own color.
class KitDiscItem extends StatelessWidget {
  final String text;
  final TextStyle style;
  final double indent;

  const KitDiscItem(this.text,
      {super.key, required this.style, required this.indent});

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize!;
    final disc = KitListDisc.of(
      fontSize: size,
      line: (style.height ?? 1.2) * size,
      serif: style.fontFamily == AppTheme.fontSerif,
    );
    return Stack(children: [
      Padding(
        padding: EdgeInsets.only(left: indent),
        child: KitPretty(child: Text(text, style: style)),
      ),
      Positioned(
        left: indent - disc.before,
        top: disc.top,
        width: disc.size,
        height: disc.size,
        child: DecoratedBox(
          decoration: BoxDecoration(color: style.color, shape: BoxShape.circle),
        ),
      ),
    ]);
  }
}

/// `.panel-bar` — what a panel says at the left and its controls at the right,
/// 12 apart. A control that does not fit beside it goes under it, 8 below and
/// from the left; under a line that fills the bar, at the right.
class KitPanelBar extends MultiChildRenderObjectWidget {
  KitPanelBar({super.key, required Widget lead, required List<Widget> controls})
      : super(children: [lead, ...controls]);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPanelBar();
}

class _BarSlot extends ContainerBoxParentData<RenderBox> {}

class _RenderPanelBar extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _BarSlot>,
        RenderBoxContainerDefaultsMixin<RenderBox, _BarSlot> {
  static const double _gap = 12;
  static const double _lineGap = 8;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _BarSlot) child.parentData = _BarSlot();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final lead = firstChild!;
    final loose = BoxConstraints(maxWidth: width);
    // The space that pushes the controls to the right stands after the lead
    // where there is any left on its line, and opens the next line where not.
    final spacerUnder =
        lead.getMaxIntrinsicWidth(double.infinity) + _gap > width;
    lead.layout(loose, parentUsesSize: true);
    final lines = <List<RenderBox>>[
      [lead]
    ];
    var used = lead.size.width;
    for (var c = childAfter(lead); c != null; c = childAfter(c)) {
      c.layout(loose, parentUsesSize: true);
      // The spacer has no width of its own, only the gap before it.
      final spacer = lines.length == 1 && !spacerUnder && lines.first.length == 1;
      final next = used + (spacer ? 2 : 1) * _gap + c.size.width;
      if (next > width || (spacerUnder && lines.length == 1)) {
        lines.add([c]);
        used = c.size.width + (spacerUnder && lines.length == 2 ? _gap : 0);
      } else {
        lines.last.add(c);
        used = next;
      }
    }
    var y = 0.0;
    for (final (i, line) in lines.indexed) {
      if (i > 0) y += _lineGap;
      final high = line.map((c) => c.size.height).reduce(math.max);
      final pushed = i == (spacerUnder ? 1 : 0);
      var x = 0.0;
      if (pushed) {
        final controls = i == 0 ? line.skip(1) : line;
        x = width -
            controls.fold(0.0, (w, c) => w + c.size.width) -
            _gap * math.max(0, controls.length - 1);
      }
      for (final c in line) {
        final at = identical(c, lead) ? 0.0 : x;
        (c.parentData! as _BarSlot).offset =
            Offset(at, y + (high - c.size.height) / 2);
        if (!identical(c, lead) || !pushed) x += c.size.width + _gap;
      }
      y += high;
    }
    size = constraints.constrain(Size(width, y));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

/// What the manuscript draws its own way: a picture (`.ms-body img`), at its
/// own width up to the column's, in a 1px `--border` at `--r-sm`, opening full
/// size at a tap; code set as a block (`.ms-body pre`), whose long lines
/// scroll sideways; and an extractor's note inside a sentence (§17.2), in text
/// of [size]. The blocks take the margins the page's styles left them.
List<HtmlExtension> kitManuscriptBlocks(
  BuildContext context, {
  required double size,
  required TextStyle altStyle,
  void Function(String url, String? alt)? onOpen,
}) {
  EdgeInsets around(ExtensionContext block) {
    final m = block.style?.margin;
    return EdgeInsets.only(
        top: m?.top?.value ?? 0, bottom: m?.bottom?.value ?? 0);
  }

  return [
    kitMarkInHtml(context, size: size),
    ImageExtension(
      handleAssetImages: false,
      handleDataImages: false,
      builder: (picture) => Padding(
        padding: around(picture),
        child: _ManuscriptPicture(
          src: picture.attributes['src'] ?? '',
          alt: picture.attributes['alt'],
          altStyle: altStyle,
          onOpen: onOpen,
        ),
      ),
    ),
    MatcherExtension(
      matcher: (block) => block.elementName == 'pre',
      builder: (block) => Padding(
        padding: around(block),
        child: _ManuscriptCode(
          (block.element?.text ?? '').trimRight(),
          // `.ms-body code { font-size: .9em }` inside the block's 14.
          size: block.elementChildren.length == 1 &&
                  block.elementChildren.first.localName == 'code'
              ? 12.6
              : 14,
        ),
      ),
    ),
  ];
}

class _ManuscriptPicture extends StatelessWidget {
  final String src;
  final String? alt;
  final TextStyle altStyle;
  final void Function(String url, String? alt)? onOpen;

  const _ManuscriptPicture({
    required this.src,
    required this.alt,
    required this.altStyle,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget framed(Widget child) => Container(
          decoration: BoxDecoration(
            borderRadius: AppRadius.smR,
            border: Border.all(color: t.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: child,
        );
    return Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: GestureDetector(
        onTap: onOpen == null ? null : () => onOpen!(src, alt),
        child: Semantics(
          image: true,
          label: alt,
          child: Image.network(
            src,
            frameBuilder: (_, child, _, _) => framed(child),
            // A picture that will not load says what it was.
            errorBuilder: (_, _, _) => framed(
              Padding(
                padding: const EdgeInsets.all(2),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  KitIcon(Icons.broken_image_outlined,
                      size: 16, color: t.fgSubtle),
                  if ((alt ?? '').isNotEmpty) ...[
                    const SizedBox(width: 4),
                    Flexible(child: Text(alt!, style: altStyle)),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ManuscriptCode extends StatelessWidget {
  final String code;
  final double size;
  const _ManuscriptCode(this.code, {required this.size});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: AppRadius.smR,
        border: Border.all(color: t.border),
      ),
      clipBehavior: Clip.antiAlias,
      // scroll-secondary: a block of code, inside the reader's page
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Text(
          code,
          softWrap: false,
          style: AppTheme.mono(
              fontSize: size,
              fontWeight: FontWeight.w400,
              height: 1.55,
              color: t.fg),
        ),
      ),
    );
  }
}
