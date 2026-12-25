part of 'kit_controls.dart';

// ── A document being processed (screens/sources.md §Composition, 4.98.0,
// ADR-131; web `SourcesBrowse.jsx` ProcRow + `app-sources-browse.css` .proc-*) ──
//
// One CARD per document, the stage in a STATUS PILL — never in the subtitle.
// The composition line said "keep the row anatomy and carry the stage in the
// subtitle" until 4.98.0, contradicting §Document processing's own table; web
// had always drawn this.

/// The pill's tone, from §Document processing's table (web `procPill`).
enum KitProcTone { work, wait, done, fail, hold }

/// `.proc-pill`: mono 10 caps at `--r-pill`, toned; `work` leads with a
/// spinner, `fail` with the alert glyph.
class KitProcPill extends StatelessWidget {
  final String label;
  final KitProcTone tone;

  /// The `work` tone's spinner. False for a figure drawn in the work tone
  /// that is not work in flight — a suggestion's confidence (web
  /// `<span className="proc-pill work">` with no `.proc-spinner`).
  final bool spin;

  const KitProcPill(this.label,
      {super.key, required this.tone, this.spin = true});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final (bg, fg) = switch (tone) {
      KitProcTone.work => (t.accentSoft, t.accentChipFg),
      KitProcTone.wait => (t.surfaceSunken, t.fgMuted),
      KitProcTone.done => (t.positiveChipBg, t.positiveChipFg),
      KitProcTone.fail => (t.accentSoft, t.criticalText),
      KitProcTone.hold => (t.surfaceSunken, t.warning),
    };
    // `.lx-cloud .proc-pill`: the words alone, a little wider set.
    final flat = KitCloudScope.maybeOf(context) != null;
    return Container(
      padding: flat
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: flat
          ? null
          : BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
            ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tone == KitProcTone.fail) ...[
            KitIcon(Icons.warning_amber_rounded, size: 12, color: fg),
            const SizedBox(width: 7),
          ],
          Text(
            label.toUpperCase(),
            style: KitText.capsLabel(context,
                fontSize: 10, letterSpacing: flat ? 0.12 : 0.06, color: fg),
          ),
          if (tone == KitProcTone.work && spin) KitBusyMark(size: 10, color: fg),
        ],
      ),
    );
  }
}

/// Web's `.lx-cloud` (`app-library.css`), the scope around what a connected
/// service brings in: the Library's Correspondence and a service's own page.
/// Inside it [KitProcCard] is a flat row on a `--rule` edge, [KitProcPill] is
/// its words with no fill, and [SectionHeader] sets its eyebrow in mono.
///
/// A scope and not a change to those widgets, because web's is: every other
/// host of `.proc-row` keeps the card. Drawing the card here was the F-160
/// frame's drift, with every test green.
class KitCloudScope extends InheritedWidget {
  /// The Library draws a `--fg` rule over a list's head; a service's page does
  /// not (`.dp-svc .lib-section-h`).
  final bool ruled;

  const KitCloudScope({super.key, this.ruled = true, required super.child});

  static KitCloudScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitCloudScope>();

  @override
  bool updateShouldNotify(KitCloudScope oldWidget) => ruled != oldWidget.ruled;
}

/// `.proc-row`: a `--surface` card (1px `--border`, `--r-md`, `--shadow-1`)
/// whose top line leads with its [mark], the title (serif `name` 15, one line)
/// over a mono 11 `--fg-subtle` subtitle, and the trailing [pill]; beneath it
/// [foot] — the progress strip while working, the ruled attention strip when
/// the row needs a person. Below the compact width the pill drops under the
/// title, as web's does at 720.
///
/// An import job's row (F-102, web `ImportJobRow`) adds two parts: the
/// [subtitleLeading] mark before the sub-line (`{mark} {provider} · {path}`,
/// the vendor's own mark at 12) and [actions] — `.proc-actions`, the row's
/// set-link controls ahead of the pill, 12 apart, wrapping under the title on a
/// phone as the pill does.
class KitProcCard extends StatelessWidget {
  /// What leads the row: the source as its object (§33 Cover lead, ADR-306 —
  /// never the retired plate), a suggestion's checkbox, §22's kind mark.
  final Widget mark;
  final String title;
  final String subtitle;

  /// Drawn before [subtitle], 5 apart; keeps its size while the text
  /// ellipsizes (`.proc-sub`'s mark, web `ProviderLogo` with `flexShrink: 0`).
  final Widget? subtitleLeading;
  final Widget pill;

