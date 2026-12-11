import 'package:flutter/material.dart'
    show
        Checkbox,
        DropdownButton,
        DropdownButtonHideUnderline,
        DropdownMenuItem,
        Icons,
        InputBorder,
        InputDecoration,
        TextField,
        TextInputType,
        Tooltip;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:flutter/widgets.dart';
import '../../models/document.dart' show DocumentStitch;
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_busy_mark.dart';
import 'kit_progress.dart';
import 'kit_d_parts.dart' show KitDScope;
import 'kit_d_settings.dart' show KitDSetScope;
import 'kit_lift.dart';
import 'kit_shell.dart' show KitGlyph;
import 'kit_text.dart';
import 'kit_wait.dart';

part 'kit_proc.dart';

/// §6.1 — the four button variants, and **the variant carries meaning**.
enum KitButtonVariant {
  /// `--accent`. The only primary CTA colour in the app.
  primary,

  /// `--secondary` — plum on paper, a white wash on ink.
  secondary,

  /// `--critical`. Destructive only.
  danger,

  /// Transparent, `--fg-muted`, fills `--hover`.
  ghost,

  /// The QUIET destructive control (`.ss-delete`): no fill, no padding, sans
  /// 13 at `--critical-text` behind a 14px glyph, underlined on hover. A
  /// destructive action at rest in a settings panel is a sentence, not a
  /// filled button — the §18 confirm it opens carries the filled one.
  dangerText,
}

/// A kit button. Height 36, radius from its height (`0.25 × h`), sans 14/500.
///
/// Never build a button from a bare `TextButton`/`ElevatedButton`: Material's
/// defaults are a different design system, and a screen that reaches for one
/// gets Material's radius, ripple, elevation and padding — none of which appear
/// in any token file.
class KitButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final KitButtonVariant variant;

  /// The glyph after the label, not before it — an advance control
  /// (onboarding's `Begin →`, `IcoArrowR` after the text on the reference).
  final bool iconTrailing;

  /// Centre the label when the button is given more width than it needs —
  /// `.nl-actions .btn { justify-content: center }`, a button a
  /// [KitActionFlow] grows across its line. `.btn` itself starts its content
  /// at the left, so this is opt-in, never the default.
  final bool center;

  /// Take focus when first built — §18's safe choice, which the reference
  /// focuses on open (`cancelRef.current.focus()`), so Enter or Space on a
  /// keyboard answers with the alternative rather than the destruction.
  ///
  /// A button is a focus target whether or not this is set: until 2026-10-05
  /// it was a bare `GestureDetector`, so nothing could focus it and §18's
  /// "the safe choice first and autofocused" had no widget to land on.
  final bool autofocus;

  /// §6.1 **Waiting** (4.107.0, ADR-140): the whole seconds left on a
  /// cooldown this control's request was refused with — read through
  /// [KitWait]. Above zero the button is **disabled**, whatever [onPressed]
  /// says, and its label carries ` · m:ss` in tabular figures. Zero (the
  /// default) is a button that has never waited, drawn exactly as before.
  final int wait;

  /// §6.1 **Busy** (ADR-237): this button's own request is in flight. It is
  /// held, whatever [onPressed] says, and the busy mark takes the leading
  /// glyph's place. A sibling held by the same request stays false.
  final bool busy;

  /// A ghost's ink when its host sets one — §12's action is
  /// `--accent-chip-fg` at rest and on hover, over `--surface` (web
  /// `.kit-notice .btn`). Null: the ghost's own `--fg-muted` / `--fg`.
  final Color? ink;

  const KitButton(
    this.label, {
    super.key,
    this.icon,
    this.onPressed,
    this.variant = KitButtonVariant.primary,
    this.iconTrailing = false,
    this.center = false,
    this.autofocus = false,
    this.wait = 0,
    this.busy = false,
    this.ink,
  });

  const KitButton.primary(this.label,
      {super.key,
      this.icon,
      this.onPressed,
      this.iconTrailing = false,
      this.autofocus = false,
      this.wait = 0,
      this.busy = false})
      : variant = KitButtonVariant.primary,
        center = false,
        ink = null;
  const KitButton.secondary(this.label,
      {super.key,
      this.icon,
      this.onPressed,
      this.autofocus = false,
      this.wait = 0,
      this.busy = false})
      : variant = KitButtonVariant.secondary,
        iconTrailing = false,
        center = false,
        ink = null;
  const KitButton.danger(this.label,
      {super.key,
      this.icon,
      this.onPressed,
      this.autofocus = false,
      this.wait = 0,
      this.busy = false})
      : variant = KitButtonVariant.danger,
        iconTrailing = false,
        center = false,
        ink = null;
  const KitButton.dangerText(this.label,
      {super.key, this.icon, this.onPressed, this.autofocus = false, this.busy = false})
      : variant = KitButtonVariant.dangerText,
        iconTrailing = false,
        center = false,
        wait = 0,
        ink = null;
  const KitButton.ghost(this.label,
      {super.key,
      this.icon,
      this.onPressed,
      this.autofocus = false,
      this.wait = 0,
      this.busy = false,
      this.ink})
      : variant = KitButtonVariant.ghost,
        iconTrailing = false,
        center = false;

  @override
  State<KitButton> createState() => _KitButtonState();
}

class _KitButtonState extends State<KitButton> {
  bool _hover = false;

  /// True only while focus should be SHOWN — keyboard traversal, never a tap
  /// ([FocusableActionDetector.onShowFocusHighlight] answers for the
  /// platform's highlight mode, so a touch screen never draws the ring).
  bool _focusRing = false;

  static const double _height = 36;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final waiting = widget.wait > 0;
    final disabled = widget.onPressed == null || waiting || widget.busy;
    final onPressed = waiting || widget.busy ? null : widget.onPressed;

    late final Color bg;
    late final Color fg;
    List<BoxShadow>? shadow;

    switch (widget.variant) {
      case KitButtonVariant.primary:
        bg = _hover ? t.accentHover : t.accent;
        fg = t.accentFg;
        shadow = AppShadows.s1;
      case KitButtonVariant.secondary:
        bg = _hover ? t.secondaryHover : t.secondary;
        fg = t.secondaryFg;
      case KitButtonVariant.danger:
        // `--critical` stays brick-500 in both themes, so the label is
        // paper-50 — NOT accentFg, which flips dark and would fail contrast.
        bg = _hover ? t.criticalHover : t.critical;
        fg = t.criticalFg;
        shadow = AppShadows.s1;
      case KitButtonVariant.ghost:
        // §49's ghost face paints its `--hover` while it is up (F-227) — a
        // pointer's hover included, so the box draws none of its own; on the
        // chrome, which paints its own, it keeps it.
        final ink = widget.ink;
        bg = !_hover
            ? const Color(0x00000000)
            : ink != null
            ? t.surface
            : KitLiftChrome.of(context)
            ? t.hover
            : const Color(0x00000000);
        fg = ink ?? (_hover ? t.fg : t.fgMuted);
      case KitButtonVariant.dangerText:
        bg = const Color(0x00000000);
        fg = t.criticalText;
    }
    final quiet = widget.variant == KitButtonVariant.dangerText;
    // Through [KitGlyph], so a ported reference glyph (the shelf map's) draws
    // where a sentinel is passed; any Material icon is drawn as [Icon] was.
    final glyph = widget.icon == null
        ? null
        : KitGlyph(widget.icon!, size: 14, color: fg);

    final button = MouseRegion(
      cursor: disabled
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: onPressed,
        // §6.1 State — Held (4.108.0, ADR-145): disabled, waiting or busy,
        // every variant, at the shared token.
        child: Opacity(
          opacity: disabled ? AppSpacing.heldOpacity : 1,
          child: Container(
            height: quiet ? null : _height,
            padding: quiet
                ? const EdgeInsets.symmetric(vertical: 4)
                : const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: AppRadius.controlR(_height),
              boxShadow: shadow,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: widget.center
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                if (glyph != null && !widget.iconTrailing) ...[
                  glyph,
                  SizedBox(width: quiet ? 7 : AppSpacing.s2),
                ],
                // Flexible, not a bare Text: a button in a card that is a
                // quarter of the grid gets a bounded width, and a label one
                // hundredth of a pixel too wide is a striped overflow banner
                // rather than a slightly tight button.
                Flexible(
                  child: kitWaitLabel(
                    widget.label,
                    widget.wait,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTheme.fontSans,
                      fontSize: quiet ? 13 : 14,
                      height: 1,
                      fontWeight: quiet ? FontWeight.w400 : FontWeight.w500,
                      color: fg,
                      decoration: quiet && _hover
                          ? TextDecoration.underline
                          : null,
                      decorationColor: fg,
                    ),
                  ),
                ),
                // §6.1 Busy (ADR-237 addendum 1): the quill writes the ellipsis
                // after the label, in a trailing glyph's place.
                if (widget.busy)
                  KitBusyMark(size: quiet ? 13 : 14, color: fg)
                else if (glyph != null && widget.iconTrailing) ...[
                  const SizedBox(width: AppSpacing.s2),
                  glyph,
                ],
              ],
            ),
          ),
        ),
      ),
    );

    // Enter and Space activate it (the app's default shortcuts map both to
    // ActivateIntent); a disabled button is not a focus target at all, so a
    // panel whose cancel disables in flight cannot be answered by a key.
    return FocusableActionDetector(
      enabled: !disabled,
      autofocus: widget.autofocus,
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onPressed?.call();
            return null;
          },
        ),
      },
      onShowFocusHighlight: (v) => setState(() => _focusRing = v),
      // The kit's focus-visible ring (`outline: 2px solid var(--accent);
      // outline-offset: 2px`), drawn OUTSIDE the button so showing it never
      // moves a pixel. `passthrough`: the button keeps the exact constraints
      // it had before this Stack existed (a loose Stack would let a button a
      // flow stretches shrink back to its label).
      // §49: it lifts toward the hand, the focus ring riding on it — the
      // box casts (ground), a quiet text button's words do (type), and a
      // ghost, which draws nothing at rest, shows its hitbox (ghost).
      child: KitLift(
        face: quiet
            ? KitLiftFace.type
            : widget.variant == KitButtonVariant.ghost
            ? KitLiftFace.ghost
            : KitLiftFace.ground,
        radius: AppRadius.controlR(_height),
        enabled: !disabled,
        child: Stack(
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: [
            button,
            if (_focusRing)
              Positioned(
                left: -4,
                top: -4,
                right: -4,
                bottom: -4,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: t.accent, width: 2),
                      borderRadius: AppRadius.controlR(_height + 8),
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

/// A key hint (`.rsvp-hint`): the key as a `kbd` chip — mono 10 at
/// `--fg-muted` on `--surface-sunken`, a 1px `--border` at `--r-xs`, 3/5
/// padding — then what it does, sans 12 at `--fg-subtle`.
///
/// Only for a gesture or key the client actually honours: a hint for a key
/// nothing binds is a control that lies.
class KitKeyHint extends StatelessWidget {
  final String keyLabel;
  final String text;

  const KitKeyHint(this.keyLabel, this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: BoxDecoration(
            color: t.surfaceSunken,
            border: Border.all(color: t.border),
            borderRadius: AppRadius.xsR,
          ),
          child: Text(keyLabel,
              style: AppTheme.mono(fontSize: 10, height: 1, color: t.fgMuted)),
        ),
        const SizedBox(width: 4),
        Text(text,
            style: TextStyle(
                fontFamily: AppTheme.fontSans, fontSize: 12, color: t.fgSubtle)),
      ],
    );
  }
}

/// §6.2 — tag pill variants.
enum KitTagVariant { shelf, source, accent, ghost }

