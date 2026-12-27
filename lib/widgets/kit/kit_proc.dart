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

/// `.proc-pill`: the `label small` role at `--r-pill`, toned; `work` ends in
/// the busy mark, `fail` leads with the alert glyph. A failure is the critical
/// color and nothing else is: it never borrows the page's.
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
      KitProcTone.fail => (t.critical.withValues(alpha: .14), t.criticalText),
      KitProcTone.hold => (t.surfaceSunken, t.warning),
    };
    // `.lx-cloud .proc-pill`: the words alone.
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
            label,
            style: KitText.labelSmall(context, color: fg),
          ),
          if (tone == KitProcTone.work && spin) KitBusyMark(size: 11, color: fg),
        ],
      ),
    );
  }
}

/// Web's `.lx-cloud` (`app-library.css`), the scope around what a connected
/// service brings in: the Library's Correspondence and a service's own page.
/// Inside it [KitProcCard] is a flat row on a `--rule` edge, [KitProcPill] is
/// its words with no fill, [SectionHeader] sets its label in the ink, and a
/// sentence is [KitCloudNote]'s.
///
/// A scope and not a change to those widgets, because web's is: every other
/// host of `.proc-row` keeps the card. Drawing the card here was the F-160
/// frame's drift, with every test green.
class KitCloudScope extends InheritedWidget {
  /// The Library draws a `--border` rule over a list's head; a service's page
  /// does not (`.dp-svc .lib-section-h`).
  final bool ruled;

  const KitCloudScope({super.key, this.ruled = true, required super.child});

  static KitCloudScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KitCloudScope>();

  @override
  bool updateShouldNotify(KitCloudScope oldWidget) => ruled != oldWidget.ruled;
}

/// `:is(.lx-cloud,.dp-review) .proc-note`: what a connected service's section
/// says, in the app's words at 14/1.45, no wider than 64 of its characters.
/// Outside the scope the same sentence is [KitProcNote].
class KitCloudNote extends StatelessWidget {
  final String text;
  final EdgeInsetsGeometry padding;

  /// Another size on the same line (`.proc-note` inside a folder's contents).
  final double fontSize;

  const KitCloudNote(this.text,
      {super.key, this.padding = EdgeInsets.zero, this.fontSize = 14});

  static TextStyle styleOf(BuildContext context, {double fontSize = 14}) =>
      KitText.said(context, fontSize: fontSize, height: 1.45);

  @override
  Widget build(BuildContext context) {
    final style = styleOf(context, fontSize: fontSize);
    return Padding(
      padding: padding,
      // The Align lets the measure hold in a column that stretches its
      // children, which hands down a fixed width and overrules any maximum.
      child: Align(
        alignment: AlignmentDirectional.topStart,
        widthFactor: 1,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxWidth: 64 * KitText.ch(context, style)),
          child: Text(text, style: style),
        ),
      ),
    );
  }
}

/// `.proc-row`: a `--surface` card (1px `--border`, `--r-md`, `--shadow-1`)
/// whose top line leads with its [mark], the title (serif `name` 15, one line)
/// over a sans 12/24 `--fg-subtle` subtitle, and the trailing [pill]; beneath
/// it [foot] — the progress strip while working, the ruled attention strip
/// when the row needs a person. Below the compact width the pill takes a line
/// of its own under the words, as web's does at 720.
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

  /// The width of [mark]'s own column (`.proc-main`'s grid): 32, or 30 for a
  /// cover (`.proc-main:has(> .cvl)`).
  final double lead;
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

  /// A failed row's edge is the critical color at 34% (`.proc-row.failed`).
  final bool failed;

  const KitProcCard({
    super.key,
    required this.mark,
    required this.title,
    required this.subtitle,
    required this.pill,
    required this.foot,
    this.failed = false,
    this.lead = 32,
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
        style: KitText.count(context, height: 2));
    // `.proc-actions`: inline, the pill last; wraps on a phone.
    final trailing = actions.isEmpty
        ? pill
        : KitReach(
            child: Wrap(
              spacing: flat ? 16 : 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [...actions, pill],
            ),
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
      ],
    );
    return Container(
      // `.lx-cloud .proc-row` comes after `.proc-row.failed` in the cascade, so
      // a failed row keeps the plain rule too.
      decoration: flat
          ? BoxDecoration(border: Border(bottom: BorderSide(color: t.rule)))
          : BoxDecoration(
              color: t.surface,
              border: Border.all(
                  color: failed
                      ? t.critical.withValues(alpha: .34)
                      : t.border),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SizedBox(width: lead, child: mark),
                    const SizedBox(width: 14),
                    Expanded(child: info),
                    if (!compact) ...[
                      const SizedBox(width: 14),
                      trailing,
                    ],
                  ],
                ),
                // Its own line of the grid, under the words: 14 between the
                // two and 2 of its own.
                if (compact)
                  Padding(
                    padding: EdgeInsets.only(left: lead + 14, top: 16),
                    child: Align(
                        alignment: Alignment.centerLeft, child: trailing),
                  ),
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
/// (serif `name` 15, one line) over the sans 12 `--fg-subtle` line, the three
/// centered on one another; no pill. Beneath, while the section is chosen,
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
                            style: KitText.count(context, height: 2)),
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

