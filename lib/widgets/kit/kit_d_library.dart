// The Library's and Add a source's own D parts (screens/sources.md
// §Composition; web `pages/SourcesBrowse.jsx`, `pages/AddSource.jsx`,
// `pages/sources/intake.jsx`, `pages/sources/proc.jsx` + `styles/
// app-library.css`): the cloud notices, the service rows, the processing rows
// and arrivals, the Shelf facet, the jump letters. A page file never styles
// its own type or spacing (ADR-041), so a part only these pages draw still
// lives in the kit.

import 'dart:math' as math;

import 'package:flutter/material.dart'
    show
        Icons,
        InputBorder,
        InputDecoration,
        TextField,
        TextInputAction,
        TextInputType;
import 'package:flutter/widgets.dart';

import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_lift.dart';
import 'kit_controls.dart' show KitProcTone;
import 'kit_d_frame.dart' show KitSheetScope;
import 'kit_d_home.dart' show KitHxLink;
import 'kit_d_parts.dart';
import 'kit_d_shelf.dart' show KitShelfRow, KitShelfRows;
import 'kit_provider_logo.dart';
import 'kit_shell.dart' show KitGlyph;
import 'kit_wait.dart' show kitWaitLabel;
import 'kit_busy_mark.dart';
import 'kit_progress.dart';
import 'kit_icon.dart';

// ── The cloud notices (`.lx-notices`, `.lx-notice`) ─────────────────────────

/// One cloud notice: a sentence on a 2px rule — `--positive`, or `--accent`
/// for a reason banner ([warn]) — set in the standfirst's italic serif
/// (17/26 `--fg-lede`), with a trailing *Dismiss* where it can be dismissed.
/// [status] announces it (the claim in flight).
class KitLibNotice extends StatelessWidget {
  final String text;
  final bool warn;
  final bool status;
  final VoidCallback? onDismiss;

  const KitLibNotice(
    this.text, {
    super.key,
    this.warn = false,
    this.status = false,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final sentence = Text(
      text,
      style: AppTheme.serif(
        SerifRole.aside,
        t,
        fontSize: 17,
        height: 26 / 17,
        fontStyle: FontStyle.italic,
        color: t.fgLede,
      ),
    );
    final dismiss = onDismiss == null
        ? null
        : KitHxLink('Dismiss', onTap: onDismiss);
    return Semantics(
      liveRegion: status,
      container: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 2, 0, 2),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: warn ? t.accent : t.positive, width: 2),
          ),
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            // `flex: 1 1 320px` beside the link: the link takes the next line
            // once the sentence would fall under 320.
            if (dismiss == null) return sentence;
            if (c.maxWidth >= 320 + 18 + 72) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: sentence),
                  const SizedBox(width: 18),
                  dismiss,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [sentence, const SizedBox(height: 6), dismiss],
            );
          },
        ),
      ),
    );
  }
}

/// The notices strip between the masthead and the grid: 24 above the first,
/// 16 apart; with nothing to say it takes no room.
class KitLibNotices extends StatelessWidget {
  final List<Widget> children;
  const KitLibNotices({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 24 : 16),
            child: children[i],
          ),
      ],
    );
  }
}

/// `.lx-note` — a calm line under a part (a disconnect's outcome, a
/// playlist's measured count): sans 12.5/18 `--fg-muted`, 10 above.
class KitLibNote extends StatelessWidget {
  final String text;
  final bool status;
  const KitLibNote(this.text, {super.key, this.status = true});

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: status,
    child: Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AppTheme.fontSans,
          fontSize: 12.5,
          height: 18 / 12.5,
          color: Tokens.of(context).fgMuted,
        ),
      ),
    ),
  );
}

// ── The row's quiet actions (`.lx-act`) ─────────────────────────────────────

