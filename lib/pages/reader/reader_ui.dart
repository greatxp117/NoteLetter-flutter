import 'package:flutter/material.dart';
import '../../theme/app_shadows.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';

/// Shared reader-panel chrome.
///
/// Two jobs, and they are different: the getters are a **token facade** for the
/// brightness (the `Html` style map needs a `Tokens` object, and six panels
/// need the same handful of colours); the builders below are the reader's own
/// **component layer** — the panel intro, the panel note, the empty state and
/// the panel strip.
///
/// Every one of those builders composes its type from `KitText`. A screen that
/// reaches for a local helper instead of the kit drifts exactly as far as one
/// that writes the style inline (ADR-041).
///
/// The panel strip lives here rather than in `lib/widgets/kit/` on purpose:
/// §6.8 says the segmented control is **not tabs** and no kit pattern draws
/// one, so this is the reader's own device and naming it a kit pattern would
/// be a `/contract-change`, not a refactor.
class ReaderUi {
  /// The page's tokens, its part's accent with them, so a caller that needs a
  /// token this facade does not name (the Html style map) adds no third copy.
  final Tokens tokens;

  /// Inside one of the D page's sections (§31's head names it), a panel's
  /// opening eyebrow is not drawn twice (web `.rx .panel-intro >
  /// .eyebrow:first-child { display: none }`).
  final bool inSection;
  ReaderUi(BuildContext context)
      : tokens = Tokens.of(context),
        inSection = ReaderSectionScope.of(context);

  // Every getter is a semantic token, never a palette step. They were raw
  // `AppColors` pairs until F-43 — the same values for eleven of them, and the
  // twelfth is why that mattered: [surface] was `--surface-raised` in light
  // and `--secondary`'s white wash in dark, two different roles under one
  // name, so nothing could say which one a box was meant to be. It is
  // `--surface-raised` in both now. A raw pair is also how `criticalText` sat
  // pinned to its light step after 4.21.0 (ADR-057) made the severities flip,
  // drawing the reader's error text in the accent in dark.
  Color get muted => tokens.fgMuted;
  Color get border => tokens.border;
  Color get card => tokens.surface;
  Color get surface => tokens.surfaceRaised;
  Color get fg => tokens.fg;
  Color get primary => tokens.accent;
  Color get accentFg => tokens.accentFg;
  Color get criticalText => tokens.criticalText;
  Color get rule => tokens.rule;
  Color get subtle => tokens.fgSubtle;
  Color get sunken => tokens.surfaceSunken;
  Color get positive => tokens.positive;

  /// The section label opening a panel (web `.eyebrow`) — the kit's type role,
  /// not a local approximation of it.
  Widget eyebrow(String text) => KitLabel(text);

  /// `.lt-head` — the label over a text that follows along: a line of 24 with
  /// 12 under it.
  Widget textHead(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(text,
            style: KitText.label(context).copyWith(height: 24 / 13.5)),
      );

