// Deep study's own D parts (`screens/study.md` §Composition, §Today, §Session
// player; web `pages/StudyView.jsx`, `pages/study/TodaySheet.jsx` and
// `pages/study/SessionPlayer.jsx` over
// `styles/app-study.css` and `app-d-pages.css` `.dp-study`, `.dp-sess`,
// `.dp-qs`). A page file never styles its own type or spacing (ADR-041), so a
// part only Study draws still lives in the kit. Metrics are web's numbers and
// this client's starting values; the one breakpoint web draws at 900 for
// these parts is kept at 900, because it is the player's own (a question's
// excerpt beside it, the grades in four).

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_html/flutter_html.dart'
    show Style, Margins, HtmlPaddings, FontSize, LineHeight;

import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_controls.dart' show KitButton;
import 'kit_lift.dart';
import 'kit_d_format.dart' show kitCap, kitSay;
import 'kit_d_frame.dart' show KitSheetScope;
import 'kit_d_letter.dart' show KitStudyDue;
import 'kit_d_parts.dart';
import 'kit_program_card.dart' show KitStudyChip, KitStudyMeter;
import 'kit_shell.dart' show KitGlyph;
import 'kit_text.dart';
import 'kit_underline.dart';
import 'kit_busy_mark.dart';
import 'kit_icon.dart';

/// Web's own breakpoint for the player and the history rows (`max-width:
/// 900px` in `app-study.css`).
const double _narrow = 900;

bool _isNarrow(BuildContext context) =>
    MediaQuery.sizeOf(context).width <= _narrow;

// ── Study programs ─────────────────────────────────────────────────────────

/// What Study asks for today (`screens/study.md` §Today; web
/// `TodaySheet.jsx`): the newest session's questions with no grade yet, as the
/// one sheet of solid color on the page ([AppGround.study]), the way the letter
/// is on Home. *Today* and, at the trailing edge, what the session holds —
/// `{n} new, {n} due for review`, or `{n} of {n} answered` once it is begun —
/// then the number waiting as the title (display 28, 40 on a card of 600 or
/// wider), the program's name under it, and one thing to press, which opens
/// those questions. The page draws it only while something waits: nothing
/// waiting, a read still out and a refused one are not this sheet's to say
/// (INV-24).
class KitStudyToday extends StatelessWidget {
  final KitStudyDue due;
  final VoidCallback onOpen;

