import 'package:flutter/material.dart' show Icons;
import 'package:flutter/rendering.dart'
    show BoxHitTestEntry, BoxHitTestResult, OverflowBoxFit, RenderProxyBox;
import 'package:flutter/widgets.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_lift.dart';
import 'kit_d_parts.dart' show KitDScope, KitPanelScope;
import 'kit_d_settings.dart' show KitDSet, KitDSetScope;
import 'kit_controls.dart';
import 'kit_shell.dart' show KitGlyph;
import 'kit_text.dart';
import 'kit_underline.dart';
import 'kit_wait.dart';
import 'kit_provider_logo.dart';
import 'kit_busy_mark.dart';
import 'kit_progress.dart';
import 'kit_icon.dart';


/// §4.1 — the list primitive: a bordered surface holding hairline-divided rows.
///
/// The container clips, so the rows' dividers stop at the corners; the last row
/// has no divider.
class KitRowList extends StatelessWidget {
  final List<Widget> rows;

  /// The settings form's list (`.set-rows`) carries `--shadow-1`; the §4.1
  /// source list sits flat. Same container otherwise.
  final bool raised;

  const KitRowList({super.key, required this.rows, this.raised = false});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // Direction D's Settings and Notifications (web `.dp-set .d-main
    // .set-rows`): a ruled register under a 1px `--border` rule — no card,
    // shadow or radius; a `--rule` under every row but the group's last,
    // whose foot the next head's hairline divides.
    if (KitDSetScope.of(context)) {
      return Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: t.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) Container(height: 1, color: t.rule),
              rows[i],
            ],
          ],
        ),
      );
    }
    // Flat inside a §28 panel (web `.d-pnl :is(.set-rows, .set-row)`).
    if (KitPanelScope.of(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 18),
            rows[i],
          ],
        ],
      );
    }
    return ClipRRect(
      borderRadius: AppRadius.mdR,
      child: Container(
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: AppRadius.mdR,
          border: Border.all(color: t.border),
          boxShadow: raised ? AppShadows.s1 : null,
        ),
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) Container(height: 1, color: t.rule),
              rows[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// §4.1 — one row: **[cover lead · title + subtitle · count · date]**.
class KitSourceRow extends StatefulWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final String? count;
  final String? date;
  final VoidCallback? onTap;

  /// The unread dot beside the title. Unread is **`view_count == 0`** and
  /// nothing else (`screens/sources.md` §Unread) — never chunk coverage, which
  /// is a per-row query and a different claim besides.
  final bool unread;

  /// Per-source affordances, after the date. The row keeps its anatomy: this
  /// is the overflow that hangs off it, not a fifth column of content.
  final Widget? trailing;

  /// A trailing cluster too wide to share a phone's row with the text — an
  /// import row's View · Import again · status, say. Below the compact width it
  /// drops **under the title**, into the text column (web `.proc-actions {
  /// grid-column: 2 }` at ≤720), rather than taking the title's width: beside
  /// two actions and a glyph a filename broke as `taxes.pd` / `f` (F-45).
  ///
  /// The same adaptation a setting row's control strip already makes at the
  /// same breakpoint (`CLAUDE.md` §Composition deviations). A `Row` that
  /// cannot fit does not shrink — it paints the striped bar and clips whatever
  /// is last, which here was the reader's only way back from a failed source.
  final bool wideTrailing;

  const KitSourceRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.count,
    this.date,
    this.onTap,
    this.unread = false,
    this.trailing,
    this.wideTrailing = false,
  });

  @override
  State<KitSourceRow> createState() => _KitSourceRowState();
}

