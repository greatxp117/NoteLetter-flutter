// The letter, compact (screens/letters.md §The compact letter; Xavier,
// 2026-12-21: "use a letter component throughout the app … a compact one
// (maybe just a few lines of the passage) and a full one", and "make sure the
// option to read a letter fully / listen to it are at the top of the letter
// UI, not the bottom").
//
// ONE card wherever a letter is quoted without being opened — Home's letter
// and Letters' latest. Until then Home drew a letterhead over its first three
// passages and Letters a kicker over ALL of them, each with *Read the letter*
// under the last passage: on a phone, a screen or more below the title. Here
// the way into the letter stands under its title and lede, and each passage is
// a few lines that open the full letter where that passage is.

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_controls.dart' show KitButton;
import 'kit_d_format.dart';
import 'kit_d_letter.dart';
import 'kit_d_letters.dart' show KitLetterKicker, KitLatestState;
import 'kit_d_parts.dart';
import 'kit_lift.dart';

/// The compact card's lines of each passage.
const int kitLetterCompactLines = 3;

/// The passages a compact card quotes; the rest are counted.
const int kitLetterCompactPassages = 3;

/// The compact letter: a paper card with the kicker (`The letter · No. {n}`,
/// the day, the figures), the title, the lede, **the way in** — *Read the
/// letter* (primary), *Listen* where the letter is read aloud, and the page's
/// ghost (*Letter settings* / *Next letter …*) — then up to three passages,
/// each its number and source, its title and three lines, opening the full
/// letter at that passage; *{n} more in the letter* when there are more.
///
/// Every state keeps the kicker: in flight a skeleton; none yet and refused
/// their head and line ([noneTitle], [noneDeck], [failure]).
class KitLetterCompact extends StatelessWidget {
  final KitLatestState state;
  final KitLetterParts? parts;

  /// `{n} passages · ~{m} min read`, or null without `chunk_ids` (ADR-109).
  final String? figures;

  final VoidCallback? onRead;

  /// Opens the letter with its player started; null where the letter is not
  /// read aloud, and then nothing is drawn — never a held control.
  final VoidCallback? onListen;

  /// Opens the full letter at passage `i` (0-based).
  final ValueChanged<int>? onPassage;

  /// The ghost at the end of the way in (the page's letter settings).
  final String? settingsLabel;
  final IconData settingsIcon;
  final VoidCallback? onSettings;

  /// What none-yet and refused say (each page has its own sentence).
  final String? noneTitle;
  final String? noneDeck;
  final Widget? failure;

  /// The keys the pages' tests and device runs find the card's parts by.
  final Key? cardKey;
  final Key? readKey;
  final Key? listenKey;
  final Key? settingsKey;
  final DateTime? now;

