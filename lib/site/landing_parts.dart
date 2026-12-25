// What the landing's parts share (ADR-313): the type of `landing-acts.css`,
// the eyebrow and the two-line heading every part opens with, the page's
// press target, and CSS's `position: sticky` inside one scroll view.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../models/document.dart';
import '../theme/app_colors.dart';
import '../theme/app_shadows.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit_lift.dart';
import 'day_score.dart';
import 'depth_score.dart' show DepthThing;
import 'landing_copy.dart' show Two;

/// The day's landing sets its serif in numbers of its own, as web's did until
/// ADR-317 drew the page again on the roles. It goes with F-261.
TextStyle landingSerif({
  required double fontSize,
  FontWeight fontWeight = FontWeight.w400,
  double? opsz,
  Color? color,
  double? height,
  FontStyle? fontStyle,
  double? letterSpacing,
}) =>
    TextStyle(
      fontFamily: AppTheme.fontSerif,
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontVariations: [FontVariation('opsz', (opsz ?? fontSize).clamp(8.0, 60.0))],
      color: color,
      height: height,
      fontStyle: fontStyle,
      letterSpacing: letterSpacing,
    );

/// The page's type and measures at a window [w] by [h].
class Lt {
  final Tokens t;
  final double w, h;
  const Lt(this.t, this.w, this.h);

  /// `--lac-gut`: the film's own margin, 64 of its 1200.
  double get gut => w <= 720 ? 20 : w * 0.05334;
  double vw(double lo, double pct, double hi) => (w * pct / 100).clamp(lo, hi);
  double vh(double lo, double pct, double hi) => (h * pct / 100).clamp(lo, hi);
  Lt on(Tokens t) => Lt(t, w, h);

  TextStyle mono(double size, double tracking, Color c, {double height = 1, FontWeight w = FontWeight.w500}) =>
      AppTheme.mono(fontSize: size, fontWeight: w, color: c, height: height, letterSpacing: tracking * size)
          .copyWith(leadingDistribution: TextLeadingDistribution.even);

  TextStyle sans(double size, Color c, {double? height, FontWeight? w}) => TextStyle(
        fontFamily: AppTheme.fontSans, fontSize: size, color: c, height: height, fontWeight: w,
        leadingDistribution: TextLeadingDistribution.even,
      );

  /// Source Serif; [line] is the CSS line height in pixels.
  TextStyle serif(double size, Color c, {double? line, FontWeight w = FontWeight.w400, double tracking = 0, double? opsz, bool italic = false}) =>
      landingSerif(
        fontSize: size, fontWeight: w, color: c, height: line == null ? null : line / size,
        fontStyle: italic ? FontStyle.italic : null, letterSpacing: tracking * size, opsz: opsz,
      ).copyWith(leadingDistribution: TextLeadingDistribution.even);

  /// Two lines, the second in the accent's italic.
  TextSpan two((String, String) v, TextStyle s) => TextSpan(style: s, children: [
        TextSpan(text: '${v.$1}\n'),
        TextSpan(text: v.$2, style: TextStyle(fontStyle: FontStyle.italic, color: t.accent)),
      ]);

  /// `.act-h h2`.
  TextStyle get h2 {
    final s = vw(38, 4.9, 74);
    return serif(s, t.fg, line: s * 1.1, tracking: -.018, opsz: 60);
  }

  /// `.act-p`.
  TextStyle get lede {
    final s = vw(17, 1.35, 20);
    return serif(s, t.fgMuted, line: s * 1.55);
  }
}

double textWidth(String s, TextStyle style) {
  final p = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)..layout();
  final w = p.width;
  p.dispose();
  return w;
}

/// `.act-eb` / `.dy-eb`: the hour, a rule, and which part of the day it is.
/// [hold] keeps the hour's place as wide as its longest, so what follows it
/// does not step as the clock runs.
class LandingEyebrow extends StatelessWidget {
  final Lt lt;
  final Widget Function(TextStyle style) hour;
  final String name;
  final double size;
  final String? hold;
  const LandingEyebrow({super.key, required this.lt, required this.hour, required this.name, this.size = 12.5, this.hold});

  @override
  Widget build(BuildContext context) {
    final st = lt.mono(size, .16, lt.t.accentText).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final h = hour(st), scaler = MediaQuery.textScalerOf(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      hold == null ? h : ConstrainedBox(constraints: BoxConstraints(minWidth: scaler.scale(1) * textWidth(hold!, st)), child: h),
      const SizedBox(width: 14),
      Container(width: 32, height: 1, color: lt.t.borderStrong),
      const SizedBox(width: 14),
      Flexible(child: Text(name.toUpperCase(), semanticsLabel: name, style: lt.mono(size, .16, lt.t.fg), maxLines: 1, softWrap: false, overflow: TextOverflow.visible)),
    ]);
  }
}