  /// The controls ahead of [pill] (`.proc-actions`).
  final List<Widget> actions;

  /// A title with emphasis inside it, drawn in the title's own role: an
  /// organization suggestion's "Move **taxes.pdf** → /Docs/Finance" (web
  /// `SuggestionCard`, F-106). Wins over [title] when set.
  final List<InlineSpan>? titleSpans;

  /// Lines under the sub-line, inside the info column — a README suggestion's
  /// proposed charter and what approving it does.
  final List<Widget> infoExtra;

  /// A line between the title and the sub-line: an import row's shelves
  /// (5.59.0, ADR-213 — "on a line of their own above the origin line").
  final Widget? underTitle;
  final Widget foot;

  /// A failed row's edge takes the accent chip border (`.proc-row.failed`).
  final bool failed;

  const KitProcCard({
    super.key,
    required this.mark,
    required this.title,
    required this.subtitle,
    required this.pill,
    required this.foot,
    this.failed = false,
    this.subtitleLeading,
    this.actions = const [],
    this.titleSpans,
    this.infoExtra = const [],
    this.underTitle,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final flat = KitCloudScope.maybeOf(context) != null;
    final compact = MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
    final sub = Text(subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTheme.mono(fontSize: 11, color: t.fgSubtle));
    // `.proc-actions`: inline, 12 apart, the pill last; wraps on a phone.
    final trailing = actions.isEmpty
        ? pill
        : Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [...actions, pill],
          );
    // `.lx-cloud .proc-title`: serif 16/21, where the card's is 15.
    final titleStyle = flat
        ? AppTheme.serif(
            SerifRole.name,
            t,
            fontSize: 16,
            height: 21 / 16,
            color: t.fg)
        : AppTheme.serif(
            SerifRole.name,
            t,
            fontSize: 15, color: t.fg);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (titleSpans == null)
          Text(title,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle)
        else
          Text.rich(TextSpan(style: titleStyle, children: titleSpans),
              maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        if (underTitle != null) ...[underTitle!, const SizedBox(height: 2)],
        if (subtitleLeading == null)
          sub
        else
          Row(children: [
            subtitleLeading!,
            const SizedBox(width: 5),
            Flexible(child: sub),
          ]),
        ...infoExtra,
        if (compact) ...[
          const SizedBox(height: 8),
          trailing,
        ],
      ],
    );
    return Container(
      // `.lx-cloud .proc-row` comes after `.proc-row.failed` in the cascade, so
      // a failed row keeps the plain rule too.
      decoration: flat
          ? BoxDecoration(border: Border(bottom: BorderSide(color: t.rule)))
          : BoxDecoration(
              color: t.surface,
              border: Border.all(color: failed ? t.accentChipBorder : t.border),
              borderRadius: AppRadius.mdR,
              boxShadow: AppShadows.s1,
            ),
      clipBehavior: flat ? Clip.none : Clip.antiAlias,
      padding: flat
          ? const EdgeInsets.symmetric(vertical: 12)
          : const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 13),
            child: Row(
              crossAxisAlignment: compact
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                mark,
                const SizedBox(width: 14),
                Expanded(child: info),
                if (!compact) ...[
                  const SizedBox(width: 14),
                  trailing,
                ],
              ],
            ),
          ),
          foot,
        ],
      ),
    );
  }
}