/// A pill. `3px 10px`, pill radius, sans 12/500, optional 6px leading dot.
///
/// A shelf pill takes its colour from the tag's **stored token name**. Swatches,
/// dots, plates and spines carry a hairline border in every theme — `plum-600`
/// and `ink-500` sit close to the dark-mode page and would otherwise vanish.
class KitTag extends StatelessWidget {
  final String label;
  final KitTagVariant variant;

  /// A `/tags.color` token name. Resolved via [AppColors.shelfColor]; an
  /// unrecognised value falls back to muted rather than failing.
  final String? colorToken;
  final VoidCallback? onTap;

  /// A trailing `×` inside the pill — a chip that stands for one member of a
  /// set the reader can shrink (the sync-folder scope, `sources.md` §Sync
  /// control: "chips with remove affordances"). Null draws no control, and a
  /// set that cannot shrink right now passes null rather than a dead `×`.
  final VoidCallback? onRemove;

  /// §6.1 Busy: the `×` was pressed and its write is in flight.
  final bool removeBusy;

  /// What the `×` does, for a screen reader — the glyph alone says nothing
  /// about WHICH member it removes.
  final String? removeLabel;

  /// The label may be longer than the row the pill sits in (web `.tag-label`
  /// under a `max-width: 100%` pill): the pill stops at its parent's width and
  /// the label ends in an ellipsis. Only where the parent bounds the width —
  /// a Wrap or a column — never in an unbounded horizontal run.
  final bool clip;

  const KitTag(
    this.label, {
    super.key,
    this.variant = KitTagVariant.source,
    this.colorToken,
    this.onTap,
    this.onRemove,
    this.removeBusy = false,
    this.removeLabel,
    this.clip = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    late final Color bg;
    late final Color fg;
    Color? borderColor;

    switch (variant) {
      case KitTagVariant.shelf:
        bg = t.positiveChipBg;
        fg = t.positiveChipFg;
      case KitTagVariant.source:
        bg = t.surfaceSunken;
        fg = t.fgMuted;
      case KitTagVariant.accent:
        bg = t.accentChipBg;
        fg = t.accentChipFg;
        borderColor = t.accentChipBorder;
      case KitTagVariant.ghost:
        bg = const Color(0x00000000);
        fg = t.fgMuted;
        borderColor = t.borderStrong;
    }

    final dot = AppColors.shelfColor(colorToken, dark: t.isDark);

    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: borderColor == null ? null : Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot != null) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dot,
                shape: BoxShape.circle,
                // The hairline that keeps plum-600 and ink-500 visible on the
                // dark page.
                border: Border.all(color: t.border, width: 0.5),
              ),
            ),
            const SizedBox(width: 6),
          ],
          () {
            final text = Text(
              label,
              maxLines: clip ? 1 : null,
              softWrap: clip ? false : null,
              overflow: clip ? TextOverflow.ellipsis : null,
              style: TextStyle(
                fontFamily: AppTheme.fontSans,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: dot != null && variant == KitTagVariant.shelf ? fg : fg,
              ),
            );
            return clip ? Flexible(child: text) : text;
          }(),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            Semantics(
              button: true,
              label: removeLabel ?? 'Remove $label',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onRemove,
                  child: removeBusy
                      ? KitBusyMark(size: 12, color: fg, solo: true)
                      : Icon(Icons.close, size: 12, color: fg),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return onTap == null
        ? pill
        : GestureDetector(onTap: onTap, child: pill);
  }
}

/// §6.3 — a status pill. Mono 10 / 0.1em caps.
class KitStatusPill extends StatelessWidget {
  final String label;
  final bool positive;

  const KitStatusPill(this.label, {super.key, this.positive = false});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s2, vertical: 2),
      decoration: BoxDecoration(
        color: positive ? t.positiveChipBg : t.surfaceSunken,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label.toUpperCase(),
        style: KitText.capsLabel(
          context,
          fontSize: 10,
          letterSpacing: 0.1,
          color: positive ? t.positiveChipFg : t.fgMuted,
        ),
      ),
    );
  }
}

/// The letter chip (Xavier's ruling 2026-10-14; screens/library.md §The
/// letter chip, kit §21's optional part): a §6.3 Status pill on a shelf whose
/// `letter_mode` CHANGES the letter — *Lead* on the connected/positive tone,
/// *Muted* on idle. The tone belongs to the state, never to the label (§6.3).
enum KitLetterChip {
  lead('Lead', positive: true),
  muted('Muted', positive: false);

  const KitLetterChip(this.label, {required this.positive});
  final String label;
  final bool positive;

  /// The rule, in one place. [letterMode] as stored (`lead | mixed | muted`;
  /// absent or unknown reads `mixed`); [letterOn] is `settings/newsletter`
  /// holding `enabled: true` — absent is off, and a read that has not
  /// answered or failed is off too.
  ///
  /// - `mixed`, absent, unknown → none: the build reads only `lead` and
  ///   `muted` (ADR-122 §3), and every untouched shelf is `mixed`, so a chip
  ///   there would sit on every shelf and say nothing;
  /// - letter off → none anywhere: a mode that changes a letter nobody is
  ///   sent changes nothing.
  static KitLetterChip? forShelf(String? letterMode, {required bool letterOn}) {
    if (!letterOn) return null;
    return switch (letterMode) {
      'lead' => KitLetterChip.lead,
      'muted' => KitLetterChip.muted,
      _ => null,
    };
  }

  /// The pill itself — §6.3's own, no glyph (§6.3 gives these tones none).
  Widget pill() => KitStatusPill(label, positive: positive);
}

/// §6.4 — the document plate. Portrait, tinted per type, mono 9 caps.
enum KitBadgeSize {
  /// 26×32 — inline, in a timeline row.
  inline(26, 32, 8),

  /// 36×44 — in a source row.
  row(36, 44, 9),

  /// 34×42, mono 9 — a chapter opening's **lead** (component-kit §6.4 at
  /// 4.98.0: `.ch-folio-row .filebadge`, the reader's header). It was 40×48
  /// from `.reader-head .filebadge`, a dead class the reader never mounts
  /// (ADR-131).
  header(34, 42, 9),

  /// 30×38 — on a source card (`.src-card .filebadge`).
  card(30, 38, 9),

  /// 28×34 — in a form's list (`.st-row .filebadge`, the program editor).
  form(28, 34, 9),

  /// 32×40 — on a processing card (`.proc-row .filebadge`).
  proc(32, 40, 9),

  /// Content-sized — the plate is its label and a hairline, no fixed box: a
  /// readings-day passage card's head (`.sc-p-h .filebadge`, which sets no
  /// width or height), where a 36×44 row plate made each quoted passage read
  /// as a source row.
  chip(null, null, 9),

  /// 22×26, mono 7 — a volume chip on the shelf map (§24, `.rm-badge`).
  mapChip(22, 26, 7),

  /// 18×22, mono 6 — a relation chip in the map's inspector
  /// (`.rm-badge.rm-badge-sm`).
  mapRelation(18, 22, 6),

  /// 30×38, mono 7 — the inspector's identity (`.rm-ident .rm-badge`, which
  /// resizes the plate and keeps `.rm-badge`'s 7px).
  mapIdentity(30, 38, 7);

  /// `null` for [chip]: the plate sizes to its label.
  final double? width;
  final double? height;
  final double fontSize;
  const KitBadgeSize(this.width, this.height, this.fontSize);
}

class KitFileBadge extends StatelessWidget {
  /// `pdf` · `epub` · `web` · `youtube` · `instagram` · `tiktok` · `podcast` · `video` · `note` — anything
  /// else renders neutral. Build it from a document's `type` with [kitDocKind].
  final String kind;
  final KitBadgeSize size;

  const KitFileBadge(this.kind, {super.key, this.size = KitBadgeSize.row});

  /// The plate's own word, which is **not** the kind: an audio source's plate
  /// reads AUDIO, and an unknown kind reads DOC rather than printing whatever
  /// token was passed in. Printing the raw value is the same class of defect as
  /// showing a user the literal status `pending_upload`.
  ///
  /// Keyed by every kind [kKindByType] can produce, and nothing else
  /// (test/kit/file_badge_labels_test.dart reads both directions, and web's
  /// `LABELS`): `video` was missing until 4.105.1's burn-down, so every
  /// uploaded video plated as DOC — a kind the renderer never lists falls
  /// through to the fallback with no error.
  static const labels = <String, String>{
    'pdf': 'PDF',
    'epub': 'EPUB',
    'web': 'WEB',
    // Platform plates abbreviate (4.84.0): a plate is too narrow for a brand
    // name; every surface with room spells it.
    'youtube': 'YT',
    'instagram': 'IG',
    'tiktok': 'TT',
    'podcast': 'AUDIO',
    // 4.13.0 (ADR-049): its own kind, never the audio bucket — a lecture video
    // plated AUDIO would read as a voice memo.
    'video': 'VIDEO',
    'note': 'NOTE',
  };

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final k = kind.toLowerCase();

    late final Color bg;
    late final Color fg;
    late final Color border;

    switch (k) {
      case 'pdf':
        bg = t.accentChipBg;
        fg = t.accentChipFg;
        border = t.accentChipBorder;
      case 'epub':
        bg = t.positiveChipBg;
        fg = t.positiveChipFg;
        border = t.positiveChipBorder;
      case 'web':
      case 'note':
        bg = t.surfaceSunken;
        fg = t.fgMuted;
        border = t.border;
      // The platforms and the recordings take no tint on the reference: no
      // `.filebadge.youtube` (… `.podcast`, `.video`) rule exists, so the
      // plate is the base `.filebadge` — transparent, the hairline, the
      // host's text colour (§6.4: "pdf brick, epub sage, web and note
      // neutral"; F-79 (5)). Filled --surface-sunken here, they read as web.
      case 'youtube':
      case 'instagram':
      case 'tiktok':
      case 'podcast':
      case 'video':
        bg = const Color(0x00000000);
        fg = t.fg;
        border = t.border;
      default:
        bg = t.surfaceSunken;
        fg = t.fgMuted;
        border = t.border;
    }

    return Container(
      width: size.width,
      height: size.height,
      alignment: size.width == null ? null : Alignment.center,
      // A chip's hairline sits a breath off its glyphs; the reference's
      // content-sized plate has none, and its border touches the letters.
      padding: size.width == null
          ? const EdgeInsets.symmetric(horizontal: 3, vertical: 2)
          : null,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.xsR,
        border: Border.all(color: border),
      ),
      child: Text(
        labels[k] ?? 'DOC',
        style: AppTheme.mono(
          fontSize: size.fontSize,
          height: 1,
          letterSpacing: 0.06 * size.fontSize,
          color: fg,
        ),
      ),
    );
  }
}

/// §6.5 — a 34×34 icon button. Icon 17px. [tooltip] is web's `title` +
/// `aria-label`: shown on hover (long-press on touch) and read as the label.
///
/// Icon stroke weight is **1.75 everywhere**, round caps and joins. Flutter's
/// bundled Material icons have a fixed stroke, so the app uses the `_outlined`
/// set throughout — mixing filled and outlined is visible across a screen even
/// when nothing else is wrong.
class KitIconButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;

  /// §6.1 Busy (ADR-237): its own request is in flight, and the mark replaces
  /// the glyph.
  final bool busy;

  const KitIconButton(this.icon,
      {super.key, this.onPressed, this.tooltip, this.color, this.busy = false});

  @override
  State<KitIconButton> createState() => _KitIconButtonState();
}

class _KitIconButtonState extends State<KitIconButton> {
  bool _hover = false;
  static const double _size = 34;