/// `.proc-error`: a `--rule` above, the detail in the app's words at 14/1.45,
/// an optional §14.2 [failure], then the actions — trailing beside the
/// sentence on a wide row, under it (right-aligned) below the compact width.
/// An import job's strip carries the sentence alone (its controls are the
/// card's [KitProcCard.actions]): with no actions nothing is drawn for them.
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
              style: KitText.said(context, fontSize: 14, height: 1.45)),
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
/// Required parts: a **kind mark** (the 32×40 plate; a shelf's color dot for
/// a shelf task) · the subject [title] over a [detail] line built only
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
/// line) over its file count (sans 12 `--fg-subtle`), then [trailing] (the
/// README chip and the rescan control), and under them [below] (the charter,
/// its editor, a refusal). It drew as a §5.1 card with a folder glyph, a doc
/// count and a row of buttons until F-90 (6).
class KitFolderCard extends StatelessWidget {
  final String title;

  /// Null draws no sub-line — an approval's outcome card (web
  /// `ApprovalOutcome`, `1fr auto`) is its title alone.
  final String? subtitle;
  final List<Widget> trailing;

  /// The row's own control at its far edge ([KitFolderRescan]), which brings
  /// its gap with it.
  final Widget? control;
  final Widget? below;

  const KitFolderCard({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing = const [],
    this.control,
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
          Padding(
            // `.proc-main`'s own 13 under it, inside the row's 12.
            padding: EdgeInsets.only(bottom: flat ? 13 : 0),
            child: Row(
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
                          style: KitText.count(context, height: 2)),
                    ],
                  ],
                ),
              ),
              for (final w in trailing) ...[const SizedBox(width: 14), w],
              ?control,
            ],
          )),
          ?below,
        ],
      ),
    );
  }
}

/// A folder row's *Rescan this folder* (web's `.proc-cancel` around the retry
/// glyph): the glyph at 13 on the row's edge. The 14 before it belong to the
/// control, so a finger has the whole 27 by 32 to land on.
class KitFolderRescan extends StatelessWidget {
  final bool busy;
  final String tooltip;
  final VoidCallback? onPressed;

  const KitFolderRescan(
      {super.key, this.busy = false, required this.tooltip, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: Opacity(
            opacity: onPressed == null ? AppSpacing.heldOpacity : 1,
            child: SizedBox(
              width: 14 + 13,
              height: 32,
              child: Align(
                alignment: Alignment.centerRight,
                child: busy
                    ? KitBusyMark(size: 13, color: t.fgMuted, solo: true)
                    : KitIcon(Icons.refresh, size: 13, color: t.fgMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A folder's README status (web `ReadmeChip`): sans 11/600 at 0.02em in a
/// pill, `2px 8px` around a line of 24, on the status's own ground. An unknown
/// status draws as `pending`, never as its raw token.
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
      decoration: BoxDecoration(color: bg, borderRadius: AppRadius.pillR(28)),
      child: Text(label,
          softWrap: false,
          style: TextStyle(
            fontFamily: AppTheme.fontSans,
            fontSize: 11,
            height: 24 / 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.02 * 11,
            color: fg,
          )),
    );
  }
}
