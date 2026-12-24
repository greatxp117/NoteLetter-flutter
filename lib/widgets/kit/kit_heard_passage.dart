import 'package:flutter/material.dart';

import '../../theme/app_motion.dart';
import '../../theme/app_spacing.dart';
import '../../theme/tokens.dart';
import 'kit_busy_mark.dart';
import 'kit_controls.dart';
import 'kit_failure.dart';
import 'kit_icon.dart';
import 'kit_lift.dart';
import 'kit_text.dart';
import 'kit_wait.dart';

/// `.heard` — the passage being heard, on a letter's player card between the
/// transport and Speed (screens/letters.md §Listen, 5.123.0, ADR-315): a
/// hairline, the passage's place in mono caps, its source, and the source's two
/// buttons over one quiet line. With no [actions] it names the source alone.
class KitHeardPassage extends StatelessWidget {
  const KitHeardPassage({
    super.key,
    required this.place,
    required this.source,
    required this.actions,
    required this.note,
    this.failure,
  });

  final String place;
  final String source;
  final List<Widget> actions;
  final String note;
  final String? failure;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.only(top: 18),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            place.toUpperCase(),
            style: KitText.monoCaps(context, letterSpacing: 0.1),
          ),
          const SizedBox(height: 5),
          Text(
            source,
            style: KitText.title(
              context,
              fontSize: 17,
              height: 1.3,
              weight: FontWeight.w400,
            ).copyWith(fontStyle: FontStyle.italic),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            KitActionFlow(grow: true, children: actions),
            const SizedBox(height: 10),
            KitWaitNote(note),
          ],
          if (failure != null) ...[
            const SizedBox(height: 8),
            KitFailureInline(failure!),
          ],
        ],
      ),
    );
  }
}

/// `.heard-btn` — a 40-tall pill that is on or off: outlined at rest, the
/// accent's soft ground when on. Busy, it carries §6.1's mark after its label.
class KitHeardAction extends StatelessWidget {
  const KitHeardAction({
    super.key,
    required this.label,
    required this.icon,
    required this.on,
    this.busy = false,
    this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool on;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final color = on ? t.accentText : t.fgMuted;
    final held = onPressed == null;
    return Semantics(
      button: true,
      toggled: on,
      enabled: !held,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Opacity(
          opacity: held ? AppSpacing.heldOpacity : 1,
          child: KitLift(
            radius: BorderRadius.circular(999),
            enabled: !held,
            child: AnimatedContainer(
              duration: AppMotion.durFast,
              curve: AppMotion.easeOut,
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: on ? t.accentSoft : t.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: on ? t.accentChipBorder : t.borderStrong,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  KitIcon(icon, size: 14, color: color),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitText.ui(
                        context,
                      ).copyWith(fontSize: 14, height: 1, color: color),
                    ),
                  ),
                  if (busy) KitBusyMark(size: 14, color: color),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
