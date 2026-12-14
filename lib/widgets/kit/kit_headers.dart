import 'package:flutter/material.dart' show Icons;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_d_pages.dart' show KitDGroupHeads, KitDGroupHead;
import 'kit_d_parts.dart' show KitDTap, KitPanelScope;
import 'kit_lift.dart';
import 'kit_controls.dart';
import 'kit_text.dart';
import '../../theme/app_motion.dart';
import 'kit_icon.dart';

part 'kit_library_head.dart';

/// The page header (`component-kit.md` §2.1) — **one pattern with optional
/// parts**, used by nine of the eleven screens.
///
/// Anatomy: `lead` (badge/seal) → `folio` (mono caps at `--accent-text`) → **title**
/// (the one required part; serif, letterpressed, with an italic `--accent`
/// clause written as `*clause*`) → `standfirst` (italic serif, never the UI
/// sans) → `actions` → the **chapter rule**.
///
/// 4.5.0 shipped three header widgets here — a greeting header and a page
/// header alongside this one — because the kit was transcribed from
/// `app-kit.css` without reading the call sites. `.lib-greeting`, `.lib-sub`,
/// `.sources-h1` and `.sources-sub` are dead CSS that no web component
/// renders. Corrected at contract 4.5.1; a stylesheet records what was once
/// true, only the components say what renders now.
/// `.ob-rule` — a 38px `--ink-300` dash, 5, a 12px accent tick; both 2 high
/// and rounded.
class _OnboardingRule extends StatelessWidget {
  const _OnboardingRule();

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 2,
            decoration: const BoxDecoration(
              color: AppColors.obRuleDash,
              borderRadius: BorderRadius.all(Radius.circular(2)),
            ),
          ),
          const SizedBox(width: 5),
          Container(
            width: 12,
            height: 2,
            decoration: BoxDecoration(
              color: Tokens.of(context).accent,
              borderRadius: const BorderRadius.all(Radius.circular(2)),
            ),
          ),
        ],
      );
}

double _obTitle(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  return w <= 460 ? 27 : (w < AppSpacing.compactWidth ? 31 : 40);
}

double _obStand(BuildContext context) =>
    MediaQuery.sizeOf(context).width <= 460 ? 17 : 19;

class ChapterOpening extends StatelessWidget {
  /// Opens the folio row — a source's object (§33 [KitCoverLead]) or a seal.
  final Widget? mark;

  /// Mono caps at `--accent-text` (ADR-069). Carries the screen's count.
  final String? folio;

  /// A trailing folio clause set QUIET, at `--fg-subtle` after ` · ` — the
  /// part of the line that is a note rather than the screen's count
  /// (onboarding's `SETTING UP · a few minutes`, `.ob-folio .dim`).
  final String? folioAside;

  /// Accent clause written as `*clause*`.
  final String title;
  final String? standfirst;

  /// Top-aligned with the title block.
  final List<Widget> actions;

  /// Suppressible where the header runs straight into a control bar.
  final bool rule;

  /// A note UNDER the rule and inside the block — the day's cycle line on the
  /// readings day view (`.rl-fnote`, reference `margin-top: 10`). It belongs
  /// to the opening: set outside it, it clears the block's own 30px foot and
  /// reads as a caption on whatever comes next.
  final String? footnote;

  /// Onboarding's own head (`.ob-folio` · `.ob-title` · `.ob-stand` ·
  /// `.ob-rule`), which is not §2.1's: the title 40/1.06 at -0.02em (31 below
  /// the compact width, 27 at ≤460), the standfirst 19/1.5 (17 at ≤460), and
  /// in place of the two-bar chapter rule a 38px --ink-300 dash with a 12px
  /// accent tick, 24 under the standfirst and 30 above the step (F-80 (4)).
  final bool onboarding;