/// A processing row's or a service row's action as quiet underlined text:
/// sans 12.5/18 `--fg-muted`, underlined `--border-strong`; [strong] (Retry,
/// Index it anyway, Connect) in `--fg` 500 underlined `--link-decor`. Hover
/// `--fg`; held at `--held-opacity` while [onTap] is null or [wait] runs, the
/// wait's ` · m:ss` after the label (§6.1).
class KitLibAct extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool strong;
  final int wait;

  /// §6.1 Busy (ADR-237): this control's own request is in flight.
  final bool busy;

  const KitLibAct(
    this.label, {
    super.key,
    this.onTap,
    this.icon,
    this.strong = false,
    this.wait = 0,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final held = onTap == null || wait > 0 || busy;
    return Opacity(
      opacity: held ? AppSpacing.heldOpacity : 1,
      child: KitDTap(
        lift: KitLiftFace.type,
        label: label,
        enabled: !held,
        onTap: held ? null : onTap,
        builder: (context, hover, focus) {
          final fg = strong || hover ? t.fg : t.fgMuted;
          final line = strong || hover ? t.linkDecor : t.borderStrong;
          // Its own width, never the line's: a Container with an alignment
          // fills what it is given, so in a phone's KitLibActs (a Wrap) each
          // action took a whole line and the row stacked them (F-207's
          // retry-wait pair; web runs them in one row).
          return Container(
            constraints: const BoxConstraints(minHeight: 24),
            decoration: focus
                ? BoxDecoration(
                    border: Border.all(color: t.accent, width: 2),
                    borderRadius: BorderRadius.circular(3),
                  )
                : null,
            // In a narrow arrival the label takes a second line, as web's
            // wraps: three covers to a row, *Index it anyway* lost its last
            // word. Beside a service row it takes its own width.
            child: LayoutBuilder(
              builder: (context, c) {
                final text = kitWaitLabel(
                  label,
                  wait,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 12.5,
                    height: 18 / 12.5,
                    fontWeight: strong ? FontWeight.w500 : FontWeight.w400,
                    color: fg,
                    decoration: TextDecoration.underline,
                    decorationColor: line,
                  ),
                );
                return Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                        KitGlyph(icon!, size: 13, color: fg),
                        const SizedBox(width: 5),
                      ],
                    c.maxWidth.isFinite ? Flexible(child: text) : text,
                    if (busy) KitBusyMark(size: 13, color: fg),
                  ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// `.lx-acts` — a row's actions, wrapping `4px 14px` (an arrival's `2px 12px`).
class KitLibActs extends StatelessWidget {
  final List<Widget> children;
  final bool tight;
  final WrapAlignment alignment;

  const KitLibActs({
    super.key,
    required this.children,
    this.tight = false,
    this.alignment = WrapAlignment.start,
  });

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: alignment,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: tight ? 12 : 14,
    runSpacing: tight ? 2 : 4,
    children: children,
  );
}

// ── Correspondence: the services (`.lx-svc`) ────────────────────────────────

/// One service that sends the library volumes: its mark on a white plate (32,
/// `--r-c-32`), its name (serif 16/21), the [account] — or *Connected* while
/// none is stored — with a `--positive` dot in `--positive-text`, or its
/// [line] (sans 12/17 `--fg-muted`), and one quiet [action] (kit §5.1, "the
/// account or the invitation", 5.46.0, ADR-201). A refused connect
/// ([failure], §14.2) runs under the name.
///
/// The camera roll's row (sources.md §Camera roll, the first in
/// Correspondence on a client with a photo library) is the same row with a
/// [glyph] in place of a vendor's [provider] mark — on the prototype's plate
/// (`.lx-svc-logo`: `--surface` inside a 1px `--border`, the glyph 17 in
/// `--fg`; F-146) — a [critical] line (`--critical-text`) where a failure
/// stands, no [line] where its store could not be read ([failure] says so),
/// and [on] (`.lx-svc.on`): its own line after the `--positive` dot, in
/// `--positive-text`, while it is looking, waiting or on.
class KitServiceRow extends StatelessWidget {
  final String? provider;
  final IconData? glyph;
  final String name;
  final String? line;

  /// The connected account (`provider_email`), drawn in place of *Connected*.
  final String? account;
  final bool connected;

  /// A connected service whose sign-in has expired (`reconnect_required`,
  /// 5.59.0, ADR-213; web `.lx-svc.on.expired`): *Sign-in expired* in place of
  /// the account, its dot and its words in `--warning`.
  final bool expired;
  final bool on;
  final bool critical;
  final Widget? action;
  final Widget? failure;

  const KitServiceRow({
    super.key,
    this.provider,
    this.glyph,
    required this.name,
    this.line,
    this.account,
    this.connected = false,
    this.expired = false,
    this.on = false,
    this.critical = false,
    this.action,
    this.failure,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final lineStyle = TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: 12,
      height: 17 / 12,
      color: connected && expired
          ? t.warning
          : connected || on
          ? t.positiveText
          : critical
          ? t.criticalText
          : t.fgMuted,
    );
    final mark = provider != null
        ? Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              // A vendor's plate (web `.lx-svc-logo`): white under a colour
              // mark, `--surface` under a mono one in dark mode (ADR-213).
              color: KitProviderLogo.plateColor(context, provider),
              borderRadius: AppRadius.controlR(32),
              border: Border.all(color: t.border),
            ),
            child: KitProviderLogo(provider: provider!, size: 18),
          )
        : Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: AppRadius.controlR(32),
              border: Border.all(color: t.border),
            ),
            child: KitGlyph(
              glyph ?? Icons.photo_camera_outlined,
              size: 17,
              color: t.fg,
            ),
          );
    final shown = connected && expired
        ? 'Sign-in expired'
        : connected
        ? (account != null && account!.isNotEmpty ? account! : 'Connected')
        : line;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              mark,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.serif(
                        SerifRole.name,
                        t,
                        fontSize: 16,
                        height: 21 / 16,
                        color: t.fg,
                      ),
                    ),
                    if (shown != null)
                      Row(
                        children: [
                          if (connected || on) ...[
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: connected && expired
                                    ? t.warning
                                    : t.positive,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              shown,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: lineStyle,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              if (action != null) ...[const SizedBox(width: 12), action!],
            ],
          ),
          if (failure != null)
            Padding(
              padding: const EdgeInsets.only(left: 44, top: 4),
              child: failure!,
            ),
        ],
      ),
    );
  }
}

/// The services as a list (nothing connected: a column at most 680 wide) or,
/// with a service connected, a compact grid of `minmax(300px, 1fr)` columns
/// 36 apart, 36 above the cloud panels.
class KitServiceList extends StatelessWidget {
  final List<Widget> rows;
  final bool compact;

  const KitServiceList({super.key, required this.rows, this.compact = false});

