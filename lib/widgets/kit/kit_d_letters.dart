/// Direction D parts for F-144's letters screens (component-kit §26–§42;
/// screens/letters.md §Composition *Letters*, *A letter*, *The readings day*).
/// Web `pages/LettersView.jsx`, `pages/letters/LetterRead.jsx`,
/// `PinnedSources.jsx`, `ScriptureDayView.jsx`; sheet `styles/app-letters.css`.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';

import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_lift.dart';
import 'kit_d_frame.dart' show KitContentsItem, KitSections;
import 'kit_d_covers.dart' show KitLetterCovers;
import 'kit_d_letter.dart';
import 'kit_d_parts.dart';
import 'kit_d_shelf.dart' show KitDNote;
import 'kit_failure.dart' show KitFailureInline, kitRevealNearest;
import 'kit_icon.dart' show KitIcon;
import 'kit_letter.dart' show KitLetterBadge, KitVersal;
import 'kit_text.dart' show KitText;
import 'kit_busy_mark.dart';
import 'kit_letter_compact.dart';

// ── Letters: the latest letter ──────────────────────────────────────────────

/// The latest letter's line on Letters (Home draws a letterhead instead), a
/// label: [lead] in `--fg` (`The letter · No. {n}`), the [day], and [right] at
/// the trailing edge in `--fg-subtle` (the figures). Wraps `6px 14px`.
class KitLetterKicker extends StatelessWidget {
  final String lead;
  final String? day;
  final String? right;

  const KitLetterKicker({super.key, required this.lead, this.day, this.right});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final lead = Text(this.lead, style: KitText.label(context, color: t.fg));
    final day = this.day == null
        ? null
        : Text(this.day!, style: KitText.label(context));
    final right = this.right == null
        ? null
        : Text(this.right!, style: KitText.label(context, color: t.fgSubtle));
    Widget line(List<Widget> kids) => Wrap(
      spacing: 14,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: kids,
    );
    final head = line([lead, ?day]);
    if (right == null) return head;
    // `margin-left: auto` on the figures: they keep the line's trailing edge
    // beside the lead when they fit, and drop to a line of their own when they
    // do not; in a card 520 or narrower they follow the day where it ends.
    final scaler = MediaQuery.textScalerOf(context);
    double width(Text x) {
      final tp = TextPainter(
        text: TextSpan(text: x.data, style: x.style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = tp.width;
      tp.dispose();
      return w;
    }

    final need =
        width(lead) + (day == null ? 0 : 14 + width(day)) + 14 + width(right);
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth <= 520
          ? line([lead, ?day, right])
          : need <= c.maxWidth
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: head),
                const SizedBox(width: 14),
                right,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                head,
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerRight, child: right),
              ],
            ),
    );
  }
}

/// What [KitLatestLetter] shows.
enum KitLatestState { loading, none, refused, built }

/// Letters' latest letter: the compact letter ([KitLetterCompact],
/// screens/letters.md §The compact letter), its ghost *Letter settings*.
/// Loading is the kicker over skeleton lines; none yet and a refused
/// archive read are the kicker over their head (the failure itself is §14.1
/// under *Sent*, INV-24).
class KitLatestLetter extends StatelessWidget {
  final KitLatestState state;
  final KitLetterParts? parts;

  /// `{n} passages · ~{m} min read` ([letterFigures]), or null without
  /// `chunk_ids` (ADR-109).
  final String? figures;
  final VoidCallback? onRead;

  /// Opens the letter with its player started (screens/letters.md §Listen,
  /// 5.100.0, ADR-293). Null where `offersListen` does not offer it, and then
  /// no control is drawn — never a held one.
  final VoidCallback? onListen;
  final VoidCallback onSettings;

  /// Opens the full letter at passage `i` (0-based).
  final ValueChanged<int>? onPassage;
  final DateTime? now;

  const KitLatestLetter({
    super.key,
    required this.state,
    required this.onSettings,
    this.parts,
    this.figures,
    this.onRead,
    this.onListen,
    this.onPassage,
    this.now,
  });