  const KitLetterCompact({
    super.key,
    required this.state,
    this.parts,
    this.figures,
    this.onRead,
    this.onListen,
    this.onPassage,
    this.settingsLabel,
    this.settingsIcon = Icons.tune,
    this.onSettings,
    this.noneTitle,
    this.noneDeck,
    this.failure,
    this.cardKey,
    this.readKey,
    this.listenKey,
    this.settingsKey,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final p = parts;
    final built = state == KitLatestState.built && p != null;
    final phone = KitD.phone(context);

    final kids = <Widget>[
      KitLetterKicker(
        lead: 'The letter${built && p.no != null ? ' · No. ${p.no}' : ''}',
        day: built
            ? (kitIsToday(p.at, now) ? 'This morning' : kitLongDay(p.at ?? 0))
            : null,
        right: built ? figures : null,
      ),
    ];

    Widget head(String s) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Semantics(
        header: true,
        child: Text(
          s,
          style: AppTheme.serif(
            SerifRole.display,
            t,
            fontSize: phone ? 28 : 34,
            height: 1.1,
            color: t.fg,
          ).copyWith(shadows: AppShadows.letterpress),
        ),
      ),
    );
    Widget deck(String s, {int? lines}) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        s,
        maxLines: lines,
        overflow: lines == null ? null : TextOverflow.ellipsis,
        style: AppTheme.serif(
          SerifRole.aside,
          t,
          fontSize: 17,
          height: 26 / 17,
          fontStyle: FontStyle.italic,
          color: t.fgLede,
        ),
      ),
    );
    Widget? ghost() => onSettings == null || settingsLabel == null
        ? null
        : KitButton.ghost(
            settingsLabel!,
            key: settingsKey,
            icon: settingsIcon,
            onPressed: onSettings,
          );

    switch (state) {
      case KitLatestState.loading:
        kids.add(
          const KitSkeletonLines(
            top: 18,
            lines: [KitSkelLine(0.6, true), KitSkelLine(0.8)],
          ),
        );
      case KitLatestState.none:
        kids.add(head(noneTitle ?? 'No letter yet'));
        kids.add(
          deck(noneDeck ?? 'It draws from what’s in your library so far.'),
        );
        final g = ghost();
        if (g != null) kids.add(_Way([g]));
      case KitLatestState.refused:
        kids.add(head(noneTitle ?? 'Your letters could not be read'));
        if (failure != null) {
          kids.add(
            Padding(padding: const EdgeInsets.only(top: 12), child: failure),
          );
        }
        final g = ghost();
        if (g != null) kids.add(_Way([g]));
      case KitLatestState.built:
        if (p == null) break;
        kids.add(head(p.title));
        if (p.lede.isNotEmpty) kids.add(deck(p.lede, lines: 4));
        kids.add(
          _Way([
            KitButton.primary(
              'Read the letter',
              key: readKey,
              icon: Icons.mail_outline,
              onPressed: onRead,
            ),
            if (onListen != null)
              KitButton.secondary(
                'Listen',
                key: listenKey,
                icon: Icons.headset_outlined,
                onPressed: onListen,
              ),
            ?ghost(),
          ]),
        );
        final shown = p.sections.take(kitLetterCompactPassages).toList();
        if (shown.isNotEmpty) {
          kids.add(
            Container(
              key: const ValueKey('letter-compact-passages'),
              margin: const EdgeInsets.only(top: 22),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: t.fg)),
              ),
              // Over 900 of card the passages stand side by side, a 1px
              // `--border` between them (Home's wide letter until 5.118.1);
              // narrower they stack, ruled.
              child: LayoutBuilder(
                builder: (context, c) {
                  Widget one(int i, {required bool ruled}) => _Passage(
                    section: shown[i],
                    ruled: ruled,
                    onTap: onPassage == null ? null : () => onPassage!(i),
                  );
                  if (c.maxWidth <= 900 || shown.length < 2) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < shown.length; i++)
                          one(i, ruled: i > 0),
                      ],
                    );
                  }
                  // The 1px `--border` between cells is drawn over the row,
                  // so no cell needs an intrinsic height.
                  final cw = c.maxWidth / kitLetterCompactPassages;
                  return Stack(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < kitLetterCompactPassages; i++)
                            SizedBox(
                              width: cw,
                              child: i < shown.length
                                  ? Padding(
                                      padding: EdgeInsets.only(
                                        left: i == 0 ? 0 : 15,
                                        right: i == kitLetterCompactPassages - 1
                                            ? 0
                                            : 14,
                                      ),
                                      child: one(i, ruled: false),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
                      for (var i = 1; i < shown.length; i++)
                        Positioned(
                          left: cw * i,
                          top: 0,
                          bottom: 0,
                          child: SizedBox(
                            width: 1,
                            child: ColoredBox(color: t.border),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          );
        }
        final more = p.sections.length - shown.length;
        if (more > 0) {
          kids.add(
            KitDTap(
              key: const ValueKey('letter-compact-more'),
              lift: KitLiftFace.type,
              label: '$more more in the letter',
              onTap: onRead,
              builder: (context, hover, focus) => Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '$more more ${more == 1 ? 'passage' : 'passages'} in the letter →',
                  style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: t.accentText,
                    decoration: hover ? TextDecoration.underline : null,
                  ),
                ),
              ),
            ),
          );
        }
    }

    return Semantics(
      container: true,
      liveRegion: state == KitLatestState.loading,
      child: Container(
        key: cardKey,
        padding: phone
            ? const EdgeInsets.fromLTRB(18, 20, 18, 18)
            : const EdgeInsets.fromLTRB(30, 28, 30, 26),
        decoration: BoxDecoration(
          color: t.surface,
          border: Border.all(color: t.border),
          borderRadius: phone ? AppRadius.lgR : AppRadius.xlR,
          boxShadow: AppShadows.s2,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: kids,
        ),
      ),
    );
  }
}

/// The way in: right under the title block, wrapping 10 apart.
class _Way extends StatelessWidget {
  final List<Widget> children;
  const _Way(this.children);

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('letter-compact-way'),
    padding: const EdgeInsets.only(top: 18),
    child: Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    ),
  );
}

/// One passage, compact: `§ 01` and its source, its title, three lines.
class _Passage extends StatelessWidget {
  final KitLetterSection section;
  final bool ruled;
  final VoidCallback? onTap;

  const _Passage({required this.section, required this.ruled, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget body() => Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: ruled
          ? BoxDecoration(
              border: Border(top: BorderSide(color: t.rule)),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '§ ${section.n.toString().padLeft(2, '0')}',
                style: AppTheme.mono(
                  fontSize: 11,
                  letterSpacing: 0.14 * 11,
                  color: t.accentText,
                ),
              ),
              if (section.source != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    section.source!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.serif(
                      SerifRole.aside,
                      t,
                      fontSize: 13.5,
                      fontStyle: FontStyle.italic,
                      color: t.fgMuted,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            section.title,
            style: AppTheme.serif(
              SerifRole.title,
              t,
              tracked: true,
              fontSize: 19,
              height: 24 / 19,
              color: t.fg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            section.text,
            maxLines: kitLetterCompactLines,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.serif(
              SerifRole.reading,
              t,
              fontSize: 16,
              height: 25 / 16,
              color: t.fg,
            ),
          ),
        ],
      ),
    );
    final tap = onTap;
    if (tap == null) return body();
    return KitDTap(
      key: ValueKey('letter-compact-passage-${section.n}'),
      lift: KitLiftFace.row,
      label: 'Read “${section.title}” in the letter',
      onTap: tap,
      builder: (context, hover, focus) => body(),
    );
  }
}
