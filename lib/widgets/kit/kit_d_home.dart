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
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_lift.dart';
import 'kit_controls.dart' show KitButton;
import 'kit_d_covers.dart' show KitCoverStrip, KitLetterCovers;
import 'kit_d_format.dart';
import 'kit_d_letter.dart';
import 'kit_d_library.dart' show KitDropCard;
import 'kit_d_parts.dart';
import 'kit_d_shelves.dart';
import 'kit_failure.dart' show KitFailureInline;
import 'kit_shell.dart' show KitCardsGlyph, KitGlyph, KitQuill, KitUploadGlyph;
import 'kit_text.dart' show KitBalance, KitPretty, KitText;
import 'kit_busy_mark.dart';
import 'kit_d_letters.dart' show KitLatestState;
import 'kit_letter_compact.dart';
import 'kit_progress.dart';
import '../../shared/shelf_pick.dart' show libraryReadLine;
import 'kit_icon.dart';
import 'kit_underline.dart';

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

  /// In full ink: Search's *Open source*, the one such link that is an address
  /// (web's `<a class="hx-link">`). The others are muted until hovered.
  final bool leads;

  const KitHxLink(
    this.label, {
    super.key,
    this.icon,
    this.iconSize = 13,
    this.onTap,
    this.busy = false,
    this.leads = false,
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
          final fg = hover || leads ? t.fg : t.fgMuted;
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
            ),
          );
          final written = KitUnderline(
            color: t.linkDecor,
            thickness: hover ? 2 : 1,
            child: text,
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
                  if (c.maxWidth.isFinite)
                    Flexible(child: written)
                  else
                    written,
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
                KitUnderline(
                  color: strong ? t.linkDecor : t.borderStrong,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: AppTheme.fontSans,
                      fontSize: 13,
                      fontWeight: strong ? FontWeight.w500 : FontWeight.w400,
                      color: fg,
                    ),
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

/// `.hx-none` — a listing's own quiet sentence: sans 15.5/1.5 `--fg-lede`,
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

  static TextStyle style(BuildContext context) => KitText.said(
    context,
    fontSize: 15.5,
    height: 1.5,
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
/// `--r-lg`; the mark (a glyph 17 in `--seal` on a 38 `--accent-soft` disc),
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
        Text(eyebrow, style: KitText.label(context)),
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
          borderRadius: AppRadius.lgR,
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
    return PartScope(part: AppPart.study, child: Builder(builder: _band));
  }

  Widget _band(BuildContext context) {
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

/// `ed-lower` — Recently added, then Earlier letters under it: one column, 88
/// below the letter and 84 apart (64 and 64 on a phone), so the page's line has
/// one place to cross each at (§54).
class KitHomeLower extends StatelessWidget {
  final Widget recent;
  final Widget? earlier;

  const KitHomeLower({super.key, required this.recent, this.earlier});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: KitD.phone(context) ? 64 : 88),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        recent,
        if (earlier != null) ...[SizedBox(height: gap(context)), earlier!],
      ],
    ),
  );

  /// Between two of Home's lower sections, *The shelves* (`.ed-shelves`)
  /// included.
  static double gap(BuildContext context) => KitD.phone(context) ? 64 : 84;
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

/// Home's letter (web `EditionLetter`): the one compact card
/// ([KitLetterCompact]), by state — refused (§14.2 and *Go to Letters*), in
/// flight (a skeleton headline, busy), none built (what starts the first
/// letter, and *Letter settings*), or built (the headline, the lede, the way in
/// with the ghost *Next letter …* / *Letter settings*, and the first three
/// passages read from the letterheaded body as TEXT).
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
          : '$n ${n == 1 ? 'passage' : 'passages'} · '
                '~${p.minutes ?? n} min read',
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
/// ([reading]), where it opens, and the [part] of the app that is, when it is
/// not the ledger's own.
class KitLedgerRow {
  final String id;
  final String? n;
  final String line;
  final String? sub;
  final List<Document> reading;
  final VoidCallback onTap;
  final AppPart? part;

  const KitLedgerRow({
    required this.id,
    required this.n,
    required this.line,
    required this.onTap,
    this.sub,
    this.reading = const [],
    this.part,
  });
}