  @override
  Widget build(BuildContext context) {
    final button = _button(context);
    final tip = widget.tooltip;
    return tip == null ? button : Tooltip(message: tip, child: button);
  }

  Widget _button(BuildContext context) {
    final t = Tokens.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        // §49's ghost face (F-227): nothing drawn at rest, its hitbox shown
        // while it is up — the lift paints the `--hover` a pointer's hover
        // used to. On the chrome, which paints its own, the hover stays.
        child: KitLift(
          face: KitLiftFace.ghost,
          radius: AppRadius.controlR(_size),
          enabled: widget.onPressed != null && !widget.busy,
          child: Container(
          width: _size,
          height: _size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _hover && KitLiftChrome.of(context)
                ? t.hover
                : const Color(0x00000000),
            borderRadius: AppRadius.controlR(_size),
          ),
          child: widget.busy
              ? KitBusyMark(size: 15, color: widget.color ?? t.fgMuted, solo: true)
              : Icon(
            widget.icon,
            size: 17,
            color: widget.color ?? (_hover ? t.fg : t.fgMuted),
          ),
        ),
        ),
      ),
    );
  }
}

/// A row of actions that **wraps rather than overflows** — CSS
/// `display: flex; flex-wrap: wrap; gap` over the children, with [grow] as
/// `flex: 1` on each of them.
///
/// Each child keeps at least its natural (max-intrinsic) width; a child that
/// cannot fit beside the ones already on a line starts the next. With [grow],
/// the children on each line then share that line — equally, except where a
/// natural width beats the equal share (a flex item never shrinks below its
/// min-content) — which is `.nl-actions { flex-wrap: wrap } .btn { flex: 1 }`
/// on the Letters card. Without it they stay at their natural width,
/// `.letter-hero .actions { flex-direction: row; flex-wrap: wrap }`.
///
/// Why not `Wrap`: a `Wrap` cannot grow its children, and a `Row` of
/// `Expanded` cannot wrap. At 320 the Letters card's three actions held a
/// nowrap line open past the card (web `9a84288`, gate:phone); a child wider
/// than the whole line is given the line and left to ellipsise its label.
class KitActionFlow extends MultiChildRenderObjectWidget {
  final bool grow;
  final double spacing;
  final double runSpacing;

  const KitActionFlow({
    super.key,
    required super.children,
    this.grow = false,
    this.spacing = AppSpacing.s2,
    this.runSpacing = AppSpacing.s2,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderActionFlow(grow: grow, spacing: spacing, runSpacing: runSpacing);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderActionFlow)
      ..grow = grow
      ..spacing = spacing
      ..runSpacing = runSpacing;
  }
}

class _FlowParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderActionFlow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FlowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FlowParentData> {
  _RenderActionFlow(
      {required bool grow, required double spacing, required double runSpacing})
      : _grow = grow,
        _spacing = spacing,
        _runSpacing = runSpacing;

  bool _grow;
  set grow(bool v) {
    if (v == _grow) return;
    _grow = v;
    markNeedsLayout();
  }

  double _spacing;
  set spacing(double v) {
    if (v == _spacing) return;
    _spacing = v;
    markNeedsLayout();
  }

  double _runSpacing;
  set runSpacing(double v) {
    if (v == _runSpacing) return;
    _runSpacing = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FlowParentData) {
      child.parentData = _FlowParentData();
    }
  }

  List<RenderBox> get _kids {
    final out = <RenderBox>[];
    var c = firstChild;
    while (c != null) {
      out.add(c);
      c = childAfter(c);
    }
    return out;
  }

  @override
  double computeMinIntrinsicWidth(double height) => _kids.fold(0.0, (m, c) {
        final w = c.getMinIntrinsicWidth(height);
        return w > m ? w : m;
      });

  @override
  double computeMaxIntrinsicWidth(double height) {
    final kids = _kids;
    if (kids.isEmpty) return 0;
    return kids.fold(0.0, (a, c) => a + c.getMaxIntrinsicWidth(height)) +
        _spacing * (kids.length - 1);
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      _layout(width, dry: true).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _layout(width, dry: true).height;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      constraints.constrain(_layout(constraints.maxWidth, dry: true));

  @override
  void performLayout() {
    size = constraints.constrain(_layout(constraints.maxWidth, dry: false));
  }

  /// Lines by natural width, then each child's width on its line, then (when
  /// not [dry]) the real layout and the offsets.
  Size _layout(double avail, {required bool dry}) {
    final kids = _kids;
    if (kids.isEmpty) return Size.zero;
    // Each natural width rounded UP to the pixel. A real font's width is
    // fractional, and the floors this layout took until 2026-10-14 (of a
    // natural width, and of a share a hair wider than one) left a label a
    // fraction of a pixel short: it ellipsised its last characters — on a
    // held button, the countdown ("Send now · 0:…"). Whole naturals make a
    // floored share at least the natural of any child it is given to.
    final natural = [
      for (final c in kids)
        (avail.isFinite
                ? c
                    .getMaxIntrinsicWidth(double.infinity)
                    .ceilToDouble()
                    .clamp(0.0, avail)
                : c.getMaxIntrinsicWidth(double.infinity).ceilToDouble())
            .toDouble(),
    ];
    final lines = <List<int>>[];
    var line = <int>[];
    var used = 0.0;
    for (var i = 0; i < kids.length; i++) {
      final need = natural[i] + (line.isEmpty ? 0 : _spacing);
      if (line.isNotEmpty && avail.isFinite && used + need > avail) {
        lines.add(line);
        line = <int>[];
        used = 0;
      }
      used += natural[i] + (line.isEmpty ? 0 : _spacing);
      line.add(i);
    }
    lines.add(line);

    final widths = List<double>.from(natural);
    if (_grow && avail.isFinite) {
      for (final l in lines) {
        final space = avail - _spacing * (l.length - 1);
        final frozen = <int, double>{};
        while (true) {
          final free = l.where((i) => !frozen.containsKey(i)).toList();
          if (free.isEmpty) break;
          final left = space - frozen.values.fold(0.0, (a, b) => a + b);
          final share = left / free.length;
          final over = free.where((i) => natural[i] > share).toList();
          if (over.isEmpty) {
            for (final i in free) {
              frozen[i] = share.floorToDouble();
            }
            break;
          }
          for (final i in over) {
            frozen[i] = natural[i];
          }
        }
        for (final i in l) {
          widths[i] = frozen[i]!;
        }
      }
    }

    var y = 0.0;
    var maxW = 0.0;
    for (var li = 0; li < lines.length; li++) {
      final l = lines[li];
      final sizes = <Size>[];
      for (final i in l) {
        final cons = _grow && avail.isFinite
            ? BoxConstraints.tightFor(width: widths[i])
            : BoxConstraints(maxWidth: widths[i]);
        if (dry) {
          sizes.add(kids[i].getDryLayout(cons));
        } else {
          kids[i].layout(cons, parentUsesSize: true);
          sizes.add(kids[i].size);
        }
      }
      final lineH = sizes.fold(0.0, (m, s) => s.height > m ? s.height : m);
      var x = 0.0;
      for (var k = 0; k < l.length; k++) {
        if (!dry) {
          (kids[l[k]].parentData! as _FlowParentData).offset =
              Offset(x, y + (lineH - sizes[k].height) / 2);
        }
        x += sizes[k].width + (k < l.length - 1 ? _spacing : 0);
      }
      if (x > maxW) maxW = x;
      y += lineH + (li < lines.length - 1 ? _runSpacing : 0);
    }
    return Size(_grow && avail.isFinite ? avail : maxW, y);
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// The theme control as the reference draws it (`shell/AppShell.jsx`
/// `ThemeToggle`, `.theme-toggle`): three GLYPHS — sun, monitor, moon — with
/// their names as titles, no text; a `--surface-sunken` pill track, 3 inside,
/// 1 between, each button a 30×26 pill with its glyph at 15 in --fg-muted, the
/// chosen one `--surface` + `--shadow-1` at --fg. Settings drew a labelled
/// segmented control here (F-80 (3)).
class KitThemeToggle extends StatelessWidget {
  /// 0 light · 1 system · 2 dark.
  final int selected;
  final ValueChanged<int> onChanged;

  const KitThemeToggle(
      {super.key, required this.selected, required this.onChanged});

  static const _items = [
    (Icons.wb_sunny_outlined, 'Light'),
    (Icons.desktop_windows_outlined, 'System'),
    (Icons.dark_mode_outlined, 'Dark'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      label: 'Theme',
      container: true,
      // §49: the picker lifts whole; its options never on their own.
      child: KitLift(
        whole: true,
        radius: AppRadius.pillR(32),
        child: _track(t),
      ),
    );
  }

  Widget _track(Tokens t) {
    return Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: t.surfaceSunken,
          borderRadius: AppRadius.pillR(32),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _items.length; i++) ...[
              if (i > 0) const SizedBox(width: 1),
              Tooltip(
                message: _items[i].$2,
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  label: _items[i].$2,
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: () => onChanged(i),
                    child: _optionTint(
                      on: i == selected,
                      enabled: true,
                      build: (up) => AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      width: 30,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == selected
                            ? t.surface
                            : (up ? t.hover : const Color(0x00000000)),
                        borderRadius: AppRadius.pillR(26),
                        boxShadow: i == selected ? AppShadows.s1 : null,
                      ),
                      child: Icon(_items[i].$1,
                          size: 15, color: i == selected ? t.fg : t.fgMuted),
                    ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
  }
}

/// A checkbox as the reference draws one: the platform's own 13px box,
/// tinted by `accent-color: var(--accent)` — a 1px `--border-strong` square at
/// 2px radius on `--surface`, filled `--accent` with an `--accent-fg` tick
/// when checked. Material's is an 18px square with a 2px rule, which read as
/// a heavier control than every other on the row (F-79 (4)). The tap target
/// is the slot the caller gives it, not the 13px drawn.
class KitCheckbox extends StatelessWidget {
  final bool value;
  final VoidCallback? onChanged;
  final String? semanticsLabel;

  const KitCheckbox(
      {super.key, required this.value, this.onChanged, this.semanticsLabel});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      checked: value,
      label: semanticsLabel,
      enabled: onChanged != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged,
        child: Center(
          child: Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              color: value ? t.accent : t.surface,
              borderRadius: const BorderRadius.all(Radius.circular(2)),
              border: Border.all(color: value ? t.accent : t.borderStrong),
            ),
            child: value
                ? Icon(Icons.check, size: 11, color: t.accentFg)
                : null,
          ),
        ),
      ),
    );
  }
}

/// §6.6 — the control bar (contract 4.5.2): the row of filters between a
/// screen's header and its list, **closed by a 1px `--rule`**.
///
/// The chips wrap and the trailing controls do not. A bar that lets its sort
/// control wrap puts the least important element on a line of its own.
class KitControlBar extends StatelessWidget {
  /// Filter chips. They take the leading side and wrap.
  final List<Widget> filters;

  /// Sort / view controls. They neither wrap nor shrink.
  final List<Widget> trailing;

  /// Search's phone bar (4.108.0, ADR-146; screens/search.md §Phone,
  /// component-kit §1.4 and §6.6): once the bar has stacked, the chips are
  /// ONE row that scrolls sideways instead of a column of wrapping chips, so
  /// the pinned header and bar leave the results their room. A declared
  /// horizontal scroller (§1.4). Every other bar still wraps.
  final bool scrollChips;

  /// The measured count line (search's `.search-result-count`). It **stays
  /// trailing**: last in the trailing row while the bar is one line, and on a
  /// line of its own at the trailing edge once the bar has stacked — the
  /// reference's `margin-left: auto` in a wrapping row. Drawn as a plain
  /// trailing item it wrapped to the LEADING edge (F-78 (5)).
  final Widget? count;