class _KitSourceRowState extends State<KitSourceRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // Below the compact breakpoint the row's four trailing columns do not fit
    // — with a count, a date AND an affordance it overflowed by 45px on a
    // phone, which paints the yellow-and-black bars over the content and is a
    // layout error, not a squeeze. The count is the one that goes, as the
    // reference's does (app-responsive.css: `.src-row .count { display:
    // none }`): the subtitle already says `N passages`, and moving it under
    // the subtitle drew that figure a second time as a lone third line.
    // At 768, not web's 680 — CLAUDE.md §Composition deviations.
    final compact =
        MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
    final stackTrailing = compact && widget.wideTrailing;
    return MouseRegion(
      cursor: widget.onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          color: _hover && widget.onTap != null
              ? t.hover
              : const Color(0x00000000),
          padding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              if (widget.leading != null) ...[
                widget.leading!,
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.serif(
                              SerifRole.name,
                              t,
                              fontSize: 17,
                              height: 22 / 17,
                              color: t.fg,
                            ),
                          ),
                        ),
                        if (widget.unread) ...[
                          const SizedBox(width: 7),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: t.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (widget.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTheme.fontSans,
                          fontSize: 12,
                          color: t.fgMuted,
                        ),
                      ),
                    ],
                    if (stackTrailing && widget.trailing != null) ...[
                      const SizedBox(height: 6),
                      widget.trailing!,
                    ],
                  ],
                ),
              ),
              if (widget.count != null && !compact) ...[
                const SizedBox(width: 14),
                Text(widget.count!,
                    style: KitText.count(context, color: t.fgMuted)),
              ],
              if (widget.date != null) ...[
                const SizedBox(width: 14),
                SizedBox(
                  width: 64,
                  child: Text(
                    widget.date!,
                    textAlign: TextAlign.right,
                    style: KitText.count(context),
                  ),
                ),
              ],
              if (widget.trailing != null && !stackTrailing) ...[
                const SizedBox(width: 6),
                widget.trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The event families a timeline node can carry. The colour names the family;
/// it is not decoration.
/// The four family colours §4.2 names, plus the two severity tones that
/// **override** a family (4.21.0, ADR-057): a feed whose job is to surface
/// failures cannot draw one in its family's colour.
enum KitNodeTone { accent, sage, plum, ink, warning, critical }

/// §4.2 — the activity timeline.
///
/// A continuous 1px **spine** runs behind the whole list, with a 32px surface
/// **node** per row sitting on it. The `-12px` inset is carried by **every
/// row**, linked or not, so the dividers stay one width and only the hover fill
/// distinguishes a row that leads somewhere.
class KitTimeline extends StatelessWidget {
  final List<Widget> rows;

  const KitTimeline({super.key, required this.rows});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // The rows carry `margin: 0 -12px`: each is 24 wider than the list and
    // starts 12 before it, so its 12 of padding puts the node FLUSH with the
    // list's edge and the spine at 15 runs through the nodes' centres. Without
    // the inset the spine ran along the nodes' left edges (F-79 (5)). Drawn
    // as an overflow of the list's own width, centred; the 12 either side is
    // paint (divider and hover), not a tap target.
    return LayoutBuilder(
      builder: (context, c) => Stack(
        children: [
          Positioned(
            left: 15,
            top: 6,
            bottom: 6,
            child: Container(width: 1, color: t.rule),
          ),
          OverflowBox(
            fit: OverflowBoxFit.deferToChild,
            minWidth: c.maxWidth + 24,
            maxWidth: c.maxWidth + 24,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Container(height: 1, color: t.rule),
                  rows[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// §4.2 — one timeline row: node · `[chip · subject]` over a detail line ·
/// trailing timestamp.
///
/// A row that leads somewhere is a link whose affordance is **deliberately
/// quiet** — the feed is a record first, so it reads as a row until hovered.
class KitTimelineRow extends StatefulWidget {
  final IconData icon;
  final KitNodeTone tone;

  /// What happened, a small label: *Indexed*.
  final String chip;
  final String subject;

  /// The optional third part of the line — the subject as its object, §33's
  /// Cover lead at 22 (ADR-306). `[chip · subject · cover]` is the whole
  /// anatomy; the cover is optional, its **position** is not.
  final Widget? cover;
  final String? detail;
  final String time;
  final VoidCallback? onTap;

  /// §4.2's optional part, **action** (2026-10-14; activity.md §Where a row
  /// leads): one action beneath the detail line, in the body column — with
  /// its §14.2 line under it. The row still leads where it led: a tap on the
  /// action is the action's (the innermost gesture wins), and a tap anywhere
  /// else on the row is the row's. Web `.act-acts` over `.act-row-cover`.
  final Widget? action;

  /// A running event: adds the pulsing ring **and the running label**.
  /// Both are suppressed under `prefers-reduced-motion`; the label stays, it
  /// just stops animating — the fact that something is in progress is
  /// information, not decoration.
  final bool live;

  const KitTimelineRow({
    super.key,
    required this.icon,
    this.tone = KitNodeTone.ink,
    required this.chip,
    required this.subject,
    this.cover,
    this.detail,
    required this.time,
    this.onTap,
    this.action,
    this.live = false,
  });

  @override
  State<KitTimelineRow> createState() => _KitTimelineRowState();
}

class _KitTimelineRowState extends State<KitTimelineRow>
    with SingleTickerProviderStateMixin {
  bool _hover = false;
  AnimationController? _pulse;

  @override
  void initState() {
    super.initState();
    if (widget.live) {
      _pulse = AnimationController(
          vsync: this, duration: const Duration(milliseconds: 1800))
        ..repeat();
    }
  }

  @override
  void dispose() {
    _pulse?.dispose();
    super.dispose();
  }

  Color _toneColor(Tokens t) => switch (widget.tone) {
        KitNodeTone.accent => t.toneAccent,
        KitNodeTone.sage => t.toneSage,
        KitNodeTone.plum => t.tonePlum,
        KitNodeTone.ink => t.toneInk,
        KitNodeTone.warning => t.warning,
        KitNodeTone.critical => t.critical,
      };


  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final compact =
        MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
    // Direction D (`screens/activity.md` §Composition; web `.dp-act`): the
    // subject in serif 16.5/23.
    final d = KitDScope.of(context);
    final timeStyle = KitText.count(context, height: 1.5);
    // A live node is plum whatever family it belongs to, and borders in plum
    // too: "running" outranks the family for as long as it lasts.
    final nodeColor = widget.live ? t.tonePlum : _toneColor(t);

    Widget node = Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: t.surface,
        shape: BoxShape.circle,
        // A severity node borders in its own colour too, like a live one: the
        // 15px glyph alone is a small target for the one thing on the row the
        // reader most needs to catch (web `.act-node.critical`).
        border: Border.all(
          color: widget.live ||
                  widget.tone == KitNodeTone.critical ||
                  widget.tone == KitNodeTone.warning
              ? nodeColor
              : t.border,
        ),
        boxShadow: AppShadows.s1,
      ),
      child: KitIcon(widget.icon, size: 15, color: nodeColor),
    );

    if (widget.live && !reduceMotion && _pulse != null) {
      node = Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          AnimatedBuilder(
            animation: _pulse!,
            builder: (context, _) {
              final v = _pulse!.value;
              return Opacity(
                opacity: v < 0.7 ? (0.55 * (1 - v / 0.7)) : 0,
                child: Transform.scale(
                  scale: 0.85 + v * 0.4,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: nodeColor, width: 1.5),
                    ),
                  ),
                ),
              );
            },
          ),
          node,
        ],
      );
    }

    return MouseRegion(
      cursor: widget.onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        // §49's row face: while it is up the row takes the surface and casts
        // the lift shadow, a card lifted out of the feed.
        child: KitLift(
          face: KitLiftFace.row,
          radius: AppRadius.smR,
          enabled: widget.onTap != null,
          child: Container(
          decoration: BoxDecoration(
            color: _hover && widget.onTap != null
                ? t.hover
                : const Color(0x00000000),
            borderRadius: AppRadius.smR,
          ),
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 32, child: Center(child: node)),
              const SizedBox(width: AppSpacing.s4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 9,
                        runSpacing: 4,
                        children: [
                          Text(widget.chip,
                              style: KitText.labelSmall(context, color: t.fgSubtle)),
                          Text(
                            widget.subject,
                            style: (d
                                    ? AppTheme.serif(SerifRole.title, t,
                                        fontSize: 16.5, height: 23 / 16.5)
                                    : const TextStyle(
                                        fontFamily: AppTheme.fontSans,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600))
                                .copyWith(
                              color: t.fg,
                              decoration: _hover && widget.onTap != null
                                  ? TextDecoration.underline
                                  : null,
                              decorationColor: t.linkDecor,
                            ),
                          ),
                          if (widget.cover != null) widget.cover!,
                          if (widget.live)
                            _RunningLabel(
                              color: nodeColor,
                              animate: !reduceMotion,
                            ),
                        ],
                      ),
                      if (widget.detail != null) ...[
                        const SizedBox(height: 3),
                        Text(widget.detail!,
                            style: TextStyle(
                              fontFamily: AppTheme.fontSans,
                              fontSize: 13,
                              height: 1.5,
                              color: t.fgMuted,
                            )),
                      ],
                      // `.act-acts { margin-top: 10px }`.
                      if (widget.action != null) ...[
                        const SizedBox(height: 10),
                        widget.action!,
                      ],
                      // Below the compact width the time drops to its own line
                      // in column 2. The inset and the divider width do not
                      // change with it.
                      if (compact) ...[
                        const SizedBox(height: 2),
                        Text(widget.time, style: timeStyle),
                      ],
                    ],
                  ),
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: AppSpacing.s4),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(widget.time, style: timeStyle),
                ),
              ],
            ],
          ),
        ),
        ),
      ),
    );
  }
}