  @override
  Widget build(BuildContext context) {
    if (!compact) {
      return Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 36),
      child: KitLibGrid(
          min: 300, colGap: 36, rowGap: 0, covers: false, children: rows),
    );
  }
}

/// §33 — how many covers stand in a row of [width], and the gaps between them.
///
/// **A phone draws three to a row** (Xavier, 2026-12-22: *"On the grid view in
/// mobile, it should be three sources to a row, not two"*): at 680 or less the
/// gaps close to `22px 14px` and three covers share the row however narrow it
/// is, a fourth joining only where each still has [phoneMin]. Wider, it is
/// `repeat(auto-fill, minmax([min], 1fr))` at the gaps given. One rule, read by
/// the wall, the arrivals and Home's strip, so no grid of covers can keep two.
class KitCoverColumns {
  final int n;
  final double colGap;
  final double rowGap;
  final double itemWidth;

  const KitCoverColumns._(this.n, this.colGap, this.rowGap, this.itemWidth);

  static const int phoneRow = 3;
  static const double phoneMin = 112;
  static const double phoneColGap = 14;
  static const double phoneRowGap = 22;

  factory KitCoverColumns.of(
    BuildContext context,
    double width, {
    required double min,
    double colGap = 26,
    double rowGap = 30,
  }) {
    final phone = KitD.phone(context);
    final gap = phone ? phoneColGap : colGap;
    final least = phone ? phoneMin : min;
    final n = math.max(
      phone ? phoneRow : 1,
      ((width + gap) / (least + gap)).floor(),
    );
    return KitCoverColumns._(
      n,
      gap,
      phone ? phoneRowGap : rowGap,
      math.max(0, (width - (n - 1) * gap) / n),
    );
  }
}

/// `repeat(auto-fill, minmax({min}px, 1fr))` — as many equal columns of at
/// least [min] as fit, [colGap] and [rowGap] apart. The arrivals' grid and
/// the catalogue's wall (`136`, `30px 26px`, both [covers], so three to a row
/// on a phone — [KitCoverColumns]), the services' (`300`, `36`).
class KitLibGrid extends StatelessWidget {
  final double min;
  final double colGap;
  final double rowGap;

  /// Room above the grid: the arrivals' 10, the wall's 14.
  final double top;

  /// The children are covers (§33), and take a phone's three to a row.
  final bool covers;
  final List<Widget> children;

  const KitLibGrid({
    super.key,
    required this.children,
    this.min = 136,
    this.colGap = 26,
    this.rowGap = 30,
    this.top = 0,
    this.covers = true,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top),
    child: LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth.isFinite ? c.maxWidth : min;
        final cols = covers
            ? KitCoverColumns.of(context, w,
                min: min, colGap: colGap, rowGap: rowGap)
            : null;
        final n = cols?.n ??
            math.max(1, ((w + colGap) / (min + colGap)).floor());
        final gap = cols?.colGap ?? colGap;
        final itemW = cols?.itemWidth ?? (w - (n - 1) * gap) / n;
        return Wrap(
          spacing: gap,
          runSpacing: cols?.rowGap ?? rowGap,
          children: [
            for (final ch in children) SizedBox(width: itemW, child: ch),
          ],
        );
      },
    ),
  );
}

// ── Being catalogued: the stage and the bar (`.lx-stage`, `.lx-bar`) ────────

/// A document's stage in the pipeline: mono 10.5/`.12em` caps — `work` with
/// a pulsing dot in `--fg-muted`, `wait` in `--fg-subtle`, `fail` in
/// `--critical-text` with the alert glyph, `done` in `--positive-text`, `hold`
/// (a proposal that needs the reader, *Needs you*) in `--warning` (web
/// `.lx-stage.hold`; F-234 — it had drawn in `--fg-muted`, the colour of work
/// that needs nobody). The dot holds still under reduced motion.
class KitLibStage extends StatefulWidget {
  final String label;
  final KitProcTone tone;

  const KitLibStage(this.label, {super.key, required this.tone});

  @override
  State<KitLibStage> createState() => _KitLibStageState();
}

class _KitLibStageState extends State<KitLibStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(KitLibStage old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.tone == KitProcTone.work && !KitD.still(context);
    if (run && !_c.isAnimating) _c.repeat(reverse: true);
    if (!run && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final fg = switch (widget.tone) {
      KitProcTone.fail => t.criticalText,
      KitProcTone.done => t.positiveText,
      KitProcTone.wait => t.fgSubtle,
      KitProcTone.hold => t.warning,
      KitProcTone.work => t.fgMuted,
    };
    final dot = Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.tone == KitProcTone.work) ...[
          KitD.still(context)
              ? dot
              : AnimatedBuilder(
                  animation: _c,
                  builder: (context, child) => Opacity(
                    opacity:
                        0.35 + 0.65 * AppMotion.easeInOut.transform(_c.value),
                    child: child,
                  ),
                  child: dot,
                ),
          const SizedBox(width: 6),
        ],
        if (widget.tone == KitProcTone.fail) ...[
          KitIcon(Icons.warning_amber_rounded, size: 11, color: fg),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            widget.label.toUpperCase(),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.mono(
              fontSize: 10.5,
              letterSpacing: 0.12 * 10.5,
              color: fg,
            ),
          ),
        ),
      ],
    );
  }
}