  const KitStudyToday({super.key, required this.due, required this.onOpen});

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Today',
    child: PartScope(
      part: AppPart.study,
      child: GroundScope(
        ground: AppGround.study,
        child: Builder(builder: _card),
      ),
    ),
  );

  Widget _card(BuildContext context) {
    final t = Tokens.of(context);
    final said = KitText.said(
      context,
      fontSize: 16.5,
      height: 1.55,
      color: t.fgLede,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final small = c.maxWidth <= 600;
        final side = small ? 19.0 : 31.0;
        return Container(
          padding: EdgeInsets.fromLTRB(side, small ? 21 : 29, side, 31),
          decoration: BoxDecoration(
            color: t.ground,
            borderRadius: AppRadius.xlR,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    Text('Today', style: KitText.label(context, color: t.fg)),
                    Text(
                      due.started
                          ? '${due.answered} of ${due.total} answered'
                          : '${due.fresh} new, ${due.review} due for review',
                      style: KitText.label(context, color: t.fgSubtle),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Semantics(
                header: true,
                child: Text(
                  '${kitCap(kitSay(due.left))} '
                  '${due.left == 1 ? 'question' : 'questions'} waiting',
                  style: AppTheme.serif(
                    SerifRole.display,
                    t,
                    fontSize: small ? 28 : 40,
                    height: 1.1,
                    color: t.fg,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 62 * KitText.ch(context, said),
                ),
                child: Text(
                  due.programTitle,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: said,
                ),
              ),
              const SizedBox(height: 18),
              KitButton.primary(
                due.started ? 'Resume session' : 'Start the session',
                icon: Icons.play_arrow,
                onPressed: onOpen,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One past session in the Sessions register (web `HistoryRow`, `.dp-study
/// .st-hrow`): the date over its time in sans 12, the program's title in
/// serif `name` 17, the session's figures in sans 12 parted by dots, and its
/// chip — or, when nothing happened to it, a chevron. A rule under it, 14
/// above and below; §36's hover reaching 12 past its text. On a narrow page
/// the date takes a line of its own, 18 under the title and its chip.
class KitStudyHistoryRow extends StatelessWidget {
  final String date;
  final String time;
  final String title;
  final List<String> parts;
  final String? chip;
  final VoidCallback onTap;

  const KitStudyHistoryRow({
    super.key,
    required this.date,
    required this.time,
    required this.title,
    required this.parts,
    required this.onTap,
    this.chip,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final narrow = _isNarrow(context);
    final sub = TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: 12,
      height: 16 / 12,
      color: t.fgMuted,
    );
    final when = Text(
      '$date\n$time',
      style: KitText.count(context, height: 16 / 12),
    );
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.serif(
            SerifRole.name,
            t,
            fontSize: 17,
            height: 22 / 17,
            color: t.fg,
          ),
        ),
        const SizedBox(height: 3),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (var i = 0; i < parts.length; i++) ...[
              if (i > 0)
                Container(
                  width: 3,
                  height: 3,
                  decoration: BoxDecoration(
                    color: t.fgSubtle,
                    shape: BoxShape.circle,
                  ),
                ),
              Text(parts[i], style: sub),
            ],
          ],
        ),
      ],
    );
    final trailing = chip != null
        ? KitStudyChip(status: 'session', label: chip!)
        : KitIcon(Icons.chevron_right, size: 16, color: t.fgSubtle);
    return KitRowHover(
      onTap: onTap,
      label: '$title, $date',
      child: Container(
        padding: const EdgeInsets.fromLTRB(0, 14, 8, 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: t.rule)),
        ),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: main),
                      const SizedBox(width: 18),
                      trailing,
                    ],
                  ),
                  const SizedBox(height: 18),
                  when,
                ],
              )
            : Row(
                children: [
                  SizedBox(width: 92, child: when),
                  const SizedBox(width: 18),
                  Expanded(child: main),
                  const SizedBox(width: 18),
                  trailing,
                ],
              ),
      ),
    );
  }
}

// ── A session: the sheet ───────────────────────────────────────────────────

/// One question on the session's sheet.
class KitStudyQuestionItem {
  final String title;

  /// The grade given (*Good*…), once answered.
  final String? grade;
  const KitStudyQuestionItem(this.title, {this.grade});
}

/// The session sheet's **Questions** (web `.dp-qs` on `.rx-nav-toc` rows):
/// one row per question, numbered `1…n` in the sans, its source title in serif
/// on one line, and the grade given on an answered one, which reads in
/// `--fg-subtle`. The [marked]
/// row is the question to answer NEXT — `--fg` 600 with the accent dot — not
/// the one in view. A row calls [onJump] and folds the running head.
class KitStudyQuestions extends StatelessWidget {
  final List<KitStudyQuestionItem> items;
  final int? marked;
  final ValueChanged<int> onJump;

