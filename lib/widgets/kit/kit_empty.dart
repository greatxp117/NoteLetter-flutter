import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../shared/upload_types.dart' show kImageSetMax, kScrollHint;
import 'kit_controls.dart' show KitButton;
import 'kit_d_parts.dart' show KitDScope, KitRowHover;
import 'kit_shell.dart' show KitGlyph;
import 'kit_text.dart';
import '../../theme/app_motion.dart';
import 'kit_icon.dart';

/// §7's **mark** — the rounded chrome-filled tile holding a glyph that opens an
/// empty state, and the seal that opens a first-run step.
///
/// It was drawn inline inside [KitEmptyState] until F-14, which is fine until a
/// second surface needs it: the onboarding welcome step opens with the same
/// tile at 72 and the finish step with the [KitMark.seal] variant, and a second
/// hand-built copy of a mark is how one of them ends up a different tile
/// (`spec/screens/onboarding.md` §Composition — "onboarding introduces no new
/// primitives; a step that needs one is a kit change").
///
/// Two tones, and the tone is the whole meaning: [KitMark] is the chrome tile
/// that says *this is the app talking*, and [KitMark.seal] is the accent-soft
/// disc inside a dashed ring that says *this is finished and sealed*.
class KitMark extends StatelessWidget {
  final IconData icon;

  /// 60 for §7, 72 for the onboarding welcome, 86 for the finish seal — the
  /// reference's own sizes. The glyph scales with it.
  final double size;

  /// The seal form: a circle on `--accent-soft` with the glyph at `--seal`,
  /// inside a dashed `--accent-chip-border` ring.
  final bool seal;

  const KitMark(this.icon, {super.key, this.size = 60}) : seal = false;

  const KitMark.seal(this.icon, {super.key, this.size = 86}) : seal = true;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final tile = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: seal ? t.accentSoft : t.chrome,
        borderRadius: seal ? null : AppRadius.lgR,
        shape: seal ? BoxShape.circle : BoxShape.rectangle,
        boxShadow: seal ? null : AppShadows.s2,
      ),
      // Rounded, so §7's own 60 keeps the 26 the empty state has always drawn:
      // extracting this widget must not move a pixel on the screens that
      // already had it.
      child: KitGlyph(icon,
          size: (size * 0.433).roundToDouble(),
          color: seal ? t.seal : t.chromeFg),
    );
    if (!seal) return tile;
    // The ring sits OUTSIDE the disc (`inset: -7px` on the reference), so it is
    // padding around the tile rather than a border on it — a border would eat
    // into the 86 and shrink the seal.
    return CustomPaint(
      painter: _DashedRingPainter(t.accentChipBorder),
      child: Padding(padding: const EdgeInsets.all(7), child: tile),
    );
  }
}

class _DashedRingPainter extends CustomPainter {
  final Color color;

  const _DashedRingPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addOval(Rect.fromLTWH(0.75, 0.75, size.width - 1.5, size.height - 1.5));
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + 5).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + 4;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRingPainter old) => old.color != color;
}