  const ChapterOpening({
    super.key,
    this.mark,
    this.folio,
    this.folioAside,
    required this.title,
    this.standfirst,
    this.actions = const [],
    this.rule = true,
    this.footnote,
    this.onboarding = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final compact =
        MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mark != null || folio != null) ...[
          Row(
            children: [
              if (mark != null) ...[
                mark!,
                const SizedBox(width: AppSpacing.s3),
              ],
              if (folio != null)
                Expanded(
                  // A plain Text when there is no aside: the folio stays ONE
                  // string to anything that reads it (the ADR-109 test does).
                  child: folioAside == null
                      ? Text(
                          folio!.toUpperCase(),
                          // Two lines on a phone rather than an ellipsis: the
                          // folio carries the screen's COUNT, at the end of
                          // the line — truncating drops the only figure in it.
                          maxLines: compact ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: KitText.capsLabel(context,
                              color: t.accentText, letterSpacing: 0.18),
                        )
                      : Text.rich(
                          TextSpan(children: [
                            TextSpan(text: folio!.toUpperCase()),
                            TextSpan(
                              text: ' · ${folioAside!.toUpperCase()}',
                              style: TextStyle(color: t.fgSubtle),
                            ),
                          ]),
                          maxLines: compact ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: KitText.capsLabel(context,
                              color: t.accentText, letterSpacing: 0.18),
                        ),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (onboarding)
          AccentTitle(
            title,
            style: AppTheme.serif(
              fontSize: _obTitle(context),
              height: 1.06,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.02 * _obTitle(context),
              color: t.fg,
            ).copyWith(shadows: AppShadows.letterpress),
          )
        else
          AccentTitle(
            title,
            style: AppTheme.serif(
              // The reference is 44px; a 44px display line does not fit a
              // phone, so narrow viewports take 32. Recorded in CLAUDE.md
              // §Composition deviations — the proportions and roles hold.
              fontSize: compact ? 32 : 44,
              height: 1.03,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.024 * (compact ? 32 : 44),
              color: t.fg,
            ).copyWith(shadows: AppShadows.letterpress),
          ),
        if (standfirst != null) ...[
          const SizedBox(height: 14),
          if (onboarding)
            Lede(standfirst!,
                fontSize: _obStand(context), height: _obStand(context) * 1.5)
          else
            Lede(standfirst!, fontSize: 18, height: 28),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s2, bottom: 30),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 768),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (actions.isEmpty)
              titleBlock
            // On a phone the actions go BELOW the title. Beside it they take
            // half the width, and a 32px display line in the other half wraps
            // mid-word — the greeting rendered as "Good mornin / g, / reader".
            else if (compact) ...[
              titleBlock,
              const SizedBox(height: AppSpacing.s4),
              KitActionFlow(children: actions),
            ] else
              // `.ch-acts { display: flex; flex-wrap: wrap; gap: 8px;
              // max-width: 100% }` — the actions WRAP. They were a `Row`
              // here, which cannot: a shelf with a volume carries three
              // actions, and in the test font they overflowed the 768 column
              // by 96px (2026-10-02). A real font fits at 768 today; a longer
              // label or a fourth action would not have.
              KitTitleActionsRow(
                title: titleBlock,
                actions: KitActionFlow(children: actions),
              ),
            if (rule && onboarding) ...[
              const SizedBox(height: 24),
              const _OnboardingRule(),
            ] else if (rule) ...[
              const SizedBox(height: 22),
              const ChapterRule(),
            ],
            if (footnote != null) ...[
              const SizedBox(height: 10),
              Text(footnote!, style: KitText.meta(context)),
            ],
          ],
        ),
      ),
    );
  }
}

/// The back control (`.src-back`) — a 15px chevron and the PARENT's name in
/// the UI sans, above the header of a screen reached from another one.
///
/// It names where it goes ("All shelves"), never the gesture: a bare "Back" is
/// a browser control, and on a screen a reader can arrive at from two places it
/// says nothing at all. Extracted from [SubScreenHeader] at F-08 because a
/// shelf takes the back control and then opens a full **chapter** (§2.1) —
/// it is its own subject, with a folio and a title, not a utility page.
class KitBackControl extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const KitBackControl(this.label, {super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              KitIcon(Icons.chevron_left, size: 15, color: t.fgMuted),
              // `.src-back` gap 6 — the reference's, not a guess.
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AppTheme.fontSans,
                  fontSize: 13,
                  color: t.fgMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// §2.2 — the header for a screen reached *from* another one. Back control →
/// eyebrow → the kit's standalone **lede**, italic serif 16/24 (web
/// `.sources-sub`) — a size step down from a chapter opening's 18/28, which is
/// what marks a utility screen, not a change of face.
///
/// Until 4.88.1 this drew a plain sans standfirst, because §2.2 said so — a
/// sentence transcribed from the web while its lede rule reached one of three
/// hosts and the other two rendered a bare paragraph (QUEUE F-29).
class SubScreenHeader extends StatelessWidget {
  final String parentLabel;
  final VoidCallback? onBack;
  final String eyebrow;
  final String? standfirst;

  const SubScreenHeader({
    super.key,
    required this.parentLabel,
    this.onBack,
    required this.eyebrow,
    this.standfirst,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KitBackControl(parentLabel, onTap: onBack),
        const SizedBox(height: AppSpacing.s4),
        Eyebrow(eyebrow),
        if (standfirst != null) ...[
          const SizedBox(height: AppSpacing.s1),
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s5),
            child: Lede(standfirst!, fontSize: 16, height: 24),
          ),
        ],
      ],
    );
  }
}

