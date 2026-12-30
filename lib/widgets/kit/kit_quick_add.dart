import 'package:flutter/material.dart';

import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_lift.dart';
import 'kit_d_covers.dart' show KitCoverLead;
import 'kit_d_parts.dart' show KitD, KitDTap;
import 'kit_provider_logo.dart';
import 'kit_shell.dart' show KitGlyph;
import 'kit_busy_mark.dart';
import 'kit_progress.dart';
import 'kit_text.dart' show KitText;

// ── Quick add's own parts (F-152) ───────────────────────────────────────────
//
// Web `overlays/QuickAdd.jsx` and its `.qa-*` rules (`app-responsive.css`):
// the parts only quick add draws, spelled once here so the overlay
// (`lib/widgets/quick_add.dart`) composes and styles nothing itself. Its frame
// is component-kit §15's add sheet ([KitOverlaySheet], 540 / 82%), its zone
// [KitDropZone] `compact`, its one-source question [KitImageSetChoice].

/// `.qa-body` — the sheet's body: padded 16 20, its parts 14 apart.
class KitQaBody extends StatelessWidget {
  final List<Widget> children;

  const KitQaBody({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          children[i],
        ],
      ],
    ),
  );
}

/// Under a part of [KitQaBody] — the connect refusal under the chips
/// (`.qa-connect-fail`, 8 above), the device's image-set row under the link
/// row: [below] hangs off [child] rather than taking the body's 14.
class KitQaHang extends StatelessWidget {
  final Widget child;
  final Widget? below;
  final double gap;

  const KitQaHang({super.key, required this.child, this.below, this.gap = 8});

  @override
  Widget build(BuildContext context) {
    final b = below;
    if (b == null) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        SizedBox(height: gap),
        b,
      ],
    );
  }
}