/// The desk ledger under *On your desk* (web `Ledger`): one row per thing
/// waiting — each a button (a large numeral, a serif line, an optional sans
/// sub-line, a chevron nudging 2px on hover) — or, when [quiet], *Nothing is
/// waiting on you. The library is quiet.* The host says quiet only when every
/// read behind the ledger ANSWERED with nothing.
///
/// [wide]: one row across a computer's column, 36 under the letter, in place
/// of a list in a sheet — the head is then only read out, the rows are drawn
/// without a chevron or a rule, and nothing is drawn where nothing waits.
class KitDeskLedger extends StatelessWidget {
  final List<KitLedgerRow> rows;
  final bool quiet;
  final String label;
  final String quietText;
  final bool loading;
  final bool wide;

  const KitDeskLedger({
    super.key,
    required this.rows,
    this.quiet = false,
    this.label = 'On your desk',
    this.quietText = 'Nothing is waiting on you. The library is quiet.',
    this.loading = false,
    this.wide = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    if (wide) return rows.isEmpty ? const SizedBox.shrink() : _across(context);
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.border)),
            ),
            child: Semantics(
              header: true,
              child: Text(label, style: KitText.label(context, color: t.fg)),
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

  /// `.ledger-wide`: three columns 12 apart, `36 0 0` / `0 17`; one, 4 apart,
  /// in a column 760 or narrower.
  Widget _across(BuildContext context) => Semantics(
    container: true,
    label: label,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(17, 36, 17, 0),
      child: LayoutBuilder(
        builder: (context, c) {
          final cells = [for (final r in rows) _LedgerRowView(r, wide: true)];
          if (c.maxWidth + 34 <= 760) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, cell) in cells.indexed) ...[
                  if (i > 0) const SizedBox(height: 4),
                  cell,
                ],
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(
                  child: i < cells.length ? cells[i] : const SizedBox.shrink(),
                ),
              ],
            ],
          );
        },
      ),
    ),
  );
}

/// The ledger's quiet sentence (web `.ledger-none`): sans 14.5/1.5 in
/// `--fg-lede`. A sheet that counts what waits says its nothing in this voice
/// too (For your review's *Nothing is waiting on you.*).
class KitLedgerNone extends StatelessWidget {
  final String text;
  const KitLedgerNone(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: KitText.said(
      context,
      fontSize: 14.5,
      height: 1.5,
      color: Tokens.of(context).fgLede,
    ),
  );
}

class _LedgerRowView extends StatelessWidget {
  final KitLedgerRow row;
  final bool wide;
  const _LedgerRowView(this.row, {this.wide = false});

  @override
  Widget build(BuildContext context) {
    final part = row.part;
    if (part == null) return Builder(builder: _row);
    return PartScope(part: part, child: Builder(builder: _row));
  }

  Widget _line(BuildContext context, String line) {
    final t = Tokens.of(context);
    final text = Text(
      line,
      style: AppTheme.serif(
        SerifRole.name,
        t,
        fontSize: wide ? 19 : 18,
        height: 24 / (wide ? 19 : 18),
        color: t.fg,
      ),
    );
    return wide
        ? Align(
            alignment: Alignment.centerLeft,
            heightFactor: 1,
            child: KitBalance(child: text),
          )
        : text;
  }