/// The chapter rule: **two bars, not one.** A 54×2 rule in `--fg` with a 26×1
/// `--accent` bar 5px beneath it. The short accent underbar is the part that
/// gets dropped, and without it the rule reads as a generic divider.
class ChapterRule extends StatelessWidget {
  const ChapterRule({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return SizedBox(
      width: 54,
      height: 8,
      child: Stack(
        children: [
          Container(width: 54, height: 2, color: t.fg),
          Positioned(
            top: 5,
            child: Container(width: 26, height: 1, color: t.accent),
          ),
        ],
      ),
    );
  }
}

/// §3 — separates the stacked sections of an index screen.
///
/// An **eyebrow** (optionally carrying its own count as part of the text) and
/// an optional trailing link, **baseline-aligned** with it.
class SectionHeader extends StatelessWidget {
  final String eyebrow;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// An icon before [actionLabel] makes the trailing link the reference's
  /// **help trigger** (`.si-open`, Sources' "What can I add?"): sans 12.5/500
  /// at `--fg-muted` behind a 13px glyph, and NOT underlined — it opens a
  /// sheet rather than going somewhere, and the underline is the link's.
  final IconData? actionIcon;

  /// A trailing **note**, not a control: the processing section's split count
  /// ("3 indexing now — 2 need attention") sits beside the total rather than
  /// replacing it, because one number for two states buries the half that
  /// needs a person and the other half is still true.
  final String? note;

  /// The reference margin is `32px 0 14px`; the leading 32 is suppressed for
  /// the first section on a screen, which sits under a header that has already
  /// paid for the space.
  final bool first;

  /// Controls that sit BEFORE the trailing link, centred with it
  /// (`.lib-section-tools`, gap 14): the Library's list / shelf toggles.
  final Widget? tools;

  const SectionHeader(
    this.eyebrow, {
    super.key,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.note,
    this.first = false,
    this.tools,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // Inside a §28 panel the panel's own label names the group (web `.d-pnl
    // .set-section .lib-section-h { display: none }`).
    if (KitPanelScope.of(context)) return const SizedBox(height: 14);
    // A ported D page's group head (For your review, F-145): the same header
    // the group's own surface draws, set in D's type where the page asks.
    final group = KitDGroupHeads.maybeOf(context);
    if (group != null) {
      return KitDGroupHead(
        eyebrow,
        top: first || group.first ? 0 : group.gap,
        trailing: [
          ?tools,
          if (note != null)
            Text(note!, style: KitText.lede(context, fontSize: 13, height: 18)),
          if (actionLabel != null)
            GestureDetector(
              onTap: onAction,
              child: Text(
                actionLabel!,
                style: TextStyle(
                  fontFamily: AppTheme.fontSans,
                  fontSize: 13,
                  color: t.fgMuted,
                  decoration: TextDecoration.underline,
                  decorationColor: t.linkDecor,
                ),
              ),
            ),
        ],
      );
    }
    final cloud = KitCloudScope.maybeOf(context);
    final row = Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: cloud == null
                ? Eyebrow(eyebrow)
                // `.lx-cloud .eyebrow`: mono 11/500 at .16em, in `--fg`.
                : Text(eyebrow.toUpperCase(),
                    style: KitText.capsLabel(context,
                        letterSpacing: 0.16, color: t.fg)),
          ),
          // Expanded, not Flexible: the reference's `space-between` puts the
          // note at the row's END. A loose Flexible shrank a one-line note to
          // its text and left it mid-row ("0 of 1 imported", F-102's pair);
          // only a note long enough to wrap ever reached the edge.
          if (note != null)
            Expanded(
              child: Text(
                note!,
                textAlign: TextAlign.right,
                style: KitText.lede(context, fontSize: 13, height: 18),
              ),
            ),
          if (actionLabel != null && actionIcon != null)
            Semantics(
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onAction,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KitIcon(actionIcon, size: 13, color: t.fgMuted),
                      const SizedBox(width: 6),
                      Text(
                        actionLabel!,
                        style: TextStyle(
                          fontFamily: AppTheme.fontSans,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: t.fgMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (actionLabel != null || tools != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (tools != null) tools!,
                if (tools != null && actionLabel != null)
                  const SizedBox(width: 14),
                if (actionLabel != null)
                  GestureDetector(
                    onTap: onAction,
                    child: Text(
                      actionLabel!,
                      style: TextStyle(
                        fontFamily: AppTheme.fontSans,
                        fontSize: 13,
                        color: t.fgMuted,
                        decoration: TextDecoration.underline,
                        decorationColor: t.linkDecor,
                      ),
                    ),
                  ),
              ],
            ),
        ],
    );
    if (cloud == null) {
      return Padding(
        padding: EdgeInsets.only(top: first ? 0 : AppSpacing.s8, bottom: 14),
        child: row,
      );
    }
    // `.lx-cloud .lib-section-h` under web's `marginTop: 18`; a service's page
    // takes off the rule and keeps the air (`.dp-svc .lib-section-h`).
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Container(
        padding: EdgeInsets.only(top: cloud.ruled ? 12 : 14, bottom: 10),
        decoration: cloud.ruled
            ? BoxDecoration(border: Border(top: BorderSide(color: t.fg)))
            : null,
        child: row,
      ),
    );
  }
}