/// The running label beside a live event's subject: three pulsing dots and the
/// words, a label at the node's plum.
///
/// It is a **required part** of a running row (`component-kit.md` §4.2), not an
/// animation for its own sake: the pulsing node says *something* is live, and
/// only this label says which row it is.
class _RunningLabel extends StatefulWidget {
  final Color color;
  final bool animate;

  const _RunningLabel({required this.color, required this.animate});

  @override
  State<_RunningLabel> createState() => _RunningLabelState();
}

class _RunningLabelState extends State<_RunningLabel>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _c = AnimationController(
          vsync: this, duration: const Duration(milliseconds: 1200))
        ..repeat();
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  /// The web's `act-dot`: 0.25 → 1 → 0.25 over the cycle, each dot 0.2s behind
  /// the one before it.
  double _opacity(int i) {
    if (_c == null) return 0.35;
    final phase = (_c!.value - i * (0.2 / 1.2)) % 1.0;
    final wave = phase < 0.5 ? phase * 2 : (1 - phase) * 2;
    return 0.25 + 0.75 * wave;
  }

  @override
  Widget build(BuildContext context) {
    final dots = _c == null
        ? _dots()
        : AnimatedBuilder(animation: _c!, builder: (context, _) => _dots());
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dots,
        const SizedBox(width: 6),
        Text('in progress',
            style: KitText.label(context, color: widget.color)),
      ],
    );
  }

  Widget _dots() => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Opacity(
              opacity: _opacity(i),
              child: Container(
                width: 4,
                height: 4,
                decoration:
                    BoxDecoration(color: widget.color, shape: BoxShape.circle),
              ),
            ),
          ],
        ],
      );
}