/// `.qa-linkrow` — the link glyph (16, `--fg-subtle`), a sans 14 field padded
/// 11 above and below, and **Add** (30 tall, `--secondary`, held on an empty
/// field), in one row: 1px `--border` (`--accent` in focus), `--r-sm`,
/// `--surface`, padded 0 12, gap 9.
class KitQaLinkRow extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmit;
  final bool autofocus;

  const KitQaLinkRow({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
    this.autofocus = false,
  });

  static const placeholder = 'Paste a link to an article, video, or podcast…';

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final style = TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: 14,
      height: 20 / 14,
      color: t.fg,
    );
    return ListenableBuilder(
      listenable: Listenable.merge([focusNode, controller]),
      builder: (context, _) {
        final held = controller.text.trim().isEmpty;
        return AnimatedContainer(
          duration: KitD.dur(context, AppMotion.durFast),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: AppRadius.smR,
            border: Border.all(color: focusNode.hasFocus ? t.accent : t.border),
          ),
          child: Row(
            children: [
              KitGlyph(Icons.link, size: 16, color: t.fgSubtle),
              const SizedBox(width: 9),
              Expanded(
                // 42 tall, as web's `11px 0` around a 20px line: the theme's
                // field grew the row to 67 on a device (as KitLibLinkField's).
                child: SizedBox(
                  height: 42,
                  child: Center(
                    child: Semantics(
                      label: 'Paste a link',
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        autofocus: autofocus,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.go,
                        autocorrect: false,
                        style: style,
                        cursorColor: t.accent,
                        onSubmitted: (_) => onSubmit(),
                        decoration: InputDecoration(
                          isCollapsed: true,
                          contentPadding: EdgeInsets.zero,
                          // The row above IS the field; the theme's outline
                          // would draw a second one inside it.
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          hintText: placeholder,
                          hintMaxLines: 1,
                          hintStyle: style.copyWith(color: t.fgSubtle),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              // `.qa-link-btn` is a `.btn-secondary`, held at the token.
              Opacity(
                opacity: held ? AppSpacing.heldOpacity : 1,
                child: KitDTap(
                  lift: KitLiftFace.ground,
                  liftRadius: AppRadius.controlR(30),
                  label: 'Add',
                  enabled: !held,
                  onTap: held ? null : onSubmit,
                  builder: (context, hover, focus) => AnimatedContainer(
                    duration: KitD.dur(context, AppMotion.durFast),
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: hover ? t.secondaryHover : t.secondary,
                      borderRadius: AppRadius.controlR(30),
                      border: focus
                          ? Border.all(color: t.accent, width: 2)
                          : null,
                    ),
                    child: Text(
                      'Add',
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: AppTheme.fontSans,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: t.secondaryFg,
                      ),
                    ),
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

/// `.qa-noterow` (5.105.0, ADR-297; sources.md §Quick add 3n) — kit §46's
/// composer in the link row's frame: the sans field (14/20, `--fg`) spans the
/// card, three lines tall while empty and growing to about seven (172) before
/// it scrolls, and under it, 6 apart, a bar with *Save note*
/// (`.btn-secondary`) at its trailing edge, held while the field is empty,
/// over the cap or out — then *Saving*, the mark after it. No glyph leads the
/// field: beside a three-line field the pen and the button took a column
/// each, and on a phone the words had half the card. Enter is a new line: a
/// note is often more than one.
class KitQaNoteRow extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSave;
  final bool busy;
  final int maxChars;

  const KitQaNoteRow({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSave,
    this.busy = false,
    required this.maxChars,
  });

  static const placeholder =
      'Or write a note. It’s filed on the shelves it’s about…';

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final style = TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: 14,
      height: 20 / 14,
      color: t.fg,
    );
    return ListenableBuilder(
      listenable: Listenable.merge([focusNode, controller]),
      builder: (context, _) {
        final v = controller.text.trim();
        final held = busy || v.isEmpty || v.length > maxChars;
        return AnimatedContainer(
          duration: KitD.dur(context, AppMotion.durFast),
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: AppRadius.smR,
            border: Border.all(color: focusNode.hasFocus ? t.accent : t.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 172),
                child: Semantics(
                  label: 'Write a note',
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    // The words being written stay as they are until the
                    // write lands (kit §46 rule 2).
                    readOnly: busy,
                    // Three lines while empty (kit §46): one line reads as a
                    // one-line input.
                    minLines: 3,
                    maxLines: null,
                    textInputAction: TextInputAction.newline,
                    style: style,
                    cursorColor: t.accent,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 7),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      hintText: placeholder,
                      hintMaxLines: 3,
                      hintStyle: style.copyWith(color: t.fgSubtle),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Opacity(
                  opacity: held && !busy ? AppSpacing.heldOpacity : 1,
                  child: KitDTap(
                    lift: KitLiftFace.ground,
                    liftRadius: AppRadius.controlR(30),
                    label: 'Save note',
                    enabled: !held,
                    onTap: held ? null : onSave,
                    builder: (context, hover, focus) => AnimatedContainer(
                      duration: KitD.dur(context, AppMotion.durFast),
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: hover ? t.secondaryHover : t.secondary,
                        borderRadius: AppRadius.controlR(30),
                        border:
                            focus ? Border.all(color: t.accent, width: 2) : null,
                      ),
                      // As wide as its words, at the bar's trailing edge.
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            busy ? 'Saving' : 'Save note',
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: AppTheme.fontSans,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: t.secondaryFg,
                            ),
                          ),
                          // The label's size (kit §6.1): 14, as web's `.btn`.
                          if (busy) KitBusyMark(size: 14, color: t.secondaryFg),
                        ],
                      ),
                    ),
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

/// `.qa-added` — *Going to your library* (the label, `--fg-subtle`) over the
/// rows this opening made, `{ready} of {n} filed` (sans 12 `--fg-muted`) at its
/// trailing edge; 8 to the rows, 7 between them.
class KitQaAdded extends StatelessWidget {
  final int ready;
  final List<Widget> rows;

  const KitQaAdded({super.key, required this.ready, required this.rows});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                'Going to your library',
                style: KitText.label(context, color: t.fgSubtle),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '$ready of ${rows.length} filed',
              style: KitText.count(
                context,
                height: 1.35,
                weight: const FontWeight(550),
                color: t.fgMuted,
              ),
            ),
          ],
        ),
        for (final (i, r) in rows.indexed) ...[
          SizedBox(height: i == 0 ? 8 : 7),
          r,
        ],
      ],
    );
  }
}

/// Where a quick-add row stands (`.ustate`).
enum KitQaState { uploading, filed, error }

/// `.qa-urow` — one source going to the library: the object it will become
/// (§33 Cover lead, 30 wide; the 28-wide plate until ADR-306), its name
/// (serif `name` 14, one line), the line under it (sans 12 `--fg-subtle`:
/// *uploading… n%*, the refusal's own words, or *added —
/// indexing will begin shortly*), the quill while it uploads — a figure only
/// on committed bytes ([pct]) — and the state chip. On `--surface-raised`,
/// 1px `--border`, `--r-sm`, padded 10 12.
///
/// The chip (`.ustate`, the small label): *Uploading* on `--accent-soft`,
/// *Filed* on the positive chip with its dot, *Error* in the critical text on
/// the sunken ground.
class KitQaRow extends StatelessWidget {
  /// The row's own id — a cover's cloth depth; no document exists yet, so the
  /// cover is ink (§33 Cover lead, ADR-306).
  final String id;

  /// The document `type` the row will become: an upload's
  /// (`uploadSourceType`), a link's detected type (`pendingCoverType`), a set's
  /// `image_set`, a note's `plain`.
  final String type;
  final String name;
  final String line;
  final KitQaState state;

  /// Whole percent of committed bytes; null while nothing measurable has
  /// moved (the session being made, a link being read).
  final int? pct;

  /// A note's row (5.105.0): *Filing* where a file says *Uploading*, and no
  /// bar — a note sends no bytes to measure.
  final bool note;

  const KitQaRow({
    super.key,
    required this.id,
    required this.type,
    required this.name,
    required this.line,
    required this.state,
    this.pct,
    this.note = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final uploading = state == KitQaState.uploading && !note;
    final (label, bg, fg) = switch (state) {
      KitQaState.uploading =>
        (note ? 'Filing' : 'Uploading', t.accentSoft, t.accentChipFg),
      KitQaState.filed => ('Filed', t.positiveChipBg, t.positiveChipFg),
      KitQaState.error => ('Error', t.surfaceSunken, t.criticalText),
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      decoration: BoxDecoration(
        color: t.surfaceRaised,
        borderRadius: AppRadius.smR,
        border: Border.all(color: t.border),
      ),
      child: Row(
        children: [
          // `.qa-urow`'s 30px column: the object it will become.
          KitCoverLead(id: id, type: type),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.serif(
                    SerifRole.name,
                    t,
                    fontSize: 14,
                    height: 24 / 14,
                    color: t.fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(line, style: KitText.count(context, height: 2)),
                // `.qa-prog`: §50 — the bytes sent as its figure, the quill
                // crossing while there is none.
                if (uploading) ...[
                  const SizedBox(height: 4),
                  KitProgress(value: pct == null ? null : pct! / 100),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(9, 5, 9, 4),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state == KitQaState.filed) ...[
                  Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: t.positive,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Text(label, style: KitText.labelSmall(context, color: fg)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `.qa-or` — a hairline, the label (`--fg-subtle`), a hairline; 12 apart.
class KitQaOr extends StatelessWidget {
  final String label;

  const KitQaOr(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget hr() => Expanded(child: Container(height: 1, color: t.rule));
    return Row(
      children: [
        hr(),
        const SizedBox(width: 12),
        Text(
          label,
          style: KitText.label(context, color: t.fgSubtle),
        ),
        const SizedBox(width: 12),
        hr(),
      ],
    );
  }
}

/// `.qa-chip` — one service to connect: its mark on a fixed white plate (24,
/// `--r-xs`, 1px `--border`), then its name (sans 13/500), in a pill (1px
/// `--border`, `--surface`, padded 7 13 7 8, gap 9). While its connect is in
/// flight it says *Connecting {name}* with the busy mark after it and is held (`--held-opacity`).
class KitQaChip extends StatelessWidget {
  final String provider;
  final String name;
  final bool busy;
  final VoidCallback? onTap;

  const KitQaChip({
    super.key,
    required this.provider,
    required this.name,
    this.busy = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Opacity(
      opacity: busy ? AppSpacing.heldOpacity : 1,
      child: KitDTap(
        lift: KitLiftFace.ground,
        liftRadius: BorderRadius.circular(999),
        label: busy ? 'Connecting $name' : name,
        enabled: !busy,
        onTap: busy ? null : onTap,
        builder: (context, hover, focus) => AnimatedContainer(
          duration: KitD.dur(context, AppMotion.durFast),
          padding: const EdgeInsets.fromLTRB(8, 7, 13, 7),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: focus
                  ? t.accent
                  : hover
                  ? t.accentChipBorder
                  : t.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  // A vendor's plate (web `.qa-chip .iconbox`): it follows a
                  // mono mark in dark mode (ADR-213).
                  color: KitProviderLogo.plateColor(context, provider),
                  borderRadius: AppRadius.xsR,
                  border: Border.all(color: t.border),
                ),
                child: KitProviderLogo(provider: provider, size: 15),
              ),
              const SizedBox(width: 9),
              Text(
                busy ? 'Connecting $name' : name,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: AppTheme.fontSans,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: t.fg,
                ),
              ),
              if (busy) KitBusyMark(size: 13, color: t.fgMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// A §15 foot's link (`.qa-more`): sans 13/500, §49's ghost face over its
/// padded hitbox. [hoverFg]: the muted link that turns `--fg` under the
/// pointer (*What can I add?*, *Back to adding*); a `--link` one keeps its
/// colour and shows only the face.
Widget _qaLink(
  Tokens t,
  String label,
  Color color,
  VoidCallback onTap, {
  IconData? icon,
  bool hoverFg = false,
}) => KitDTap(
  // §49's ghost face (`.qa-more`, F-227): its padded hitbox, `--hover`
  // and all, shows while it is up.
  lift: KitLiftFace.ghost,
  liftRadius: AppRadius.xsR,
  label: label,
  onTap: onTap,
  builder: (context, hover, focus) => Container(
    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
    decoration: BoxDecoration(
      borderRadius: AppRadius.xsR,
      border: focus ? Border.all(color: t.accent, width: 2) : null,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          KitGlyph(icon, size: 14, color: hover && hoverFg ? t.fg : color),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTheme.fontSans,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: hover && hoverFg ? t.fg : color,
            ),
          ),
        ),
      ],
    ),
  ),
);

/// `.qa-foot` — *What can I add?* (the help glyph, sans 13/500 `--fg-muted`)
/// at the leading edge and *More options →* (sans 13/500 `--link`) at the
/// trailing one, padded 12 18. The surface and the rule above it are the
/// sheet's (§15's foot).
class KitQaFoot extends StatelessWidget {
  final VoidCallback onHelp;
  final VoidCallback onMore;

  const KitQaFoot({super.key, required this.onHelp, required this.onMore});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget link(
      String label,
      Color color,
      VoidCallback onTap, {
      IconData? icon,
    }) => _qaLink(t, label, color, onTap, icon: icon, hoverFg: icon != null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 18),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: link(
              'What can I add?',
              t.fgMuted,
              onHelp,
              icon: Icons.help_outline,
            ),
          ),
          const SizedBox(width: 18),
          Flexible(child: link('More options →', t.link, onMore)),
        ],
      ),
    );
  }
}

/// The body of *What can I add?* (web `.qa-body.si-body`): its groups 22
/// apart, padded as [KitQaBody] is.
class KitSiBody extends StatelessWidget {
  final List<Widget> children;

  const KitSiBody({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) const SizedBox(height: 22),
          c,
        ],
      ],
    ),
  );
}

/// One way in (`.si-section`): its glyph (15) on a 28 tile of the soft accent,
/// 11 to its name (serif `title` 16) over its [note] (sans 12.5), then [rows]
/// — ruled between, 2 apart — or [child], both set in under the words.
class KitSiSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final String note;
  final List<Widget> rows;
  final Widget? child;

  const KitSiSection({
    super.key,
    required this.icon,
    required this.title,
    required this.note,
    this.rows = const [],
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: t.accentSoft,
                borderRadius: AppRadius.smR,
              ),
              child: KitGlyph(icon, size: 15, color: t.seal),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 1),
                  Text(
                    title,
                    style: AppTheme.serif(
                      SerifRole.title,
                      t,
                      fontSize: 16,
                      height: 1.5,
                      color: t.fg,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    note,
                    style: KitText.note(context).copyWith(height: 24 / 12.5),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 11),
        Padding(
          padding: const EdgeInsets.only(left: 39),
          child: child ??
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, r) in rows.indexed) ...[
                    if (i > 0) const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: i == 0
                          ? null
                          : BoxDecoration(
                              border: Border(top: BorderSide(color: t.rule)),
                            ),
                      child: r,
                    ),
                  ],
                ],
              ),
        ),
      ],
    );
  }
}

