/// The Guide's parts (`spec/screens/guide.md`, UI-only at 5.118.1; web
/// `styles/app-guide.css`, `.dp-guide .gd-*`). The page composes these under
/// §29's numbered heads, every word from `guide.json`; nothing here reads.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/document.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_d_covers.dart';
import 'kit_d_parts.dart';
import 'kit_lift.dart';

TextStyle _name(Tokens t) => AppTheme.serif(
  SerifRole.title,
  t,
  tracked: true,
  fontSize: 17,
  height: 23 / 17,
  color: t.fg,
);

TextStyle _body(Tokens t, {double size = 14, double line = 21, Color? color}) =>
    TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: size,
      height: line / size,
      color: color ?? t.fgMuted,
    );

/// The serif lede (`.gd-lede p`, `.gd-prose p`): 18/30, at most 62ch, 14
/// between paragraphs. Web's `.gd-sec` 18 and a last paragraph's 14 collapse
/// into the margins around them, so neither is drawn here.
class KitGuideProse extends StatelessWidget {
  final List<String> paragraphs;
  const KitGuideProse(this.paragraphs, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        // 62ch of an 18px serif.
        constraints: const BoxConstraints(maxWidth: 620),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, p) in paragraphs.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
                child: Text(
                  p,
                  style: AppTheme.serif(
                    SerifRole.reading,
                    t,
                    fontSize: 18,
                    height: 30 / 18,
                    color: t.fg,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A name over its sentence (`.gd-name`, `.gd-text`), the words of every
/// Guide row.
class _Words extends StatelessWidget {
  final String name;
  final String text;
  final List<Widget> after;
  const _Words(this.name, this.text, {this.after = const []});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(name, style: _name(t))),
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: Text(text, style: _body(t)),
        ),
        ...after,
      ],
    );
  }
}

/// *In brief*'s steps (`.gd-steps`): a 1px `--fg` rule over a ruled list,
/// each step numbered in the accent italic.
class KitGuideSteps extends StatelessWidget {
  final List<(String, String)> steps;
  const KitGuideSteps(this.steps, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 22),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.fg)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, s) in steps.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: t.rule)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 24,
                    child: ExcludeSemantics(
                      child: Text(
                        '${i + 1}',
                        style: AppTheme.serif(
                          SerifRole.figure,
                          t,
                          fontSize: 22,
                          height: 23 / 22,
                          fontStyle: FontStyle.italic,
                          color: t.accentText,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: _Words(s.$1, s.$2)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A Guide group's eyebrow (`.gd-group`): mono 11 caps at `--fg-subtle`.
class KitGuideGroup extends StatelessWidget {
  final String label;
  final bool first;
  const KitGuideGroup(this.label, {super.key, this.first = false});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Padding(
      // The first group's 6 collapses into the head's 20 on web.
      padding: EdgeInsets.only(top: first ? 0 : 30, bottom: 14),
      child: Semantics(
        header: true,
        child: Text(
          label.toUpperCase(),
          style: AppTheme.mono(
            fontSize: 11,
            height: 16 / 11,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.14 * 11,
            color: t.fgSubtle,
          ),
        ),
      ),
    );
  }
}

/// The specimen grid (`.gd-specs`): as many columns at least 300 wide as fit,
/// 30 apart and 26 between rows; one at a phone's width.
class KitGuideSpecimens extends StatelessWidget {
  final List<Widget> children;
  const KitGuideSpecimens({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final phone = KitD.phone(context);
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 30.0;
        final cols = phone
            ? 1
            : math.max(1, ((box.maxWidth + gap) / (300 + gap)).floor());
        final w = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: phone ? 22 : 26,
          children: [for (final c in children) SizedBox(width: w, child: c)],
        );
      },
    );
  }
}

/// §33's **specimen**: the Cover drawn for a TYPE rather than a source — its
/// title the type's Guide name, read (no ribbon), in its group's [cloth], no
/// link, no lift, hidden from assistive technology — with the name, what is
/// added and what is read beside it (`.gd-spec`). 84 wide, 72 on a phone.
class KitGuideSpecimen extends StatelessWidget {
  final String type;
  final String name;
  final String adds;
  final String reads;

  /// The group's shelf token (`brick-500`, …).
  final String cloth;

  const KitGuideSpecimen({
    super.key,
    required this.type,
    required this.name,
    required this.adds,
    required this.reads,
    required this.cloth,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final doc = Document(
      id: type,
      userId: '',
      title: name,
      type: type,
      status: DocumentStatus.complete,
      viewCount: 1,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: KitD.phone(context) ? 72 : 84,
          child: KitCover(
            doc: doc,
            shelf: AppColors.shelfColor(cloth, dark: t.isDark),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: Text(name, style: _name(t))),
              const SizedBox(height: 3),
              Text(
                adds,
                style: _body(t, size: 12.5, line: 18, color: t.fgSubtle),
              ),
              const SizedBox(height: 6),
              Text(reads, style: _body(t)),
            ],
          ),
        ),
      ],
    );
  }
}

/// One row of a Guide list (`.gd-row`): an optional §33 Cover lead, the name
/// over its sentence, and under them a formula block or a link.
class KitGuideRow {
  final String name;
  final String text;

  /// The type the row's Cover lead draws (a special case), with its cloth.
  final String? leadType;
  final String? leadCloth;
  final String? formula;
  final (String, VoidCallback)? link;

  const KitGuideRow({
    required this.name,
    required this.text,
    this.leadType,
    this.leadCloth,
    this.formula,
    this.link,
  });
}

/// A Guide list (`.gd-list`): a 1px `--fg` rule over rows ruled in `--rule`.
class KitGuideList extends StatelessWidget {
  final List<KitGuideRow> rows;
  const KitGuideList({super.key, required this.rows});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.fg)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final r in rows) _row(context, t, r)],
      ),
    );
  }

  Widget _row(BuildContext context, Tokens t, KitGuideRow r) {
    final lead = r.leadType;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.rule)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (lead != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: KitCoverLead(
                id: lead,
                type: lead,
                shelf: AppColors.shelfColor(r.leadCloth, dark: t.isDark),
              ),
            ),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: _Words(
              r.name,
              r.text,
              after: [
                if (r.formula != null) KitGuideFormula(r.formula!),
                if (r.link != null) _GuideLink(r.link!.$1, onTap: r.link!.$2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A formula (`.gd-f`): mono 12.5/19 on the sunken surface, scrolling
/// sideways inside itself rather than wrapping or widening the page.
class KitGuideFormula extends StatelessWidget {
  final String text;
  const KitGuideFormula(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: AppRadius.xsR,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        child: Text(
          text,
          softWrap: false,
          style: AppTheme.mono(fontSize: 12.5, height: 19 / 12.5, color: t.fg),
        ),
      ),
    );
  }
}

/// The Study entry's way on (`.link.gd-more`): sans 14 in `--link`,
/// underlined in `--link-decor`, 8 under the sentence.
class _GuideLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _GuideLink(this.label, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: KitDTap(
        label: label,
        onTap: onTap,
        lift: KitLiftFace.ghost,
        liftRadius: AppRadius.xsR,
        builder: (context, hover, focus) => Text(
          label,
          style: TextStyle(
            fontFamily: AppTheme.fontSans,
            fontSize: 14,
            height: 20 / 14,
            color: hover ? t.fg : t.link,
            decoration: TextDecoration.underline,
            decorationColor: t.linkDecor,
          ),
        ),
      ),
    );
  }
}