/// How a [KitSettingRow] stands: a setting on its page, or in *What can I
/// add?* a kind of source beside its cover ([kind], web `.si-row`) and a
/// special case, words alone ([special], web `.si-special-row`).
enum KitSettingFace { setting, kind, special }

/// The setting row (`screens/notifications.md` §Composition, `.set-row`):
/// **icon plate · title + description · trailing control**, inside a
/// [KitRowList]. Padding `18px 20px`, gap 18; the plate is 38px on
/// `--accent-soft` with the icon at `--accent`; title sans 14.5/600, description
/// sans 13 `--fg-muted` 3px below; [below] is the row's own control strip
/// (a level picker), 8px under the description and aligned with the title.
///
/// The description slot is where a channel that **cannot deliver says so**
/// (no permission, no key) — never a silent enabled row.
class KitSettingRow extends StatelessWidget {
  final IconData icon;

  /// Replaces the icon plate — the account row's avatar.
  final Widget? leading;
  final String title;

  /// Beside the title, in the description role — "(paused)".
  final String? titleNote;
  final String? description;

  /// A second paragraph in the description role, 3 under the first (web's
  /// second `.set-row-desc`): the generative-AI switch's caption while off.
  final String? caption;
  final Widget? below;

  /// A §12 notice about the whole row (web `.set-row-notice`, the Plan row's
  /// limit): the row's full width, from the plate's edge, 18 under the row —
  /// never in the text column, where [below]'s strips sit.
  final Widget? notice;
  final List<Widget> trailing;