  @override
  Widget build(BuildContext context) => KitLetterCompact(
    key: const ValueKey('d-letters-latest'),
    state: state,
    parts: parts,
    figures: figures,
    onRead: onRead,
    onListen: onListen,
    onPassage: onPassage,
    settingsLabel: 'Letter settings',
    settingsIcon: Icons.tune,
    onSettings: onSettings,
    readKey: const ValueKey('d-letters-read'),
    listenKey: const ValueKey('d-letters-listen'),
    settingsKey: const ValueKey('d-letters-settings'),
    now: now,
  );
}

// ── Letters: the send line ──────────────────────────────────────────────────

/// `.dp-send-line` — what Send now answered, under the masthead (beside where
/// the action is pressed: the rail, a phone's tab bar): [note] — queued, or
/// the cooldown's calm caption — said at 14.5/1.5, or [failure] as §14.2. 18
/// under the rule, at most 72ch. **Brought into view when it arrives** (web
/// `scrollIntoView({block: 'nearest'})`): a refusal a screen above the reader's
/// place is one nobody sees (ADR-056).
class KitSendLine extends StatefulWidget {
  final String? note;
  final String? failure;

  const KitSendLine({super.key, this.note, this.failure})
    : assert(note != null || failure != null);

  @override
  State<KitSendLine> createState() => _KitSendLineState();
}

class _KitSendLineState extends State<KitSendLine> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  Future<void> _reveal() async {
    if (!mounted) return;
    await kitRevealNearest(context);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.failure;
    final said = KitText.said(context, fontSize: 14.5, height: 1.5);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 72 * KitText.ch(context, said)),
            child: f != null
                ? KitFailureInline(f)
                : Text(widget.note!, style: said),
          ),
        ),
      ),
    );
  }
}

// ── Letters: the archive by month ───────────────────────────────────────────

/// `.lx-reg-h` over a month of letters: `{Month YYYY}` serif `heading` 22/1.2
/// over a 1px `--border` rule, its [count] in the sans at 12 `--fg-subtle`, on
/// the month's baseline. [first]: no space above (straight under *Sent*'s
/// head); otherwise 34.
class KitLetterMonthHead extends StatelessWidget {
  final String label;
  final String count;
  final bool first;

  const KitLetterMonthHead(
    this.label, {
    super.key,
    required this.count,
    this.first = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final heading = AppTheme.serif(
      SerifRole.heading,
      t,
      fontSize: 22,
      height: 1.2,
      color: t.fg,
    );
    return Container(
      margin: EdgeInsets.only(top: first ? 0 : 34),
      padding: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Semantics(
        header: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(label, style: heading),
            ),
            const SizedBox(width: 12),
            // Inside the heading, so in its tracking and its line.
            Text(
              count,
              maxLines: 1,
              softWrap: false,
              style: KitText.small(context, color: t.fgSubtle).copyWith(
                height: heading.height,
                letterSpacing: heading.letterSpacing,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `.dp-lrow` — one letter in the archive, the daily one and the readings one
/// alike (§36's row hover): its [number] (serif `figure` 24 `--fg-muted`, right
/// in a 52 cell; blank for a letter without one), the [title] (serif `name`
/// 17.5/23, underlined under a pointer) over its [lede] (what it said, or what
/// became of it: 14/1.45, one line), the covers of what it drew from
/// ([KitLetterCovers]), the [figures] and the [date] (sans 12 `--fg-subtle`),
/// and the badge, 18 between them and a `--rule` under.
///
/// In a column 700 or narrower: the number (20, a 40 cell), the text (its title
/// on two lines at most) and the date, then the covers under the text with the
/// badge at the trailing edge. No figures there. [onTap] null: an informational
/// row (generating, empty, failed — ADR-011), no hover.
class KitLetterRow extends StatelessWidget {
  final int? number;
  final String title;
  final String? lede;

  /// The sources it drew from ([kitLetterDocIds]): their covers, three at most.
  final List<String> docIds;
  final String? figures;
  final String date;
  final String badge;
  final bool settled;
  final VoidCallback? onTap;

  const KitLetterRow({
    super.key,
    required this.number,
    required this.title,
    required this.date,
    required this.badge,
    required this.settled,
    this.lede,
    this.docIds = const [],
    this.figures,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => KitRowHover(
      onTap: onTap,
      label: title,
      builder: (context, hover) =>
          _row(context, c.maxWidth <= 700, hover && onTap != null),
    ),
  );

  Widget _row(BuildContext context, bool narrow, bool hover) {
    final t = Tokens.of(context);
    const gap = SizedBox(width: 18);
    final aside = KitText.count(context, height: 2);
    final number = SizedBox(
      width: narrow ? 40 : 52,
      child: this.number == null
          ? null
          : Text(
              '${this.number}',
              textAlign: TextAlign.right,
              maxLines: 1,
              softWrap: false,
              style: AppTheme.serif(
                SerifRole.figure,
                t,
                fontSize: narrow ? 20 : 24,
                height: 1,
                color: t.fgMuted,
              ),
            ),
    );
    final said = lede;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: narrow ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.serif(
            SerifRole.name,
            t,
            fontSize: 17.5,
            height: 23 / 17.5,
            color: t.fg,
          ).copyWith(
            decoration: hover ? TextDecoration.underline : null,
            decorationColor: t.linkDecor,
          ),
        ),
        if (said != null && said.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            said,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KitText.said(context, fontSize: 14, height: 1.45),
          ),
        ],
      ],
    );
    final date = Text(
      this.date,
      maxLines: 1,
      softWrap: false,
      textAlign: TextAlign.right,
      style: aside,
    );
    final badge = KitLetterBadge(this.badge, settled: settled);
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 14, 8, 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.rule)),
      ),
      child: narrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [number, gap, Expanded(child: body), gap, date]),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(left: 58),
                  child: Row(
                    children: [KitLetterCovers(docIds), const Spacer(), badge],
                  ),
                ),
              ],
            )
          : Row(
              children: [
                number,
                gap,
                Expanded(child: body),
                gap,
                KitLetterCovers(docIds),
                gap,
                if (figures case final f?)
                  Text(f, maxLines: 1, softWrap: false, style: aside),
                gap,
                SizedBox(width: 64, child: date),
                gap,
                badge,
              ],
            ),
    );
  }
}