  const KitStudyQuestions({
    super.key,
    required this.items,
    required this.marked,
    required this.onJump,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final dock = KitSheetScope.maybeOf(context)?.dock ?? false;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Questions',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++)
            Builder(
              builder: (context) {
                final it = items[i];
                final on = marked == i;
                final done = it.grade != null;
                return KitDTap(
                  // §49's row face (`.rx-nav-b`, F-227): 10 of side room,
                  // the rule giving way to the edge while it is up.
                  lift: KitLiftFace.row,
                  liftRoom: 10,
                  liftRule: t.rule,
                  key: ValueKey('d-q-$i'),
                  label: '${i + 1} ${it.title}${done ? ', ${it.grade}' : ''}',
                  selected: on,
                  onTap: () {
                    onJump(i);
                    KitSheetScope.pick(context);
                  },
                  builder: (context, hover, focus) => Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        // The rule's 1px under the text, as its border was.
                        padding: EdgeInsets.only(
                          top: dock ? 11 : 9,
                          bottom: (dock ? 11 : 9) + 1,
                        ),
                        foregroundDecoration: focus
                            ? BoxDecoration(
                                border: Border.all(color: t.accent, width: 2),
                                borderRadius: BorderRadius.circular(3),
                              )
                            : null,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 24,
                              child: Text(
                                '${i + 1}',
                                style: KitText.count(
                                  context,
                                  height: 24 / 12,
                                  weight: on ? FontWeight.w600 : null,
                                  color: t.fgMuted,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                it.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.serif(
                                  on ? SerifRole.title : SerifRole.reading,
                                  t,
                                  fontSize: 16,
                                  height: 24 / 16,
                                  color: on || (hover && !done)
                                      ? t.fg
                                      : done
                                      ? t.fgSubtle
                                      : t.fgMuted,
                                ),
                              ),
                            ),
                            if (done) ...[
                              const SizedBox(width: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: t.hoverStrong,
                                  borderRadius: AppRadius.controlR(20),
                                ),
                                child: Text(
                                  it.grade!,
                                  style: KitText.count(
                                    context,
                                    height: 24 / 12,
                                    color: t.fgMuted,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (on)
                        Positioned(
                          left: -14,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: t.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

// ── A session: the column ──────────────────────────────────────────────────

/// `.st-quiet` — a quiet note at the head of a session (the email that did
/// not send; Exam prep): sans 12.5/18 `--fg-muted` on the sunken ground,
/// `12px 14px`, `--r-sm`, an optional 15px glyph. [lead] is set in 600 `--fg`
/// before the sentence (*Exam prep* — …).
class KitStudyQuiet extends StatelessWidget {
  final IconData? icon;
  final String? lead;
  final String text;
  final double top;

  const KitStudyQuiet(
    this.text, {
    super.key,
    this.icon,
    this.lead,
    this.top = 20,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final note = TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: 12.5,
      height: 18 / 12.5,
      color: t.fgMuted,
    );
    return Container(
      margin: EdgeInsets.only(top: top),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: AppRadius.smR,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: KitGlyph(icon!, size: 15, color: t.fgMuted),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  if (lead != null)
                    TextSpan(
                      text: lead,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: t.fg,
                      ),
                    ),
                  TextSpan(text: text),
                ],
              ),
              style: note,
            ),
          ),
        ],
      ),
    );
  }
}

/// `.st-prog-line` — *1 of 3 answered* beside the session's measured meter
/// (one count over its own total, the program card's meter).
class KitStudyAnswered extends StatelessWidget {
  final int answered;
  final int total;
  final double top;

  const KitStudyAnswered({
    super.key,
    required this.answered,
    required this.total,
    this.top = 18,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Row(
        children: [
          Text(
            '$answered of $total answered',
            style: KitText.label(context, color: t.fgMuted),
          ),
          const SizedBox(width: 14),
          Expanded(child: KitStudyMeter(n: answered, of: total)),
        ],
      ),
    );
  }
}

/// `.st-panel` — a session's state said as information, never as an error:
/// still being made, not made, caught up, and *That’s the session*. A
/// surface card (`--border`, `--r-lg`, `24px 26px`, 28 above): an optional
/// label [eyebrow] ([eyebrowCritical] in `--critical-text`: *Not made*),
/// the serif `heading` 20/27 [title], its serif 16/26 `--fg-lede` [paragraphs]
/// (≤56ch, 10 apart), skeleton lines while the questions are drawn
/// ([building]), and [actions] 18 under it.
class KitStudyPanel extends StatelessWidget {
  final String? eyebrow;
  final bool eyebrowCritical;
  final String title;
  final List<String> paragraphs;
  final bool building;
  final List<Widget> actions;
  final double top;

  const KitStudyPanel({
    super.key,
    required this.title,
    this.eyebrow,
    this.eyebrowCritical = false,
    this.paragraphs = const [],
    this.building = false,
    this.actions = const [],
    this.top = 28,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final p = AppTheme.serif(
      SerifRole.reading,
      t,
      fontSize: 16,
      height: 26 / 16,
      color: t.fgLede,
    );
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(top: top),
      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.lgR,
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null) ...[
            Text(
              eyebrow!,
              // It stands in a line of 24.
              style: KitText.label(context,
                      color: eyebrowCritical ? t.criticalText : null)
                  .copyWith(height: 24 / 13.5),
            ),
            const SizedBox(height: 8),
          ],
          Semantics(
            header: true,
            child: Text(
              title,
              style: AppTheme.serif(
                SerifRole.heading,
                t,
                fontSize: 20,
                height: 27 / 20,
                color: t.fg,
              ),
            ),
          ),
          for (var i = 0; i < paragraphs.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 8 : 10),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 56 * KitText.ch(context, p)),
                child: Text(paragraphs[i], style: p),
              ),
            ),
          if (building)
            const KitSkeletonLines(
              lines: [KitSkelLine(0.62), KitSkelLine(0.84), KitSkelLine(0.46)],
              top: 20,
            ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 18),
            Wrap(spacing: 12, runSpacing: 12, children: actions),
          ],
        ],
      ),
    );
  }
}