  Widget _row(BuildContext context) {
    final t = Tokens.of(context);
    final r = row;
    final size = wide ? 66.0 : 46.0;
    final numeral = Text(
      r.n ?? '—',
      textAlign: wide ? TextAlign.left : TextAlign.right,
      maxLines: 1,
      style: AppTheme.serif(
        SerifRole.figure,
        t,
        fontSize: size,
        height: wide ? 0.86 : 0.9,
        letterSpacing: (wide ? -0.03 : -0.02) * size,
        color: t.fg,
      ).copyWith(fontFeatures: const [FontFeature.liningFigures()]),
    );
    return KitRowHover(
      key: ValueKey('ledger-${r.id}'),
      onTap: r.onTap,
      reach: wide ? 0 : 12,
      label: [r.n ?? '—', r.line, ?r.sub].join(' '),
      child: Container(
        padding: wide
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 16)
            : const EdgeInsets.fromLTRB(0, 16, 6, 16),
        decoration: wide
            ? null
            : BoxDecoration(
                border: Border(bottom: BorderSide(color: t.rule)),
              ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (wide) numeral else SizedBox(width: 58, child: numeral),
            SizedBox(width: wide ? 14 : 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _line(context, r.line),
                  if (r.sub != null && r.sub!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: KitPretty(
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
                    ),
                  if (r.reading.isNotEmpty) _IncomingBars(r.reading),
                ],
              ),
            ),
            if (!wide) ...[
              const SizedBox(width: 16),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child:
                    KitIcon(Icons.chevron_right, size: 15, color: t.fgSubtle),
              ),
            ],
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
                              height: 24 / 12.5,
                              color: t.fgMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(st.label, style: KitText.count(context, height: 2)),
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
                style: KitText.said(
                  context,
                  fontSize: 13,
                  height: 1.4,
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

/// One earlier letter: its No. (null draws the dash), its title, its date, and
/// the ids of what it drew from ([kitLetterDocIds]).
class KitEarlierLetter {
  final String id;
  final String? no;
  final String title;
  final String date;
  final List<String> docIds;
  const KitEarlierLetter({
    required this.id,
    required this.no,
    required this.title,
    required this.date,
    this.docIds = const [],
  });
}

/// *Earlier letters* (web `EarlierLetters`): a SectionHead with *All letters →*,
/// then one row per letter — its No., its title, the covers of what it drew
/// from ([KitLetterCovers]) and its date — each opening Letters. In a column of
/// 620 or less the date stands under the title. Nothing at all with no rows: the
/// section claims nothing.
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
    return PartScope(
      part: AppPart.letters,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KitSectionHead(
            'Earlier letters',
            flushTop: true,
            gap: 10,
            actions: [KitHxLink('All letters →', onTap: onAll)],
          ),
          for (final l in rows) _EarlierRow(l, onOpen: onOpen),
        ],
      ),
    );
  }
}

class _EarlierRow extends StatelessWidget {
  final KitEarlierLetter letter;
  final VoidCallback onOpen;
  const _EarlierRow(this.letter, {required this.onOpen});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => _row(context, c.maxWidth <= 620),
  );

  Widget _row(BuildContext context, bool narrow) {
    final t = Tokens.of(context);
    final l = letter;
    final no = Text(
      l.no ?? '—',
      maxLines: 1,
      style: AppTheme.serif(
        SerifRole.figure,
        t,
        fontSize: 24,
        height: 1,
        color: t.fgMuted,
      ),
    );
    final title = Text(
      l.title,
      maxLines: narrow ? null : 1,
      softWrap: narrow,
      overflow: narrow ? null : TextOverflow.ellipsis,
      style: AppTheme.serif(SerifRole.name, t, fontSize: 17, color: t.fg),
    );
    final date = Text(l.date, style: KitText.count(context, height: 2));
    return KitRowHover(
      key: ValueKey('ed-past-${l.id}'),
      onTap: onOpen,
      label: '${l.no == null ? '' : 'No. ${l.no} '}${l.title} ${l.date}',
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: t.rule)),
        ),
        child: Row(
          children: [
            SizedBox(width: 34, child: no),
            SizedBox(width: narrow ? 12 : 14),
            Expanded(
              child: narrow
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [title, const SizedBox(height: 2), date],
                    )
                  : title,
            ),
            if (l.docIds.isNotEmpty) ...[
              SizedBox(width: narrow ? 12 : 14),
              KitLetterCovers(l.docIds),
            ],
            if (!narrow) ...[
              const SizedBox(width: 14),
              SizedBox(
                width: 92,
                child: Align(alignment: Alignment.centerRight, child: date),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Recently added ──────────────────────────────────────────────────────────

/// *Recently added* (web `Register`): a SectionHead — meta `{N} volumes`,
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
    ({String title, String? color})? homeOf(Document d) {
      final n = model.homeOf[d.id];
      return n == null ? null : (title: n.title, color: n.color);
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
    return PartScope(
      part: AppPart.library,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KitSectionHead(
            'Recently added',
            flushTop: true,
            gap: 10,
            meta: meta,
            actions: [
              KitHxLink('The whole library →', onTap: onWholeLibrary),
              ?toggle,
            ],
          ),
          body,
        ],
      ),
    );
  }
}

// ── An empty library: the first sources ────────────────────────────────────

/// *Your first sources* (web `FirstSources`), an empty library only, 64 above
/// the letter: a SectionHead (*Files, links, services*), the drop zone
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
    return PartScope(
      part: AppPart.library,
      child: Padding(
      padding: const EdgeInsets.only(bottom: 64),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const KitSectionHead(
            'Your first sources',
            flushTop: true,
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
      ),
    );
  }
}