/// `.lx-bar` — a row's §50 progress, as wide as its cell (web proc.jsx `Bar`):
/// [value] while its bytes leave this device (the one measured fraction), the
/// quill crossing while a document is [live]ly being read, [done] as it joins
/// the catalogue, and the rule alone while it waits in the queue.
class KitLibBar extends StatelessWidget {
  final bool live;
  final double? value;
  final bool done;
  const KitLibBar({super.key, this.live = false, this.value, this.done = false});

  @override
  Widget build(BuildContext context) => KitProgress(
    value: value,
    done: done,
    waiting: !live && value == null && !done,
  );
}

/// `.lx-proc-msg` — the detail sentence of a row that needs the reader: serif
/// italic 14/20 `--fg-lede` (an arrival's 13/18).
class KitLibProcMessage extends StatelessWidget {
  final String text;
  final bool small;
  const KitLibProcMessage(this.text, {super.key, this.small = false});

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppTheme.serif(
      SerifRole.aside,
      Tokens.of(context),
      fontSize: small ? 13 : 14,
      height: small ? 18 / 13 : 20 / 14,
      fontStyle: FontStyle.italic,
      color: Tokens.of(context).fgLede,
    ),
  );
}

// ── Being catalogued: the row (`.lx-proc`) ──────────────────────────────────

/// A source in the pipeline as a register row: the cover's [word] for its
/// type (mono caps `--fg-subtle`), the [title] (serif `name` 16.5/22), its
/// [stage], a 32px [bar] — or, when it needs the reader ([attention]), the
/// detail [message] — then its [wait] sentence, its [refusal] and its
/// [actions]. A container 720 or wider runs it as
/// `104px minmax(0,1.5fr) minmax(150px,.9fr) auto`; narrower, word and stage
/// share the first line and the title takes the next.
///
/// The title's place (web `.lx-proc-tt`) can carry a quiet [sub] line under
/// the title (a task's detail; a source's arrival line), a [titleWidget] in
/// the title's stead (a shelf task's §35 label), and a [lead] before both: a
/// source is drawn as its object (§33's Cover lead at row 30, UI-only at
/// 5.114.0, 2026-12-13; `features/source-row-object.md`). With a lead, what
/// runs under the title (the sentence, the wait, the refusal, the actions,
/// and on a phone the bar) starts under the NAME, 44 in (30 + 14).
class KitLibProcRow extends StatelessWidget {
  final String word;
  final String title;
  final Widget? titleWidget;
  final String? sub;
  final Widget? lead;
  final Widget stage;
  final Widget? bar;
  final String? message;
  final Widget? wait;
  final Widget? refusal;
  final Widget? actions;
  final bool attention;

  /// A quiet line under the [message] — a copy's *In your library since…*
  /// (5.51.0, [KitProcOriginLine]).
  final Widget? note;

  const KitLibProcRow({
    super.key,
    required this.word,
    required this.title,
    this.titleWidget,
    this.sub,
    this.lead,
    required this.stage,
    this.bar,
    this.message,
    this.wait,
    this.refusal,
    this.actions,
    this.attention = false,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final wordText = Text(
      word.toUpperCase(),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: AppTheme.mono(
        fontSize: 10.5,
        letterSpacing: 0.12 * 10.5,
        color: t.fgSubtle,
      ),
    );
    final Widget name = titleWidget ??
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.serif(
            SerifRole.name,
            t,
            fontSize: 16.5,
            height: 22 / 16.5,
            color: t.fg,
          ),
        );
    // `.lx-proc-sub`: sans 12.5/18 `--fg-muted`, one line, 1 under the title.
    final Widget named = sub == null
        ? (titleWidget == null
            ? name
            : Align(alignment: Alignment.centerLeft, child: name))
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              name,
              const SizedBox(height: 1),
              Text(
                sub!,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.fontSans,
                  fontSize: 12.5,
                  height: 18 / 12.5,
                  color: t.fgMuted,
                ),
              ),
            ],
          );
    // `.lx-src-tt`: the object, 14, then the name over its line.
    final Widget titleText = lead == null
        ? named
        : Row(
            children: [
              lead!,
              const SizedBox(width: 14),
              Expanded(child: named),
            ],
          );
    final double inset = lead == null ? 0 : 44;
    Widget inUnder(Widget w) =>
        inset == 0 ? w : Padding(padding: EdgeInsets.only(left: inset), child: w);
    final msg = message == null ? null : KitLibProcMessage(message!);
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 720;
        final List<Widget> lines;
        if (!wide) {
          lines = [
            // The stage at the line's end (`.lx-proc` below 720: the word,
            // then the stage pushed right) — Flexible beside an Expanded
            // split the line in half and started it mid-row.
            Row(
              children: [
                Expanded(child: wordText),
                const SizedBox(width: 18),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: c.maxWidth * 0.6),
                  child: stage,
                ),
              ],
            ),
            const SizedBox(height: 4),
            titleText,
            if (attention) ...[
              if (msg != null) ...[const SizedBox(height: 4), inUnder(msg)],
              if (note != null) inUnder(note!),
              if (wait != null) ...[const SizedBox(height: 4), inUnder(wait!)],
              if (refusal != null) ...[
                const SizedBox(height: 4),
                inUnder(refusal!),
              ],
              if (actions != null) ...[
                const SizedBox(height: 8),
                inUnder(actions!),
              ],
            ] else ...[
              if (bar != null || actions != null) ...[
                const SizedBox(height: 4),
                // The bar takes the line and the actions follow it at the
                // end, as web's phone row draws them.
                Row(
                  children: [
                    Expanded(
                      child: bar == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: EdgeInsets.only(top: 2, left: inset),
                              child: bar!,
                            ),
                    ),
                    if (actions != null) ...[
                      const SizedBox(width: 18),
                      actions!,
                    ],
                  ],
                ),
              ],
              if (wait != null) ...[const SizedBox(height: 4), wait!],
              if (refusal != null) ...[const SizedBox(height: 4), refusal!],
            ],
          ];
          return Container(
            padding: const EdgeInsets.fromLTRB(0, 11, 0, 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.rule)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: lines,
            ),
          );
        }
        final indent = 104.0 + 22 + inset;
        Widget under(Widget w, [double top = 3]) => Padding(
          padding: EdgeInsets.only(left: indent, top: top),
          child: w,
        );
        final head = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(width: 104, child: wordText),
            const SizedBox(width: 22),
            Expanded(flex: 15, child: titleText),
            const SizedBox(width: 22),
            if (attention)
              stage
            else ...[
              Expanded(
                flex: 9,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 150),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      stage,
                      if (bar != null) ...[const SizedBox(height: 5), bar!],
                    ],
                  ),
                ),
              ),
              if (actions != null) ...[const SizedBox(width: 22), actions!],
            ],
          ],
        );
        return Container(
          padding: const EdgeInsets.fromLTRB(0, 14, 8, 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: t.rule)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              head,
              if (attention && msg != null) under(msg),
              if (attention && note != null) under(note!, 0),
              if (wait != null) under(wait!),
              if (refusal != null) under(refusal!),
              if (attention && actions != null) under(actions!, 7),
            ],
          ),
        );
      },
    );
  }
}