/// One of a question's four grades.
class KitStudyGrade {
  final String label;

  /// The key that grades it (`1`–`4`), drawn beside the label.
  final String key;
  final VoidCallback? onTap;

  /// This grade's write is in flight: its button shows the dots.
  final bool busy;

  const KitStudyGrade(this.label, this.key, {this.onTap, this.busy = false});
}

/// `.st-excerpt` — the passage a question came from: *From {title}* as a
/// label, then its [body] (the chunk's sanitized html, in the page's renderer).
/// On the sunken ground under a question; flat beside a new one ([aside]).
class KitStudyExcerpt extends StatelessWidget {
  final String title;
  final Widget body;
  final bool aside;

  const KitStudyExcerpt({
    super.key,
    required this.title,
    required this.body,
    this.aside = false,
  });

  /// The excerpt body's type (`.st-excerpt-body`): serif 15/24 `--fg-lede`.
  static TextStyle bodyStyle(BuildContext context) => AppTheme.serif(
    SerifRole.reading,
    Tokens.of(context),
    fontSize: 15,
    height: 24 / 15,
    color: Tokens.of(context).fgLede,
  );

  /// The same, as the html renderer's `body` — for `AppTheme.htmlStyles(…,
  /// body:)`, which every `Html` passes — flush under its label.
  static Style htmlBody(BuildContext context) => Style(
    margin: Margins.zero,
    padding: HtmlPaddings.zero,
    fontFamily: AppTheme.fontSerif,
    fontSize: FontSize(15),
    lineHeight: LineHeight(24 / 15),
    color: Tokens.of(context).fgLede,
  );

  /// Each paragraph `0 0 8px` (`.st-excerpt-body p`), the last one flush with
  /// the foot of its card; spread after the shared map.
  static final Map<String, Style> htmlParagraphs = {
    'p': Style(margin: Margins.only(top: 0, bottom: 8)),
    'p:last-child': Style(margin: Margins.zero),
  };

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final inner = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('From $title', style: KitText.label(context)),
        const SizedBox(height: 6),
        AppTheme.htmlSerif(t, child: body),
      ],
    );
    if (aside) return inner;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: AppRadius.smR,
      ),
      child: inner,
    );
  }
}

/// `.st-q` — one question of a session (web `QuestionCard`): its kind's mark
/// (*New*, *Review*, *Exam prep*), the source, `n / N`; the question in serif
/// 22/32; *Show answer* until it is revealed; the answer under a rule; the
/// four grades — never optimistic, every one held while a grade is being
/// written; once graded, the grade's chip and the schedule's own answer
/// ([notes]: *back in 6 days*). A new question offers its [aside] excerpt
/// beside it, or under it where the window is 900 or less or the card would
/// leave the question less room than the excerpt ([besideMin]); a review keeps
/// its excerpt behind [onDisclose] until asked. [current] is the question to
/// answer next.
class KitStudyQuestionCard extends StatelessWidget {
  static const double _asideWidth = 264;
  static const double _asideGap = 24;

  /// The narrowest card (inside its padding) that holds the excerpt beside the
  /// question: there the two are the same width. An upright iPad is 1032 wide,
  /// past the window's 900, but its rail and the session's sheet leave the
  /// question 96, and *Show answer* ran 68 past it.
  static const double besideMin = 2 * _asideWidth + _asideGap;

  /// `new`, `review` or `ramp`.
  final String kind;
  final String source;
  final String index;
  final String question;
  final String answer;
  final bool revealed;
  final bool done;
  final bool current;
  final String? grade;
  final List<String> notes;
  final VoidCallback onReveal;
  final List<KitStudyGrade> grades;

  /// A grade is being written: the note under the grades says so.
  final bool saving;