/// §7 — the empty state.
///
/// Mark → letterpressed serif title → italic serif standfirst → a stack of
/// **suggestion rows the user can act on**.
///
/// **An empty state is an offer, not an apology.** The suggestion rows are a
/// required part: a centred sentence saying "nothing here yet" is not this
/// pattern, and it is the form every one of these screens degrades into when
/// nobody is looking.
class KitEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String standfirst;

  /// Suggestion rows — build with [KitSuggestion], or pass buttons for the
  /// action-row form.
  final List<Widget> suggestions;

  /// A row of buttons instead of suggestion rows (the study screen's form).
  final List<Widget> actions;

  /// The **quiet** form (`.sup-empty`, Support): an empty thread under a
  /// composer is not a screen with nothing in it, it is a conversation that
  /// has not started. The mark is a 52px `--accent-soft` disc with a solid
  /// `--accent-chip-border` edge and the glyph at `--seal` — not the chrome
  /// tile — and the title steps down to serif 22/30 over a 16/24 lede. The
  /// chrome tile here read as "the app has nothing to show you".
  final bool quiet;

  const KitEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.standfirst,
    this.suggestions = const [],
    this.actions = const [],
    this.quiet = false,
    this.flush = false,
  });

  /// No inset of its own: the state spans the page frame's gutter, as the
  /// reference's `.st-empty` does and `.ask-empty`'s 24px does where the pane
  /// has no gutter. On a phone the 24px inset stacked on the frame's 20px
  /// drew the offer rows 44px in from each edge.
  final bool flush;

  /// Numbered moves (§7's explainer form) are ONE surface block with a
  /// hairline between rows (`.st-moves`), not a stack of separate cards.
  bool get _movesOnly => suggestions.every(
      (w) => w is KitNumberedMove && !w.ruled && w.icon == null);

  /// Study's offer — its numbered moves where the rows go (`.st-empty`). It
  /// keeps its documented 28/34 title and 16/25 standfirst; every other §7
  /// draws the kit's 28/1.1 and 16/24 (component-kit §7; ruled 2026-10-13:
  /// the kit and web stand). This widget drew 34/25 everywhere until then.
  bool get _studyForm => suggestions.isNotEmpty && _movesOnly;

  /// §37 — an empty D page is still a D page: the SAME component, set on the
  /// column's leading edge (≤640), its mark a seal (a round `--accent-soft`
  /// disc, an `--accent-chip-border` edge, the glyph in `--seal`), its offers a
  /// ruled list (a `--fg` rule on top, a rule under each, upright serif). Web
  /// does it with `.hx-d` rules over `shared/EmptyState.jsx`; here [KitDScope]
  /// asks, so a screen never chooses the form.
  Widget _d(BuildContext context) {
    final t = Tokens.of(context);
    return LayoutBuilder(builder: (context, c) {
      final size = (0.026 * c.maxWidth).clamp(26.0, 32.0);
      final sub = KitText.lede(context, fontSize: 17, height: 27, opsz: 18);
      return Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: t.accentSoft,
                  shape: BoxShape.circle,
                  border: Border.all(color: t.accentChipBorder),
                ),
                child: KitGlyph(icon, size: 22, color: t.seal),
              ),
              SizedBox(height: quiet ? 0 : 18),
              AccentTitle(
                title,
                style: AppTheme.serif(
                  fontSize: size,
                  height: 1.12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.02 * size,
                  color: t.fg,
                  opsz: 30,
                ).copyWith(shadows: AppShadows.letterpress),
              ),
              // An empty standfirst draws nothing (web's `.be-title` alone,
              // as Listen's *Loading the recording…*, F-184).
              if (standfirst.isNotEmpty) ...[
                SizedBox(height: quiet ? 8 : 10),
                ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: 58 * KitText.ch(context, sub)),
                  child: Text(standfirst, style: sub),
                ),
              ],
              if (suggestions.isNotEmpty && !quiet) ...[
                const SizedBox(height: 24),
                Container(
                  decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: t.fg))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    // Study's three numbered moves as a ruled list in D
                    // (`screens/study.md` §Composition, web `.dp-study
                    // .st-moves`): 16 rows, a rule under each, no card.
                    children: _movesOnly
                        ? [
                            for (final m
                                in suggestions.cast<KitNumberedMove>())
                              Container(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                decoration: BoxDecoration(
                                    border: Border(
                                        bottom: BorderSide(color: t.rule))),
                                child: _MoveGroup.row(context, m),
                              ),
                          ]
                        : suggestions,
                  ),
                ),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.s6),
                Wrap(spacing: 10, runSpacing: 10, children: actions),
              ],
            ],
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (KitDScope.of(context)) return _d(context);
    final t = Tokens.of(context);
    // `.empty-state-sub` names its optical size, "opsz" 18 (Study's keeps it);
    // the quiet form's `inherit` leaves the browser's own, the size's.
    final sub = KitText.lede(context,
        fontSize: 16, height: _studyForm ? 25 : 24, opsz: quiet ? null : 18);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: EdgeInsets.fromLTRB(flush ? 0 : AppSpacing.s6,
              AppSpacing.s8, flush ? 0 : AppSpacing.s6, AppSpacing.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (quiet)
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: t.accentSoft,
                    shape: BoxShape.circle,
                    border: Border.all(color: t.accentChipBorder),
                  ),
                  child: KitGlyph(icon, size: 26, color: t.seal),
                )
              else
                KitMark(icon),
              SizedBox(height: quiet ? 14 : AppSpacing.s5),
              // AccentTitle, not Text: callers write the reference's `<em>` as
              // `*clause*`, and a plain Text drew the asterisks — "Nothing has
              // happened *yet.*" on the activity feed — from the day §7's
              // titles grew one.
              AccentTitle(
                title,
                textAlign: TextAlign.center,
                style: quiet
                    ? AppTheme.serif(
                        fontSize: 22,
                        height: 30 / 22,
                        fontWeight: FontWeight.w600,
                        color: t.fg,
                      )
                    : AppTheme.serif(
                        fontSize: 28,
                        height: _studyForm ? 34 / 28 : 1.1,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.02 * 28,
                        color: t.fg,
                        // `.empty-state-title`'s "opsz" 30; Study's `inherit`
                        // leaves the size's own.
                        opsz: _studyForm ? null : 30,
                      ).copyWith(shadows: AppShadows.letterpress),
              ),
              SizedBox(height: quiet ? 8 : 10),
              ConstrainedBox(
                // `max-width: 44ch` (`.empty-state-sub`), 48ch in the quiet
                // form — in the standfirst's own face, so the cap is web's
                // 366/406 here, not a constant (it was 420 for both).
                constraints: BoxConstraints(
                    maxWidth: (quiet ? 48 : 44) * KitText.ch(context, sub)),
                child:
                    Text(standfirst, textAlign: TextAlign.center, style: sub),
              ),
              if (suggestions.isNotEmpty && _movesOnly) ...[
                // `.st-empty .empty-state-sub`'s 24 over `.st-moves`' own 4:
                // the state is a flex column, so the two margins add (28),
                // where every other §7's rows sit the standfirst's 26 under.
                const SizedBox(height: 24 + 4),
                _MoveGroup(moves: suggestions.cast<KitNumberedMove>()),
              ] else if (suggestions.isNotEmpty) ...[
                const SizedBox(height: 26),
                // The width is the state's own (560 less its inset), not a
                // narrower column inside it: the reference's offer rows span
                // `.ask-empty`/`.st-empty` edge to edge.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < suggestions.length; i++) ...[
                        if (i > 0) const SizedBox(height: AppSpacing.s2),
                        suggestions[i],
                      ],
                    ],
                  ),
                ),
              ],
              if (actions.isNotEmpty) ...[
                // Under Study's moves, `.st-moves`' 26 bottom margin.
                SizedBox(height: _studyForm ? 26 : AppSpacing.s6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      actions[i],
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A suggestion row inside an empty state: a full-width surface card with a
/// `--seal` leading icon and an **italic serif** label.
class KitSuggestion extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const KitSuggestion(
      {super.key, required this.icon, required this.label, this.onTap});

  @override
  State<KitSuggestion> createState() => _KitSuggestionState();
}

class _KitSuggestionState extends State<KitSuggestion> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    if (KitDScope.of(context)) {
      // §37's offer in D: a ruled row (`14px 8px 14px 0`, a rule under), no
      // radius, fill or shadow, upright serif 17/23 in `--fg`; §36's hover.
      return KitRowHover(
        onTap: widget.onTap,
        label: widget.label,
        child: Container(
          padding: const EdgeInsets.fromLTRB(0, 14, 8, 14),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.rule))),
          child: Row(
            children: [
              KitGlyph(widget.icon, size: 15, color: t.seal),
              const SizedBox(width: 14),
              Expanded(
                child: Text(widget.label,
                    style: AppTheme.serif(
                        fontSize: 17, height: 23 / 17, color: t.fg)),
              ),
            ],
          ),
        ),
      );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppMotion.durBase,
          curve: AppMotion.easeOut,
          padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: AppRadius.mdR,
            border: Border.all(
                color: _hover ? t.accentChipBorder : t.border),
            boxShadow: _hover ? AppShadows.s2 : AppShadows.s1,
          ),
          child: Row(
            children: [
              // `.empty-state-row` draws its glyph at 15 (`<r.icon size={15}/>`).
              KitGlyph(widget.icon, size: 15, color: t.seal),
              const SizedBox(width: AppSpacing.s3),
              Expanded(
                child: Text(
                  widget.label,
                  // `.empty-state-row span`: 16/22, "opsz" 18.
                  style: KitText.lede(context,
                      fontSize: 16, height: 22, opsz: 18),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The **drop zone** — the library's empty state leads with this rather than
/// with suggestion rows (`screens/library.md` §Composition).
///
/// Dashed 1.5px `--border-strong` on `--bg`, `--r-lg`, `44px 28px` padding,
/// the upload glyph at `--fg-subtle`, a serif 22/600 title and a SANS 14
/// `--fg-muted` help line (`.empty-dropzone`) — and, where the call site asks,
/// the accepted formats as source pills (`.dz-formats`: the library's empty
/// state carries them, Sources' add panel does not). The offer is the zone itself: a reader
/// with an empty library is not told their library is empty, they are shown
/// where to put the first thing in it.
///
/// Flutter has no dashed border primitive, so the dashes are painted
/// ([_DashedBorderPainter]) — a solid border here would read as a card and stop
/// looking like a target.
///
/// [compact] is quick add's zone (`.qa-drop`, F-152): one row — the glyph (26,
/// `--fg-subtle`) leading a serif 16/600 title over a sans 12.5 `--fg-muted`
/// help line — on `--bg` behind the same 1.5px dash at `--r-md`, padded
/// `16px 18px`; the dash turns `--accent-chip-border` on hover. No formats.
class KitDropZone extends StatefulWidget {
  final IconData icon;
  final String title;
  final String help;

  /// Format pills, rendered as source tags.
  final List<Widget> formats;
  final VoidCallback? onTap;
  final bool compact;

  const KitDropZone({
    super.key,
    required this.icon,
    required this.title,
    required this.help,
    this.formats = const [],
    this.onTap,
    this.compact = false,
  });

  @override
  State<KitDropZone> createState() => _KitDropZoneState();
}

class _KitDropZoneState extends State<KitDropZone> {
  bool _hover = false;

  Widget _compact(BuildContext context) {
    final t = Tokens.of(context);
    return CustomPaint(
      painter: _DashedBorderPainter(
        color: _hover ? t.accentChipBorder : t.borderStrong,
        radius: AppRadius.md,
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
        decoration: BoxDecoration(color: t.bg, borderRadius: AppRadius.mdR),
        child: Row(
          children: [
            KitGlyph(widget.icon, size: 26, color: t.fgSubtle),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.title,
                      style: AppTheme.serif(
                        fontSize: 16,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: t.fg,
                      )),
                  const SizedBox(height: 1),
                  Text(widget.help,
                      style: TextStyle(
                        fontFamily: AppTheme.fontSans,
                        fontSize: 12.5,
                        height: 1.6,
                        color: t.fgMuted,
                      )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    if (widget.compact) {
      return Semantics(
        button: widget.onTap != null,
        child: MouseRegion(
          cursor: widget.onTap == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(onTap: widget.onTap, child: _compact(context)),
        ),
      );
    }
    return MouseRegion(
      cursor: widget.onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: CustomPaint(
          painter: _DashedBorderPainter(
            color: _hover ? t.accent : t.borderStrong,
            radius: AppRadius.lg,
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 28),
            decoration: BoxDecoration(
              color: t.bg,
              borderRadius: AppRadius.lgR,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // `.dz-feather` — the glyph is a quiet cue at `--fg-subtle`,
                // turning `--accent` only while something is over the zone.
                // A 40 BLOCK, which `text-align: center` does not move: the
                // reference draws it at the zone's leading edge while the
                // title and help centre (F-79 (1)).
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(
                      child: KitGlyph(widget.icon,
                          size: 36,
                          color: _hover ? t.accent : t.fgSubtle),
                    ),
                  ),
                ),
                const SizedBox(height: 8 + 6),
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: AppTheme.serif(
                    fontSize: 22,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: t.fg,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.help,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 14,
                    height: 1.6,
                    color: t.fgMuted,
                  ),
                ),
                if (widget.formats.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: AppSpacing.s2,
                    runSpacing: AppSpacing.s2,
                    children: widget.formats,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// **The one-source question** (5.10.0, ADR-170; `screens/sources.md`
/// §Endpoints used) — web `shared/ImageSetChoice.jsx`, `.set-choice`. Asked
/// when 2 or more images arrive in one pick: §18's recorded **arming** shape,
/// in the flow — a box (1px `--border-strong`, `--r-md`, `--surface-raised`,
/// padded 14, 12 above it), the line *Add these {count} images as one source?*
/// (sans 14/20 600), the hint sentence verbatim (sans 13/19 `--fg-muted`), and
/// a §6.1 pair: **One source** (primary) and **Separate sources** (secondary).
/// Not a §12 notice (two actions, nothing the backend measured) and not a §18
/// panel (nothing is lost: looking away abandons it). Over [kImageSetMax]
/// images *One source* is held and says why.
class KitImageSetChoice extends StatelessWidget {
  final int count;
  final VoidCallback onOne;
  final VoidCallback onSeparate;

  const KitImageSetChoice({
    super.key,
    required this.count,
    required this.onOne,
    required this.onSeparate,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final tooMany = count > kImageSetMax;
    TextStyle hint() => TextStyle(
          fontFamily: AppTheme.fontSans,
          fontSize: 13,
          height: 19 / 13,
          color: t.fgMuted,
        );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        container: true,
        label: 'Add these images as one source or separately',
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.surfaceRaised,
            borderRadius: AppRadius.mdR,
            border: Border.all(color: t.borderStrong),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add these $count images as one source?',
                  style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w600,
                    color: t.fg,
                  )),
              const SizedBox(height: 4),
              Text(kScrollHint, style: hint()),
              if (tooMany) ...[
                const SizedBox(height: 4),
                Text('One source holds up to $kImageSetMax images.',
                    style: hint()),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: AppSpacing.s2,
                runSpacing: AppSpacing.s2,
                children: [
                  KitButton.primary('One source',
                      onPressed: tooMany ? null : onOne),
                  KitButton.secondary('Separate sources',
                      onPressed: onSeparate),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// **Add an image set (up to 20)** — this client's device capability web
/// lacks (Flutter CLAUDE.md, §Composition deviations): a quiet ghost offer
/// that makes ONE source of up to 20 images, never asking, and under it the
/// set-making sentence verbatim (5.10.0, ADR-170). One spelling for every
/// surface that offers it — Add a source, the empty Library, quick add.
class KitImageSetRow extends StatelessWidget {
  final VoidCallback? onPressed;

  const KitImageSetRow({super.key, this.onPressed});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: KitButton.ghost(
              'Add an image set (up to 20)',
              icon: Icons.photo_library_outlined,
              onPressed: onPressed,
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, top: 2),
            child: Text(kScrollHint, style: KitText.note(context)),
          ),
        ],
      );
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedBorderPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(radius),
      ));
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + 6).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + 5;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}

/// A **numbered move** — the explainer row form of §7's suggestion stack.
///
/// The reference's study empty state uses it (`.st-move`): a mono numeral, a
/// sans title and a line of copy, in a surface card. It is read, not tapped,
/// which is the one way it differs from [KitSuggestion] — an empty state whose
/// rows explain the feature is still "an offer, not an apology", and dropping
/// the copy to fit a one-line suggestion row would throw away the offer.
///
/// The reference spells it **twice**: the study card above, and onboarding's
/// welcome step (`.ob-move`), where the same three parts sit in a **ruled**
/// row with an accent-soft icon tile leading them. Both live here, chosen by
/// [ruled] and [icon], rather than the second one being retyped on the screen
/// that needs it — a kit widget that can only draw one of the reference's two
/// spellings is a kit rule that quietly outranks the screen's (4.46.0).
class KitNumberedMove extends StatelessWidget {
  /// The numeral as the reference sets it — `I`, `II`, `III`.
  final String number;
  final String title;
  final String description;

  /// The leading glyph, on an `--accent-soft` tile at `--accent`. Onboarding's
  /// spelling; the study card has none.
  final IconData? icon;

  /// The ruled form: no card and no shadow, a 1px `--rule` above each row and
  /// below the last, so a stack reads as one ruled list rather than a pile of
  /// sheets. [last] draws that closing rule.
  final bool ruled;
  final bool last;

  const KitNumberedMove({
    super.key,
    required this.number,
    required this.title,
    required this.description,
    this.icon,
    this.ruled = false,
    this.last = false,
  });

  /// The move without its own card, in onboarding's `.ob-move` type (Study's
  /// group draws `.st-move`'s own, [_MoveGroup]): the numeral mono 11 /
  /// 0.1em at `--fg-subtle` on the body's 24 line, 4 above the title; the
  /// title serif 18/24 600; the line sans 13.5 / 1.45 at `--fg-muted`, 3
  /// under it. It drew 11/0.12em at `--fg-muted`, 17/22, 4 and 13/19 until
  /// 2026-10-14 — a third spelling of the move, web's neither.
  Widget content(BuildContext context) {
    final t = Tokens.of(context);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(number,
            style: AppTheme.mono(
              fontSize: 11,
              height: 24 / 11,
              fontWeight: FontWeight.w400,
              letterSpacing: 0.1 * 11,
              color: t.fgSubtle,
            )),
        const SizedBox(height: 4),
        Text(title,
            style: AppTheme.serif(
              fontSize: 18,
              height: 24 / 18,
              fontWeight: FontWeight.w600,
              color: t.fg,
            )),
        const SizedBox(height: 3),
        Text(description,
            style: TextStyle(
              fontFamily: AppTheme.fontSans,
              fontSize: 13.5,
              height: 1.45,
              color: t.fgMuted,
            )),
      ],
    );

    final lead = icon == null
        ? null
        : Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.accentSoft,
              borderRadius: AppRadius.smR,
            ),
            child: KitIcon(icon, size: 20, color: t.accent),
          );

    final content = lead == null
        ? body
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              lead,
              const SizedBox(width: AppSpacing.s4),
              Expanded(child: body),
            ],
          );

    return content;
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final content = this.content(context);
    return Container(
      width: double.infinity,
      padding: ruled
          ? const EdgeInsets.symmetric(vertical: AppSpacing.s4, horizontal: 2)
          : const EdgeInsets.symmetric(
              horizontal: AppSpacing.s4, vertical: AppSpacing.s3 + 1),
      decoration: ruled
          ? BoxDecoration(
              border: Border(
                top: BorderSide(color: t.rule),
                bottom: last ? BorderSide(color: t.rule) : BorderSide.none,
              ),
            )
          : BoxDecoration(
              color: t.surface,
              borderRadius: AppRadius.mdR,
              border: Border.all(color: t.border),
              boxShadow: AppShadows.s1,
            ),
      child: content,
    );
  }
}


/// `.st-moves` — the numbered moves as one `--surface` block, `--border` edge,
/// `--r-md`, 2px between rows (its flex `gap`) and a 1px `--rule` atop each
/// row after the first, each row `16px 18px`.
///
/// A row is `.st-move`'s own type, not [KitNumberedMove.content] (onboarding's
/// ruled row is a different spelling): the numeral mono 10 / 0.14em at
/// `--fg-subtle` on the body's 24 line, the title serif 17/23 "opsz" 18 two
/// under it, the line sans 13/20 four under that.
class _MoveGroup extends StatelessWidget {
  final List<KitNumberedMove> moves;

  const _MoveGroup({required this.moves});

  /// One move in `.st-move`'s type — also the D form's row (§37's ruled list).
  static Widget row(BuildContext context, KitNumberedMove m) {
    final t = Tokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(m.number,
            style: AppTheme.mono(
              fontSize: 10,
              height: 24 / 10,
              letterSpacing: 0.14 * 10,
              color: t.fgSubtle,
            )),
        const SizedBox(height: 2),
        Text(m.title,
            style: AppTheme.serif(
              fontSize: 17,
              height: 23 / 17,
              fontWeight: FontWeight.w600,
              color: t.fg,
              opsz: 18,
            )),
        const SizedBox(height: 4),
        Text(m.description,
            style: TextStyle(
              fontFamily: AppTheme.fontSans,
              fontSize: 13,
              height: 20 / 13,
              color: t.fgMuted,
            )),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.mdR,
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < moves.length; i++) ...[
            if (i > 0) const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
              decoration: i == 0
                  ? null
                  : BoxDecoration(
                      border: Border(top: BorderSide(color: t.rule))),
              child: row(context, moves[i]),
            ),
          ],
        ],
      ),
    );
  }
}