/// `.proc-row` as the reorganize sheet lists a section (web
/// `ReorganizeSheet.jsx`; F-235): [KitProcCard]'s card, with a checkbox where
/// its mark stands (`.proc-main`'s 32 column, 14 to the text), the title
/// (serif `name` 15, one line) over the mono 11 `--fg-subtle` line, the three
/// centred on one another; no pill. Beneath, while the section is chosen,
/// [controls] — 30 in from the content edge, 10 apart, wrapping — on the
/// card's lower edge: the reference's padding is `14px 16px 0`, and nothing
/// under its controls row adds any. Unchosen, the whole row at half.
class KitProcChoiceRow extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final String title;
  final String subtitle;

  /// The checkbox's name (`aria-label` "Include {title}").
  final String checkLabel;
  final List<Widget> controls;

  const KitProcChoiceRow({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    required this.subtitle,
    required this.checkLabel,
    this.controls = const [],
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Opacity(
      opacity: value ? 1 : 0.5,
      child: Container(
        decoration: BoxDecoration(
          color: t.surface,
          border: Border.all(color: t.border),
          borderRadius: AppRadius.mdR,
          boxShadow: AppShadows.s1,
        ),
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 13),
              child: Row(
                children: [
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: KitCheckbox(
                      value: value,
                      semanticsLabel: checkLabel,
                      onChanged: () => onChanged(!value),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.serif(
                                SerifRole.name,
                                t,
                                fontSize: 15,
                                color: t.fg)),
                        const SizedBox(height: 2),
                        Text(subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.mono(
                                fontSize: 11, color: t.fgSubtle)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (controls.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 30),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: controls,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// `.proc-active`: §50's progress (web proc.jsx `ProcRow`) — a figure only
/// for an upload's own fraction (ADR-024 declines to synthesise a server-side
/// percentage), the quill crossing while it is read, the rule alone while
/// [queued] — then the trailing controls. [done]: the row that just landed
/// draws the done form alone, no controls (`<Progress done/>`).
class KitProcActive extends StatelessWidget {
  final double? fraction;
  final bool queued;
  final bool done;
  final List<Widget> actions;

  const KitProcActive(
      {super.key,
      this.fraction,
      this.queued = false,
      this.done = false,
      required this.actions});

  @override
  Widget build(BuildContext context) {
    if (done) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 8),
        child: KitProgress(done: true),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: KitProgress(
              value: fraction,
              waiting: fraction == null && queued,
            ),
          ),
          const SizedBox(width: 10),
          ...actions,
        ],
      ),
    );
  }
}

/// `.proc-error`: a `--rule` above, the italic serif detail sentence, an
/// optional §14.2 [failure], then the actions — trailing beside the sentence
/// on a wide row, under it (right-aligned) below the compact width. An import
/// job's strip carries the sentence alone (its controls are the card's
/// [KitProcCard.actions]): with no actions nothing is drawn for them.
class KitProcAttention extends StatelessWidget {
  /// Null: the strip holds only its [failure] and actions (§22 — a proposal
  /// whose kind no renderer lists has no one-line summary to give).
  final String? detail;
  final Widget? failure;
  final List<Widget> actions;

  /// A quiet line under the sentence — a copy's *In your library since…*
  /// (5.51.0, [KitProcOriginLine]).
  final Widget? note;

  const KitProcAttention(
      {super.key,
      required this.detail,
      this.failure,
      required this.actions,
      this.note});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final compact = MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (detail != null)
          Text(detail!,
              style: AppTheme.serif(
                  SerifRole.aside,
                  t,
                  fontSize: 14,
                  height: 20 / 14,
                  fontStyle: FontStyle.italic,
                  color: t.fgLede)),
        ?note,
        if (failure != null) ...[
          if (detail != null) const SizedBox(height: 6),
          failure!,
        ],
      ],
    );
    final acts = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: actions,
    );
    return Container(
      padding: const EdgeInsets.only(top: 12, bottom: 14),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: t.rule))),
      child: actions.isEmpty
          ? text
          : compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                text,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: acts),
              ],
            )
          : Row(
              children: [
                Expanded(child: text),
                const SizedBox(width: 16),
                acts,
              ],
            ),
    );
  }
}

/// §22 · Review row (4.101.0, ADR-136) — one background task in For your
/// review: the processing card's family, because it is the same kind of
/// thing — work the reader started, with a state and a next step.
///
/// Required parts: a **kind mark** (the 32×40 plate; a shelf's colour dot for
/// a shelf task) · the subject [title] over a mono [detail] line built only
/// from measured values · a §6.3 [pill] in the work tones · on a row that
/// [waiting]s on the reader, the ruled strip with its [sentence], any
/// [failure], and the [actions] (one primary beside Dismiss). A running row
/// has no strip: work in flight is not the reader's to discard from here. A
/// running row with a measured done of total draws it as §50's figure
/// ([progress], `.review-prog`, 8 under the row).
class KitReviewRow extends StatelessWidget {
  final String title;
  final String detail;
  final Widget pill;

  /// Draw the shelf mark — the dot in [shelfColor] (a stored colour token, or
  /// null for the subtle default). False: the plate alone.
  final bool shelfMark;
  final String? shelfColor;
  final bool failed;
  final bool waiting;
  final String? sentence;
  final Widget? failure;
  final List<Widget> actions;