  /// The endpoint's refusal of this question's grade (§14.2), under the
  /// grades it answered — a 404 (no longer in the session), a 409 (already
  /// recorded) and a 401 each want a different next move (C6).
  final Widget? failure;
  final Widget? aside;
  final Widget? excerpt;
  final VoidCallback? onDisclose;

  const KitStudyQuestionCard({
    super.key,
    required this.kind,
    required this.source,
    required this.index,
    required this.question,
    required this.answer,
    required this.revealed,
    required this.done,
    required this.current,
    required this.onReveal,
    required this.grades,
    this.grade,
    this.notes = const [],
    this.saving = false,
    this.failure,
    this.aside,
    this.excerpt,
    this.onDisclose,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final narrow = _isNarrow(context);
    final sans = TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: t.fg,
    );
    final kbd = AppTheme.sans(fontSize: 11.5, color: t.fgSubtle);
    // Key hints draw only at 1024 and wider (5.45.0, ruled 2026-11-01;
    // `screens/study.md` §A session): the keys stay bound at every width, so a
    // narrow window with a keyboard still grades; the hints alone go.
    final hints = kitStudyKeyHints(context);

    final (markBg, markFg, markBorder) = switch (kind) {
      'new' => (t.accentChipBg, t.accentChipFg, t.accentChipBorder),
      'ramp' => (t.accentSoft, t.accentText, t.accentChipBorder),
      _ => (t.surfaceSunken, t.fgMuted, null),
    };
    final markLabel = switch (kind) {
      'new' => 'New',
      'ramp' => 'Exam prep',
      _ => 'Review',
    };

    final head = Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: markBg,
              borderRadius: AppRadius.controlR(20),
              border: markBorder == null ? null : Border.all(color: markBorder),
            ),
            child: Text(
              markLabel,
              style: KitText.labelSmall(context, color: markFg),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              source,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.sans(
                fontSize: 12.5,
                height: 24 / 12.5,
                color: t.fgMuted,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            index,
            style: AppTheme.sans(
              fontSize: 12,
              height: 24 / 12,
              color: t.fgSubtle,
            ),
          ),
        ],
      ),
    );

    Widget pill({
      required Widget child,
      required double height,
      VoidCallback? onTap,
      Color? fill,
      Color? edge,
      String? label,
      bool held = false,
      bool expand = false,
    }) => Opacity(
      opacity: held ? AppSpacing.heldOpacity : 1,
      child: KitDTap(
        lift: KitLiftFace.ground,
        liftRadius: AppRadius.controlR(height),
        onTap: held ? null : onTap,
        label: label,
        builder: (context, hover, focus) => AnimatedContainer(
          duration: KitD.dur(context, AppMotion.durFast),
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          // A grade fills its column (`grid`); Show answer is inline.
          alignment: expand ? Alignment.center : null,
          decoration: BoxDecoration(
            color: hover && !held ? t.hover : fill,
            borderRadius: AppRadius.controlR(height),
            border: Border.all(
              color: focus ? t.accent : (edge ?? t.borderStrong),
              width: focus ? 2 : 1,
            ),
          ),
          child: child,
        ),
      ),
    );

    final answerStyle = AppTheme.serif(
      SerifRole.reading,
      t,
      fontSize: done ? 16 : 18,
      height: done ? 26 / 16 : 29 / 18,
      color: done ? t.fgMuted : t.fg,
    );
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KitPretty(
          child: Text(
            question,
            style: done
                ? AppTheme.serif(
                    SerifRole.reading,
                    t,
                    fontSize: 18,
                    height: 27 / 18,
                    // The question keeps its heading's tracking.
                    letterSpacing: SerifRole.heading.track! * 18,
                    color: t.fgMuted,
                  )
                : AppTheme.serif(
                    SerifRole.heading,
                    t,
                    fontSize: 22,
                    height: 32 / 22,
                    color: t.fg,
                  ),
          ),
        ),
        if (revealed || done)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 18),
            padding: const EdgeInsets.only(top: 16),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: t.rule)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Answer', style: KitText.label(context)),
                const SizedBox(height: 7),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 60 * KitText.ch(context, answerStyle),
                  ),
                  child: KitPretty(child: Text(answer, style: answerStyle)),
                ),
              ],
            ),
          ),
        if (!revealed && !done)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: pill(
              height: 40,
              onTap: onReveal,
              label: 'Show answer',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text('Show answer', style: sans),
                  if (hints) ...[
                    const SizedBox(width: 10),
                    Text('space', style: kbd),
                  ],
                ],
              ),
            ),
          ),
        if (revealed && !done) ...[
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: LayoutBuilder(
              builder: (context, c) {
                // Two up where the window is narrow (web's 900) OR the column
                // is: beside the sheet at a ~1024 window the column is under
                // 400, and four up overflowed each pill by 18–51px (F-148).
                final cols = narrow || c.maxWidth < 480 ? 2 : 4;
                final w = (c.maxWidth - 8 * (cols - 1)) / cols;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in grades)
                      SizedBox(
                        width: w,
                        child: pill(
                          height: 46,
                          expand: true,
                          onTap: g.onTap,
                          label: g.label,
                          held: g.onTap == null,
                          fill: g.busy ? t.accentSoft : t.surface,
                          edge: g.busy ? t.accentChipBorder : null,
                          child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(g.label, style: sans),
                                    // §6.1 Busy: after the label, in the key
                                    // hint's place.
                                    if (g.busy) ...[
                                      const SizedBox(width: 8),
                                      KitBusyMark(
                                        size: 16,
                                        color: t.accentText,
                                        solo: true,
                                      ),
                                    ] else if (hints) ...[
                                      const SizedBox(width: 8),
                                      Text(g.key, style: kbd),
                                    ],
                                  ],
                                ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          // The busy note is not a hint: it draws at every width.
          if (current && (saving || hints))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                saving ? 'Saving your grade…' : 'Keys 1–4 grade, space reveals.',
                style: AppTheme.sans(
                  fontSize: 12,
                  height: 24 / 12,
                  color: t.fgSubtle,
                ),
              ),
            ),
        ],
        if (failure != null)
          Padding(padding: const EdgeInsets.only(top: 10), child: failure),
        if (done)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 18),
            padding: const EdgeInsets.only(top: 14),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: t.rule)),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: t.surfaceSunken,
                    borderRadius: AppRadius.controlR(24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KitIcon(Icons.check, size: 13, color: t.fgMuted),
                      const SizedBox(width: 7),
                      Text(
                        grade ?? '',
                        style: AppTheme.sans(
                          fontSize: 12.5,
                          height: 24 / 12.5,
                          fontWeight: FontWeight.w600,
                          color: t.fg,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final n in notes)
                  Text(
                    n,
                    style: AppTheme.sans(
                      fontSize: 12,
                      height: 24 / 12,
                      color: t.accentText,
                    ),
                  ),
              ],
            ),
          ),
        if (excerpt != null)
          excerpt!
        else if (onDisclose != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: KitDTap(
              lift: KitLiftFace.ground,
              liftRadius: AppRadius.controlR(28),
              onTap: onDisclose,
              label: 'Show the excerpt',
              builder: (context, hover, focus) => Container(
                height: 30,
                padding: const EdgeInsets.fromLTRB(9, 0, 11, 0),
                decoration: BoxDecoration(
                  color: hover ? t.hover : null,
                  borderRadius: AppRadius.controlR(28),
                  border: Border.all(
                    color: focus ? t.accent : t.border,
                    width: focus ? 2 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KitIcon(
                      Icons.visibility_outlined,
                      size: 14,
                      color: hover ? t.fg : t.fgMuted,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'Show the excerpt',
                      style: TextStyle(
                        fontFamily: AppTheme.fontSans,
                        fontSize: 12.5,
                        color: hover ? t.fg : t.fgMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );

    final side = aside;
    final body = side == null
        ? main
        : LayoutBuilder(
            builder: (context, c) => narrow || c.maxWidth < besideMin
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      main,
                      Container(
                        margin: const EdgeInsets.only(top: 24),
                        padding: const EdgeInsets.only(top: 16),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: t.rule)),
                        ),
                        child: side,
                      ),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: main),
                      const SizedBox(width: _asideGap),
                      Container(
                        width: _asideWidth,
                        padding: const EdgeInsets.only(left: 24),
                        decoration: BoxDecoration(
                          border: Border(left: BorderSide(color: t.rule)),
                        ),
                        child: side,
                      ),
                    ],
                  ),
          );

    return AnimatedContainer(
      duration: KitD.dur(context, AppMotion.durBase),
      curve: AppMotion.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
      decoration: BoxDecoration(
        color: done ? t.bg : t.surface,
        borderRadius: AppRadius.lgR,
        border: Border.all(
          color: done
              ? t.rule
              : current
              ? t.borderStrong
              : t.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [head, body],
      ),
    );
  }
}

