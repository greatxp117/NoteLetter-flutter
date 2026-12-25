// Home's own D parts (screens/library.md §Composition; web
// `pages/LibraryHome.jsx` + `styles/app-home.css`): the letter as it is sent,
// the desk ledger, Earlier letters, Recently added, and Your first sources. A
// page file never styles its own type or spacing (ADR-041), so a part only
// Home draws still lives in the kit. Metrics are the spec's Reference metrics
// (web's numbers) and this client's starting values.

import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../models/document.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_lift.dart';
import 'kit_controls.dart' show KitButton;
import 'kit_d_covers.dart' show KitCoverStrip;
import 'kit_d_format.dart';
import 'kit_d_letter.dart';
import 'kit_d_library.dart' show KitDropCard;
import 'kit_d_parts.dart';
import 'kit_d_shelves.dart';
import 'kit_failure.dart' show KitFailureInline;
import 'kit_shell.dart' show KitCardsGlyph, KitGlyph, KitQuill, KitUploadGlyph;
import 'kit_text.dart' show KitText;
import 'kit_busy_mark.dart';
import 'kit_d_letters.dart' show KitLatestState;
import 'kit_letter_compact.dart';
import 'kit_progress.dart';
import '../../shared/shelf_pick.dart' show libraryReadLine;
import 'kit_icon.dart';

// ── Small D type every listing uses ─────────────────────────────────────────

/// `.hx-link` — D's quiet text action: sans 13/1.3 in `--fg-muted`, underlined
/// in `--link-decor`; hover `--fg` and a 2px underline; a 2px accent focus
/// ring. An optional leading glyph, 6 before the label.
class KitHxLink extends StatelessWidget {
  final String label;
  final IconData? icon;
  final double iconSize;

  /// Null holds the link (`--held-opacity`, no press): a write it starts is
  /// in flight.
  final VoidCallback? onTap;

  /// §6.1 Busy (ADR-237): this link's own request is in flight.
  final bool busy;

  const KitHxLink(
    this.label, {
    super.key,
    this.icon,
    this.iconSize = 13,
    this.onTap,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Opacity(
      opacity: onTap == null ? AppSpacing.heldOpacity : 1,
      child: KitDTap(
        lift: KitLiftFace.type,
        label: label,
        enabled: onTap != null,
        onTap: onTap,
        builder: (context, hover, focus) {
          final fg = hover ? t.fg : t.fgMuted;
          final text = Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTheme.fontSans,
              fontSize: 13,
              height: 1.3,
              color: fg,
              decoration: TextDecoration.underline,
              decorationColor: t.linkDecor,
              decorationThickness: hover ? 2 : 1,
            ),
          );
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              border: focus ? Border.all(color: t.accent, width: 2) : null,
            ),
            // `white-space: nowrap`, ellipsis only where the row is bounded:
            // a Flexible in an unbounded row (a section head's actions)
            // throws.
            child: LayoutBuilder(
              builder: (context, c) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                  KitGlyph(icon!, size: iconSize, color: fg),
                  const SizedBox(width: 6),
                ],
                  if (c.maxWidth.isFinite) Flexible(child: text) else text,
                  if (busy) KitBusyMark(size: iconSize, color: fg),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// `.lx-cloud .proc-retry` / `.proc-remove` (web `app-library.css`, the D
/// Library 094eb18) — inside a connected service's scope ([KitCloudScope]) a
/// picker's confirm and Cancel are words, not buttons: sans 13 on the 32 tall
/// hit row, underlined; [strong] (the confirm) in `--fg` 500 over
/// `--link-decor`, else `--fg-muted` over `--border-strong`, `--fg` on hover.
/// Held at the token, with its busy mark while its own request runs.
class KitProcLink extends StatelessWidget {
  final String label;
  final bool strong;
  final VoidCallback? onTap;
  final bool busy;

  const KitProcLink(this.label,
      {super.key, this.strong = false, this.onTap, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final held = onTap == null || busy;
    return Opacity(
      opacity: held && !busy ? AppSpacing.heldOpacity : 1,
      child: KitDTap(
        lift: KitLiftFace.type,
        label: label,
        enabled: !held,
        onTap: held ? null : onTap,
        builder: (context, hover, focus) {
          final fg = strong || hover ? t.fg : t.fgMuted;
          // Its own width, never the line's: a Container with an alignment
          // fills what it is given, and in a Wrap each link took a whole
          // line (F-207's folder-contents pair stacked Import and Cancel).
          return Container(
            height: 32,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              border: focus ? Border.all(color: t.accent, width: 2) : null,
            ),
            child: Align(
              widthFactor: 1,
              child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 13,
                    fontWeight: strong ? FontWeight.w500 : FontWeight.w400,
                    color: fg,
                    decoration: TextDecoration.underline,
                    decorationColor: strong ? t.linkDecor : t.borderStrong,
                  ),
                ),
                if (busy) KitBusyMark(size: 13, color: fg),
              ],
            ),
            ),
          );
        },
      ),
    );
  }
}