  const KitControlBar({
    super.key,
    this.filters = const [],
    this.trailing = const [],
    this.scrollChips = false,
    this.count,
  });

  /// The bar's own width below which it stacks even on a wide window — the
  /// width the reference's `.browse-controls` gives up its one line at
  /// (720, web 9a84288). A wide window with the rail beside the page can hand
  /// the bar less than that, and a trailing slot that neither wraps nor
  /// shrinks then left the chips a few pixels once Sources' view toggle
  /// joined the sort (F-65).
  static const double _stackBelow = 720;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => _build(
          context,
          compact: MediaQuery.sizeOf(context).width < AppSpacing.compactWidth ||
              (c.hasBoundedWidth && c.maxWidth < _stackBelow),
        ),
      );

  Widget _build(BuildContext context, {required bool compact}) {
    final t = Tokens.of(context);

    final Widget chips = compact && scrollChips
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < filters.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.s2),
                  filters[i],
                ],
              ],
            ),
          )
        : Wrap(
            spacing: AppSpacing.s2,
            runSpacing: AppSpacing.s2,
            children: filters,
          );
    // §6.6: the trailing slot neither wraps nor shrinks — at the width the
    // reference bar is drawn at. Below the compact breakpoint the bar has
    // already stacked, and the slot wraps BETWEEN its items rather than
    // overflowing: a Row that cannot fit does not shrink, it paints the
    // striped bar and clips whatever is last, which on search was the measured
    // count sitting beside two segmented controls. Each control stays whole —
    // what wraps is the boundary between them, never a track (§6.8).
    final wideTail = [...trailing, ?count];
    final tail = compact
        ? Wrap(
            spacing: 10,
            runSpacing: AppSpacing.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: trailing,
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < wideTail.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                wideTail[i],
              ],
            ],
          );

    return Container(
      padding: const EdgeInsets.only(bottom: 14),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.rule)),
      ),
      child: compact
          // Below the compact width the bar stacks, chips first — the same
          // rule the web reference applies at 680px.
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                chips,
                if (trailing.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.s3),
                  Align(alignment: Alignment.centerLeft, child: tail),
                ],
                if (count != null) ...[
                  const SizedBox(height: AppSpacing.s2),
                  Align(alignment: Alignment.centerRight, child: count),
                ],
              ],
            )
          : Row(
              children: [
                Expanded(child: chips),
                if (wideTail.isNotEmpty) ...[
                  const SizedBox(width: AppSpacing.s4),
                  tail,
                ],
              ],
            ),
    );
  }
}

/// §6.7 — a filter chip. **Not a tag pill**: §6.2 labels an object, this
/// narrows a list and answers to a click.
///
/// Selection changes **fill, border and foreground together**, never colour
/// alone. A chip whose count is zero renders **disabled, not hidden** — the
/// chip set is a vocabulary (the document `type` enum, the event families), and
/// dropping the empty ones reshapes the bar per library, so the same filter
/// sits somewhere different for every user.
class KitFilterChip extends StatefulWidget {
  final String label;

  /// The trailing count, in the mono face. Null renders no count at all —
  /// which is not the same as `0`, and `0` is what disables the chip.
  final int? count;
  final bool selected;
  final VoidCallback? onPressed;

  const KitFilterChip(
    this.label, {
    super.key,
    this.count,
    this.selected = false,
    this.onPressed,
  });

  @override
  State<KitFilterChip> createState() => _KitFilterChipState();
}