  /// A trailing control too wide to share a phone's row with the text — a
  /// three-way segmented control. Below the compact width it drops under
  /// the main column on the trailing edge, the reference's `.set-row`
  /// wrap at 640; a switch or a link stays beside the text.
  final bool wideControl;

  /// D's register centres the plate and the control on the text (`.set-row
  /// {align-items: center}`) except where the row holds a strip of its own
  /// (`alignItems: flex-start`: the Summary style, a channel, a provider).
  /// Null: top-aligned exactly when [below] is given. Before D, always top.
  final bool? alignTop;

  /// How the row stands: a setting's, or one of *What can I add?*'s.
  final KitSettingFace face;

  const KitSettingRow({
    super.key,
    required this.icon,
    this.leading,
    required this.title,
    this.titleNote,
    this.description,
    this.caption,
    this.below,
    this.notice,
    this.trailing = const [],
    this.wideControl = false,
    this.alignTop,
    this.face = KitSettingFace.setting,
  });

  /// `.si-row` and `.si-special-row`: the lead at the top of the words, or
  /// none; the name over what it says, the page's own padding round them.
  Widget _told(BuildContext context) {
    final t = Tokens.of(context);
    final special = face == KitSettingFace.special;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: special
              ? AppTheme.serif(SerifRole.title, t,
                  fontSize: 14, height: 24 / 14, color: t.fg)
              : AppTheme.sans(
                  fontSize: 13.5,
                  height: 24 / 13.5,
                  fontWeight: FontWeight.w600,
                  color: t.fg),
        ),
        if (description != null) ...[
          const SizedBox(height: 2),
          Text(description!,
              style: KitText.note(context).copyWith(height: 1.45)),
        ],
      ],
    );
    if (leading == null || special) return words;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: leading),
        const SizedBox(width: 11),
        Expanded(child: words),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (face != KitSettingFace.setting) return _told(context);
    final t = Tokens.of(context);
    // Below 768 a [wideControl] drops under the main column (the web wraps
    // `.set-row` at 640). Recorded in CLAUDE.md §Composition deviations with
    // the other stacks at this breakpoint.
    final compact =
        MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
    // Direction D's Settings and Notifications (web `.dp-set .d-main
    // .set-row*`): the title serif `title` 18/24, the description sans 13/19 at
    // most 64ch, the row `18px 0` — the plate, the gap and the control as
    // before.
    final d = KitDSetScope.of(context);
    final descStyle = d
        ? KitDSet.desc(context)
        : TextStyle(
            fontFamily: AppTheme.fontSans,
            fontSize: 13,
            height: 1.45,
            color: t.fgMuted,
          );
    Widget desc(String text) => d
        ? ConstrainedBox(
            constraints: BoxConstraints(maxWidth: KitDSet.descMax(context)),
            child: Text(text, style: descStyle),
          )
        : Text(text, style: descStyle);
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            text: title,
            style: d
                ? KitDSet.title(context)
                : TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: t.fg,
                  ),
            children: [
              if (titleNote != null)
                TextSpan(
                  text: '  $titleNote',
                  // In D the note inherits the title's weight in the
                  // description's face (`.set-row-desc` inside the title).
                  style: d
                      ? descStyle.copyWith(fontWeight: FontWeight.w600)
                      : descStyle,
                ),
            ],
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: 3),
          desc(description!),
        ],
        if (caption != null) ...[
          const SizedBox(height: 3),
          desc(caption!),
        ],
        // In the text column at every width (`.set-row-main` holds the level
        // picker on web, phone included): beside the icon column, where on a
        // phone its track wraps into a 2×2 block. It took the whole row width
        // under the plate below 768 (F-90 (1)).
        if (below != null) ...[
          const SizedBox(height: AppSpacing.s2),
          below!,
        ],
      ],
    );
    final stackTrailing = compact && wideControl && trailing.isNotEmpty;
    // In D the cluster is bounded (a Wrap under a 360 cap): a §14.1 block in
    // it — the Plan row's, the generative-AI switch's — fills the width it is
    // given, and a Row hands its children none.
    final Widget controls = d
        ? ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Wrap(
              spacing: AppSpacing.s2,
              runSpacing: AppSpacing.s2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: trailing,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < trailing.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.s2),
                trailing[i],
              ],
            ],
          );
    // Inside a §28 panel: no inset and no icon plate (web `.d-pnl
    // .set-row-ico { display: none }`, `.d-pnl .set-row { padding: 0 }`).
    final panel = KitPanelScope.of(context);
    final top = !d || (alignTop ?? below != null);
    return Padding(
      padding: panel
          ? EdgeInsets.zero
          : (d
                ? const EdgeInsets.symmetric(vertical: 18)
                : const EdgeInsets.symmetric(horizontal: 20, vertical: 18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment:
                top ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              if (!panel) ...[
              leading ??
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    // A vendor's mark sits on `.set-row-ico.provider`'s plate:
                    // white with the border under a colour mark; under a mono
                    // one it follows the page in dark mode (ADR-213).
                    decoration: KitProviderLogo.providerOf(icon) != null
                        ? BoxDecoration(
                            color: KitProviderLogo.plateColor(
                                context, KitProviderLogo.providerOf(icon)),
                            borderRadius: AppRadius.smR,
                            border: Border.all(color: t.border),
                          )
                        : BoxDecoration(
                            color: t.accentSoft,
                            borderRadius: AppRadius.smR,
                          ),
                    child: KitGlyph(icon, size: 18, color: t.accent),
                  ),
              const SizedBox(width: 18),
              ],
              Expanded(child: main),
              if (trailing.isNotEmpty && !stackTrailing) ...[
                const SizedBox(width: 18),
                controls,
              ],
            ],
          ),
          if (stackTrailing) ...[
            const SizedBox(height: AppSpacing.s3),
            Align(alignment: Alignment.centerRight, child: controls),
          ],
          // `.set-row-notice`: the row's own 18 below, then the notice, then
          // the row's bottom inset as its margin.
          if (notice != null) ...[
            const SizedBox(height: 18),
            notice!,
          ],
        ],
      ),
    );
  }
}

