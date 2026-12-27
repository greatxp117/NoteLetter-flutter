import 'package:flutter/widgets.dart';
import '../../theme/app_motion.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'kit_lift.dart';
import 'kit_shell.dart' show KitGlyph;
import 'kit_text.dart';
import 'kit_underline.dart';

/// First-run setup's own parts (`spec/screens/onboarding.md` §Composition; web
/// `app-onboarding-wizard.css`). The check card is [KitObCheck], a labeled
/// control [KitObField]; both are older and live with the forms.

/// What a step adds under its control (`.ob-note`): the app's own words, 14 at
/// `--fg-muted`, 18 below what it is about.
class KitObNote extends StatelessWidget {
  final String text;
  const KitObNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Text(
      text,
      style: KitText.said(
        context,
        fontSize: 14,
        height: 1.5,
        color: Tokens.of(context).fgMuted,
      ),
    ),
  );
}

/// A mission to start from (`.ob-preset`): a pill with a dot, lit while the box
/// holds exactly its words.
class KitObPreset extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  const KitObPreset(
    this.label, {
    super.key,
    required this.selected,
    required this.onPressed,
  });

  @override
  State<KitObPreset> createState() => _KitObPresetState();
}

class _KitObPresetState extends State<KitObPreset> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final on = widget.selected;
    final fg = on ? t.accentChipFg : t.fgMuted;
    return Semantics(
      button: true,
      selected: on,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onPressed,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: KitLift(
            radius: AppRadius.pillR(36),
            child: AnimatedContainer(
              duration: AppMotion.durFast,
              curve: AppMotion.easeQuill,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: on ? t.accentSoft : (_hover ? t.hover : t.surface),
                borderRadius: AppRadius.pillR(36),
                border: Border.all(color: on ? t.accent : t.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: fg.withValues(alpha: .7),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTheme.fontSans,
                        fontSize: 13,
                        fontWeight: on ? FontWeight.w500 : FontWeight.w400,
                        color: fg,
                      ),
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

/// One line of [KitObSummary]: what it is, what it was left at, and the way
/// back to the step that sets it.
class KitObSummaryRow {
  final IconData icon;
  final String label;
  final String value;
  final String? action;
  final VoidCallback? onTap;

  const KitObSummaryRow({
    required this.icon,
    required this.label,
    required this.value,
    this.action,
    this.onTap,
  });
}

/// What setup ended with (`.ob-summary`): one card of rows, a quiet label over
/// the reader's own answer in the reading serif.
class KitObSummary extends StatelessWidget {
  final List<KitObSummaryRow> rows;
  const KitObSummary({super.key, required this.rows});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.mdR,
        border: Border.all(color: t.border),
        boxShadow: AppShadows.s1,
      ),
      child: Column(
        children: [
          for (final (i, r) in rows.indexed)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              decoration: i == 0
                  ? null
                  : BoxDecoration(
                      border: Border(top: BorderSide(color: t.rule)),
                    ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.accentSoft,
                      borderRadius: AppRadius.smR,
                    ),
                    child: KitGlyph(r.icon, size: 17, color: t.accent),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.label,
                          style: KitText.label(context, color: t.fgSubtle),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          r.value,
                          style: AppTheme.serif(
                            SerifRole.reading,
                            t,
                            fontSize: 16,
                            height: 24 / 16,
                            color: t.fg,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (r.action != null) ...[
                    const SizedBox(width: 14),
                    KitObLink(r.action!, onTap: r.onTap),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A quiet way out or back (`.ob-sum-edit`, `.ob-skip`): underlined, no arrow.
class KitObLink extends StatefulWidget {
  final String label;
  final double fontSize;
  final VoidCallback? onTap;
  const KitObLink(this.label, {super.key, this.fontSize = 12.5, this.onTap});

  @override
  State<KitObLink> createState() => _KitObLinkState();
}

class _KitObLinkState extends State<KitObLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final color = _hover ? t.accentText : t.fgMuted;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: KitLift(
            face: KitLiftFace.type,
            // A thumb's room, over words 17 tall.
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 13),
              child: KitUnderline(
                color: t.linkDecor,
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontFamily: AppTheme.fontSans,
                    fontSize: widget.fontSize,
                    color: color,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