/// `.act-h`: a part's eyebrow, heading and paragraph.
class LandingHead extends StatelessWidget {
  final Lt lt;
  final Widget eyebrow;
  final Two head;
  final String text;
  final bool center;
  const LandingHead({super.key, required this.lt, required this.eyebrow, required this.head, required this.text, this.center = false});

  @override
  Widget build(BuildContext context) {
    final align = center ? TextAlign.center : TextAlign.start;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: center ? 640 : 620),
      child: Column(
        crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          eyebrow,
          const SizedBox(height: 20),
          Semantics(header: true, child: Text.rich(lt.two(head, lt.h2), textAlign: align)),
          const SizedBox(height: 22),
          // 46ch of the serif's figure, which is .507em at these sizes
          ConstrainedBox(constraints: BoxConstraints(maxWidth: lt.lede.fontSize! * .507 * 46), child: Text(text, style: lt.lede, textAlign: align)),
        ],
      ),
    );
  }
}

/// A press target of the page's own: §49's answer to a hand, and a button's
/// (or a link's) name.
class LandingTap extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final KitLiftFace face;
  final BorderRadius radius;
  final bool link;
  const LandingTap({super.key, required this.child, required this.onTap, this.label, this.face = KitLiftFace.type, this.radius = BorderRadius.zero, this.link = false});

  @override
  Widget build(BuildContext context) => Semantics(
        button: !link,
        link: link,
        label: label,
        excludeSemantics: label != null,
        onTap: label != null ? onTap : null,
        child: KitLift(
          face: face,
          radius: radius,
          enabled: onTap != null,
          child: GestureDetector(onTap: onTap, behavior: HitTestBehavior.opaque, child: child),
        ),
      );
}

/// Web's `asDoc`: a thing of the film's as the kit draws a source.
Document landingDoc(String id, String type, String t, String by, (int, int)? on) => Document(
      id: 'df-$id', userId: '', title: t, type: type, status: DocumentStatus.complete, author: by,
      createdAt: on == null ? null : DateTime.utc(2026, on.$1 + 1, on.$2, 12).millisecondsSinceEpoch,
    );
Document landingDocOf(DepthThing o) => landingDoc(o.id, o.type, o.t, o.by, o.on);

Color landingShelf(String s, {required bool dark}) => AppColors.shelfColor(dayShelves[s]!.tone, dark: dark)!;

/// `--shadow-3, 0 0 0 1px var(--rule)`: a sheet lying on the page.
List<BoxShadow> landingSheetShadow(Tokens t) => [BoxShadow(color: t.rule, spreadRadius: 1), ...AppShadows.s3];

// ─── sticky ──────────────────────────────────────────────────────────────────

/// CSS's `position: sticky` in a scroll view: [child], [height]
/// tall, rests [rest] down this box and is held in the window as the box goes
/// by, never past either end of it. [top] true holds its top edge at the
/// window's; false holds its foot [inset] above the window's.
///
/// The hold is worked out as the box is painted, which the scroll view does on
/// every scrolled frame, so nothing is a frame behind the finger.
class LandingStick extends SingleChildRenderObjectWidget {
  final double height, rest, inset;
  final bool top;
  const LandingStick({super.key, required this.height, this.rest = 0, this.inset = 0, this.top = true, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderStick(height, rest, inset, top);
  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) =>
      (renderObject as _RenderStick).set(height, rest, inset, top);
}

class _RenderStick extends RenderProxyBox {
  double h, rest, inset;
  bool top;
  _RenderStick(this.h, this.rest, this.inset, this.top);
  void set(double h, double rest, double inset, bool top) {
    if (h == this.h && rest == this.rest && inset == this.inset && top == this.top) return;
    this
      ..h = h
      ..rest = rest
      ..inset = inset
      ..top = top;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    child?.layout(BoxConstraints.tightFor(width: size.width, height: h));
  }

  double get _dy {
    final view = RenderAbstractViewport.maybeOf(this);
    if (view is! RenderBox) return rest;
    final box = view as RenderBox, at = localToGlobal(Offset.zero, ancestor: box).dy;
    final held = top ? -at : box.size.height - inset - h - at;
    return top ? held.clamp(rest, math.max(rest, size.height - h)) : held.clamp(0.0, rest);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child != null) context.paintChild(child!, offset + Offset(0, _dy));
  }

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) => transform.translateByDouble(0, _dy, 0, 1);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => result.addWithPaintOffset(
        offset: Offset(0, _dy),
        position: position,
        hitTest: (r, p) => child!.hitTest(r, position: p),
      );
}