  /// The explanatory paragraph under a panel's eyebrow (web `.panel-note`):
  /// NoteLetter's own words, so the sans at 450 in `--fg-lede`, 14.5/1.5, at
  /// most 64ch.
  Widget note(String text) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: ReaderNote(text),
      );

  Widget intro(String eyebrowText, [String? noteText]) {
    if (inSection && noteText == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!inSection) eyebrow(eyebrowText),
          if (noteText != null)
            inSection ? ReaderNote(noteText) : note(noteText),
        ],
      ),
    );
  }

  /// `.rsvp-track` — the 4px progress rail Listen and Speed read share: a
  /// `--surface-sunken` pill with an `--accent` fill, and [under] it what the
  /// rail measures (Listen's times). Where [onSeek] is given a tap or a drag
  /// seeks to that fraction, as the reference's `onTrack` does. It is drawn,
  /// not a Material [Slider]: the slider's thumb and overlay are no part of
  /// the reference, and its inactive track is `--border`, a line rather than a
  /// well.
  Widget track(double fraction,
          {void Function(double)? onSeek, Widget? under}) =>
      LayoutBuilder(builder: (context, box) {
        void at(double dx) =>
            onSeek?.call((dx / box.maxWidth).clamp(0.0, 1.0));
        final rail = SizedBox(
          height: 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: ColoredBox(
              color: sunken,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: fraction.clamp(0.0, 1.0),
                  heightFactor: 1,
                  child: ColoredBox(color: primary),
                ),
              ),
            ),
          ),
        );
        final drawn = under == null
            ? rail
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [rail, under],
              );
        if (onSeek == null) return drawn;
        // A 4px rail is not a target a finger can find: the hit area is 24,
        // the rail in its middle, laid over what stands under it so the rail
        // and its times keep the reference's distance.
        return Stack(children: [
          Padding(
            padding: EdgeInsets.only(top: 10, bottom: under == null ? 10 : 0),
            child: drawn,
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 24,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => at(d.localPosition.dx),
              onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
            ),
          ),
        ]);
      });

  /// `.player-play` / `.rsvp-play` — the 60px `--solid` disc with
  /// `--shadow-1` that both transports center on. A play triangle's mass sits
  /// left of its box, so [nudge] moves it right while the Play glyph shows
  /// (`.is-play`, 3px on Listen; `:not(.is-pause)`, 2px on Speed read).
  Widget playButton(
          {required IconData icon,
          required VoidCallback onTap,
          double iconSize = 26,
          double nudge = 0,
          String? tooltip}) =>
      Tooltip(
        message: tooltip ?? '',
        // The shadow lies under the disc, not on it.
        child: DecoratedBox(
          decoration: const BoxDecoration(
              shape: BoxShape.circle, boxShadow: AppShadows.s1),
          child: Material(
            color: tokens.solid,
            shape: const CircleBorder(),
            elevation: 0,
            child: InkWell(
              customBorder: const CircleBorder(),
              hoverColor: tokens.solidHover,
              onTap: onTap,
              child: SizedBox(
                width: 60,
                height: 60,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.only(left: nudge),
                    child:
                        KitIcon(icon, size: iconSize, color: tokens.solidFg),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  /// A 1px dashed rule in `--border` (`border-top: 1px dashed`), for the
  /// manuscript's split control.
  Widget dashedRule() => SizedBox(
        height: 1,
        child: CustomPaint(painter: _DashPainter(border)),
      );

}

/// `.browse-empty` — a section with nothing to show yet: the quill in its
/// disc, a serif line and one sentence, centered with 64 above and below, 14
/// between them, and the section's offer under them. An empty section is an
/// offer, not an apology, so a panel that can fill itself gives its control as
/// the [action].
class ReaderEmpty extends StatelessWidget {
  final String title;
  final String sentence;

  /// Space around the sentence beyond the 14 (Listen's has 4 and 16).
  final EdgeInsets around;
  final Widget? action;

  /// The action's refusal (§14.2), 12 further under it.
  final String? failure;

  const ReaderEmpty(
    this.title,
    this.sentence, {
    super.key,
    this.around = EdgeInsets.zero,
    this.action,
    this.failure,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final said = KitText.said(context, fontSize: 15.5, height: 1.55);
    const gap = SizedBox(height: 14);
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 20),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: t.accentSoft, shape: BoxShape.circle),
              child: KitQuill(size: 26, color: t.seal),
            ),
            gap,
            Text(
              title,
              textAlign: TextAlign.center,
              style: KitText.title(context,
                  fontSize: 19, height: 24 / 19, color: t.fgLede),
            ),
            gap,
            Padding(
              padding: around,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: 56 * KitText.ch(context, said)),
                child:
                    Text(sentence, textAlign: TextAlign.center, style: said),
              ),
            ),
            if (action != null) ...[gap, action!],
            if (failure != null) ...[
              const SizedBox(height: 26),
              KitFailureInline(failure!),
            ],
          ],
        ),
      ),
    );
  }
}

/// `.panel-note` — a sentence NoteLetter says inside a panel: the sans at 450
/// in `--fg-lede`, 14.5/1.5, at most 64ch.
class ReaderNote extends StatelessWidget {
  final String text;
  const ReaderNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final style = KitText.said(context, fontSize: 14.5, height: 1.5);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 64 * KitText.ch(context, style)),
      child: Text(text, style: style),
    );
  }
}

class _DashPainter extends CustomPainter {
  final Color color;
  const _DashPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    // A browser draws a 1px dashed border as 3px dashes with 3px gaps.
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 0.5), Offset((x + 3).clamp(0, size.width), 0.5),
          paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Marks a reader panel as standing inside a D section, under its §31 head —
/// the head names the section, so [ReaderUi.intro] drops the panel's own
/// opening eyebrow. The reader page wraps each section's panel in it.
class ReaderSectionScope extends InheritedWidget {
  const ReaderSectionScope({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReaderSectionScope>() != null;

  @override
  bool updateShouldNotify(ReaderSectionScope oldWidget) => false;
}