  /// The task's measured `done / total`, 0..1, while it runs; null draws none.
  final double? progress;

  const KitReviewRow({
    super.key,
    required this.title,
    required this.detail,
    required this.pill,
    this.shelfMark = false,
    this.shelfColor,
    this.failed = false,
    this.waiting = false,
    this.sentence,
    this.failure,
    this.actions = const [],
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // `.review-kind`: 32×40, --r-xs, 1px --border on --surface-sunken; the
    // dot 12px at --r-pill with a 1px --border-strong hairline.
    final mark = Container(
      width: 32,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: AppRadius.xsR,
        border: Border.all(color: t.border),
      ),
      child: shelfMark
          ? Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: AppColors.shelfColor(shelfColor, dark: t.isDark) ?? t.fgSubtle, // pair-ok: a shelf's stored colour is a fixed data token
                shape: BoxShape.circle,
                border: Border.all(color: t.borderStrong),
              ),
            )
          : null,
    );
    return KitProcCard(
      mark: mark,
      title: title,
      subtitle: detail,
      pill: pill,
      failed: failed,
      foot: waiting
          ? KitProcAttention(
              detail: sentence, failure: failure, actions: actions)
          : progress != null
              ? Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 8),
                  child: KitProgress(value: progress),
                )
              : const SizedBox.shrink(),
    );
  }
}

/// An organized folder (`screens/sources.md` §Organized-folders panel; web
/// `OrganizationPanel.jsx` FolderRow): the `.proc-row` card with no badge —
/// its grid re-templated to `1fr auto auto` — the path (serif `name` 15, one
/// line) over its file count (mono 11 `--fg-subtle`), then [trailing] (the
/// README chip and the rescan control), and under them [below] (the charter,
/// its editor, a refusal). It drew as a §5.1 card with a folder glyph, a doc
/// count and a row of buttons until F-90 (6).
class KitFolderCard extends StatelessWidget {
  final String title;

  /// Null draws no sub-line — an approval's outcome card (web
  /// `ApprovalOutcome`, `1fr auto`) is its title alone.
  final String? subtitle;
  final List<Widget> trailing;
  final Widget? below;

  const KitFolderCard({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing = const [],
    this.below,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // `.lx-cloud .proc-row`: inside a connected service's scope the card is a
    // flat row on a `--rule` edge, 12 above and below, as [KitProcCard]'s.
    final flat = KitCloudScope.maybeOf(context) != null;
    return Container(
      decoration: flat
          ? BoxDecoration(border: Border(bottom: BorderSide(color: t.rule)))
          : BoxDecoration(
              color: t.surface,
              border: Border.all(color: t.border),
              borderRadius: AppRadius.mdR,
              boxShadow: AppShadows.s1,
            ),
      padding: flat
          ? const EdgeInsets.symmetric(vertical: 12)
          : const EdgeInsets.fromLTRB(16, 14, 16, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        // `.lx-cloud .proc-title`: serif 16/21.
                        style: flat
                            ? AppTheme.serif(
                                SerifRole.name,
                                t,
                                fontSize: 16,
                                height: 21 / 16,
                                color: t.fg)
                            : AppTheme.serif(
                                SerifRole.name,
                                t,
                                fontSize: 15,
                                color: t.fg)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              AppTheme.mono(fontSize: 11, color: t.fgSubtle)),
                    ],
                  ],
                ),
              ),
              for (final w in trailing) ...[
                const SizedBox(width: 10),
                w,
              ],
            ],
          ),
          ?below,
        ],
      ),
    );
  }
}

/// A folder's README status (web `ReadmeChip`): sans 11/600 at 0.02em in a
/// pill, `2px 8px`, on the status's own ground. An unknown status draws as
/// `pending`, never as its raw token.
class KitReadmeChip extends StatelessWidget {
  final String? status;
  const KitReadmeChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final (label, bg, fg) = switch (status) {
      'written' => ('README written', t.positiveChipBg, t.positiveChipFg),
      'user_modified' => ('README edited by you', t.hover, t.fg),
      'error' => ('README error', t.accentSoft, t.criticalText),
      _ => ('README pending', t.hover, t.fgMuted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: AppRadius.pillR(18)),
      child: Text(label,
          softWrap: false,
          style: TextStyle(
            fontFamily: AppTheme.fontSans,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.02 * 11,
            color: fg,
          )),
    );
  }
}