// ── Being catalogued in Grid: the arrival (`.lx-arr`) ───────────────────────

/// In Grid, a source in the pipeline arrives face-out: a ruled slip (7:10)
/// with its [word], [title] and [author] and its [bar] — or, when it needs the
/// reader ([attention]), a [stamp] (*Couldn’t be read*, *Stalled*) — then its
/// [stage], [message], wait, refusal and [actions] under the slip, 7 apart.
///
/// A stamped slip says its state once, on the stamp: the [stage] under it read
/// the same words again, so it is drawn only when there is no [stamp] (web
/// `ArrivalCover`, UI-only at 5.114.0; Xavier 2026-12-14).
///
/// [muted] (5.50.0, ADR-202; web `.lx-arr-copy`): a copy of a picture the
/// library already holds still needs the reader, but is not a failure — its
/// slip keeps the plain `--border` edge and its stamp takes `--fg-muted`,
/// never `--critical`.
class KitArrivalSlip extends StatelessWidget {
  final String word;
  final String title;
  final String? author;
  final Widget stage;
  final Widget? bar;
  final String? stamp;
  final String? message;
  final Widget? wait;
  final Widget? refusal;
  final Widget? actions;
  final bool attention;
  final bool muted;

  /// A quiet line under the [message] (5.51.0, [KitProcOriginLine]).
  final Widget? note;

  const KitArrivalSlip({
    super.key,
    required this.word,
    required this.title,
    required this.stage,
    this.author,
    this.bar,
    this.stamp,
    this.message,
    this.wait,
    this.refusal,
    this.actions,
    this.attention = false,
    this.muted = false,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // color-mix(in oklab, --critical 45%, --border), mixed in sRGB.
    final edge = attention && !muted ? Color.lerp(t.border, t.critical, 0.45)! : t.border;
    final stampInk = muted ? t.fgMuted : t.criticalText;
    final slip = AspectRatio(
      aspectRatio: 7 / 10,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final em = w * 0.104;
          return CustomPaint(
            painter: _RuledSlip(
              ground: t.surface,
              rule: t.rule,
              edge: edge,
              step: 1.9 * em,
              spine: !muted,
            ),
            child: Stack(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    0.13 * w,
                    0.13 * w,
                    0.11 * w,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        word.toUpperCase(),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        style: AppTheme.mono(
                          fontSize: 0.58 * em,
                          letterSpacing: 0.18 * 0.58 * em,
                          color: t.fgSubtle,
                        ),
                      ),
                      SizedBox(height: 0.6 * em),
                      Text(
                        title,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.serif(
                          SerifRole.title,
                          t,
                          fontSize: 1.08 * em,
                          height: 1.18,
                          color: t.fgMuted,
                        ),
                      ),
                      if (author != null && author!.isNotEmpty) ...[
                        SizedBox(height: 0.35 * em),
                        Text(
                          author!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.serif(
                            SerifRole.aside,
                            t,
                            fontSize: 0.8 * em,
                            fontStyle: FontStyle.italic,
                            color: t.fgSubtle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (stamp != null)
                  Positioned(
                    left: 0.1 * w,
                    right: 0.1 * w,
                    bottom: 0.12 * w * 10 / 7,
                    child: Transform.rotate(
                      angle: -5 * math.pi / 180,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          vertical: 0.35 * 0.58 * em * 1.6,
                          horizontal: 0.4 * 0.58 * em * 1.6,
                        ),
                        decoration: BoxDecoration(
                          color: t.surface.withValues(alpha: 0.88),
                          border: Border.all(color: stampInk, width: 1.5),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          stamp!.toUpperCase(),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: AppTheme.mono(
                            fontSize: 0.58 * em,
                            letterSpacing: 0.14 * 0.58 * em,
                            color: stampInk,
                          ),
                        ),
                      ),
                    ),
                  )
                else if (bar != null)
                  // `.lx-arr-c .lx-bar{left:13%;right:11%}`.
                  Positioned(
                    left: 0.13 * w,
                    right: 0.11 * w,
                    bottom: 0.1 * w * 10 / 7,
                    child: bar!,
                  ),
              ],
            ),
          );
        },
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        slip,
        if (stamp == null) ...[const SizedBox(height: 7), stage],
        if (attention && message != null) ...[
          const SizedBox(height: 7),
          KitLibProcMessage(message!, small: true),
        ],
        if (attention) ?note,
        if (wait != null) ...[const SizedBox(height: 7), wait!],
        if (refusal != null) ...[const SizedBox(height: 7), refusal!],
        if (actions != null) ...[const SizedBox(height: 7), actions!],
      ],
    );
  }
}