/// A row cell that is not a setting — the "Loading…" line, or a §14.2
/// rejection standing in for the list (INV-24). Same `18px 20px` inset as
/// [KitSettingRow], so the list keeps its rhythm whatever it holds.
class KitRowSlot extends StatelessWidget {
  final Widget child;

  const KitRowSlot({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
        // D's register has no row inset (`.dp-set .d-main .set-row`).
        padding: KitDSetScope.of(context)
            ? const EdgeInsets.symmetric(vertical: 18)
            : const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: child,
      );
}


/// A quiet text action's touch area (web pads `.lx-act` and `.set-link` 12
/// above and below under a coarse pointer and takes it back as margin):
/// [child] keeps its own size in the layout and answers a touch up to [by]
/// past its top and its foot. The outermost widget of the action, and again of
/// the line that holds several: a box asks nothing of a touch outside itself,
/// and where such a line wraps, the action a touch is ON has to answer before
/// the one under it that only reaches so far.
class KitReach extends SingleChildRenderObjectWidget {
  final double by;

  const KitReach({super.key, this.by = 12, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderReach(by);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderReach).by = by;
}

class _RenderReach extends RenderProxyBox {
  _RenderReach(this.by);
  double by;

  /// While a line asks which of its actions the touch is on, none reaches.
  static bool _on = false;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final by = _on ? 0.0 : this.by;
    final reach = Rect.fromLTRB(0, -by, size.width, size.height + by);
    if (size.isEmpty || !reach.contains(position)) return false;
    // Inside the child, or the child would refuse it.
    final at = Offset(position.dx, position.dy.clamp(0, size.height - 0.5));
    if (!_isOn(result, at) && !hitTestChildren(result, position: at)) {
      return false;
    }
    result.add(BoxHitTestEntry(this, at));
    return true;
  }