/// `.hx-none` — a listing's own quiet sentence: serif italic 16 `--fg-lede`,
/// [top] and [bottom] around it (the Library's `.lx-none`: 24 each), and an
/// optional [link] after it (*No volumes match.* · *Show every volume*).
class KitDNone extends StatelessWidget {
  final String text;
  final Widget? link;
  final double top;
  final double bottom;

  const KitDNone(
    this.text, {
    super.key,
    this.link,
    this.top = 0,
    this.bottom = 0,
  });

  static TextStyle style(BuildContext context) => AppTheme.serif(
    SerifRole.aside,
    Tokens.of(context),
    fontSize: 16,
    height: 1.4,
    fontStyle: FontStyle.italic,
    color: Tokens.of(context).fgLede,
  );

  @override
  Widget build(BuildContext context) {
    final line = link == null
        ? Text(text, style: style(context))
        : Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [Text(text, style: style(context)), link!],
          );
    if (top == 0 && bottom == 0) return line;
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: bottom),
      child: line,
    );
  }
}

/// `.hx-check` — the setup checklist's slot at the head of Home's column: 36
/// under it. The host draws this only while the strip is drawn, so a hidden,
/// dismissed or complete checklist takes no room.
class KitHomeCheckSlot extends StatelessWidget {
  final Widget child;
  const KitHomeCheckSlot({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(bottom: 36), child: child);
}

/// The card under the letter that offers one thing to do (web `.hm-due`): 28
/// under what is above it, `16 20` on `--surface` with a 1px `--border` at
/// `--r-md`; the mark (a glyph 17 in `--seal` on a 38 `--accent-soft` disc),
/// the eyebrow, the title (serif `title` 18/24), a line (sans 13/19 `--fg-muted`)
/// and its [actions]. At 720 and under (web's breakpoint) the actions share the
/// full width under the text.
class KitOfferBand extends StatelessWidget {
  final Widget glyph;
  final String eyebrow;
  final String title;
  final InlineSpan line;

  /// What a screen reader names the card.
  final String semantics;

  /// Built for the width: `center` is the phone form, a full-width button.
  final List<Widget> Function(bool center) actions;
  const KitOfferBand({
    super.key,
    required this.glyph,
    required this.eyebrow,
    required this.title,
    required this.line,
    required this.semantics,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final narrow = MediaQuery.sizeOf(context).width <= 720;
    final mark = ExcludeSemantics(
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: t.accentSoft, shape: BoxShape.circle),
        child: glyph,
      ),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(eyebrow.toUpperCase(), style: KitText.eyebrow(context)),
        const SizedBox(height: 3),
        Text(
          title,
          style: AppTheme.serif(
            SerifRole.title,
            t,
            fontSize: 18,
            height: 24 / 18,
            color: t.fg,
          ),
        ),
        const SizedBox(height: 3),
        Text.rich(
          line,
          style: TextStyle(
            fontFamily: AppTheme.fontSans,
            fontSize: 13,
            height: 19 / 13,
            color: t.fgMuted,
          ),
        ),
      ],
    );
    final acts = actions(narrow);
    return Semantics(
      container: true,
      label: semantics,
      child: Container(
        margin: const EdgeInsets.only(top: 28),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: t.surface,
          border: Border.all(color: t.border),
          borderRadius: AppRadius.mdR,
        ),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      mark,
                      const SizedBox(width: 16),
                      Expanded(child: text),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (acts.length == 1)
                    acts.single
                  else
                    Row(
                      children: [
                        for (final (i, a) in acts.indexed) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(child: a),
                        ],
                      ],
                    ),
                ],
              )
            : Row(
                children: [
                  mark,
                  const SizedBox(width: 16),
                  Expanded(child: text),
                  const SizedBox(width: 16),
                  for (final (i, a) in acts.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    a,
                  ],
                ],
              ),
      ),
    );
  }
}