class _RuledSlip extends CustomPainter {
  final Color ground, rule, edge;
  final double step;

  /// The 3px spine; a copy's slip draws the hairline alone (web
  /// `.lx-arr.lx-arr-copy .lx-arr-c{box-shadow:inset 0 0 0 1px var(--border)}`).
  final bool spine;
  _RuledSlip({
    required this.ground,
    required this.rule,
    required this.edge,
    required this.step,
    this.spine = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndCorners(
      Offset.zero & size,
      topLeft: const Radius.circular(2),
      bottomLeft: const Radius.circular(2),
      topRight: const Radius.circular(5),
      bottomRight: const Radius.circular(5),
    );
    canvas.save();
    canvas.clipRRect(r);
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    final line = Paint()..color = rule;
    if (step > 1) {
      for (var y = step - 1; y < size.height; y += step) {
        canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), line);
      }
    }
    final e = Paint()..color = edge;
    // inset 0 0 0 1px, inset 3px 0 0 — the slip's hairline and its spine.
    if (spine) canvas.drawRect(Rect.fromLTWH(0, 0, 3, size.height), e);
    canvas.restore();
    canvas.drawRRect(
      r.deflate(0.5),
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_RuledSlip old) =>
      old.ground != ground ||
      old.rule != rule ||
      old.edge != edge ||
      old.step != step ||
      old.spine != spine;
}

// ── The sheet: the Shelf facet (`.lx-shelf`) ────────────────────────────────

/// One row of [KitShelfFacet]: a shelf in tree order ([depth] > 0 is nested),
/// its colour (resolved for the theme; null draws `--border-strong`) and its
/// subtree's complete volumes.
class KitShelfFacetItem {
  final String id;
  final String title;
  final Color? color;
  final int depth;
  final int count;

  const KitShelfFacetItem(
    this.id,
    this.title, {
    this.color,
    this.depth = 0,
    required this.count,
  });
}

/// The sheet's Shelf facet: *Every shelf*, then every shelf in tree order —
/// serif 16 `--fg-muted`, `8px 0`, a 1px `--rule`, an 8×11 swatch of its
/// colour, a nested one 18 in and italic, the count mono 11 `--fg-subtle`, the
/// chosen row `--fg` 600 with the 6px accent dot 16 to its left. Stacked or
/// docked the rows run as wrapping lines (a nested one not indented). Absent
/// with no shelves. Pressing the chosen row does nothing. With
/// [onAllShelves] its label carries *All shelves →* at the trailing edge,
/// which opens the Shelves page (screens/sources.md §The Library, UI-only at
/// 5.118.1): shelves are chosen here, and made, split and arranged there.
class KitShelfFacet extends StatelessWidget {
  final List<KitShelfFacetItem> items;

  /// The chosen shelf's id, or null for *Every shelf*.
  final String? value;
  final ValueChanged<String?> onChanged;
  final int total;

  /// Opens the Shelves page; null draws the label alone.
  final VoidCallback? onAllShelves;

  const KitShelfFacet({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    required this.total,
    this.onAllShelves,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final dock = KitSheetScope.maybeOf(context)?.dock ?? false;

    // The row is the kit's `.lx-shelf` ([KitShelfRow]); a facet's chosen row
    // is inert, and a choice folds the running head.
    Widget row(String? id, String title, Color? color, int depth, int count) =>
        KitShelfRow(
          title: title,
          color: color,
          count: '$count',
          sub: depth > 0,
          on: id == value,
          chosenInert: true,
          onTap: () => onChanged(id),
        );

    final rows = <Widget>[
      row(null, 'Every shelf', null, 0, total),
      for (final it in items) row(it.id, it.title, it.color, it.depth, it.count),
    ];
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Shelf',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onAllShelves == null)
            KitDLabel('Shelf', top: dock ? 16 : 22)
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(child: KitDLabel('Shelf', top: dock ? 16 : 22)),
                const SizedBox(width: 12),
                KitHxLink('All shelves →', onTap: onAllShelves),
              ],
            ),
          KitShelfRows(children: rows),
        ],
      ),
    );
  }
}

// ── The sheet: Order (`.lx-order-f`) ─────────────────────────────────────────