/// §3 variant — the ruled section label used inside the letter sheet: a mono
/// caps label beside a hairline that fills the remaining width.
class RuledSectionLabel extends StatelessWidget {
  final String label;

  const RuledSectionLabel(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s8 - 4, bottom: 14),
      child: Row(
        children: [
          Text(label.toUpperCase(),
              style: KitText.capsLabel(context,
                  fontSize: 10, letterSpacing: 0.16)),
          const SizedBox(width: AppSpacing.s3),
          Expanded(child: Container(height: 1, color: t.border)),
        ],
      ),
    );
  }
}

/// §2 — the **bespoke** screen header.
///
/// Nine of the eleven screens open a chapter ([ChapterOpening]); letters, ask
/// and search do not, and each specifies its own header in its own screen file.
/// They specify the same shape, so it lives here rather than three times in
/// `lib/pages/`: a serif title, an italic serif standfirst beneath it, and at
/// most one quiet action trailing on the title's row.
///
/// The action **yields to the title** — §2.1's rule (4.32.6), which applies
/// wherever an action shares a row with a title: below the compact breakpoint
/// it drops to its own line rather than narrowing the one required part.
class ScreenHeader extends StatelessWidget {
  final String title;

  /// A mono caps line ABOVE the title, at `--accent-text`. Ask opens with one
  /// ("Grounded in your library"); letters and search do not, so it is
  /// optional — but where a screen file names it, it is a required part and
  /// dropping it is non-conformance like any other.
  final String? eyebrow;

  final String? standfirst;
  final Widget? action;

  /// letters.md's 30/1.1/600 is the default; ask and search state their own.
  final double titleSize;

  /// The title's size below the compact width, where a screen states one
  /// (`.ask-title` 26 at ≤680). Null keeps [titleSize].
  final double? titleSizeCompact;
  final double standfirstSize;

  /// The head block is **closed by a `--rule`** (letters.md §Composition) —
  /// this is not the §2.1 chapter rule, which is two bars and an accent
  /// underbar. A screen running straight into a control bar suppresses it.
  final bool rule;

  const ScreenHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.standfirst,
    this.action,
    this.titleSize = 30,
    this.titleSizeCompact,
    this.standfirstSize = 15,
    this.rule = true,
  });

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
    final size = compact ? (titleSizeCompact ?? titleSize) : titleSize;
    final titleWidget = Text(
      title,
      style: AppTheme.serif(
        fontSize: size,
        height: 1.1,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.02 * size,
        color: Tokens.of(context).fg,
      ).copyWith(shadows: AppShadows.letterpress),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s5),
      padding: rule ? const EdgeInsets.only(bottom: AppSpacing.s4) : null,
      decoration: rule
          ? BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: Tokens.of(context).rule)))
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null && eyebrow!.isNotEmpty) ...[
            Text(
              eyebrow!.toUpperCase(),
              style: KitText.capsLabel(context,
                  color: Tokens.of(context).accentText,
                  fontSize: 10,
                  letterSpacing: 0.16),
            ),
            const SizedBox(height: 10),
          ],
          if (action == null || compact)
            titleWidget
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: titleWidget),
                const SizedBox(width: AppSpacing.s4),
                action!,
              ],
            ),
          if (standfirst != null && standfirst!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s2),
            Lede(standfirst!,
                fontSize: standfirstSize,
                height: standfirstSize + 7,
                maxWidth: double.infinity),
          ],
          // §2.1's yield rule, compact: the action drops below the TITLE BLOCK
          // — title AND standfirst — never between them. It used to sit
          // directly under the title, which splits the one required part from
          // the line that belongs to it; the reference's own compact form
          // stacks `.ask-head-text` whole and the actions after it. Wrong on
          // all three bespoke-header screens until 4.53.0, and invisible to
          // every gate: each part was present, in the right role, in the right
          // token — in the wrong order.
          if (action != null && compact) ...[
            const SizedBox(height: AppSpacing.s3),
            Align(alignment: Alignment.centerLeft, child: action!),
          ],
        ],
      ),
    );
  }
}