/// Home's study band (5.49.0, `screens/library.md` §Composition item 4; web
/// `StudyBand`): the newest session, offered to be played — the cards glyph,
/// the eyebrow *Deep study · sent {when}*, the program's title, the counts
/// (the lead figure 600 `--fg` tabular) and the brick button with the play
/// glyph — *Start the session*, or *Resume session* once started — which opens
/// THAT session. The page draws it only on the ledger's rule ([kitStudyDue]);
/// loading and a refused read draw nothing.
class KitStudyBand extends StatelessWidget {
  final KitStudyDue due;
  final VoidCallback onOpen;
  final DateTime? now;
  const KitStudyBand({
    super.key,
    required this.due,
    required this.onOpen,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final sent = kitSentPhrase(due.at, now);
    final (lead, rest) = kitStudyBandLine(due);
    return KitOfferBand(
      key: const ValueKey('hm-due'),
      glyph: KitCardsGlyph(size: 17, color: t.seal),
      eyebrow: sent == null ? 'Deep study' : 'Deep study · $sent',
      title: due.programTitle,
      line: TextSpan(
        children: [
          TextSpan(
            text: lead,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: t.fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          TextSpan(text: rest),
        ],
      ),
      semantics: 'Deep study',
      actions: (center) => [
        KitButton(
          due.started ? 'Resume session' : 'Start the session',
          icon: Icons.play_arrow_outlined,
          center: center,
          onPressed: onOpen,
        ),
      ],
    );
  }
}

/// The purpose reminder (screens/letters.md §Your librarian, *The reminder*;
/// web `PurposeReminder`): the letter is on and nobody has said what it should
/// choose by. The host draws it only when it is due; *Write it* opens the field
/// that is missing, never a second editor of it.
class KitPurposeBand extends StatelessWidget {
  final VoidCallback onWrite;
  final VoidCallback onRest;
  const KitPurposeBand({super.key, required this.onWrite, required this.onRest});

  @override
  Widget build(BuildContext context) => KitOfferBand(
    glyph: KitQuill(size: 17, color: Tokens.of(context).seal),
    eyebrow: 'Your librarian',
    title: 'What are you reading toward?',
    line: const TextSpan(
      text:
          'Your letter has no purpose to choose by, so it mostly picks what '
          'you added last. A sentence is enough.',
    ),
    semantics: 'Your letter’s purpose',
    actions: (center) => [
      KitButton.ghost(
        'Not now',
        key: const ValueKey('purpose-rest'),
        center: center,
        onPressed: onRest,
      ),
      KitButton.secondary(
        'Write it',
        key: const ValueKey('purpose-write'),
        center: center,
        onPressed: onWrite,
      ),
    ],
  );
}

/// `ed-lower` — Recently added beside Earlier letters, 72 below the letter:
/// `minmax(0,1fr) minmax(320px,400px)` with a 44 gap, one column (48 apart)
/// in a column 1180 or narrower.
class KitHomeLower extends StatelessWidget {
  final Widget recent;
  final Widget? earlier;

  const KitHomeLower({super.key, required this.recent, this.earlier});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 72),
    child: LayoutBuilder(
      builder: (context, c) {
        if (earlier == null) return recent;
        if (c.maxWidth <= 1180) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [recent, const SizedBox(height: 48), earlier!],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: recent),
            const SizedBox(width: 44),
            SizedBox(width: 400, child: earlier),
          ],
        );
      },
    ),
  );
}

// ── The letter, as it is sent ───────────────────────────────────────────────

/// The next letter's phrase (`Today, 8:00 AM`, `Monday, 8:00 AM`) inside a
/// sentence: only a leading *Today* / *Tomorrow* is lower-cased there; a
/// weekday's name and the clock's AM/PM keep their case (web `lower`,
/// f1e6ed3). D's first port lower-cased the WHOLE phrase in two decks, so
/// they read "…arrives monday, 8:00 am".
@visibleForTesting
String kitNextInSentence(String s) => s.replaceFirstMapped(
  RegExp(r'^(Today|Tomorrow)\b'),
  (m) => m[1]!.toLowerCase(),
);

