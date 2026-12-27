// The letter, compact (screens/letters.md §The compact letter; Xavier,
// 2026-12-21: "use a letter component throughout the app … a compact one
// (maybe just a few lines of the passage) and a full one", and "make sure the
// option to read a letter fully / listen to it are at the top of the letter
// UI, not the bottom").
//
// ONE card wherever a letter is quoted without being opened — Home's letter
// and Letters' latest. A letter that has been built is the one sheet of solid
// color on the page (its [AppGround]), and each passage on it stands beside the
// cover of what it is from; the cover is what lifts under the hand (§49).

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../theme/app_radius.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_controls.dart' show KitButton;
import 'kit_d_covers.dart' show KitSourceCover;
import 'kit_d_format.dart';
import 'kit_d_letter.dart';
import 'kit_d_letters.dart' show KitLetterKicker, KitLatestState;
import 'kit_d_parts.dart';
import 'kit_lift.dart';
import 'kit_text.dart';

/// The compact card's lines of each passage.
const int kitLetterCompactLines = 4;

/// The passages a compact card quotes; the rest are counted.
const int kitLetterCompactPassages = 3;

/// The compact letter: the letter's own sheet of color with the kicker (`The
/// letter · No. {n}`, the day, the figures), the title, the lede, **the way
/// in** — *Read the letter* (primary), *Listen* where the letter is read aloud,
/// and the page's ghost (*Letter settings* / *Next letter …*) — then up to three
/// passages, each beside its cover: its number and source, its title and four
/// lines, opening the full letter at that passage; *{n} more passages in the
/// letter* when there are more.
///
/// With no letter to read it is an outlined card on the page: in flight a
/// skeleton; none yet and refused their head and line ([noneTitle],
/// [noneDeck], [failure]), and the way to the settings, the card's one act.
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

  /// The page's way to its letter settings, at the end of the way in.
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
    final built = state == KitLatestState.built && parts != null;
    return Semantics(
      container: true,
      liveRegion: state == KitLatestState.loading,
      child: PartScope(
        part: AppPart.letters,
        child: built
            ? GroundScope(
                ground: AppGround.letter,
                child: Builder(builder: (context) => _card(context, true)),
              )
            : Builder(builder: (context) => _card(context, false)),
      ),
    );
  }

  Widget _card(BuildContext context, bool built) {
    final t = Tokens.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        // `@container hx (max-width: 600px)`, `@container edl (min-width: …)`:
        // the card is as wide as the page's column.
        final small = c.maxWidth <= 600;
        final side = small ? 19.0 : 31.0;
        return Container(
          key: cardKey,
          padding: EdgeInsets.fromLTRB(
            side,
            small ? 21 : 29,
            side,
            built ? 0 : (small ? 21 : 29),
          ),
          decoration: BoxDecoration(
            color: built ? t.ground : t.surface,
            border: built ? null : Border.all(color: t.border),
            borderRadius: AppRadius.xlR,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _kids(context, built, c.maxWidth, c.maxWidth - 2 * side),
          ),
        );
      },
    );
  }

  List<Widget> _kids(BuildContext context, bool built, double w, double inner) {
    final t = Tokens.of(context);
    final p = parts;
    final kids = <Widget>[
      KitLetterKicker(
        lead: 'The letter${built && p!.no != null ? ' · No. ${p.no}' : ''}',
        day: built
            ? (kitIsToday(p!.at, now) ? 'This morning' : kitLongDay(p.at ?? 0))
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
            fontSize: w >= 600 ? 40 : 28,
            height: 1.1,
            letterSpacing: w >= 600 ? -0.012 * 40 : null,
            color: t.fg,
          ),
        ),
      ),
    );
    final deckStyle = KitText.said(
      context,
      fontSize: 16.5,
      height: 1.55,
      color: t.fgLede,
    );
    Widget deck(String s, {int? lines}) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 62 * KitText.ch(context, deckStyle),
          ),
          child: KitPretty(
            child: Text(
              s,
              maxLines: lines,
              overflow: lines == null ? null : TextOverflow.ellipsis,
              style: deckStyle,
            ),
          ),
        ),
      ),
    );
    // With no letter to read, the way to the settings is the card's one act
    // and is drawn as one.
    final way = onSettings == null || settingsLabel == null
        ? null
        : built
        ? KitButton.ghost(
            settingsLabel!,
            key: settingsKey,
            icon: settingsIcon,
            onPressed: onSettings,
          )
        : KitButton.secondary(
            settingsLabel!,
            key: settingsKey,
            icon: settingsIcon,
            onPressed: onSettings,
          );

    if (!built) {
      if (state == KitLatestState.loading || state == KitLatestState.built) {
        return [
          ...kids,
          const KitSkeletonLines(
            top: 22,
            lines: [KitSkelLine(0.6, true), KitSkelLine(0.7)],
          ),
        ];
      }
      final refused = state == KitLatestState.refused;
      final line = refused
          ? noneDeck
          : noneDeck ?? 'It draws from what’s in your library so far.';
      return [
        ...kids,
        head(
          noneTitle ??
              (refused ? 'Your letters could not be read' : 'No letter yet'),
        ),
        if (line != null && line.isNotEmpty) deck(line),
        if (failure != null)
          Padding(padding: const EdgeInsets.only(top: 14), child: failure),
        if (way != null) _Way([way]),
      ];
    }

    final shown = p!.sections.take(kitLetterCompactPassages).toList();
    final more = p.sections.length - shown.length;
    return [
      ...kids,
      head(p.title),
      if (p.lede.isNotEmpty) deck(p.lede, lines: 4),
      // The way in stands under the title and the lede, never under the
      // passages.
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
        ?way,
      ]),
      if (shown.isEmpty)
        const SizedBox(height: 31)
      else
        _passages(context, shown, w, inner),
      if (more > 0)
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 31),
          child: KitDTap(
            key: const ValueKey('letter-compact-more'),
            lift: KitLiftFace.type,
            label: '$more more in the letter',
            onTap: onRead,
            builder: (context, hover, focus) => Text(
              '$more more ${more == 1 ? 'passage' : 'passages'} in the letter →',
              style: TextStyle(
                fontFamily: AppTheme.fontSans,
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w500,
                color: t.accentText,
                decoration: hover ? TextDecoration.underline : null,
              ),
            ),
          ),
        ),
    ];
  }

  Widget _passages(
    BuildContext context,
    List<KitLetterSection> shown,
    double w,
    double inner,
  ) {
    final t = Tokens.of(context);
    Widget one(int i, {required bool across}) => _Passage(
      section: shown[i],
      across: across,
      onTap: onPassage == null ? null : () => onPassage!(i),
    );
    // From 900 of card the passages stand side by side, a hairline between
    // them; narrower they stack, ruled.
    final Widget body;
    if (w < 900) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < shown.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24),
              decoration: i == 0
                  ? null
                  : BoxDecoration(
                      border: Border(top: BorderSide(color: t.border)),
                    ),
              child: one(i, across: false),
            ),
        ],
      );
    } else {
      final cw = inner / kitLetterCompactPassages;
      body = Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 28),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < shown.length; i++)
                Container(
                  width: cw,
                  constraints: const BoxConstraints(minHeight: 126),
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 22, right: 16),
                  decoration: i == 0
                      ? null
                      : BoxDecoration(
                          border: Border(left: BorderSide(color: t.border)),
                        ),
                  child: one(i, across: true),
                ),
            ],
          ),
        ),
      );
    }
    return Container(
      key: const ValueKey('letter-compact-passages'),
      margin: const EdgeInsets.only(top: 27),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.border)),
      ),
      child: body,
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