  bool _isOn(BoxHitTestResult result, Offset at) {
    if (_on) return false;
    _on = true;
    try {
      return hitTestChildren(result, position: at);
    } finally {
      _on = false;
    }
  }
}

/// The setting row's trailing link (`.set-link`): sans 13.5 at `--fg-muted`,
/// underlined in `--link-decor`, with a 14px trailing chevron; 13 inside a
/// connected service's scope ([KitCloudScope]). It leads to the screen that
/// owns the setting; a row whose control is a whole screen takes this rather
/// than a button. Held — waiting, or with nothing to follow — it is itself at
/// `--held-opacity`, with no hover and a plain cursor (`.set-link:disabled`).
///
/// `icon: null` is the bare underlined link the reference uses where the target
/// is not another screen — onboarding's "Skip setup" and its summary's
/// "Add more" both leave, but neither goes onward.
class KitSettingLink extends StatefulWidget {
  final String label;

  /// Null is a link that cannot be followed right now — its own write in
  /// flight, or the folder a breadcrumb is already on — and it is drawn HELD,
  /// as a waiting one is: the reference's `.set-link:disabled` (web
  /// `03c8f27`). Until then both clients drew a held link exactly as a live
  /// one, and only a suffix, when there was one, said it waited.
  final VoidCallback? onTap;
  final IconData? icon;

  /// §6.1 Waiting (4.107.0, ADR-140): seconds left on a cooldown this link's
  /// request was refused with. Above zero it cannot be followed and its label
  /// carries ` · m:ss`; zero is the link as it always was.
  final int wait;

  /// §6.1 Busy (ADR-237): this link's own request is in flight. Held, with the
  /// busy mark before its label.
  final bool busy;

  /// The ink of the ground it stands on (`.import-reconnect .set-link`);
  /// `--fg-muted` where the ground is the page.
  final Color? ink;

  /// A smaller link inside a row (a folder's *What's in here?* is 12).
  final double? fontSize;

  const KitSettingLink(this.label,
      {super.key,
      this.onTap,
      this.icon = Icons.chevron_right,
      this.wait = 0,
      this.busy = false,
      this.ink,
      this.fontSize});

  @override
  State<KitSettingLink> createState() => _KitSettingLinkState();
}

class _KitSettingLinkState extends State<KitSettingLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // Held (§6.1, ruled 2026-10-13): waiting out a cooldown, or nothing to
    // follow — the whole link at the token in its own colours, a plain cursor
    // and no hover (`.set-link:disabled`). It had been the quiet text tier, a
    // colour change no other control used. Still underlined, because it is
    // still the control that acts at zero.
    final held = widget.wait > 0 || widget.onTap == null || widget.busy;
    final onTap = held ? null : widget.onTap;
    final color =
        widget.ink ?? (_hover && !held ? t.accentText : t.fgMuted);
    final size = widget.fontSize ??
        (KitCloudScope.maybeOf(context) != null ? 13.0 : 13.5);
    return KitReach(
      child: MouseRegion(
        cursor: held ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: onTap,
          child: Opacity(
            opacity: held ? AppSpacing.heldOpacity : 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                KitUnderline(
                  color: t.linkDecor,
                  child: kitWaitLabel(widget.label, widget.wait,
                      style: TextStyle(
                        fontFamily: AppTheme.fontSans,
                        fontSize: size,
                        color: color,
                      )),
                ),
                // §6.1 Busy: after the label, in a trailing glyph's place.
                if (widget.busy)
                  KitBusyMark(size: size, color: color)
                else if (widget.icon != null) ...[
                  const SizedBox(width: 5),
                  KitIcon(widget.icon, size: 14, color: color),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The account row's avatar (`.set-avatar`): a 40px chrome disc carrying the
/// reader's initials in sans 14/600 at `--chrome-fg`.
class KitAvatarPlate extends StatelessWidget {
  final String initials;

  const KitAvatarPlate(this.initials, {super.key});

  /// `Ada Lovelace` → `AL`; `ada@example.test` → `AD`; nothing → `?`.
  static String initialsOf(String? name) {
    final parts = (name ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      final p = parts.first;
      return p.substring(0, p.length < 2 ? p.length : 2).toUpperCase();
    }
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: t.chrome, shape: BoxShape.circle),
      child: Text(initials,
          style: AppTheme.sans(
              fontSize: 14, fontWeight: FontWeight.w600, color: t.chromeFg)),
    );
  }
}

/// A note in a row's description role on a sunken ground — the composed
/// summary instruction, shown rather than hidden (settings.md §Simple
/// controls). `--surface-sunken` takes `--fg-muted` (ADR-073).
class KitSunkenNote extends StatelessWidget {
  final String text;
  final bool italic;

  const KitSunkenNote(this.text, {super.key, this.italic = true});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: AppRadius.smR,
      ),
      child: Text(text,
          style: TextStyle(
            fontFamily: AppTheme.fontSans,
            fontSize: 13,
            height: 1.45,
            fontStyle: italic ? FontStyle.italic : FontStyle.normal,
            color: t.fgMuted,
          )),
    );
  }
}

