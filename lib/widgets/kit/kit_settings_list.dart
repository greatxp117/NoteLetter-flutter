// Settings as a native app draws them (screens/settings.md §Phone (native);
// Xavier, 2026-12-21: "Settings needs to be reviewed, it just doesn't feel
// usable/pretty/cohesive right now"; he chose the native drill-down).
//
// The root is a short list a thumb can scan: your account in a card at the
// top, then grouped rows — a glyph on the chrome's plate, the setting's name,
// what it is set to now, a chevron — each opening a page of its own. The
// paragraphs that explained every row on one long page stay, on the page the
// row opens, beside the control they explain.

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_d_parts.dart';
import 'kit_icon.dart';
import 'kit_lift.dart';
import 'kit_shell.dart' show KitGlyph;
import 'kit_text.dart';

TextStyle _sans(
  double size, {
  FontWeight? weight,
  required Color color,
  double? height,
  double? spacing,
}) => TextStyle(
  fontFamily: AppTheme.fontSans,
  fontSize: size,
  fontWeight: weight,
  height: height,
  letterSpacing: spacing,
  color: color,
);

/// One group of the list: an optional [label] above an inset card of [rows]
/// (hairlines between them, set in past the plate), and an optional [footnote]
/// under it.
class KitSetListGroup extends StatelessWidget {
  final String? label;
  final String? footnote;
  final List<Widget> rows;

  const KitSetListGroup({
    super.key,
    this.label,
    this.footnote,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final shown = rows.toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                label!,
                style: KitText.label(context, color: t.fgSubtle),
              ),
            ),
          Container(
            decoration: BoxDecoration(
              color: t.surface,
              border: Border.all(color: t.border),
              borderRadius: AppRadius.lgR,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < shown.length; i++)
                  // The hairline is drawn on the row: it takes no height.
                  if (i == 0)
                    shown[i]
                  else
                    Stack(
                      children: [
                        shown[i],
                        Positioned(
                          left: 56,
                          right: 0,
                          top: 0,
                          height: 1,
                          child: ColoredBox(color: t.rule),
                        ),
                      ],
                    ),
              ],
            ),
          ),
          if (footnote != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                footnote!,
                style: _sans(13, height: 19 / 13, color: t.fgMuted),
              ),
            ),
        ],
      ),
    );
  }
}

/// The glyph on the chrome's plate: 30 square, `--r-sm`, the plum chrome
/// under a paper glyph — the app's own two colors, the same on every row.
class KitSetPlate extends StatelessWidget {
  final IconData icon;
  final bool quiet;
  const KitSetPlate(this.icon, {super.key, this.quiet = false});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: quiet ? t.surfaceSunken : t.chrome,
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      // [KitGlyph], not [KitIcon]: the quill and the sparkle are painted
      // sentinels, which a plain icon draws as a stray letter.
      child: KitGlyph(icon, size: 17, color: quiet ? t.fg : t.chromeFg),
    );
  }
}

/// One row: the plate, the name, what it is set to now (`--fg-muted`, at the
/// trailing edge) and a chevron; the whole row opens its page. A row with no
/// [onTap] is information. [trailing] replaces the value and chevron (a
/// switch a row carries inline). [danger] draws the name in the accent text
/// and no plate (Sign out).
class KitSetListRow extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;
  final bool chevron;

  const KitSetListRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.onTap,
    this.trailing,
    this.danger = false,
    this.chevron = true,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    Widget row(bool hover) => AnimatedContainer(
      duration: KitD.dur(context, AppMotion.durFast),
      constraints: const BoxConstraints(minHeight: 52),
      padding: EdgeInsets.fromLTRB(icon == null ? 16 : 13, 10, 12, 10),
      color: hover ? t.hover : null,
      child: Row(
        children: [
          if (icon != null) ...[KitSetPlate(icon!), const SizedBox(width: 13)],
          Expanded(
            child: Column(
              crossAxisAlignment: danger
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: _sans(
                    16,
                    height: 21 / 16,
                    weight: FontWeight.w500,
                    color: danger ? t.accentText : t.fg,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _sans(13, height: 18 / 13, color: t.fgMuted),
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else ...[
            if (value != null)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: Text(
                    value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: _sans(15, height: 21 / 15, color: t.fgMuted),
                  ),
                ),
              ),
            if (onTap != null && chevron && !danger)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: KitIcon(
                  Icons.chevron_right,
                  size: 20,
                  color: t.fgSubtle,
                ),
              ),
          ],
        ],
      ),
    );
    final tap = onTap;
    if (tap == null) return row(false);
    return KitDTap(
      lift: KitLiftFace.row,
      label: value == null ? title : '$title, $value',
      onTap: tap,
      builder: (context, hover, focus) => row(hover),
    );
  }
}

/// Your account, at the head of Settings: the initials on the chrome's
/// plate, your name (or *Your account*) over your email, opening the Account
/// page.
class KitSetAccountCard extends StatelessWidget {
  final String initials;
  final String name;
  final String? email;
  final VoidCallback onTap;

  const KitSetAccountCard({
    super.key,
    required this.initials,
    required this.name,
    this.email,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: KitDTap(
        key: const ValueKey('set-account-card'),
        lift: KitLiftFace.ground,
        label: 'Your account: $name',
        onTap: onTap,
        builder: (context, hover, focus) => Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          decoration: BoxDecoration(
            color: hover ? t.hover : t.surface,
            border: Border.all(color: t.border),
            borderRadius: AppRadius.lgR,
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: t.chrome,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  initials,
                  style: AppTheme.serif(
                    SerifRole.heading,
                    t,
                    fontSize: 20,
                    color: t.chromeFg,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.serif(
                        SerifRole.heading,
                        t,
                        fontSize: 20,
                        height: 25 / 20,
                        color: t.fg,
                      ),
                    ),
                    if (email != null && email!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          email!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _sans(14, height: 19 / 14, color: t.fgMuted),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        'Plan, account and sign out',
                        style: _sans(13, height: 18 / 13, color: t.fgSubtle),
                      ),
                    ),
                  ],
                ),
              ),
              KitIcon(Icons.chevron_right, size: 20, color: t.fgSubtle),
            ],
          ),
        ),
      ),
    );
  }
}
