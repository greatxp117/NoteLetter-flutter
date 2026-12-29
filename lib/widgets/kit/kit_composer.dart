import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_radius.dart';
import '../../theme/app_motion.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/tokens.dart';
import 'kit_d_parts.dart' show KitD;
import '../../shared/cooldown.dart' show waitSuffix;
import 'kit_failure.dart';
import 'kit_keyboard.dart' show KitKeyboard;
import 'kit_wait.dart' show KitWaitNote;
import 'kit_busy_mark.dart';
import 'kit_icon.dart';
import 'kit_text.dart';

/// §38: a docked composer is one card over the page, on the ground and edge of
/// what stands over it (§1.7), with no border; while its field has focus, a 1px
/// accent line stands round it.
class KitDockCard extends StatelessWidget {
  final FocusNode focus;
  final Widget child;

  const KitDockCard({super.key, required this.focus, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return ListenableBuilder(
      listenable: focus,
      child: child,
      builder: (context, child) => AnimatedContainer(
        duration: KitD.dur(context, AppMotion.durFast),
        curve: AppMotion.easeOut,
        decoration: BoxDecoration(
          color: t.surfaceOver,
          borderRadius: AppRadius.xlR,
          // Last is on top: the focus line lies over the card's hairline.
          boxShadow: [
            ...t.shadowOver,
            if (focus.hasFocus)
              BoxShadow(color: t.accent, spreadRadius: 1),
          ],
        ),
        child: child,
      ),
    );
  }
}

/// §10 — the composer dock: a persistent input anchored to the bottom of a
/// scrolling pane.
///
/// **Required parts** — a **gradient scrim** rising from the page colour, so
/// content dissolves under the dock rather than colliding with it (the scrim
/// ignores pointer events; the composer does not) · the composer card ·
/// leading icon controls and a **filled circular send control**.
///
/// The input is **italic serif 17/24**, not the UI sans: a prompt is written,
/// not typed into a form field. Dropping that is one of the ways a screen stops
/// looking like this app while every colour in it stays correct.
///
/// It is a **dock, not a card** — it belongs to the frame, which is what makes
/// it right for a conversation (Ask, Support) and wrong for a form.
class KitComposerDock extends StatelessWidget {
  /// How far the scrim rises above the dock (the reference's `::before`,
  /// `bottom: 100%`). A scroller the dock floats over reserves the dock's
  /// height AND this, so the support footer at the end of its scroll rests
  /// clear of the fade (ADR-173).
  static const double scrimRise = 44;

  final TextEditingController controller;
  final String placeholder;

  /// Null disables the send control — the "nothing to send" and "in flight"
  /// states are both expressed this way.
  final VoidCallback? onSend;

  /// True while the endpoint has not answered. The control shows progress and
  /// **the text stays in the box** — the caller must not clear it until the
  /// send resolves (ADR-022).
  final bool busy;

  /// Leading icon controls, if the screen has any.
  final List<Widget> leading;

  /// Rendered above the composer, inside the dock: the endpoint's own
  /// rejection copy. It sits here rather than in the transcript because the
  /// text it refers to is still in the box.
  final String? error;

  final int? maxLength;
  final int minLines;
  final int maxLines;

  /// §6.1 Waiting (4.107.0, ADR-140): seconds left on a cooldown the send was
  /// refused with. Above zero the send control is disabled and, having no
  /// label, carries ` · m:ss` in its accessible title — the server's sentence
  /// goes in [waitNote], the same slot as [error]. The text stays in the box.
  final int waitLeft;

  /// The cooldown's sentence while [waitLeft] runs: the calm caption in the
  /// dock's sentence slot, never §14.2 (support.md, 4.108.0, ADR-145). It
  /// takes the slot over [error] — one sentence at a time.
  final String? waitNote;