/// `h:mm AM` — a session's time under its date (web `toLocaleTimeString`
/// with `hour: 'numeric', minute: '2-digit'`, en-US).
String kitClockTime(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// Whether a session draws its key hints: at 1024 and wider only (5.45.0,
/// ruled 2026-11-01) — the *space* on Show answer, the 1–4 on the grades, the
/// keys note and the sheet's Keys. The keys themselves stay bound.
bool kitStudyKeyHints(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 1024;

// ── How Deep Study Works (5.45.0, `screens/study.md` §How Deep Study Works) ──
//
// Web `pages/study/StudyHow.jsx`; its rules `app-study.css` (`.st-prose`,
// `.st-move-ico`, `.st-refs`) and `app-d-pages.css` (`.dp-how`). The page's
// sections are [KitFormSection]s, its numbered rows a [KitRowList] of
// [KitFormRow]s and its foot a [KitFormFoot]; what only this page draws is here.

/// `.st-prose` — the page's opening paragraphs: serif 18/30 in `--fg`, at most
/// 62ch, 14 between them; a `*clause*` is `.st-prose em`, upright at 600.
class KitStudyProse extends StatelessWidget {
  final List<String> paragraphs;
  const KitStudyProse(this.paragraphs, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final base = AppTheme.serif(SerifRole.reading, t, fontSize: 18, height: 30 / 18, color: t.fg);
    final em = base.copyWith(fontWeight: FontWeight.w600);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          // `.st-prose`'s own 62ch, and its own type is the page's sans.
          constraints: BoxConstraints(
              maxWidth: 62 * KitText.ch(context, KitText.body(context))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (n, p) in paragraphs.indexed)
                Padding(
                  padding: EdgeInsets.only(top: n == 0 ? 0 : 14),
                  child: KitPretty(
                    child: Text.rich(TextSpan(style: base, children: [
                      for (final (i, part) in p.split('*').indexed)
                        if (part.isNotEmpty) TextSpan(text: part, style: i.isOdd ? em : null),
                    ])),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of the page's two techniques: its numeral, title, line and glyph.
class KitStudyMove {
  final String number;
  final String title;
  final String description;
  final IconData icon;
  const KitStudyMove(this.number, this.title, this.description, {required this.icon});
}

/// The two techniques as D's ruled list (`.dp-study .st-moves`): a 1px
/// `--border` rule on top, a `--rule` under each 16px row, no card; each row
/// led by `.st-move-ico`, a 34px `--accent-soft` tile (`--r-c-34`) with the
/// glyph 18 in `--seal`, 14 before the text; the text `.st-move`'s (numeral serif 14 in
/// `--fg-muted`, title serif 17/23, line sans 13/20 `--fg-muted`). 12 under its
/// section's head, whose own 6 is half of it, and 26 below.
class KitStudyMoves extends StatelessWidget {
  final List<KitStudyMove> moves;
  const KitStudyMoves(this.moves, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 26),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: t.border))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final m in moves)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.rule))),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.accentSoft,
                      borderRadius: AppRadius.controlR(34),
                    ),
                    child: KitGlyph(m.icon, size: 18, color: t.seal),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.number,
                            style: AppTheme.serif(
                              SerifRole.title,
                              t,
                              fontSize: 14,
                              height: 24 / 14,
                              color: t.fgMuted,
                            ).copyWith(letterSpacing: 0.06 * 14)),
                        const SizedBox(height: 2),
                        Text(m.title,
                            style: AppTheme.serif(
                              SerifRole.title,
                              t,
                              fontSize: 17,
                              height: 23 / 17,
                              color: t.fg,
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

/// One work of the further reading.
class KitStudyRef {
  final String authors;
  final String year;
  final String title;
  final String where;
  final String href;
  final String note;
  const KitStudyRef({
    required this.authors,
    required this.year,
    required this.title,
    required this.where,
    required this.href,
    required this.note,
  });
}

/// A work's title, which is its link: [style] in `--link`, underlined in
/// `--link-decor`. [onOpen] takes it out of the app.
class _StudyLink extends StatelessWidget {
  final String label;
  final String href;
  final TextStyle style;
  final void Function(String href) onOpen;
  const _StudyLink(this.label, this.href, this.style, this.onOpen);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      link: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onOpen(href),
          child: KitUnderline(
            color: t.linkDecor,
            child: Text(label, style: style.copyWith(color: t.link)),
          ),
        ),
      ),
    );
  }
}