/// The sheet's *Order* group: its mono label, then a §34 Switch named *Order
/// by* filling the sheet's width — 36 tall on a phone. It moves only when
/// [value] moves.
class KitLibOrder extends StatelessWidget {
  final List<(String, String)> options;
  final String value;
  final ValueChanged<String> onChanged;

  /// Leads the sheet (5.60.0, ADR-214: the switch first, the lists after).
  final bool first;

  const KitLibOrder({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.first = false,
  });

  @override
  Widget build(BuildContext context) {
    final dock = KitSheetScope.maybeOf(context)?.dock ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitDLabel('Order', first: first, top: dock ? 16 : 22),
        KitSlideSwitch<String>(
          label: 'Order by',
          fill: true,
          height: KitD.phone(context) ? 36 : null,
          value: value,
          onChanged: onChanged,
          options: [for (final o in options) KitSlideOption(o.$1, o.$2)],
        ),
      ],
    );
  }
}

// ── The catalogue: the jump letters (`.lx-jump`) ────────────────────────────

/// A–Z's row of letters that jumps to one: 30×30, serif 15 `--fg`; a letter
/// no volume files under is held (`--fg-subtle` at `--held-opacity`). 14 above.
class KitJumpLetters extends StatelessWidget {
  final Set<String> have;
  final ValueChanged<String> onJump;

  const KitJumpLetters({super.key, required this.have, required this.onJump});