/// A row's own line of quiet copy — a schedule sentence, a saved outcome —
/// in the description role.
class KitRowNote extends StatelessWidget {
  final String text;

  const KitRowNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(text,
      style: KitDSetScope.of(context)
          ? KitDSet.desc(context)
          : TextStyle(
              fontFamily: AppTheme.fontSans,
              fontSize: 13,
              height: 1.45,
              color: Tokens.of(context).fgMuted,
            ));
}

/// The build stamp that closes Settings (`BuildStamp.jsx`): the small label at
/// 1.7, saying which contract this client is pinned to.
class KitBuildStamp extends StatelessWidget {
  final String contract;
  final String platform;

  const KitBuildStamp({super.key, required this.contract, required this.platform});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final rest = KitText.labelSmall(context, color: t.fgSubtle)
        .copyWith(height: 1.7);
    final strong = TextStyle(fontWeight: FontWeight.w700, color: t.fgMuted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 4),
      child: Text.rich(
        TextSpan(
          style: rest,
          children: [
            const TextSpan(text: 'Contract '),
            TextSpan(text: contract, style: strong),
            const TextSpan(text: ' · client '),
            TextSpan(text: platform, style: strong),
          ],
        ),
      ),
    );
  }
}

/// What a run of onboarding has added (`.ob-added`; onboarding.md, F-190): a
/// box on `--surface` (1px `--border`, `--r-md`) whose HEAD says what it
/// counts — [label] in the `label` role and [total] beside it at
/// `--accent-text`, on `--surface-sunken` over a `--rule` — then the [rows]
/// it counts, a `--rule` between each. The caller draws it only when there is
/// a row: a count over nothing stands for nothing.
class KitAddedList extends StatelessWidget {
  final String label;
  final String total;
  final List<Widget> rows;

  const KitAddedList({
    super.key,
    required this.label,
    required this.total,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.mdR,
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: t.surfaceSunken,
              border: Border(bottom: BorderSide(color: t.rule)),
            ),
            child: Row(
              children: [
                Text(label, style: KitText.label(context)),
                const Spacer(),
                Text(total,
                    style: KitText.count(context, color: t.accentText)),
              ],
            ),
          ),
          for (var i = 0; i < rows.length; i++)
            DecoratedBox(
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : Border(top: BorderSide(color: t.rule)),
              ),
              child: rows[i],
            ),
        ],
      ),
    );
  }
}

/// One thing a run added (`.ob-urow`): its [cover] (§33 Cover lead, 30), the
/// [name] (sans 13.5/500, one line), the [sub] line saying where it stands
/// (sans 12 `--fg-muted`), §50's progress while it uploads — [progress] is the
/// client's own measured PUT, and null is the quill crossing — and the state
/// pill (§6.3: *Added* on the positive chip, *Uploading* / *Failed* sunken).
/// No remove: web's has none.
class KitAddedRow extends StatelessWidget {
  final Widget cover;
  final String name;
  final String sub;
  final String state;
  final bool ready;
  final bool uploading;
  final double? progress;

  const KitAddedRow({
    super.key,
    required this.cover,
    required this.name,
    required this.sub,
    required this.state,
    this.ready = false,
    this.uploading = false,
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          cover,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitText.ui(context, weight: FontWeight.w500)
                        .copyWith(fontSize: 13.5)),
                const SizedBox(height: 1),
                Text(sub, style: KitText.small(context)),
                if (uploading) ...[
                  const SizedBox(height: 6),
                  KitProgress(value: progress),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          KitStatusPill(state, positive: ready),
        ],
      ),
    );
  }
}