/// One passage, compact: the cover of what it is from, then `§ 01` and its
/// source, its title, and four lines. The whole passage is the press target;
/// the cover is what lifts.
class _Passage extends StatelessWidget {
  final KitLetterSection section;

  /// One of three across a wide card: the cover 86, 16 before the words.
  final bool across;
  final VoidCallback? onTap;

  const _Passage({required this.section, required this.across, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final s = section;
    Widget body(bool lit) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: across ? 86 : 88,
          child: KitLift.builder(
            enabled: onTap != null,
            moves: false,
            builder: (context, v, _) => KitLift.move(
              context,
              v,
              KitSourceCover(id: s.docId, title: s.source ?? s.title, lift: v),
            ),
          ),
        ),
        SizedBox(width: across ? 16 : 24),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '§ ${s.n.toString().padLeft(2, '0')}',
                    style: KitText.labelSmall(context, color: t.fg),
                  ),
                  if (s.source != null) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        s.source!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.serif(
                          SerifRole.aside,
                          t,
                          fontSize: 13.5,
                          height: 18 / 13.5,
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
                s.title,
                style: AppTheme.serif(
                  SerifRole.title,
                  t,
                  tracked: true,
                  fontSize: 18,
                  height: 24 / 18,
                  color: t.fg,
                ).copyWith(
                  decoration: lit ? TextDecoration.underline : null,
                  decorationColor: t.fg,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                s.text,
                maxLines: kitLetterCompactLines,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.serif(
                  SerifRole.reading,
                  t,
                  fontSize: 15.5,
                  height: 1.5,
                  color: t.fg,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final tap = onTap;
    if (tap == null) return body(false);
    return KitDTap(
      key: ValueKey('letter-compact-passage-${s.n}'),
      label: 'Read “${s.title}” in the letter',
      onTap: tap,
      builder: (context, hover, focus) => body(hover || focus),
    );
  }
}