  static const letters = [
    'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', //
    'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
  ];

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Jump to a letter',
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Wrap(
          spacing: 2,
          runSpacing: 2,
          children: [
            for (final c in letters)
              Opacity(
                opacity: have.contains(c) ? 1 : AppSpacing.heldOpacity,
                child: KitDTap(
                  // §49's ghost face (`.lx-jump-b`, F-227): the letter's
                  // hitbox, its `--hover` included, shows while it is up.
                  lift: KitLiftFace.ghost,
                  liftRadius: AppRadius.controlR(28),
                  label: c,
                  enabled: have.contains(c),
                  onTap: have.contains(c) ? () => onJump(c) : null,
                  builder: (context, hover, focus) => Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: AppRadius.controlR(28),
                      border: focus
                          ? Border.all(color: t.accent, width: 2)
                          : null,
                    ),
                    child: Text(
                      c,
                      style: AppTheme.serif(
                        SerifRole.reading,
                        t,
                        fontSize: 15,
                        color: !have.contains(c)
                            ? t.fgSubtle
                            : hover
                            ? t.accentText
                            : t.fg,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── The running head's line (`LibPeek`, Add a source's peek) ─────────────────

/// The Library's and Add a source's phone peek: a glyph, the [title] (serif
/// `title` 16.5/22), an optional mono caps [meta], and at the trailing edge a
/// [count] in mono with its [tail] subtler (` of 7`, ` of 3 ready`). Every
/// ported D page whose sheet is not a Contents peek draws this line too
/// (F-145: Activity's sliders, the program editor's cards, a session's
/// `№ 2` mark, and For your review's bare *For your review · Nothing
/// waiting*, which leads with nothing).
class KitLibPeek extends StatelessWidget {
  final IconData? icon;

  /// What leads the line in place of the glyph — a shelf's swatch
  /// ([KitShelfMark], kit §35a, web `ShelfMark`).
  final Widget? mark;
  final String title;
  final String? meta;
  final String? count;
  final String? tail;

  /// The title while the page's read is out: `--fg-muted` (web
  /// `.d-peek-t.d-peek-wait`).
  final bool wait;

  const KitLibPeek({
    super.key,
    this.icon,
    this.mark,
    required this.title,
    this.meta,
    this.count,
    this.tail,
    this.wait = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (mark != null || icon != null) ...[
          mark ?? KitGlyph(icon!, size: 16, color: t.fgMuted),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: _TitleFirst(
            title: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.serif(
                SerifRole.title,
                t,
                fontSize: 16.5,
                height: 22 / 16.5,
                color: wait ? t.fgMuted : t.fg,
              ),
            ),
            meta: meta == null || meta!.isEmpty
                ? null
                : Text(
                    meta!.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.mono(
                      fontSize: 10.5,
                      letterSpacing: 0.12 * 10.5,
                      color: t.fgMuted,
                    ),
                  ),
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 6),
          Text.rich(
            TextSpan(
              text: count,
              style: AppTheme.mono(fontSize: 11.5, color: t.fg),
              children: [
                if (tail != null)
                  TextSpan(
                    text: tail,
                    style: AppTheme.mono(fontSize: 11.5, color: t.fgSubtle),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The line's words: the title as wide as it reads, and its [meta] in what is
/// left — cut short, or not drawn at all under [_metaMin]. Two [Flexible]s
/// halved the line between them, so *Hobbies & Recreation* was cut to make
/// room a one-word meta never used (Xavier 2026-12-25: *"It cuts off the
/// title, is it important?"*).
class _TitleFirst extends StatelessWidget {
  final Widget title;
  final Widget? meta;
  const _TitleFirst({required this.title, this.meta});

  static const double _gap = 9;
  static const double _metaMin = 44;

  @override
  Widget build(BuildContext context) {
    final m = meta;
    if (m == null) return title;
    return LayoutBuilder(
      builder: (context, c) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: c.maxWidth),
            child: title,
          ),
          Flexible(
            child: LayoutBuilder(
              builder: (context, rest) => rest.maxWidth < _gap + _metaMin
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(left: _gap),
                      child: m,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── The empty catalogue: the drop zone card and the link field ──────────────

/// `.lx-dz-card` — the empty catalogue's drop zone, a keyboard-operable
/// control named [label]: the upload glyph (22, `--accent`), [title] (serif
/// `heading` 20/1.2) and [sub] (sans 12.5/18 `--fg-muted`) on a 1.5px dashed
/// `--border-strong` card; hover `--accent` and `--hover`.
class KitDropCard extends StatelessWidget {
  final String title;
  final String sub;
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  const KitDropCard({
    super.key,
    required this.title,
    required this.sub,
    required this.icon,
    this.label = 'Add files',
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return KitDTap(
      label: label,
      onTap: onTap,
      builder: (context, hover, focus) => CustomPaint(
        painter: _DashedCard(
          color: hover || focus ? t.accent : t.borderStrong,
          fill: hover ? t.hover : null,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KitGlyph(icon, size: 22, color: t.accent),
              const SizedBox(height: 12),
              Text(
                title,
                style: AppTheme.serif(
                  SerifRole.heading,
                  t,
                  fontSize: 20,
                  height: 1.2,
                  color: t.fg,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                sub,
                style: TextStyle(
                  fontFamily: AppTheme.fontSans,
                  fontSize: 12.5,
                  height: 18 / 12.5,
                  color: t.fgMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedCard extends CustomPainter {
  final Color color;
  final Color? fill;
  const _DashedCard({required this.color, this.fill});

  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(2),
    );
    if (fill != null) canvas.drawRRect(rr, Paint()..color = fill!);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..addRRect(rr.deflate(0.75));
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        final next = math.min(d + 4.5, m.length);
        canvas.drawPath(m.extractPath(d, next), paint);
        d = next + 4.5;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedCard old) =>
      old.color != color || old.fill != fill;
}

/// `.lx-link` — the empty catalogue's link field: the link glyph, a 42-tall
/// serif 16 field over a 1px `--border-strong` rule (`--accent` in focus), the
/// placeholder italic `--fg-subtle`, and *Add link* (30 tall, `--r-c-32`,
/// `--secondary`), held on an empty field.
class KitLibLinkField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmit;
  final bool submitting;
  final String placeholder;

  const KitLibLinkField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
    this.submitting = false,
    this.placeholder = 'Paste a link — article, video, or podcast…',
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final style = AppTheme.serif(SerifRole.reading, t, fontSize: 16, color: t.fg);
    return ListenableBuilder(
      listenable: Listenable.merge([focusNode, controller]),
      builder: (context, _) {
        final empty = controller.text.trim().isEmpty;
        final held = submitting || empty;
        return Container(
          margin: const EdgeInsets.only(top: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: focusNode.hasFocus ? t.accent : t.borderStrong,
              ),
            ),
          ),
          child: Row(
            children: [
              KitGlyph(Icons.link, size: 15, color: t.fgSubtle),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: Center(
                    child: Semantics(
                      label: 'Paste a link',
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.go,
                        style: style,
                        cursorColor: t.accent,
                        onSubmitted: (_) => onSubmit(),
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          hintText: placeholder,
                          hintMaxLines: 1,
                          hintStyle: style.copyWith(
                            fontStyle: FontStyle.italic,
                            color: t.fgSubtle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Opacity(
                opacity: held ? AppSpacing.heldOpacity : 1,
                child: KitDTap(
                  label: 'Add link',
                  enabled: !held,
                  onTap: held ? null : onSubmit,
                  builder: (context, hover, focus) => AnimatedContainer(
                    duration: KitD.dur(context, AppMotion.durFast),
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: hover && !held ? t.secondaryHover : t.secondary,
                      borderRadius: AppRadius.controlR(32),
                      border: focus
                          ? Border.all(color: t.accent, width: 2)
                          : null,
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(
                        submitting ? 'Adding' : 'Add link',
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: AppTheme.fontSans,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: t.secondaryFg,
                        ),
                      ),
                      if (submitting) KitBusyMark(size: 12.5, color: t.secondaryFg),
                    ]),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── What adding answered (`.dz-rejection`, §12) ─────────────────────────────

/// A file or link the library would not take, by NAME (§12 Notice,
/// `.dz-rejection`): the name in `--critical-text` 600, then ` — ` and the
/// sentence in sans 13 `--fg-muted`, on the accent chip ground. A batch that
/// silently drops what it would not take is the failure ADR-046 replaced.
class KitRefusedNotice extends StatelessWidget {
  final String name;
  final String reason;

  const KitRefusedNotice({super.key, required this.name, required this.reason});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final base = TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: 13,
      height: 1.45,
      color: t.fgMuted,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: t.accentChipBg,
        border: Border.all(color: t.accentChipBorder),
        borderRadius: AppRadius.smR,
      ),
      child: Text.rich(
        TextSpan(
          style: base,
          children: [
            TextSpan(
              text: name,
              style: base.copyWith(
                color: t.criticalText,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(text: ' — $reason'),
          ],
        ),
      ),
    );
  }
}

/// `.dz-rejections` — the refused files and links, 12 above, 8 apart; read
/// out as an alert.
class KitRefusedNotices extends StatelessWidget {
  final List<KitRefusedNotice> children;
  const KitRefusedNotices({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