/// Home's letter as it is sent (web `EditionLetter`): a paper card under its
/// **letterhead** — the seal disc and feather, the wordmark *NoteLetter* with
/// its initials raised, a mono caps meta line (`Vol. I · No. 253 · This
/// morning · Three passages · 4 min read`, each part only when the record
/// says it) over a 2px `--fg` rule — then, by state: refused (§14.2 and *Go
/// to Letters*), in flight (a skeleton headline, busy), none built (what
/// starts the first letter, and *Letter settings*), or built (the headline,
/// the lede, the first three passages read from the letterheaded body as
/// TEXT, *Read the letter* and the ghost *Next letter …* / *Letter settings*).
class KitEditionLetter extends StatelessWidget {
  final KitLetterRead read;
  final KitLetterParts? parts;
  final KitLetterSchedule? sched;
  final KitLibState libState;

  /// *Go to Letters* (a refused read) — opens Letters.
  final VoidCallback onLetters;

  /// *Read the letter* — the full letter over Home; null falls back to
  /// [onLetters].
  final VoidCallback? onRead;

  /// The letter read aloud; null where it is not offered.
  final VoidCallback? onListen;

  /// Opens the full letter at passage `i`.
  final ValueChanged<int>? onPassage;

  /// The ghost *Letter settings* / *Next letter …* — the §28 panel, or Letter
  /// settings where the page has none.
  final VoidCallback onSettings;
  final DateTime? now;

  const KitEditionLetter({
    super.key,
    required this.read,
    required this.parts,
    required this.sched,
    required this.libState,
    required this.onLetters,
    required this.onSettings,
    this.onRead,
    this.onListen,
    this.onPassage,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final p = parts;
    if (read.error != null) {
      return KitLetterCompact(
        cardKey: const ValueKey('ed-letter'),
        state: KitLatestState.refused,
        noneTitle: 'The letter could not be read',
        failure: KitFailureInline(read.error!),
        settingsLabel: 'Go to Letters',
        settingsIcon: Icons.mail_outline,
        onSettings: onLetters,
        now: now,
      );
    }
    if (!read.answered) {
      return KitLetterCompact(
        cardKey: const ValueKey('ed-letter'),
        state: KitLatestState.loading,
        now: now,
      );
    }
    if (p == null) {
      // An empty library has nothing to write from yet: the letter says what
      // starts it. With delivery OFF it promises no letter; with the library
      // unread or refused it says only that no letter has been built.
      final first = libState == KitLibState.empty;
      final off = sched != null && sched!.on == false;
      final known =
          libState == KitLibState.empty ||
          libState == KitLibState.reading ||
          libState == KitLibState.ready;
      final next = sched?.next;
      String? deck;
      if (off) {
        deck =
            'Scheduled delivery is off. Turn it on in Letter settings and '
            'the first letter follows its schedule.';
      } else if (first) {
        deck =
            'Add a source, and the first letter arrives '
            '${next != null ? kitNextInSentence(next) : 'the next morning'}, drawn '
            'from whatever is indexed by then.';
      } else if (libState == KitLibState.reading) {
        deck =
            'Your library is being read. ${next != null ? 'The first '
                      'letter arrives ${kitNextInSentence(next)}, drawn from what’s '
                      'indexed by then.' : 'Tomorrow’s letter will draw from '
                      'what’s indexed so far.'}';
      } else if (libState == KitLibState.ready && next != null) {
        deck =
            'The first letter arrives ${kitNextInSentence(next)}, drawn from '
            'what’s indexed by then.';
      }
      return KitLetterCompact(
        cardKey: const ValueKey('ed-letter'),
        state: KitLatestState.none,
        noneTitle: !known
            ? 'No letter has been built yet'
            : first
            ? 'Your first letter is waiting on your library'
            : 'Your first letter is being written',
        noneDeck: deck ?? '',
        settingsLabel: 'Letter settings',
        settingsIcon: Icons.schedule,
        onSettings: onSettings,
        now: now,
      );
    }
    // From `chunk_ids`: unmeasured, and so NO figure — never 0 — when the
    // record carries none (ADR-109; the Letters card's own arithmetic).
    final n = p.count;
    final ghost = sched?.next;
    return KitLetterCompact(
      cardKey: const ValueKey('ed-letter'),
      state: KitLatestState.built,
      parts: p,
      figures: n == null
          ? null
          : '${kitCap(kitSay(n))} ${n == 1 ? 'passage' : 'passages'} · '
                '${p.minutes ?? n} min read',
      onRead: onRead ?? onLetters,
      onListen: onListen,
      onPassage: onPassage,
      settingsLabel: ghost != null
          ? 'Next letter ${kitNextInSentence(ghost)}'
          : 'Letter settings',
      settingsIcon: Icons.schedule,
      onSettings: onSettings,
      now: now,
    );
  }
}