class _KitFilterChipState extends State<KitFilterChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final disabled = widget.onPressed == null;

    final Color bg = widget.selected ? t.accentSoft : t.surface;
    final Color borderColor = widget.selected
        ? t.accentChipBorder
        : (_hover ? t.borderStrong : t.border);
    final Color fg = widget.selected
        ? t.accentChipFg
        : (_hover ? t.fg : t.fgMuted);

    return MouseRegion(
      cursor:
          disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        // §6.1 Held — it was 0.4 (`.browse-chip:disabled`, ruled 2026-10-13).
        child: Opacity(
          opacity: disabled ? AppSpacing.heldOpacity : 1,
          child: KitLift(
            radius: BorderRadius.circular(999),
            enabled: !disabled,
            child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Flexible (4.84.0): a chip wider than the whole chip column
                // (a brand label at a narrow bar) ellipsises instead of
                // painting the overflow stripe.
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTheme.fontSans,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
                if (widget.count != null) ...[
                  const SizedBox(width: 7),
                  Text(
                    '${widget.count}',
                    style: AppTheme.mono(
                      fontSize: 10.5,
                      color: fg.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }
}

/// Web's `.daypill`: 38 tall, `--r-sm`, a `--border` on `--surface` with
/// `--fg-muted` words, and `--chrome` under `--paper-50` while on. A row of them
/// is the §Sync control's *Ask before importing*.
class KitDayPill extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback? onPressed;

  /// §6.1 Busy: this pill's own write is in flight.
  final bool busy;

  const KitDayPill(this.label,
      {super.key, required this.on, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        enabled: onPressed != null,
        label: label,
        excludeSemantics: true,
        onTap: onPressed,
        child: _DayPillBox(label, on: on, busy: busy, onPressed: onPressed),
      );
}

/// A sync's type choice (5.59.0, ADR-213; web `.sync-types .daypill`): the day
/// pill with a **tick while on**, and a checkbox to assistive technology. A lit
/// pill alone did not say which of two meant "comes in". Write before move:
/// [checked] is what the server returned.
class KitTypeChoice extends StatelessWidget {
  final String label;
  final bool checked;
  final VoidCallback? onPressed;

  /// §6.1 Busy: this pill's own write is in flight.
  final bool busy;

  const KitTypeChoice(this.label,
      {super.key, required this.checked, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) => Semantics(
        checked: checked,
        enabled: onPressed != null,
        label: label,
        excludeSemantics: true,
        onTap: onPressed,
        child: _DayPillBox(label,
            on: checked, tick: checked, busy: busy, onPressed: onPressed),
      );
}

class _DayPillBox extends StatelessWidget {
  final String label;
  final bool on;
  final bool tick;
  final bool busy;
  final VoidCallback? onPressed;

  const _DayPillBox(this.label,
      {required this.on, this.tick = false, this.busy = false, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final disabled = onPressed == null;
    // `--chrome` is the same dark ground in both themes, so its words are the
    // chrome's own step and never a semantic that flips.
    final fg = on ? t.chromeFg : t.fgMuted;
    return MouseRegion(
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Opacity(
          opacity: disabled ? AppSpacing.heldOpacity : 1,
          child: KitLift(
            radius: AppRadius.smR,
            enabled: !disabled && !busy,
            child: Container(
            height: 38,
            constraints: const BoxConstraints(minWidth: 72),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: on ? t.chrome : t.surface,
              borderRadius: AppRadius.smR,
              border: Border.all(
                  color: on ? const Color(0x00000000) : t.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (tick) ...[
                Icon(Icons.check, size: 13, color: fg),
                const SizedBox(width: 6),
              ],
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
                if (busy) KitBusyMark(size: 12, color: fg),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }
}

/// One position of a [KitSegmented].
class KitSegment {
  final String label;
  final IconData? icon;

  /// Draw the icon alone in a 32×30 cell — the reference's `.view-toggle
  /// .vt-btn` (list / cards / shelf), which is this same sunken track with the
  /// same raised selection, holding glyphs instead of words. [label] is then
  /// the segment's accessible name, never drawn.
  final bool iconOnly;

  /// §6.1 Busy: this segment's own write is in flight.
  final bool busy;

  const KitSegment(this.label, {this.icon, this.busy = false})
      : iconOnly = false;

  const KitSegment.icon(IconData this.icon, this.label)
      : iconOnly = true,
        busy = false;
}

/// §6.8 — the segmented control: letter tabs, summary style, sort order.
///
/// **The selection is a raise, not a tint.** The selected segment lifts onto
/// `--surface` with `--shadow-1`, the same way the rail marks its active item.
/// Recolouring in place leaves two flat labels that differ only in shade — and
/// in dark mode, barely.
class KitSegmented extends StatelessWidget {
  final List<KitSegment> segments;
  final int selected;
  final ValueChanged<int>? onChanged;

  /// Fill the available width, segments flexing equally — what the reference
  /// does below 680px, and what a phone always wants.
  final bool expand;

  /// The track's NAME, the label beside it ("Order by", "How often", "View"):
  /// web's `role="group" aria-label` (d35e334). Required, so no track is
  /// announced as a nameless row of buttons — eight of web's sixteen were.
  final String groupLabel;

  const KitSegmented({
    super.key,
    required this.segments,
    required this.selected,
    required this.groupLabel,
    this.onChanged,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
          // Filling needs a width to fill. A segmented control also sits inside
          // a `Wrap`, an `Align` or a shrink-wrapping row — all unbounded — and
          // `Expanded` there is not a layout that looks wrong, it is an
          // assertion that takes the whole screen down. The device run caught
          // exactly this on the organization panel.
          // A view toggle keeps its cells' own width at every size: the
          // reference's `.vt-btn` is 32px on a phone too.
          final glyphs = segments.every((s) => s.iconOnly);
          return _build(context,
              fill: !glyphs &&
                  (expand || compact) &&
                  constraints.hasBoundedWidth);
        },
      );

  Widget _build(BuildContext context, {required bool fill}) => _segTrack(
        context,
        segments: segments,
        fill: fill,
        isOn: (i) => i == selected,
        onTap: onChanged,
        groupLabel: groupLabel,
      );
}

/// §6.8 — the same track, holding a **set** of raised segments.
///
/// The notifications editor's level picker (`screens/notifications.md` §The
/// editor — "a multiselect over error · warning · success · info") is drawn
/// by the reference with the segmented control's own class: one sunken track,
/// every chosen level raised. Same anatomy, same raise, same metrics — only
/// the arity of the selection differs, so it shares the track rather than
/// re-deriving it (the `Wrap` of `FilterChip`s it replaced was inline
/// composition by definition).
class KitSegmentedMulti extends StatelessWidget {
  final List<KitSegment> segments;
  final Set<int> selected;
  final ValueChanged<int>? onToggle;
  final bool expand;

  /// See [KitSegmented.groupLabel].
  final String groupLabel;

  const KitSegmentedMulti({
    super.key,
    required this.segments,
    required this.selected,
    required this.groupLabel,
    this.onToggle,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    // Direction D (notifications.md §Composition; web `.seg.seg-multi`): any
    // subset, so not a §34 Switch — D's outlined track instead of the sunken
    // one, every pressed segment raised on its own, filling its row.
    if (KitDScope.of(context)) {
      return Semantics(
        container: true,
        explicitChildNodes: true,
        label: groupLabel,
        child: _SegMultiD(
          segments: segments,
          isOn: selected.contains,
          onTap: onToggle,
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
        return _segTrack(
          context,
          segments: segments,
          fill: (expand || compact) && constraints.hasBoundedWidth,
          isOn: selected.contains,
          onTap: onToggle,
          groupLabel: groupLabel,
        );
      },
    );
  }
}

/// [KitSegmentedMulti] in D (web `.seg.seg-multi`): `width: 100%; flex-wrap:
/// wrap`, no ground, a 1px `--border-strong` inset at the control radius of
/// 32, 3 inside and 2 between; each segment 26 tall, `0 12px`, at the control
/// radius of 24, sans 12.5/400 — `--fg-muted`, or raised onto `--surface`
/// with `--shadow-1` in `--fg` when pressed. Segments grow from their own
/// width by an equal share of their line (`flex: 1 1 auto`) and wrap when
/// they cannot share one. Held (no handler): every segment at the token.
class _SegMultiD extends StatelessWidget {
  final List<KitSegment> segments;
  final bool Function(int) isOn;
  final ValueChanged<int>? onTap;

  const _SegMultiD({
    required this.segments,
    required this.isOn,
    required this.onTap,
  });

  static const double _gap = 2;
  static const double _padX = 12;

  static TextStyle _style([Color? fg]) => TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        color: fg,
      );

  Widget _segment(BuildContext context, int i) {
    final t = Tokens.of(context);
    final s = segments[i];
    final on = isOn(i);
    final held = onTap == null;
    return Semantics(
      button: true,
      selected: on,
      enabled: !held,
      label: s.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: held ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: held ? null : () => onTap!(i),
          child: Opacity(
            opacity: held ? AppSpacing.heldOpacity : 1,
            child: _optionTint(
              on: on,
              enabled: !held,
              build: (up) => AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOut,
              height: 26,
              padding: const EdgeInsets.symmetric(horizontal: _padX),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? t.surface : (up ? t.hover : const Color(0x00000000)),
                borderRadius: AppRadius.controlR(24),
                boxShadow: on ? AppShadows.s1 : null,
              ),
              child: s.busy
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(
                        child: Text(
                          s.label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
                style: _style(on ? t.fg : t.fgMuted),
                        ),
                      ),
                      KitBusyMark(size: 12, color: on ? t.fg : t.fgMuted),
                    ])
                  : Text(
                      s.label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
                style: _style(on ? t.fg : t.fgMuted),
                    ),
            ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    // §49: the picker lifts whole, its outline kept under the shadow.
    return KitLift(
      whole: true,
      radius: AppRadius.controlR(32),
      enabled: onTap != null,
      child: _track(context, t, scaler),
    );
  }

  Widget _track(BuildContext context, Tokens t, TextScaler scaler) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: AppRadius.controlR(32),
        border: Border.all(color: t.borderStrong),
      ),
      child: LayoutBuilder(builder: (context, c) {
        if (!c.hasBoundedWidth) {
          return Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < segments.length; i++) ...[
              if (i > 0) const SizedBox(width: _gap),
              _segment(context, i),
            ],
          ]);
        }
        // Each segment's natural width, measured as it is DRAWN: the label in
        // the ambient style merged with its own (the theme's body style
        // carries Material's 0.25 tracking, which a bare style leaves out),
        // and a busy segment's mark and its gap beside it (§6.1). Measured
        // short, a label at its natural width lost its last letters (F-112's
        // class; row_width_rounding_test).
        final base = DefaultTextStyle.of(context).style;
        final natural = [
          for (final s in segments)
            () {
              final tp = TextPainter(
                text: TextSpan(text: s.label, style: base.merge(_style())),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                maxLines: 1,
              )..layout();
              final w = tp.width;
              tp.dispose();
              return (w + (s.busy ? KitBusyMark.widthFor(12) : 0) + 2 * _padX).ceilToDouble();
            }(),
        ];
        final avail = c.maxWidth;
        final lines = <List<int>>[];
        var line = <int>[];
        var used = 0.0;
        for (var i = 0; i < natural.length; i++) {
          final need = natural[i] + (line.isEmpty ? 0 : _gap);
          if (line.isNotEmpty && used + need > avail) {
            lines.add(line);
            line = <int>[];
            used = 0;
          }
          used += natural[i] + (line.isEmpty ? 0 : _gap);
          line.add(i);
        }
        if (line.isNotEmpty) lines.add(line);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var l = 0; l < lines.length; l++) ...[
              if (l > 0) const SizedBox(height: _gap),
              Row(children: [
                for (var k = 0; k < lines[l].length; k++) ...[
                  if (k > 0) const SizedBox(width: _gap),
                  SizedBox(
                    width: (natural[lines[l][k]] +
                            ((avail -
                                        lines[l].fold<double>(
                                            0, (a, i) => a + natural[i]) -
                                        _gap * (lines[l].length - 1)) /
                                    lines[l].length)
                                .clamp(0.0, double.infinity))
                        .clamp(0.0, avail)
                        .floorToDouble(),
                    child: _segment(context, lines[l][k]),
                  ),
                ],
              ]),
            ],
          ],
        );
      }),
    );
  }
}

/// The §6.8 track, drawn once for both arities.
Widget _segTrack(
  BuildContext context, {
  required List<KitSegment> segments,
  required bool fill,
  required bool Function(int) isOn,
  required ValueChanged<int>? onTap,
  required String groupLabel,
}) =>
    // §6.8 is a named group of toggle buttons, never a tablist (web d35e334):
    // the track carries its name, and every segment says whether it is the
    // one pressed — a segment that said only its label told a screen reader
    // "Recent, button. Title, button." and nothing about the order in use.
    Semantics(
      container: true,
      explicitChildNodes: true,
      label: groupLabel,
      child: _segTrackBody(context,
          segments: segments, fill: fill, isOn: isOn, onTap: onTap),
    );

/// §49 — a picker's option under the hand (a mouse, keyboard focus or a
/// finger held past the press delay) only TINTS, inside the track that lifts
/// whole (`:is(.seg,.hx-sw,.theme-toggle)>button:not(.on):hover`); the chosen
/// option never does.
Widget _optionTint({
  required bool on,
  required bool enabled,
  required Widget Function(bool up) build,
}) =>
    KitLift.builder(
      moves: false,
      enabled: enabled && !on,
      builder: (context, v, _) => build(v > 0),
    );

Widget _segTrackBody(
  BuildContext context, {
  required List<KitSegment> segments,
  required bool fill,
  required bool Function(int) isOn,
  required ValueChanged<int>? onTap,
}) {
  final t = Tokens.of(context);
  final cursor =
      onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click;

  Widget segment(int i) {
    final s = segments[i];
    final on = isOn(i);
    if (s.iconOnly) {
      // `.vt-btn`: 32×30, radius 4, the glyph 16 in --fg-muted, --fg when on.
      return Semantics(
        button: true,
        selected: on,
        label: s.label,
        excludeSemantics: true,
        child: MouseRegion(
          cursor: cursor,
          child: GestureDetector(
            onTap: onTap == null ? null : () => onTap(i),
            child: _optionTint(
              on: on,
              enabled: onTap != null,
              build: (up) => AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOut,
              width: 32,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? t.surface : (up ? t.hover : const Color(0x00000000)),
                borderRadius: const BorderRadius.all(Radius.circular(4)),
                boxShadow: on ? AppShadows.s1 : null,
              ),
              child: Icon(s.icon, size: 16, color: on ? t.fg : t.fgMuted),
            ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      selected: on,
      enabled: onTap != null,
      label: s.label,
      excludeSemantics: true,
      child: MouseRegion(
      cursor: cursor,
      child: GestureDetector(
        onTap: onTap == null ? null : () => onTap(i),
        child: _optionTint(
          on: on,
          enabled: onTap != null,
          build: (up) => AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          // `.seg button { padding: 7px 10px }`. Filling no longer shares the
          // track EQUALLY (which ellipsised "Successes" on a 390pt phone,
          // F-46): [_segLines] gives each segment at least its label, the way
          // flex:1 with a min-content floor does, and wraps when they cannot.
          padding: EdgeInsets.symmetric(
              horizontal: fill ? _segPadX : 14, vertical: 7),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? t.surface : (up ? t.hover : const Color(0x00000000)),
            borderRadius: AppRadius.xsR,
            boxShadow: on ? AppShadows.s1 : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (s.icon != null) ...[
                Icon(s.icon, size: 14, color: on ? t.fg : t.fgMuted),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  s.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: on ? t.fg : t.fgMuted,
                  ),
                ),
              ),
              if (s.busy) KitBusyMark(size: 13, color: on ? t.fg : t.fgMuted),
            ],
          ),
        ),
        ),
      ),
    ),
    );
  }

  // §6.1 Held (ruled 2026-10-13): a track with no handler — its write in
  // flight — is every segment at the token, the selected one included
  // (`.seg button:disabled`). It drew at full strength until then.
  Widget heldSegment(int i) => onTap == null
      ? Opacity(opacity: AppSpacing.heldOpacity, child: segment(i))
      : segment(i);

  final decoration = BoxDecoration(
    color: t.surfaceSunken,
    borderRadius: AppRadius.smR,
  );
  // §49: a picker lifts WHOLE — its track rises with its selection, and no
  // segment ever lifts out of it on its own.
  Widget whole(Widget track) => KitLift(
        whole: true,
        radius: AppRadius.smR,
        enabled: onTap != null,
        child: track,
      );
  if (!fill) {
    return whole(Container(
      padding: const EdgeInsets.all(3),
      decoration: decoration,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < segments.length; i++) ...[
            if (i > 0) const SizedBox(width: _segGap),
            heldSegment(i),
          ],
        ],
      ),
    ));
  }
  return whole(Container(
    padding: const EdgeInsets.all(3),
    decoration: decoration,
    child: LayoutBuilder(builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      final base = DefaultTextStyle.of(context).style;
      final natural = [
        for (final s in segments) _segNaturalWidth(s, base, scaler),
      ];
      final lines = _segLines(natural, constraints.maxWidth);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var l = 0; l < lines.length; l++) ...[
            if (l > 0) const SizedBox(height: _segGap),
            Row(children: [
              for (var k = 0; k < lines[l].length; k++) ...[
                if (k > 0) const SizedBox(width: _segGap),
                SizedBox(
                  width: lines[l][k].width,
                  child: heldSegment(lines[l][k].index),
                ),
              ],
            ]),
          ],
        ],
      );
    }),
  ));
}

const double _segGap = 2;
const double _segPadX = 10;