  const KitComposerDock({
    super.key,
    required this.controller,
    required this.placeholder,
    this.onSend,
    this.busy = false,
    this.leading = const [],
    this.error,
    this.maxLength,
    this.minLines = 1,
    this.maxLines = 5,
    this.waitLeft = 0,
    this.waitNote,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final compact = MediaQuery.sizeOf(context).width < AppSpacing.compactWidth;
    final gutter = compact
        ? AppSpacing.frameGutterCompact
        : AppSpacing.frameGutter;

    return Stack(
      // The scrim rises 44px ABOVE the dock (the reference's `::before` with
      // `bottom: 100%`), so the stack must not clip it.
      clipBehavior: Clip.none,
      children: [
        // The scrim: transparent → --bg, and pointer-transparent so the
        // content it dissolves stays reachable. It covers the dock and the
        // 44px above it — never the page: an `Align` with no height factor
        // expands to its constraints, and this dock once filled the whole
        // pane with its gradient, washing the header (found by QUEUE F-03's
        // composition assert, not by eye).
        Positioned(
          left: 0,
          right: 0,
          top: -KitComposerDock.scrimRise,
          bottom: 0,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [t.bg.withValues(alpha: 0), t.bg],
                ),
              ),
            ),
          ),
        ),
        Padding(
          // On a phone the dock sits at the screen's bottom edge now that the
          // footer ends the scroll instead of standing under it (ADR-173), so
          // it clears the home indicator as web's does
          // (`calc(16px + env(safe-area-inset-bottom))`).
          padding: EdgeInsets.fromLTRB(gutter, AppSpacing.s4, gutter,
              math.max(22, AppSpacing.s4 + MediaQuery.paddingOf(context).bottom)),
          child: Align(
            alignment: Alignment.bottomCenter,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSpacing.frameReading,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (waitNote != null)
                    // §6.1 — a wait is the calm caption (4.108.0).
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: AppSpacing.s2,
                        left: AppSpacing.s2,
                      ),
                      child: KitWaitNote(waitNote!),
                    )
                  else if (error != null) ...[
                    // §14.2 — the rejection at the control that refused. This
                    // was the same three declarations written out again; a kit
                    // file re-spelling a pattern is the drift the kit exists
                    // to make land once (ADR-070).
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: AppSpacing.s2,
                        left: AppSpacing.s2,
                      ),
                      child: KitFailureInline(error!),
                    ),
                  ],
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: t.surface,
                      borderRadius: AppRadius.xlR,
                      border: Border.all(color: t.border),
                      boxShadow: AppShadows.s3,
                    ),
                    // The border stands inside the padding: 64 at one line.
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(21, 13, 15, 13),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final control in leading) ...[
                            control,
                            const SizedBox(width: AppSpacing.s2),
                          ],
                          Expanded(
                            child: TextField(
                              controller: controller,
                              minLines: minLines,
                              maxLines: maxLines,
                              maxLength: maxLength,
                              textInputAction: TextInputAction.newline,
                              style: KitText.body(context),
                              decoration: InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                counterText: '',
                                contentPadding: EdgeInsets.zero,
                                hintText: placeholder,
                                hintStyle: KitText.body(context)
                                    .copyWith(color: t.fgSubtle),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.s2),
                          _SendControl(
                              onSend: onSend, busy: busy, wait: waitLeft),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The filled circular send control — 38×38, `--r-pill`, `--accent` on
/// `--accent-fg`.
class _SendControl extends StatelessWidget {
  final VoidCallback? onSend;
  final bool busy;
  final int wait;

  const _SendControl({this.onSend, this.busy = false, this.wait = 0});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final waiting = wait > 0 && !busy;
    final enabled = onSend != null && !busy && !waiting;
    // An icon control has no label to carry the wait, so its accessible title
    // does (`title="Send to support · 0:09"` on the reference) — and, while it
    // waits, a tooltip says the same to a pointer.
    final title = 'Send${waiting ? waitSuffix(wait) : ''}';
    final control = Semantics(
      button: true,
      enabled: enabled,
      label: title,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          // Kit §44 rule 5: sending ends editing.
          onTap: enabled
              ? () {
                  KitKeyboard.endEditing();
                  onSend!();
                }
              : null,
          // Held is the SAME control at `--held-opacity` (component-kit §6.1
          // State — Held; ruled again 2026-10-13, F-103), not a different,
          // grey one: a grey disc read as a secondary button, and the
          // reference's send is solid whether or not it can fire. Empty,
          // waiting AND busy are held — the reference disables its send while
          // a turn is in flight. It was 0.45 (`.sup-send`'s old figure) and
          // full strength while busy.
          child: Opacity(
            opacity: enabled ? 1 : AppSpacing.heldOpacity,
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: t.solid,
                shape: BoxShape.circle,
              ),
              child: busy
                  ? KitBusyMark(size: 16, color: t.solidFg, solo: true)
                  // `IcoSend` is a right arrow (`M5 12h14M13 5l7 7-7 7`).
                  : KitIcon(Icons.arrow_forward, size: 17, color: t.solidFg),
            ),
          ),
        ),
      ),
    );
    return waiting ? Tooltip(message: title, child: control) : control;
  }
}