/// A list of [KitLetterRow]s under a head that has no rule of its own
/// (`.dp-rsent .dp-lrows`): a 1px `--border` over the first.
class KitLetterRows extends StatelessWidget {
  final List<Widget> rows;
  const KitLetterRows({super.key, required this.rows});

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: Tokens.of(context).border)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    ),
  );
}

/// `.next-letter.rl-card` — the readings letter while it is on: a card
/// (`--surface`, a 1px `--border`, `--r-lg`, `--shadow-1`) of its [status] (a
/// label behind the part's dot), its [title] in the versal lockup with its
/// [date], the day it is for ([line]), its [readings] under a `--rule` (each a
/// label, its reference and how many passages answered, the lead one in full
/// ink) and the [meta], with its [actions] at the trailing edge. On a phone the
/// actions share a row under the words, half each.
class KitReadingsCard extends StatelessWidget {
  final String status;
  final String title;
  final String? date;
  final String line;
  final List<({String label, String ref, int count, bool lead})> readings;
  final String? meta;
  final List<Widget> actions;

  const KitReadingsCard({
    super.key,
    required this.status,
    required this.title,
    required this.date,
    required this.line,
    required this.readings,
    required this.meta,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final phone = KitD.phone(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4.4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.only(top: 5.6, right: 8),
                decoration: BoxDecoration(
                  color: t.accent,
                  shape: BoxShape.circle,
                ),
              ),
              Expanded(child: Text(status, style: KitText.label(context))),
            ],
          ),
        ),
        const SizedBox(height: 13),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: phone ? 0 : 5),
              child: KitVersal(title, fontSize: 25, line: 24),
            ),
            if (date case final d?)
              Text(
                d,
                maxLines: 1,
                softWrap: false,
                style: KitText.count(context, color: t.fgMuted, height: 2),
              ),
          ],
        ),
        const SizedBox(height: 9),
        Text(
          line,
          style: KitText.said(
            context,
            fontSize: 13,
            height: 1.5,
            color: t.fgMuted,
          ),
        ),
        SizedBox(height: readings.isEmpty ? 13 : 14),
        if (readings.isNotEmpty) ...[
          Container(
            constraints: const BoxConstraints(maxWidth: 460),
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: t.rule)),
            ),
            child: Column(
              children: [
                for (final (i, r) in readings.indexed) ...[
                  if (i > 0) const SizedBox(height: 7),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        r.label,
                        style: KitText.label(
                          context,
                          color: r.lead ? t.fg : t.fgSubtle,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          r.ref,
                          style: KitText.note(context).copyWith(
                            height: 24 / 12.5,
                            fontWeight: r.lead ? FontWeight.w600 : null,
                            color: r.lead ? t.fg : t.fgMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 14),
                        child: Text(
                          r.count == 0 ? '—' : '${r.count}',
                          textAlign: TextAlign.right,
                          style: KitText.count(
                            context,
                            height: 2,
                            color: r.lead ? t.fg : t.fgSubtle,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (meta case final m?)
          Text(m, style: KitText.ui(context, color: t.fgMuted, height: 24)),
      ],
    );
    return Container(
      padding: phone
          ? const EdgeInsets.all(20)
          : const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.lgR,
        border: Border.all(color: t.border),
        boxShadow: AppShadows.s1,
      ),
      child: phone
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                words,
                const SizedBox(height: 18),
                Row(
                  children: [
                    for (final (i, a) in actions.indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(child: a),
                    ],
                  ],
                ),
              ],
            )
          : Row(
              children: [
                Expanded(child: words),
                const SizedBox(width: 26),
                SizedBox(
                  width: 152,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, a) in actions.indexed) ...[
                        if (i > 0) const SizedBox(height: 8),
                        a,
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

// ── A letter ────────────────────────────────────────────────────────────────

/// The letter as it was sent, the column's width (screens/letters.md
/// §Composition *A letter*): a letterheaded body lifted as a sheet — a 1px
/// `--border`, `--r-xl` (`--r-lg` in a column 600 or narrower) and
/// `--shadow-2`; its own ground takes the radius. **On a phone** (a window
/// 680 or narrower) it takes the screen's full width, unframed — through the
/// page's 18px sides — as the pre-D reader gave it: its 640px table needs
/// every pixel at 320.
class KitLiftedLetter extends StatelessWidget {
  final Widget child;

  /// The page's side on a phone, given back to the letter.
  static const double phoneSide = 18;

  const KitLiftedLetter({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (KitD.phone(context)) {
      return LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth + 2 * phoneSide;
          return OverflowBox(
            key: const ValueKey('d-letter-sheet'),
            fit: OverflowBoxFit.deferToChild,
            minWidth: w,
            maxWidth: w,
            alignment: Alignment.topCenter,
            child: child,
          );
        },
      );
    }
    final t = Tokens.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        final r = c.maxWidth <= 600 ? AppRadius.lg : AppRadius.xl;
        return Container(
          key: const ValueKey('d-letter-sheet'),
          decoration: BoxDecoration(
            border: Border.all(color: t.border),
            borderRadius: BorderRadius.circular(r),
            boxShadow: AppShadows.s2,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(math.max(0, r - 1)),
            child: child,
          ),
        );
      },
    );
  }
}

/// A letter's running head on a phone (screens/letters.md §Composition *A
/// letter*): `№ {n} · {passage} · {i} of {n}` — the letter's number (just
/// `№` without one) muted, the passage the reader is in, and where it stands
/// (sans 500 13); before the letter's passages are read (or for a letter with
/// none) its [title] and `{count} passages`.
class KitLetterPeek extends StatelessWidget {
  final String? no;
  final String title;
  final int? count;
  final List<KitContentsItem> items;
  final KitSections sections;

  const KitLetterPeek({
    super.key,
    required this.no,
    required this.title,
    required this.items,
    required this.sections,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final serif = AppTheme.serif(
      SerifRole.title,
      t,
      fontSize: 16.5,
      height: 22 / 16.5,
      color: t.fg,
    );
    return ListenableBuilder(
      listenable: sections,
      builder: (context, _) {
        final i = math.max(
          0,
          items.indexWhere((s) => s.id == sections.current),
        );
        final has = items.isNotEmpty;
        final tail = has
            ? ('${i + 1}', ' of ${items.length}')
            : (count == null ? null : ('$count', ' passages'));
        return Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              no == null ? '№' : '№ $no',
              style: serif.copyWith(color: t.fgMuted),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                has ? items[i].label : title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: serif,
              ),
            ),
            if (tail != null) ...[
              const SizedBox(width: 6),
              Text.rich(
                TextSpan(
                  text: tail.$1,
                  style: KitText.ui(
                    context,
                    weight: FontWeight.w500,
                    color: t.fg,
                  ),
                  children: [
                    TextSpan(
                      text: tail.$2,
                      style: TextStyle(color: t.fgSubtle),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

// ── Letters' sheet: pinned for the next letter ──────────────────────────────

/// `.pinned` on Letters (§Pinned sources; under the letter on a computer, in the
/// sheet on a phone): its label, what the next letter carries ([sentence], said
/// at 14/21 — absent while the cap is unread), the [rows], and a refused unpin
/// as §14.2 under them.
class KitPinnedBlock extends StatelessWidget {
  final String? sentence;
  final List<Widget> rows;
  final String? error;

  const KitPinnedBlock({
    super.key,
    required this.rows,
    this.sentence,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Column(
      key: const ValueKey('d-pinned'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 26),
        Semantics(
          header: true,
          child: Text(
            'Pinned for the next letter',
            style: KitText.label(context),
          ),
        ),
        const SizedBox(height: 6),
        if (sentence != null) KitDNote(sentence!, top: 0),
        const SizedBox(height: 6),
        for (var i = 0; i < rows.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: i == 0
                ? null
                : BoxDecoration(
                    border: Border(top: BorderSide(color: t.rule)),
                  ),
            child: rows[i],
          ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: KitFailureInline(error!),
          ),
      ],
    );
  }
}

/// `.pinned-row` — the source's title (serif `name` 15.5/22, one line;
/// `--fg-muted` when it is carried to the letter after — dimmed, never struck
/// through — or [failed]), under it its [note] (sans 12/15 `--fg-subtle`;
/// `--critical-text` when [failed], the Library's *Couldn’t be read* ink), and
/// the labeled *Unpin*.
class KitPinnedRow extends StatelessWidget {
  final String title;
  final String? note;
  final bool overflow;

  /// The source could not be read (`error`/`skipped`): it will not be carried
  /// (screens/letters.md §Pinned sources 4).
  final bool failed;
  final VoidCallback? onOpen;
  final bool busy;
  final VoidCallback onUnpin;

  const KitPinnedRow({
    super.key,
    required this.title,
    required this.onUnpin,
    this.note,
    this.overflow = false,
    this.failed = false,
    this.onOpen,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final text = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTheme.serif(
        SerifRole.name,
        t,
        fontSize: 15.5,
        height: 22 / 15.5,
        color: overflow || failed ? t.fgMuted : t.fg,
      ),
    );
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              onOpen == null
                  ? text
                  : KitDTap(
                      lift: KitLiftFace.type,
                      onTap: onOpen,
                      label: title,
                      builder: (context, hover, focus) => text,
                    ),
              if (note != null)
                Text(
                  note!,
                  style: KitText.small(
                    context,
                    height: 15,
                    color: failed ? t.criticalText : t.fgSubtle,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        KitUnpinButton(title: title, busy: busy, onTap: onUnpin),
      ],
    );
  }
}

/// `.pinned-unpin` — the only undo a pin has, so a labelled control at a real
/// hit target: 32 tall, `0 12 0 10`, a 1px `--border` on `--surface`, the
/// height's radius, a 13px × and sans 12 `--fg-muted`. **Held** while its write
/// is in flight (§6.1): *Unpinning*, steady at `--held-opacity`, no pointer
/// events.
class KitUnpinButton extends StatelessWidget {
  final String title;
  final bool busy;
  final VoidCallback onTap;

  const KitUnpinButton({
    super.key,
    required this.title,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      enabled: !busy,
      child: IgnorePointer(
        ignoring: busy,
        child: Opacity(
          opacity: busy ? AppSpacing.heldOpacity : 1,
          child: KitDTap(
            lift: KitLiftFace.ground,
            liftRadius: AppRadius.controlR(32),
            onTap: onTap,
            label: 'Unpin $title',
            builder: (context, hover, focus) {
              final fg = hover ? t.fg : t.fgMuted;
              return Container(
                height: 32,
                padding: const EdgeInsets.fromLTRB(10, 0, 12, 0),
                decoration: BoxDecoration(
                  color: hover ? t.hover : t.surface,
                  border: Border.all(
                    color: focus
                        ? t.accent
                        : (hover ? t.borderStrong : t.border),
                    width: focus ? 2 : 1,
                  ),
                  borderRadius: AppRadius.controlR(32),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KitIcon(Icons.close, size: 13, color: fg),
                    const SizedBox(width: 6),
                    Text(
                      busy ? 'Unpinning' : 'Unpin',
                      style: KitText.small(context, color: fg),
                    ),
                    if (busy) KitBusyMark(size: 11, color: fg),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ── The readings day ────────────────────────────────────────────────────────

/// `.rl-fnote.dp-scday-cycle` — the day's cycle line under the readings day's
/// standfirst: sans 11.5/17 `--fg-subtle`, 10 under it.
class KitDayCycle extends StatelessWidget {
  final String text;
  const KitDayCycle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 11.5,
        height: 17 / 11.5,
        color: Tokens.of(context).fgSubtle,
      ),
    ),
  );
}

/// §14.2 where a D note would stand — [top] under what it speaks of (10, as
/// `.dp-note`): Letters' schedule unread, the readings letter's settings unread
/// (`.letters-err`, 24).
class KitDFailureNote extends StatelessWidget {
  final String text;
  final double top;
  const KitDFailureNote(this.text, {super.key, this.top = 10});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top),
    child: KitFailureInline(text),
  );
}

/// The readings letter's Off card (`.rl-optin`; letters.md §The readings
/// letter, F-189): a SUNKEN panel — `--surface-sunken`, 1px `--border`,
/// `--r-lg` — cut into the page rather than laid on it, holding the letter's
/// [body] (`.rl-optin-body`) and, 300 wide beside it, its [side]
/// (`.rl-optin-side`, a [KitLectList]). Web's phone stacks at 680 (gap 22,
/// padding 20); this client's one breakpoint is 768.
class KitOptInPanel extends StatelessWidget {
  final Widget body;
  final Widget side;

  const KitOptInPanel({super.key, required this.body, required this.side});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 768;
    return Container(
      padding: wide
          ? const EdgeInsets.symmetric(horizontal: 28, vertical: 26)
          : const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: AppRadius.lgR,
        border: Border.all(color: t.border),
      ),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: body),
                const SizedBox(width: 32),
                SizedBox(width: 300, child: side),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [body, const SizedBox(height: 22), side],
            ),
    );
  }
}

/// What a lectionary letter carries, named and never cited (`.rl-optin-side`:
/// `.rl-optin-cap`, `.lect`, `.rl-cal-note`; F-189): the [caption], a label,
/// then the [labels] in a bordered list on `--surface` (`.lect`, `--r-md`,
/// 13/14 in, rows 7 apart), each a `.lect-lbl` in `--fg-subtle` — the [lead]
/// one in `--fg` — then the [note] under it, gap 9.
/// Labels only: a client asserting today's citations would be authoring
/// lectionary knowledge (letters.md).
class KitLectList extends StatelessWidget {
  final String caption;
  final List<String> labels;
  final int? lead;
  final String? note;

  const KitLectList({
    super.key,
    required this.caption,
    required this.labels,
    this.lead,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(caption, style: KitText.label(context, color: t.fgSubtle)),
        const SizedBox(height: 9),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: AppRadius.mdR,
            border: Border.all(color: t.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < labels.length; i++) ...[
                if (i > 0) const SizedBox(height: 7),
                Text(
                  labels[i],
                  style: KitText.label(
                    context,
                    color: i == lead ? t.fg : t.fgSubtle,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: 9),
          Text(
            note!,
            style: KitText.fine(context, color: t.fgSubtle)
                .copyWith(fontSize: 11.5, height: 17 / 11.5),
          ),
        ],
      ],
    );
  }
}