/// A segment's max-content width: its label (and icon) plus `.seg button`'s
/// inline padding — what CSS floors a `flex: 1` item at.
double _segNaturalWidth(KitSegment s, TextStyle base, TextScaler scaler) {
  // Measured in the style the label is DRAWN in — the ambient style merged
  // with the segment's own, since a Text inherits whatever it does not set.
  final tp = TextPainter(
    text: TextSpan(
      text: s.label,
      style: base.merge(const TextStyle(
        fontFamily: AppTheme.fontSans,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      )),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  // What sits beside the label: the icon before it, and a busy segment's mark
  // after it (§6.1, ADR-237 addendum 1). A busy mark left out of the measure
  // cut the label of the segment whose write was in flight
  // (row_width_rounding_test).
  final lead = s.icon != null ? 14 + 7 : 0;
  final trail = s.busy ? KitBusyMark.widthFor(13) : 0;
  return (tp.width + lead + trail + 2 * _segPadX).ceilToDouble();
}

/// `.seg { flex-wrap: wrap; gap: 2px }` over `button { flex: 1 }`: segments
/// fill their line in shares that are equal except where a label needs more
/// (a flex item never shrinks below its min-content), and a segment that
/// cannot fit on the current line starts the next one. Returns, per line,
/// each segment's index and resolved width.
List<List<({int index, double width})>> _segLines(
    List<double> natural, double avail) {
  final lines = <List<int>>[];
  var line = <int>[];
  var used = 0.0;
  for (var i = 0; i < natural.length; i++) {
    final need = natural[i] + (line.isEmpty ? 0 : _segGap);
    if (line.isNotEmpty && used + need > avail) {
      lines.add(line);
      line = <int>[];
      used = 0;
    }
    used += natural[i] + (line.isEmpty ? 0 : _segGap);
    line.add(i);
  }
  if (line.isNotEmpty) lines.add(line);

  return [
    for (final l in lines) _segResolve(l, natural, avail),
  ];
}

List<({int index, double width})> _segResolve(
    List<int> line, List<double> natural, double avail) {
  final space = (avail - _segGap * (line.length - 1)).clamp(0.0, avail);
  // Freeze every item whose floor beats the equal share, then re-share what
  // is left among the rest — the flex algorithm's min-violation loop.
  final frozen = <int, double>{};
  while (true) {
    final free = line.where((i) => !frozen.containsKey(i)).toList();
    if (free.isEmpty) break;
    final left = space - frozen.values.fold(0.0, (a, b) => a + b);
    final share = left / free.length;
    final over = free.where((i) => natural[i] > share).toList();
    if (over.isEmpty) {
      for (final i in free) {
        frozen[i] = share;
      }
      break;
    }
    for (final i in over) {
      frozen[i] = natural[i];
    }
  }
  return [
    for (final i in line) (index: i, width: frozen[i]!.floorToDouble()),
  ];
}

/// The switch (`.switch`, app-responsive.css): a 38×22 pill, `--surface-sunken`
/// with a 1px `--border` at rest and the accent fill when on, a 16px knob that
/// travels 2 → 18. Used by every setting row that is a yes/no.
///
/// **Write before move.** This widget has no state of its own: it draws
/// [value] and reports [onChanged]. The screen awaits its request and only
/// then re-renders with the new value — a switch that flips first hides the
/// failure until reload (component-kit.md §Rules, ADR-022).
class KitSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? tooltip;

  /// §6.1 Busy: this switch's own write is in flight. The mark sits on the
  /// knob: a switch writes before it moves, so the knob is what has not moved.
  final bool busy;

  const KitSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.tooltip,
    this.busy = false,
  });

  static const double _w = 38;
  static const double _h = 22;
  static const double _knob = 16;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // §6.1 Held (ruled 2026-10-13): no handler — its write in flight, or
    // nothing it may change — is the whole switch at the token
    // (`.switch.is-busy`). It drew exactly as a live switch until then.
    final held = onChanged == null || busy;
    return Semantics(
      toggled: value,
      label: tooltip,
      enabled: !held,
      child: Opacity(
        opacity: held ? AppSpacing.heldOpacity : 1,
        child: MouseRegion(
          cursor: held ? SystemMouseCursors.basic : SystemMouseCursors.click,
          child: GestureDetector(
            onTap: held ? null : () => onChanged!(!value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              width: _w,
              height: _h,
              decoration: BoxDecoration(
                color: value ? t.accent : t.surfaceSunken,
                borderRadius: AppRadius.pillR(_h),
                border: Border.all(
                  color: value ? const Color(0x00000000) : t.border,
                ),
              ),
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    top: 2,
                    left: value ? _w - _knob - 4 : 2,
                    child: Container(
                      width: _knob,
                  height: _knob,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                        // literal-ok: a switch knob is white on both of its
                        // grounds — the accent fill when on, --surface-sunken
                        // when off — which is the control's convention, not a
                        // surface that flips (`.switch i` on the web).
                        color: Color(0xFFFFFFFF),
                        shape: BoxShape.circle,
                        boxShadow: AppShadows.s1,
                      ),
                  // The knob is a literal white in both themes, so the mark on
                  // it is a raw dark step in both (`.switch i .busy-mark`).
                  child: busy
                      ? const KitBusyMark(size: 11, color: AppColors.mutedForeground, dots: true) // pair-ok: the knob is white in both themes
                      : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bordered text field (`.timefield`): 1px `--border`, `--r-sm`,
/// `--surface`, padding `10px 14px`, an optional 16px leading icon at
/// `--fg-muted`, and the value in the **mono** face at 15 — an address, a time,
/// a label are all data the reader typed, and the reference sets them mono.
///
/// [face] picks the typeface role for the value and its placeholder — mono by
/// default, because that is the data-field case above. A field whose value is
/// a *name* or a *sentence* is not data: web's shelf form sets the name in
/// `.ss-input` (serif 15) and "What belongs here?" in `.sf-desc` (sans 13/1.45),
/// and drawing either in mono read as a different form. The frame is the same
/// for every face; only the type changes.
class KitTextField extends StatefulWidget {
  final TextEditingController controller;
  final KitFieldFace face;
  final String? placeholder;
  final IconData? icon;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;

  /// More than one line makes a note field; the frame is unchanged.
  final int minLines;
  final int maxLines;

  /// False while the write the field feeds is in flight (write before move).
  final bool enabled;

  /// The server's own bound, enforced as the reader types — no counter is
  /// drawn: a refusal past it is still the server's sentence (§14.2).
  final int? maxLength;
  final bool autofocus;

  /// `.rl-input` — the field cut INTO the page: `--surface-sunken`, 38 high,
  /// 11 inline padding, the glyph 15 and 9 before the value. The readings
  /// letter's and the program editor's forms; every other field is laid on
  /// the page at `--surface`.
  final bool sunken;

  const KitTextField({
    super.key,
    required this.controller,
    this.placeholder,
    this.icon,
    this.keyboardType,
    this.onChanged,
    this.minLines = 1,
    this.maxLines = 1,
    this.enabled = true,
    this.maxLength,
    this.autofocus = false,
    this.face = KitFieldFace.mono,
    this.sunken = false,
  });

  @override
  State<KitTextField> createState() => _KitTextFieldState();
}

class _KitTextFieldState extends State<KitTextField> {
  // `.ss-input:focus` draws the accent border and a 4px `--accent-soft` ring;
  // `.timefield` (the mono data field) draws no focus state at all, so the
  // ring belongs to the serif and sans faces only.
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    super.dispose();
  }

  // Tracking is pinned to 0 on EVERY face: a TextField merges its style over
  // the Material 3 `bodyLarge`, whose 0.5 letter-spacing otherwise leaks in —
  // F-38 found it on the serif and sans faces and pinned those; the mono
  // `.timefield` kept it, so every data field (an address, a time) drew ~8%
  // wider than web's for as long as the kit had one (F-49).
  TextStyle _style(Color color) => switch (widget.face) {
        // `.timefield input`
        KitFieldFace.mono =>
          AppTheme.mono(fontSize: 15, color: color, letterSpacing: 0),
        // `.ss-input`
        KitFieldFace.serif =>
          AppTheme.serif(fontSize: 15, color: color, letterSpacing: 0),
        // `.sf-desc`
        KitFieldFace.sans => TextStyle(
            fontFamily: AppTheme.fontSans,
            fontSize: 13,
            height: 1.45,
            letterSpacing: 0,
            color: color,
          ),
        // `.rl-input input`
        KitFieldFace.ui => TextStyle(
            fontFamily: AppTheme.fontSans,
            fontSize: 13.5,
            letterSpacing: 0,
            color: color,
          ),
      };

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final ring = widget.face != KitFieldFace.mono && _focus.hasFocus;
    final sunken = widget.sunken;
    return Container(
      padding: sunken
          ? const EdgeInsets.symmetric(horizontal: 11)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      constraints:
          sunken ? const BoxConstraints(minHeight: 38) : const BoxConstraints(),
      alignment: sunken ? Alignment.centerLeft : null,
      decoration: BoxDecoration(
        color: sunken ? t.surfaceSunken : t.surface,
        borderRadius: AppRadius.smR,
        border: Border.all(color: ring ? t.accent : t.border),
        boxShadow: ring
            ? [BoxShadow(color: t.accentSoft, spreadRadius: 4)]
            : null,
      ),
      child: Row(
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, size: sunken ? 15 : 16, color: t.fgMuted),
            SizedBox(width: sunken ? 9 : 10),
          ],
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              keyboardType: widget.keyboardType,
              onChanged: widget.onChanged,
              minLines: widget.minLines,
              maxLines: widget.maxLines,
              enabled: widget.enabled,
              autofocus: widget.autofocus,
              inputFormatters: widget.maxLength == null
                  ? null
                  : [LengthLimitingTextInputFormatter(widget.maxLength)],
              style: _style(t.fg),
              cursorColor: t.accent,
              // The frame above IS the field. `InputDecoration.collapsed`
              // clears `border` and nothing else, so `app_theme`'s
              // `inputDecorationTheme.enabledBorder` went on applying — every
              // kit field drew a SECOND rounded field inside the first, on
              // every screen that has one, and each piece was individually
              // correct. Each border state is suppressed by name (4.54.x,
              // F-08).
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                hintText: widget.placeholder,
                hintStyle: _style(t.fgSubtle),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The typeface role of a [KitTextField]'s value (design-tokens.md §Type:
/// serif for reading and names, sans for UI sentences, mono for data).
enum KitFieldFace {
  /// Geist Mono 15 — data the reader typed: an address, a time, a label.
  mono,

  /// Source Serif 15 (`.ss-input`) — a name: a shelf's title.
  serif,

  /// Geist 13/1.45 (`.sf-desc`) — a sentence: a shelf's description.
  sans,

  /// Geist 13.5 (`.rl-input input`) — a value in the long forms that share
  /// the readings letter's field: the program editor's name, time and email.
  ui,
}

/// A labelled field group (`.cfg-group` + `.cfg-label`): a mono caps label,
/// with an optional trailing note in the accent text role ("optional"), over
/// the control; groups stack with a 1px `--rule` between them, none above the
/// first. The settings-form rhythm — the same block letter settings uses.
class KitFieldGroup extends StatelessWidget {
  final String label;
  final String? note;
  final Widget child;
  final bool first;

  /// `.cfg-second` — letter settings' readings-letter group: 20px of top
  /// padding and a 4px gap above, because it opens a second letter rather
  /// than another field of the first.
  final bool second;

  const KitFieldGroup({
    super.key,
    required this.label,
    this.note,
    required this.child,
    this.first = false,
    this.second = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // Direction D's Settings and Notifications (web `.dp-set .d-main
    // .cfg-label .l`): the label mono 10.5/0.14em; the first group under a
    // §31 head stands on the head's own spacing, unruled
    // (`.dp-notif .dp-sh + .set-section > .cfg-group:first-child`).
    final d = KitDSetScope.of(context);
    return Container(
      margin: EdgeInsets.only(top: second ? 4 : 0),
      padding: EdgeInsets.only(
          top: d && first ? 0 : (second ? 20 : 18), bottom: 18),
      decoration: BoxDecoration(
        border: first
            ? null
            : Border(top: BorderSide(color: t.rule, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label.toUpperCase(),
                style: d
                    ? KitText.capsLabel(context,
                        fontSize: 10.5, letterSpacing: 0.14, color: t.fgMuted)
                    : KitText.capsLabel(context,
                        fontSize: 10, letterSpacing: 0.12),
              ),
              if (note != null)
                Text(
                  note!,
                  style: AppTheme.mono(fontSize: 11, color: t.accentText),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s3),
          child,
        ],
      ),
    );
  }
}

/// Onboarding's own field group (`.ob-cfg-group`): the label in sans 13/600
/// `--fg` (`.ob-clabel .l`), 10 above its control, with no rule. The host
/// stacks groups 22 apart (`.ob-cfg { gap: 22px }`). Its control keeps its
/// own width: `.ob-timefield` is at most 200 wide, and a stretching column
/// would run it the full measure (F-207's onboarding-letter pair).
class KitObField extends StatelessWidget {
  final String label;
  final Widget child;

  const KitObField({super.key, required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: AppTheme.fontSans,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: t.fg,
          ),
        ),
        const SizedBox(height: 10),
        child,
      ],
    );
  }
}

/// The mono caps label that names a trailing control in a [KitControlBar]
/// ("Order by"). Sits beside the control, not above it.
class KitControlLabel extends StatelessWidget {
  final String text;

  const KitControlLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: KitText.capsLabel(context,
            fontSize: 10,
            letterSpacing: 0.1,
            color: Tokens.of(context).fgSubtle),
      );
}

/// The document-kind vocabulary (component-kit.md §6.4.1) — **one
/// declaration, read in both directions**, exactly as the web reference
/// declares it (`src/shared/FileBadge.jsx` `KIND_BY_TYPE`).
///
/// [kitDocKind] maps a backend `type` to its coarse kind for the plate;
/// [kitTypesForKind] inverts the same table into the `sourceTypes` a chip
/// sends. It was a `switch` until 4.40.0, which cannot be inverted — and a
/// hand-written inverse beside it would be a second copy of the vocabulary,
/// which is how `podcast` and `video` came to have a chip on one screen of
/// three (ADR-064). The table is what `doc_kind_check.py` reads.
const Map<String, String> kKindByType = <String, String>{
  'pdf': 'pdf',

  // `epub` is a live kind (ADR-152): an uploaded book, read in spine order.
  // Search carries it inside the "Books & PDFs" chip (`_searchFolds`).
  'epub': 'epub',

  // The default bucket, named explicitly rather than left to the fallthrough —
  // an exhaustive table is what the gate can check, and it is what makes the
  // inverse able to answer for `note` at all.
  'plain': 'note',
  'docx': 'note',
  'pptx': 'note',
  'image': 'note',
  'image_set': 'note',
  // A Notes volume (5.105.0, ADR-297): a shelf's quick notes, one passage per
  // note — the reader's own writing, so it files beside `plain`.
  'notes': 'note',

  // A web page shares one plate with its legacy alias.
  'article': 'web',
  // Legacy alias of `article`, kept so pre-2.0 documents render (§6.4.1).
  'url': 'web',

  // The platforms are their OWN kinds (4.84.0, ADR-118), named by brand. They
  // were `web` until then, so a reel filed beside an essay under "Web" and the
  // Web chip returned both. The brand IS the kind.
  'youtube': 'youtube',
  'instagram': 'instagram',
  'tiktok': 'tiktok',

  // `audio` (4.10.0) shares the podcast kind: both are timestamped transcripts
  // with real audio behind them, and the badge already reads AUDIO.
  'podcast': 'podcast',
  'audio': 'podcast',

  // `video` (4.13.0, ADR-049) gets its OWN kind rather than joining audio: it
  // is indexed from its audio track alone but it is not a recording, and
  // labelling a lecture video AUDIO is the conflation ADR-049 refused.
  'video': 'video',
  // A post on any other video platform (5.32.0, ADR-189) is a video beside an
  // uploaded one, with no brand of its own; the Video chip sends both.
  'social_video': 'video',
};

/// The source-shape vocabulary (component-kit.md §6.4.2, 4.37.0 ADR-075) —
/// the **second** vocabulary over the same `type` column, and the reason it is
/// a table: what a document *renders as* (§6.4.1 above) is not what its source
/// *is*, and every call site used to infer the second from `gcs_path != null`.
///
/// That is a two-value test over a three-value world, and it files an
/// `image_set` — many objects, no single `gcs_path` — in the `link` branch,
/// which draws **Open the link** over a null.
///
/// `epub` is a `file` (ADR-152): one uploaded book, one stored object.
const Map<String, String> kShapeByType = <String, String>{
  // `file` — one stored object, signable by `fn_get_raw_document_url`. Written
  // by `fn_create_upload_session` BEFORE a byte is uploaded, so the shape
  // holds in every status, `error` and `pending_upload` included.
  'pdf': 'file',
  'docx': 'file',
  'pptx': 'file',
  'epub': 'file',
  'image': 'file',
  'plain': 'file',
  'audio': 'file',
  'video': 'file',

  // `link` — no stored object at all; `source_url` is the whole source. It
  // never calls the endpoint: there is nothing to sign.
  'article': 'link',
  'youtube': 'link',
  'instagram': 'link',
  'tiktok': 'link',
  'podcast': 'link',
  'social_video': 'link',
  'url': 'link',

  // `set` — many objects (`gcs_paths[]`), no single one. The endpoint signs
  // one `gcs_path`, so it answers `signed_url: null` here by construction and
  // carries the pages in `members` instead. A stitched scroll is a `set` too,
  // though typed `image` — read from its `stitch`, not from this table
  // ([kitSourceShape], 5.112.0, ADR-305).
  'image_set': 'set',

  // `none` (5.105.0, ADR-297) — no object and no link: a Notes volume's
  // passages ARE the source, so no control opens one.
  'notes': 'none',
};

/// A document's source shape, from its `type`.
///
/// The field fallbacks are defensive only, for a `type` no release has heard
/// of — `doc_kind_check.py`'s SHAPE direction fails on any writable type the
/// table misses, so they are never load-bearing.
///
/// One exception is read from a field, ahead of the table (5.112.0, ADR-305;
/// §6.4.2 rule 2): a document carrying [stitch] is a `set`, whatever its
/// type. The run that joined its screenshots re-typed it `image`, but its
/// originals are the screenshots that were uploaded — the joined picture is
/// offered beneath them (§15.2 rule 5), never in their place. Its KIND stays
/// `image`'s. Required so every caller passes the document's own record: a
/// caller that left it out would offer View file over the joined picture.
String kitSourceShape({
  String? type,
  String? gcsPath,
  String? sourceUrl,
  required DocumentStitch? stitch,
}) {
  if (stitch != null) return 'set';
  final declared = kShapeByType[type];
  if (declared != null) return declared;
  if (gcsPath != null && gcsPath.isNotEmpty) return 'file';
  if (sourceUrl != null && sourceUrl.isNotEmpty) return 'link';
  return 'set';
}

/// A document `type` → the plate kind ([KitFileBadge]).
String kitDocKind(String type) => kKindByType[type] ?? 'note';

/// The badge word for a backend `type` — its KIND's, never the type itself
/// (web `kindLabel`, `shared/FileBadge.jsx`). The reader's Original jump and
/// its section eyebrow printed `type.toUpperCase()`, so an image set read
/// "IMAGE_SET" (an enum, with its underscore) beside a header plate that says
/// NOTE, and a slide deck read "PPTX" where every other surface calls it a
/// note. One word per document, whichever surface names it (§6.4.1).
///
/// A statement about the file's BYTES ("A DOCX can't be displayed here") is
/// not a name for the document and keeps the format, as on web.
String kitKindLabel(String type) =>
    KitFileBadge.labels[kitDocKind(type)] ?? 'DOC';

/// Every backend `type` a kind renders — the `sourceTypes` a chip should send.
///
/// Empty for a kind no type maps to (a pending kind), which correctly sends no
/// filter rather than a filter that can match nothing.
List<String> kitTypesForKind(String kind) =>
    kKindByType.keys.where((t) => kKindByType[t] == kind).toList();


/// The reference's `select` inside a `.timefield` frame: the same bordered
/// surface as [KitTextField], holding one chosen value and opening a list.
/// Drawn from tokens — Material's dropdown chrome is replaced, not themed.
class KitSelect<T> extends StatelessWidget {
  final T value;
  final List<T> options;
  final String Function(T) label;
  final ValueChanged<T>? onChanged;
  final IconData? icon;

  /// The chosen value's face. A select is not a typed field: web's
  /// `.timefield select` sets it in the SANS at 14 — a zone is a choice from a
  /// list, not data the reader typed — and that is the default here. It drew
  /// mono 15 (the text field's data face) until F-51 put the letter-settings
  /// zone beside the reference. The re-shelve picker is `.ss-input`, a shelf
  /// NAME, and passes [KitFieldFace.serif].
  final KitFieldFace? face;

  /// `.rl-input` — see [KitTextField.sunken].
  final bool sunken;

  const KitSelect({
    super.key,
    required this.value,
    required this.options,
    required this.label,
    this.onChanged,
    this.icon,
    this.face,
    this.sunken = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      padding: sunken
          ? const EdgeInsets.symmetric(horizontal: 11)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      constraints:
          sunken ? const BoxConstraints(minHeight: 38) : const BoxConstraints(),
      alignment: sunken ? Alignment.centerLeft : null,
      decoration: BoxDecoration(
        color: sunken ? t.surfaceSunken : t.surface,
        borderRadius: AppRadius.smR,
        border: Border.all(color: t.border),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: sunken ? 15 : 16, color: t.fgMuted),
            SizedBox(width: sunken ? 9 : 10),
          ],
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isExpanded: true,
                isDense: true,
                dropdownColor: t.surface,
                iconEnabledColor: t.fgMuted,
                style: face == KitFieldFace.serif
                    ? AppTheme.serif(fontSize: 15, color: t.fg)
                    : face == KitFieldFace.mono
                        ? AppTheme.mono(fontSize: 15, color: t.fg)
                        : TextStyle(
                            fontFamily: AppTheme.fontSans,
                            fontSize: face == KitFieldFace.ui ? 13.5 : 14,
                            color: t.fg,
                          ),
                items: [
                  for (final o in options)
                    DropdownMenuItem(value: o, child: Text(label(o))),
                ],
                onChanged: onChanged == null
                    ? null
                    : (v) {
                        if (v != null) onChanged!(v);
                      },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A `select` drawn at its OWN width — a choice inside a row, where
/// [KitSelect] fills its field (F-235). Two grounds, both web's:
///
/// * [sunken] — `.rl-input select`, the syllabus plan's *A test I sit*:
///   `--surface-sunken`, 1px `--border`, `--r-sm`, 38 high, 11 inline, the
///   value in sans 13.5;
/// * otherwise the reorganize sheet's destination (`ReorganizeSheet.jsx`'s
///   inline style): `--surface-raised`, 1px `--border`, `--r-sm`, padding
///   `4px 8px`, the value in the body's sans 16 (`font: inherit`), 32 high.
///
/// [groups] are `<optgroup>`s — a label over its options in the list; one
/// group with a null label is a plain list. The kind of a destination is said
/// by its group, never by an emoji in the option (web's comment: an option
/// cannot hold the kit's glyphs, and 📁/📄 are the platform's art).
class KitInlineSelect<T> extends StatelessWidget {
  final T value;
  final List<(String?, List<T>)> groups;
  final String Function(T) label;
  final ValueChanged<T>? onChanged;
  final bool sunken;

  /// The control's name (`aria-label`, "Destination").
  final String? semanticsLabel;

  const KitInlineSelect({
    super.key,
    required this.value,
    required this.groups,
    required this.label,
    this.onChanged,
    this.sunken = false,
    this.semanticsLabel,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final style = TextStyle(
      fontFamily: AppTheme.fontSans,
      fontSize: sunken ? 13.5 : 16,
      letterSpacing: 0,
      color: t.fg,
    );
    final items = <DropdownMenuItem<T>>[
      for (final (head, options) in groups) ...[
        if (head != null)
          DropdownMenuItem<T>(
            enabled: false,
            child: Text(
              head,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(
                fontWeight: FontWeight.w600,
                color: t.fgSubtle,
              ),
            ),
          ),
        for (final o in options)
          DropdownMenuItem<T>(
            value: o,
            child: Text(
              label(o),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    ];
    return Semantics(
      label: semanticsLabel,
      child: Container(
        padding: sunken
            ? const EdgeInsets.symmetric(horizontal: 11)
            : const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        constraints: BoxConstraints(minHeight: sunken ? 38 : 32),
        decoration: BoxDecoration(
          color: sunken ? t.surfaceSunken : t.surfaceRaised,
          borderRadius: AppRadius.smR,
          border: Border.all(color: t.border),
        ),
        // At its own width — the longest option's — and never wider than its
        // host: a longer name ellipsizes in the field (web's card clips it)
        // where a fixed Row overflowed. Centred in the field's height; an
        // aligned Container would fill whatever width its host offers.
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          child: IntrinsicWidth(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isDense: true,
                isExpanded: true,
                style: style,
                dropdownColor: t.surface,
                borderRadius: AppRadius.smR,
                icon: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: KitGlyph(
                    Icons.keyboard_arrow_down,
                    size: 18,
                    color: onChanged == null ? t.fgSubtle : t.fg,
                  ),
                ),
                items: items,
                onChanged: onChanged == null
                    ? null
                    : (v) {
                        if (v != null) onChanged!(v);
                      },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The reference's `.sf-check` / `.bf-row`: a checkbox, a sans 14/500 title
/// and a sub line at `--fg-muted`. The whole row toggles. Used where a form
/// offers a follow-on step (a shelf's backfill, a delete's re-shelve).
class KitCheckRow extends StatelessWidget {
  final bool value;
  final String title;
  final String? subtitle;
  final ValueChanged<bool>? onChanged;

  /// A row in a list the reader is choosing FROM (the backfill review's
  /// `.bf-row.off`): unchecked, its text drops to half — the row stays, so it
  /// can be taken back.
  final bool dimWhenOff;

  /// A quiet action under the sub line (`.bf-open`: 4 under the reason, at the
  /// leading edge) — a proposal's Open source. Part of the row's text, so it
  /// dims with it; it claims its own press, so pressing it never toggles.
  final Widget? action;

  const KitCheckRow({
    super.key,
    required this.value,
    required this.title,
    this.subtitle,
    this.onChanged,
    this.dimWhenOff = false,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final change = onChanged;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: change == null ? null : () => change(!value),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: Checkbox(
              value: value,
              onChanged: change == null ? null : (v) => change(v ?? false),
              activeColor: t.accent,
            ),
          ),
          const SizedBox(width: 10),
          // `.sf-check-title`/`.bf-title` sans 14/500 at `--fg`; the line
          // beneath (`.sf-check-sub`/`.bf-reason`) at `--fg-muted` — a reason
          // is read, not skimmed past as metadata.
          Expanded(
            child: Opacity(
              opacity: dimWhenOff && !value ? 0.5 : 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: KitText.meta(context)
                          .copyWith(color: t.fg, fontWeight: FontWeight.w500)),
                  if (subtitle != null)
                    Text(subtitle!,
                        style: KitText.small(context, height: 18)),
                  if (action != null) ...[
                    const SizedBox(height: 6), // `.bf-text` gap 2 + margin 4
                    action!,
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The reference's `.stepper` (app-responsive.css): `−` · the number · `+` · a
/// unit line. The buttons are 34×34 at `--r-sm` with a sans 18 glyph, the
/// number serif 28/500 at "opsz" 28 in a 28 minimum width, the unit sans 13 at
/// `--fg-muted`, 12 between parts. It drew a 32 pill and the number in mono 15
/// until 2026-10-14 (found composing the program editor's session caps; no
/// frame had shown one). The bounds are the caller's — the control never
/// invents a range.
class KitStepper extends StatelessWidget {
  final int value;
  final int min;
  final int max;
  final ValueChanged<int>? onChanged;
  final String? unit;

  const KitStepper({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    this.onChanged,
    this.unit,
  });

  Widget _button(BuildContext context, String glyph, VoidCallback? onTap) {
    final t = Tokens.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: glyph == '+' ? 'Increase' : 'Decrease',
      // §6.1 Held (ruled 2026-10-13) — the whole control at the token; it
      // greyed only its glyph until then (`.stepper button:disabled`).
      child: Opacity(
        opacity: onTap == null ? AppSpacing.heldOpacity : 1,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: AppRadius.smR,
              border: Border.all(color: t.border),
            ),
            child: Text(glyph,
                style: TextStyle(
                  fontFamily: AppTheme.fontSans,
                  fontSize: 18,
                  height: 1,
                  color: t.fg,
                )),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final canDown = onChanged != null && value > min;
    final canUp = onChanged != null && value < max;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 6,
      children: [
        _button(context, '−', canDown ? () => onChanged!(value - 1) : null),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 28),
          child: Text('$value',
              textAlign: TextAlign.center,
              style: AppTheme.serif(
                fontSize: 28,
                fontWeight: FontWeight.w500,
                color: t.fg,
                opsz: 28,
              )),
        ),
        _button(context, '+', canUp ? () => onChanged!(value + 1) : null),
        if (unit != null)
          Text(unit!,
              style: TextStyle(
                fontFamily: AppTheme.fontSans,
                fontSize: 13,
                color: t.fgMuted,
              )),
      ],
    );
  }
}

/// §6.2's shelf swatch — the control that PICKS a shelf's colour, and the one
/// place in the app where a raw palette step is the subject rather than a
/// marker.
///
/// **The hairline is not decoration.** `plum-600` and `ink-500` sit within a
/// step or two of the dark-mode page, so a bare disc of either is an invisible
/// option in a row of ten (`screens/library.md` §Shelf color). Selection is a
/// 2px `--fg` ring OUTSIDE that hairline — a swatch cannot mark itself with a
/// tint, because the tint is the thing being chosen.
///
/// [label] is the colour's reader-facing NAME (`Moss`, `Deep plum`), never its
/// token: a swatch announced as `sage-500` names a variable.
class KitSwatch extends StatelessWidget {
  final Color color;
  final String label;
  final bool selected;

  /// Null while a write is in flight — write-before-move, so the row cannot be
  /// re-picked before the request it is waiting on answers.
  final VoidCallback? onTap;

  /// A swatch that SAYS a colour rather than offering one
  /// (`.ss-swatch-current`, `screens/library.md` §Shelf color, ruled
  /// 2026-10-08): a shelf's stored colour that is not one of the twenty. Not a
  /// control — no button role, no pointer, never dimmed as a held control is,
  /// and [tooltip] names it on hover.
  final bool readOnly;
  final String? tooltip;

  /// §6.1 Busy (ADR-237): this swatch's own write is in flight.
  final bool busy;

  const KitSwatch({
    super.key,
    required this.color,
    required this.label,
    this.selected = false,
    this.onTap,
    this.readOnly = false,
    this.tooltip,
    this.busy = false,
  });

  static const double _size = 24;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final swatch = Semantics(
      label: label,
      selected: selected,
      button: !readOnly,
      image: readOnly,
      child: MouseRegion(
        cursor: onTap == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: readOnly ? null : onTap,
          child: Opacity(
            opacity: onTap == null && !readOnly ? AppSpacing.heldOpacity : 1,
            // `.ss-swatch` is border-box: ONE 24 circle whatever its state —
            // the fill under a 2px border that is transparent at rest and
            // --fg when chosen, the --border hairline inset just inside it,
            // --shadow-1 outside. The ring drew OUTSIDE the circle here, so the
            // chosen swatch was 28 among 24s (F-81 (5)).
            child: Container(
              width: _size,
              height: _size,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: AppShadows.s1,
              ),
              foregroundDecoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? t.fg : const Color(0x00000000),
                  width: 2,
                ),
              ),
              padding: const EdgeInsets.all(2),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: t.border),
                ),
                child: busy
                    ? Center(child: KitBusyMark(size: 12, color: t.surface, dots: true))
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
    final tip = tooltip;
    return tip == null ? swatch : Tooltip(message: tip, child: swatch);
  }
}

/// The shelf plate (`.shelf-plate`) — a 30×36 spine-shaped block in a shelf's
/// stored colour, used as the §2.1 **lead** on a shelf's own chapter opening
/// the way a file badge leads a document's.
///
/// Carries the same hairline every swatch, dot and spine does, for the same
/// reason.
class KitShelfPlate extends StatelessWidget {
  /// A `/tags.color` token name; an unrecognised value (or a legacy hex)
  /// resolves muted rather than failing.
  final String? colorToken;

  const KitShelfPlate(this.colorToken, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      width: 30,
      height: 36,
      decoration: BoxDecoration(
        color: AppColors.shelfColor(colorToken, dark: t.isDark) ?? t.fgSubtle,
        borderRadius: AppRadius.xsR,
        border: Border.all(color: t.border),
        boxShadow: AppShadows.s1,
      ),
    );
  }
}

/// The sunken settings panel (`.shelf-settings`) — a disclosure a screen opens
/// under its header: `--surface-sunken`, 1px `--border`, `--r-md`, holding a
/// stack of [KitPanelRow]s.
///
/// A panel, not a card: §5.1 is a sheet laid **on** the page and reads as
/// lifted, and a settings disclosure is the opposite gesture — it is cut into
/// the page, which is what `--surface-sunken` is for.
class KitPanel extends StatelessWidget {
  final List<Widget> children;

  const KitPanel({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: AppRadius.mdR,
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// One row of a [KitPanel] (`.ss-row`): a fixed-width mono caps label naming
/// the control beside it. The label column is fixed so the controls of a panel
/// line up with each other rather than with their own labels.
///
/// `.ss-row` is `flex-wrap: wrap` (gap 16, row-gap 8), and which controls wrap
/// is decided by their flex basis: a `flex: 1` control (the name field, the
/// split body) has a zero basis, always fits, and shrinks beside the label; a
/// control sized by its content (the swatches) wraps WHOLE onto its own line
/// under the label when its natural width does not fit beside it — on a phone
/// the swatches drop under COLOR and wrap across the full width instead of
/// inside the column beside it (F-56; ten in one row then, twenty in two or
/// three since 5.41.0). [sizedByContent] is that basis.
class KitPanelRow extends StatelessWidget {
  final String label;
  final Widget child;

  /// A row whose control is taller than its label (a split proposal) aligns
  /// to the top instead of the centre.
  final bool alignTop;

  /// The control is sized by its content (no `flex: 1`), so the row wraps it
  /// whole under the label when it does not fit beside it.
  final bool sizedByContent;

  const KitPanelRow({
    super.key,
    required this.label,
    required this.child,
    this.alignTop = false,
    this.sizedByContent = false,
  });

  static const double _labelWidth = 64;

  @override
  Widget build(BuildContext context) {
    final labelBox = SizedBox(
      width: _labelWidth,
      child: Padding(
        padding: EdgeInsets.only(top: alignTop ? 6 : 0),
        child: KitControlLabel(label),
      ),
    );
    if (sizedByContent) {
      return Wrap(
        spacing: AppSpacing.s4,
        runSpacing: 8,
        crossAxisAlignment:
            alignTop ? WrapCrossAlignment.start : WrapCrossAlignment.center,
        children: [labelBox, child],
      );
    }
    return Row(
      crossAxisAlignment:
          alignTop ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        labelBox,
        const SizedBox(width: AppSpacing.s4),
        Expanded(child: child),
      ],
    );
  }
}

/// A switch with its label and the line under it (`.or-switch`, the connect
/// page's *Keep in sync*; F-191): the 40-wide switch, 11 apart from the text —
/// [label] sans 13.5/500 at `--fg`, [sub] sans 12/17 at `--fg-subtle`, 3
/// apart. Null [onChanged] holds the switch (`.or-switch.held`).
class KitSyncSwitch extends StatelessWidget {
  final bool value;
  final String label;
  final String sub;
  final ValueChanged<bool>? onChanged;

  const KitSyncSwitch({
    super.key,
    required this.value,
    required this.label,
    required this.sub,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KitSwitch(value: value, tooltip: label, onChanged: onChanged),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: KitText.ui(context, weight: FontWeight.w500)
                      .copyWith(fontSize: 13.5)),
              const SizedBox(height: 3),
              Text(sub,
                  style: KitText.small(context, color: t.fgSubtle, height: 17)),
            ],
          ),
        ),
      ],
    );
  }
}