/// The fine line under the works: the overviews, each a link in the line's own
/// color, broken across lines with the words around it.
class _StudyOverviews extends StatefulWidget {
  final List<(String, String)> overviews;
  final TextStyle style;
  final void Function(String href) onOpen;
  const _StudyOverviews(this.overviews, this.style, this.onOpen);

  @override
  State<_StudyOverviews> createState() => _StudyOverviewsState();
}

class _StudyOverviewsState extends State<_StudyOverviews> {
  late final List<TapGestureRecognizer> _taps = [
    for (final (i, _) in widget.overviews.indexed)
      TapGestureRecognizer()
        ..onTap = () => widget.onOpen(widget.overviews[i].$2),
  ];

  @override
  void dispose() {
    for (final tap in _taps) {
      tap.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final link = TextStyle(
      decoration: TextDecoration.underline,
      decorationColor: Tokens.of(context).linkDecor,
    );
    final last = widget.overviews.length - 1;
    return Text.rich(TextSpan(style: widget.style, children: [
      const TextSpan(text: 'Overviews of both ideas: '),
      for (final (i, o) in widget.overviews.indexed) ...[
        if (i > 0) TextSpan(text: i == last ? ' and ' : ', '),
        TextSpan(
          text: o.$1,
          style: link,
          recognizer: _taps[i],
          mouseCursor: SystemMouseCursors.click,
        ),
      ],
      const TextSpan(text: '.'),
    ]));
  }
}

/// `.st-refs` — the further reading: one card (1px `--border`, `--r-md`,
/// `--surface`), each work 16/18 inside with a `--rule` between: its title as a
/// link (serif 17, a line of 25), then authors · year · venue (sans 12/16
/// `--fg-subtle`, the venue in `--fg-muted`), then its note (sans 13/20
/// `--fg-muted`, 64ch). Under the card, the fine line naming the two
/// overviews, each a link. Every link leaves the app ([onOpen]): these are
/// someone else's pages.
class KitStudyRefs extends StatelessWidget {
  final List<KitStudyRef> refs;
  final List<(String, String)> overviews;
  final void Function(String href) onOpen;
  const KitStudyRefs({super.key, required this.refs, required this.overviews, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final titleStyle = AppTheme.serif(SerifRole.title, t, fontSize: 17, height: 25 / 17, color: t.fg);
    final meta = AppTheme.sans(fontSize: 12, height: 16 / 12, color: t.fgSubtle);
    final note = TextStyle(fontFamily: AppTheme.fontSans, fontSize: 13, height: 20 / 13, color: t.fgMuted);
    final fine = TextStyle(fontFamily: AppTheme.fontSans, fontSize: 12, height: 18 / 12, color: t.fgSubtle);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          // 12 under the section's head, whose own 6 is half of it.
          margin: const EdgeInsets.only(top: 6),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: AppRadius.mdR,
            border: Border.all(color: t.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, r) in refs.indexed)
                Container(
                  margin: EdgeInsets.only(top: i == 0 ? 0 : 2),
                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
                  decoration: i == 0 ? null : BoxDecoration(border: Border(top: BorderSide(color: t.rule))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _StudyLink(r.title, r.href, titleStyle, onOpen),
                      const SizedBox(height: 6),
                      Text.rich(TextSpan(style: meta, children: [
                        TextSpan(text: '${r.authors} · ${r.year} · '),
                        TextSpan(text: r.where, style: meta.copyWith(color: t.fgMuted)),
                      ])),
                      const SizedBox(height: 6),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: 64 * KitText.ch(context, note)),
                        child: Text(r.note, style: note),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: _StudyOverviews(overviews, fine, onOpen),
        ),
      ],
    );
  }
}