// ── The desk ledger (the sheet's figures) ───────────────────────────────────

/// The review inbox's parts in words (web `reviewParts`): *{n} source
/// couldn’t be read*, *{n} import held*, *{n} filing suggestion*, *{n} change
/// to approve* — each only when it has any.
List<String> kitReviewParts({
  required int sources,
  required int holds,
  required int suggestions,
  required int proposals,
}) {
  final out = <String>[];
  void add(int n, String one, String many) {
    if (n != 0) out.add('$n ${n == 1 ? one : many}');
  }

  add(sources, 'source couldn’t be read', 'sources couldn’t be read');
  add(holds, 'import held', 'imports held');
  add(suggestions, 'filing suggestion', 'filing suggestions');
  add(proposals, 'change to approve', 'changes to approve');
  return out;
}

/// One thing waiting on the reader: a numeral ([n] null is unmeasured — the
/// dash), a serif line, an optional sans sub-line, the volumes being read
/// ([reading]), and where it opens.
class KitLedgerRow {
  final String id;
  final String? n;
  final String line;
  final String? sub;
  final List<Document> reading;
  final VoidCallback onTap;

  const KitLedgerRow({
    required this.id,
    required this.n,
    required this.line,
    required this.onTap,
    this.sub,
    this.reading = const [],
  });
}

/// The desk ledger under *On your desk* (web `Ledger`): one row per thing
/// waiting — each a button (a large italic numeral in `--accent-text`, a serif
/// line, an optional sans sub-line, a chevron nudging 2px on hover) — or, when
/// [quiet], *Nothing is waiting on you. The library is quiet.* The host says
/// quiet only when every read behind the ledger ANSWERED with nothing.
///
/// One part for every ledger (web QA 139e34e, kit `Ledger`): Study's *Today*
/// (F-145, `screens/study.md` §Composition) is this widget with its own
/// [label] and [quietText], and [loading] draws skeleton lines in place of the
/// rows while the read behind them is out.
class KitDeskLedger extends StatelessWidget {
  final List<KitLedgerRow> rows;
  final bool quiet;
  final String label;
  final String quietText;
  final bool loading;

  const KitDeskLedger({
    super.key,
    required this.rows,
    this.quiet = false,
    this.label = 'On your desk',
    this.quietText = 'Nothing is waiting on you. The library is quiet.',
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.fg)),
            ),
            child: Semantics(
              header: true,
              child: Text(
                label.toUpperCase(),
                style: AppTheme.mono(
                  fontSize: 11,
                  height: 14 / 11,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.16 * 11,
                  color: t.fg,
                ),
              ),
            ),
          ),
          if (loading)
            const KitSkeletonLines(
              lines: [KitSkelLine(0.7), KitSkelLine(0.4)],
            )
          else ...[
            if (quiet)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: KitLedgerNone(quietText),
              ),
            for (final r in rows) _LedgerRowView(r),
          ],
        ],
      ),
    );
  }
}

/// The ledger's quiet sentence (web `.ledger-none`): italic serif 15 in
/// `--fg-lede`. A sheet that counts what waits says its nothing in this voice
/// too (For your review's *Nothing is waiting on you.*).
class KitLedgerNone extends StatelessWidget {
  final String text;
  const KitLedgerNone(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppTheme.serif(
      SerifRole.aside,
      Tokens.of(context),
      fontSize: 15,
      fontStyle: FontStyle.italic,
      color: Tokens.of(context).fgLede,
    ),
  );
}