/// The services NoteLetter connects to, named (`.si-connectors`): each its own
/// mark on a 22 plate beside its name, in a pill nothing presses.
class KitSiConnectors extends StatelessWidget {
  /// `(provider id, name)`.
  final List<(String, String)> services;

  const KitSiConnectors(this.services, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (id, name) in services)
          Container(
            padding: const EdgeInsets.fromLTRB(7, 6, 12, 6),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: t.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: KitProviderLogo.plateColor(context, id),
                    borderRadius: AppRadius.xsR,
                    border: Border.all(color: t.border),
                  ),
                  child: KitProviderLogo(provider: id, size: 15),
                ),
                const SizedBox(width: 8),
                Text(
                  name,
                  style: AppTheme.sans(
                    fontSize: 12.5,
                    height: 24 / 12.5,
                    fontWeight: FontWeight.w500,
                    color: t.fg,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// *Smart handling* (`.si-special`): the cases worth opening this sheet for,
/// 12 apart on the soft accent, under a label in the accent's text behind the
/// sparkle.
class KitSiSpecial extends StatelessWidget {
  final String title;
  final List<Widget> rows;

  const KitSiSpecial(this.title, {super.key, required this.rows});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 16),
      decoration: BoxDecoration(
        color: t.accentSoft,
        borderRadius: AppRadius.mdR,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              KitGlyph(
                Icons.auto_awesome_outlined,
                size: 13,
                color: t.accentText,
              ),
              const SizedBox(width: 7),
              Text(title, style: KitText.label(context, color: t.accentText)),
            ],
          ),
          for (final r in rows) ...[const SizedBox(height: 12), r],
        ],
      ),
    );
  }
}

/// *What can I add?*'s foot (web `SourcesInfoSheet` `.qa-foot`): *Back to
/// adding* (the back chevron, `--fg-muted`) at the leading edge and *Read the
/// guide* (the book, `--link`) at the trailing one, padded 12 18 — the Guide
/// (screens/guide.md §The info sheet). Web's `esc` hint is a keyboard's; a
/// touch client draws none (CLAUDE.md, touch copy).
class KitSiFoot extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback? onGuide;

  const KitSiFoot({super.key, required this.onBack, this.onGuide});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 18),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: _qaLink(t, 'Back to adding', t.fgMuted, onBack,
                icon: Icons.chevron_left, hoverFg: true),
          ),
          if (onGuide != null) ...[
            const SizedBox(width: 18),
            Flexible(
              child: _qaLink(t, 'Read the guide', t.link, onGuide!,
                  icon: Icons.book_outlined),
            ),
          ],
        ],
      ),
    );
  }
}