/// §2.1's title row: the title block and its **actions**, on one line where
/// they fit and stacked where they do not — and it is the ACTIONS that yield.
///
/// The actions are an optional part and the title is the one required part
/// (component-kit.md §2.1), and until contract 4.32.6 the reference's CSS had
/// that backwards: `.ch-acts` refused to shrink and `.ch-open-main` had
/// `min-width: 0`, so the required part absorbed the whole squeeze. On the
/// reader — four actions, ~620px of them, in an 860px column — the title got
/// 240px and *Quarterly Tax Summary* set as three stacked lines at 44px with
/// half the frame empty beside it. This client had the same shape, because it
/// was ported from the same row: `Expanded(titleBlock)` takes whatever the
/// non-flexible action row leaves, however little that is.
///
/// This is `flex-wrap: wrap` with `flex: 1 1 24ch` on the title, written as a
/// render object because Flutter has neither: a `Row` cannot wrap, a `Wrap`
/// cannot flex, and both of the layouts that CAN be composed from the
/// framework's boxes are one of the two failures — a title that shrinks past
/// its floor, or actions that always drop to their own line even when there is
/// a frame's worth of room beside a one-word title.
///
/// **No gate can see this.** A title that merely wraps throws nothing, renders
/// at correct tokens, and passes every contract test; it was found by looking
/// at it, and [KitTitleActionsRow] is where the next reader finds the rule
/// rather than re-deriving it per screen.
class KitTitleActionsRow extends MultiChildRenderObjectWidget {
  KitTitleActionsRow({super.key, required Widget title, required Widget actions})
      : super(children: [title, actions]);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTitleActions();
}

class _TitleActionsParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderTitleActions extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _TitleActionsParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _TitleActionsParentData> {
  /// The 24ch floor, in this client's units. `ch` is the advance of `0` in the
  /// element's own font, and `.ch-open-main` inherits the UI sans at
  /// `--text-base` (16px) — about 0.55em — so 24ch is ~212px. Converted once,
  /// here, on the same principle as `AppSpacing.measure`'s 68ch.
  static const double floor = 212;

  /// The gap beside the actions, and the one under the title when they wrap —
  /// `.ch-open-row`'s `gap: 16px`, which in CSS applies on both axes.
  static const double gap = AppSpacing.s4;

  /// `.ch-acts { padding-top: 6px }` — the actions sit a little below the top
  /// of the title block, not on it.
  static const double actionsTop = 6;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _TitleActionsParentData) {
      child.parentData = _TitleActionsParentData();
    }
  }

  @override
  void performLayout() {
    final title = firstChild!;
    final actions = childAfter(title)!;
    // An unbounded width has no "does it fit" to answer, so it takes the
    // stacked branch rather than guessing — the same answer a flex container
    // in an unbounded inline axis gives.
    final width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : double.infinity;

    actions.layout(
        BoxConstraints(maxWidth: constraints.hasBoundedWidth ? width : double.infinity),
        parentUsesSize: true);
    final beside = width - gap - actions.size.width;

    if (constraints.hasBoundedWidth && beside >= floor) {
      title.layout(BoxConstraints.tightFor(width: beside), parentUsesSize: true);
      _offsetOf(title).offset = Offset.zero;
      _offsetOf(actions).offset =
          Offset(width - actions.size.width, actionsTop);
      size = constraints.constrain(Size(
          width,
          title.size.height > actions.size.height + actionsTop
              ? title.size.height
              : actions.size.height + actionsTop));
      return;
    }

    final titleConstraints = constraints.hasBoundedWidth
        ? BoxConstraints.tightFor(width: width)
        : const BoxConstraints();
    title.layout(titleConstraints, parentUsesSize: true);
    _offsetOf(title).offset = Offset.zero;
    _offsetOf(actions).offset = Offset(0, title.size.height + gap);
    size = constraints.constrain(Size(
      constraints.hasBoundedWidth
          ? width
          : (title.size.width > actions.size.width
              ? title.size.width
              : actions.size.width),
      title.size.height + gap + actions.size.height,
    ));
  }

  _TitleActionsParentData _offsetOf(RenderBox child) =>
      child.parentData! as _TitleActionsParentData;

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