class _LedgerRowView extends StatelessWidget {
  final KitLedgerRow row;
  const _LedgerRowView(this.row);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final r = row;
    return KitRowHover(
      key: ValueKey('ledger-${r.id}'),
      onTap: r.onTap,
      reach: 12,
      label: [r.n ?? '—', r.line, ?r.sub].join(' '),
      child: Container(
        padding: const EdgeInsets.fromLTRB(0, 16, 6, 16),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: t.rule)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 58,
              child: Text(
                r.n ?? '—',
                textAlign: TextAlign.right,
                maxLines: 1,
                style: AppTheme.serif(
                  SerifRole.figure,
                  t,
                  fontSize: 46,
                  height: 0.9,
                  fontStyle: FontStyle.italic,
                  letterSpacing: -0.02 * 46,
                  color: t.accentText,
                ).copyWith(fontFeatures: const [FontFeature.liningFigures()]),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    r.line,
                    style: AppTheme.serif(
                      SerifRole.name,
                      t,
                      fontSize: 18,
                      height: 24 / 18,
                      color: t.fg,
                    ),
                  ),
                  if (r.sub != null && r.sub!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        r.sub!,
                        style: TextStyle(
                          fontFamily: AppTheme.fontSans,
                          fontSize: 12.5,
                          height: 18 / 12.5,
                          color: t.fgMuted,
                        ),
                      ),
                    ),
                  if (r.reading.isNotEmpty) _IncomingBars(r.reading),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: KitIcon(Icons.chevron_right, size: 15, color: t.fgSubtle),
            ),
          ],
        ),
      ),
    );
  }
}

/// `.hx-bars` — up to three volumes being read: the title, its stage (kit
/// §32's vocabulary), §50's progress (the quill crosses only while
/// processing; queued, the rule alone), then *and {n in words} more in the
/// queue*.
class _IncomingBars extends StatelessWidget {
  final List<Document> docs;
  const _IncomingBars(this.docs);

  static const int _max = 3;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < math.min(_max, docs.length); i++) ...[
            if (i > 0) const SizedBox(height: 9),
            Builder(
              builder: (context) {
                final d = docs[i];
                final st = kitStageOf(d) ?? (label: 'Being read', live: false);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(
                          child: Text(
                            d.title.isEmpty ? 'Untitled' : d.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTheme.fontSans,
                              fontSize: 12.5,
                              color: t.fgMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          st.label,
                          style: AppTheme.mono(
                            fontSize: 10.5,
                            letterSpacing: 0.02 * 10.5,
                            color: t.fgSubtle,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    KitProgress(waiting: !st.live),
                  ],
                );
              },
            ),
          ],
          if (docs.length > _max)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Text(
                'and ${kitSay(docs.length - _max)} more in the queue',
                style: AppTheme.serif(
                  SerifRole.aside,
                  t,
                  fontSize: 13,
                  fontStyle: FontStyle.italic,
                  color: t.fgSubtle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Earlier letters ─────────────────────────────────────────────────────────

/// One earlier letter: its No. (null draws the dash), its title, its date.
class KitEarlierLetter {
  final String id;
  final String? no;
  final String title;
  final String date;
  const KitEarlierLetter({
    required this.id,
    required this.no,
    required this.title,
    required this.date,
  });
}

/// *Earlier letters* (web `EarlierLetters`): a small SectionHead with *All
/// letters →*, then one row per letter — its No. in italic serif
/// `--accent-text`, its title, its date in mono — each opening Letters.
/// Nothing at all with no rows: the section claims nothing.
class KitEarlierLetters extends StatelessWidget {
  final List<KitEarlierLetter> rows;
  final VoidCallback onOpen;
  final VoidCallback onAll;

  const KitEarlierLetters({
    super.key,
    required this.rows,
    required this.onOpen,
    required this.onAll,
  });

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final t = Tokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitSectionHead(
          'Earlier letters',
          small: true,
          actions: [KitHxLink('All letters →', onTap: onAll)],
        ),
        for (final l in rows)
          KitRowHover(
            key: ValueKey('ed-past-${l.id}'),
            onTap: onOpen,
            label: '${l.no == null ? '' : 'No. ${l.no} '}${l.title} ${l.date}',
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: t.rule)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  SizedBox(
                    width: 46,
                    child: Text(
                      l.no ?? '—',
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      style: AppTheme.serif(
                        SerifRole.figure,
                        t,
                        fontSize: 24,
                        height: 1,
                        fontStyle: FontStyle.italic,
                        color: t.accentText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      l.title,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.serif(SerifRole.name, t, fontSize: 17, color: t.fg),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    l.date,
                    style: AppTheme.mono(
                      fontSize: 11,
                      letterSpacing: 0.03 * 11,
                      color: t.fgSubtle,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ── Recently added ──────────────────────────────────────────────────────────

/// *Recently added* (web `Register`): a small SectionHead — meta `{N} volumes`,
/// or `{N in words} being read` while nothing has finished, none while the
/// read is out or refused — with *The whole library →* and the List / Grid
/// toggle; then the six newest complete volumes as register rows, or in
/// [grid] §33's cover strip of the twelve newest. Before anything finished,
/// the newest six arrivals as reading rows, or *Nothing has finished reading
/// yet.* Loading: skeleton lines. Refused: §14.2.
class KitRecentlyAdded extends StatelessWidget {
  final KitShelfModel model;

  /// Documents `queued` or `processing`, newest first.
  final List<Document> incoming;
  final bool loaded;
  /// The two reads this stands on, apart (kit §14.3, F-206): the line names
  /// the one that was refused — the documents read's whenever it was.
  final String? docsError;
  final String? tagsError;
  final bool grid;
  final Widget? toggle;
  final VoidCallback onWholeLibrary;

  const KitRecentlyAdded({
    super.key,
    required this.model,
    required this.incoming,
    required this.loaded,
    required this.docsError,
    this.tagsError,
    required this.grid,
    required this.onWholeLibrary,
    this.toggle,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final items = model.complete.take(6).toList();
    final reading = items.isNotEmpty
        ? const <Document>[]
        : incoming.take(6).toList();
    final failed =
        libraryReadLine(docsError, tagsError, 'Your library could not be read');
    final String? meta = !loaded || failed != null
        ? null
        : (items.isNotEmpty || reading.isEmpty)
        ? kitCounted(model.total, 'volume')
        : '${kitCap(kitSay(reading.length))} being read';
    ({String title, Color? color})? homeOf(Document d) {
      final n = model.homeOf[d.id];
      if (n == null) return null;
      return (
        title: n.title,
        color: AppColors.shelfColor(n.color, dark: t.isDark) ?? t.fgSubtle,
      );
    }

    Widget body;
    if (failed != null) {
      body = KitFailureInline(failed);
    } else if (!loaded) {
      body = const KitSkeletonLines(
        lines: [KitSkelLine(0.7), KitSkelLine(0.6), KitSkelLine(0.7)],
      );
    } else if (items.isEmpty) {
      body = reading.isNotEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final v in reading) KitRegisterRow(doc: v)],
            )
          : const KitDNone('Nothing has finished reading yet.');
    } else if (grid) {
      body = KitCoverStrip(
        items: model.complete.take(12).toList(),
        homeOf: homeOf,
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final v in items)
            Builder(
              builder: (context) {
                return KitRegisterRow(
                  doc: v,
                  shelves: model.shelvesOf[v.id],
                );
              },
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitSectionHead(
          'Recently added',
          small: true,
          meta: meta,
          actions: [
            KitHxLink('The whole library →', onTap: onWholeLibrary),
            ?toggle,
          ],
        ),
        body,
      ],
    );
  }
}

// ── An empty library: the first sources ────────────────────────────────────

/// *Your first sources* (web `FirstSources`), an empty library only, 64 above
/// the letter: a small SectionHead (*Files, links, services*), the drop zone
/// card — a control named *Add files*, *Drop files to begin* / *or tap to
/// browse — …* (this client's touch copy, CLAUDE.md) — and under it *Paste a
/// link* and *Connect Google Drive, Dropbox or Notion*. The drop zone opens
/// Add a source already picking: one upload path, not a second.
class KitFirstSources extends StatelessWidget {
  final VoidCallback onAddFiles;
  final VoidCallback onPasteLink;
  final VoidCallback onConnect;

  const KitFirstSources({
    super.key,
    required this.onAddFiles,
    required this.onPasteLink,
    required this.onConnect,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 64),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const KitSectionHead(
            'Your first sources',
            small: true,
            meta: 'Files, links, services',
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            // The Library's own drop zone card (`.lx-dz.lx-dz-card`): one
            // part, two hosts.
            child: KitDropCard(
              key: const ValueKey('d-first-dz'),
              icon: KitUploadGlyph.icon,
              title: 'Drop files to begin',
              sub: 'or tap to browse — PDF, EPUB, Word, slides, Markdown, '
                  'images, audio, video',
              onTap: onAddFiles,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Wrap(
              spacing: 26,
              runSpacing: 10,
              children: [
                KitHxLink(
                  'Paste a link',
                  icon: Icons.link,
                  iconSize: 14,
                  onTap: onPasteLink,
                ),
                KitHxLink(
                  'Connect Google Drive, Dropbox or Notion',
                  icon: Icons.menu_book_outlined,
                  iconSize: 14,
                  onTap: onConnect,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

