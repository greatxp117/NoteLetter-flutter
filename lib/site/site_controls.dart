// What is on the pages between the landing and the app (web's
// `styles/site-pages.css`): their type, and the controls a reader answers with.
// Each takes the colors of the page it stands on.
import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons, InputDecoration, OutlineInputBorder, TextField;
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter, TextCapitalization, TextInputAction;
import 'package:flutter/widgets.dart';

import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import '../theme/oklab.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit.dart';
import 'landing_parts.dart';

extension SitePageType on Lp {
  TextStyle siteTitle(Tokens t) => display(t, small ? vw(30, 9.2, 42) : (narrow ? vw(38, 6.6, 68) : fit(38, 5.4, 11, 108)));
  TextStyle siteLede(Tokens t) => small ? sans(t, 16.5, height: 1.4) : sans(t, fit(17, 1.45, 2.5, 24), height: 1.45);
  TextStyle siteSmall(Tokens t) => sans(t, small ? 14 : 15, height: small ? 1.4 : 1.45, color: t.fgMuted);
  TextStyle siteLabel(Tokens t) => sans(t, 16, height: 1.3, weight: FontWeight.w600);

  /// The edge of what can be filled in or taken: quieter than a button's.
  Color siteEdge(Tokens t) => mixOklab(t.fg, t.bg, .62);
}

/// What is wrong, under what it is about. The app's failure color is mixed into
/// the page's own words: alone it could not be read on the blue or the coral
/// ([BandTokens.criticalText]).
class SiteFailure extends StatelessWidget {
  final Lp lp;
  final String text;
  const SiteFailure(this.text, {super.key, required this.lp});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(liveRegion: true, child: Text(text, style: lp.sans(t, 15.5, height: 1.45, weight: FontWeight.w600, color: t.criticalText)));
  }
}

/// Words that do something, with the line's ink under them. [reach] is what a
/// finger has over and under them.
class SiteWord extends StatelessWidget {
  final Lp lp;
  final String text;
  final VoidCallback? onTap;
  final bool busy, line;
  final String? label;
  final double reach;
  const SiteWord(this.text, {super.key, required this.lp, required this.onTap, this.busy = false, this.line = true, this.label, this.reach = 10});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Opacity(
      opacity: onTap == null ? AppSpacing.heldOpacity : 1,
      child: LandingTap(
        onTap: onTap,
        label: label,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: reach),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: DecoratedBox(
                decoration: BoxDecoration(border: line ? Border(bottom: BorderSide(color: t.accent, width: 2)) : null),
                child: Padding(padding: const EdgeInsets.only(bottom: 1), child: Text(text, style: lp.sans(t, 15, height: 1.3, weight: FontWeight.w600))),
              ),
            ),
            if (busy) KitBusyMark(size: 15, color: t.fg),
          ]),
        ),
      ),
    );
  }
}

/// A sentence with words in it that do something: *New here? Get started*.
class SiteAsk extends StatelessWidget {
  final Lp lp;
  final String text;
  final Widget word;
  const SiteAsk(this.text, this.word, {super.key, required this.lp});

  @override
  Widget build(BuildContext context) =>
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 5, children: [Text(text, style: lp.siteSmall(Tokens.of(context))), word]);
}

/// The page's button. [wide] fills its column; [small] stands beside a field.
class SiteButton extends StatelessWidget {
  final Lp lp;
  final String text;
  final VoidCallback? onTap;
  final bool busy, wide, small;
  final IconData? icon;
  const SiteButton(this.text, {super.key, required this.lp, required this.onTap, this.busy = false, this.wide = false, this.small = false, this.icon});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), r = BorderRadius.circular(AppRadius.control(small ? 44 : 52)), size = small ? 16.0 : 17.5;
    return Opacity(
      opacity: onTap == null ? AppSpacing.heldOpacity : 1,
      child: LandingTap(
        onTap: onTap,
        face: KitLiftFace.ground,
        radius: r,
        child: Container(
          width: wide ? double.infinity : null,
          constraints: BoxConstraints(minHeight: small ? 44 : (wide || !lp.small ? 54 : 48)),
          padding: EdgeInsets.symmetric(horizontal: small ? 18 : (lp.small ? 20 : 25), vertical: 6),
          decoration: BoxDecoration(color: t.fg, borderRadius: r),
          child: Row(mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            Flexible(child: Text(text, textAlign: TextAlign.center, style: lp.sans(t, size, height: 1.15, weight: FontWeight.w600, color: t.bg))),
            if (busy) KitBusyMark(size: size, color: t.bg) else if (icon != null && lp.w > 359) ...[const SizedBox(width: 10), KitIcon(icon, size: 18, color: t.bg)],
          ]),
        ),
      ),
    );
  }
}

/// A plate of the page with an edge: a service, *Continue with Google*, files.
class SitePlate extends StatelessWidget {
  final Lp lp;
  final Widget child;
  final VoidCallback? onTap;
  final double tall;
  final EdgeInsets pad;
  final BorderRadius radius;
  final Color? edge;
  final bool raised, dashed;
  final bool? on;
  final String? label;
  const SitePlate({
    super.key,
    required this.lp,
    required this.child,
    required this.onTap,
    required this.tall,
    this.pad = EdgeInsets.zero,
    this.radius = AppRadius.mdR,
    this.edge,
    this.raised = false,
    this.dashed = false,
    this.on,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), plate = Container(
      constraints: BoxConstraints(minHeight: tall),
      padding: pad,
      decoration: BoxDecoration(
        color: dashed ? null : (raised ? t.surfaceRaised : t.surface),
        borderRadius: radius,
        border: dashed ? null : Border.all(color: edge ?? const Color(0x00000000), width: 2),
      ),
      child: child,
    );
    return Opacity(
      opacity: onTap == null ? AppSpacing.heldOpacity : 1,
      child: Semantics(
        toggled: on,
        child: LandingTap(
          onTap: onTap,
          label: label,
          face: KitLiftFace.ground,
          radius: radius,
          child: dashed ? CustomPaint(painter: _Dashes(edge ?? t.fg, radius), child: plate) : plate,
        ),
      ),
    );
  }
}

/// CSS's `2px dashed`: twice as long as it is thick, and as far apart.
class _Dashes extends CustomPainter {
  final Color color;
  final BorderRadius radius;
  const _Dashes(this.color, this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final m in (Path()..addRRect(radius.toRRect(Offset.zero & size).deflate(1))).computeMetrics()) {
      final n = math.max(1, (m.length / 9).round()), step = m.length / n;
      for (var i = 0; i < n; i++) {
        canvas.drawPath(m.extractPath(i * step, i * step + step * .55), ink);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes oldDelegate) => oldDelegate.color != color || oldDelegate.radius != radius;
}

/// A line to write on. [onTap] is for one that is answered another way (a time):
/// it is not typed in.
class SiteField extends StatelessWidget {
  final Lp lp;
  final TextEditingController controller;
  final String? label, hint;

  /// At the right of its label.
  final Widget? beside;

  /// Inside it, at its right.
  final Widget? tail;
  final bool hidden, enabled;
  final Iterable<String>? fills;
  final TextInputType? keys;
  final TextInputAction? action;
  final TextCapitalization caps;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onDone;
  final FocusNode? node;
  final int? most;

  /// Lines tall while it is empty: more than one is what is written in the
  /// reading face, and grows.
  final int lines;
  const SiteField({
    super.key,
    required this.lp,
    required this.controller,
    this.label,
    this.hint,
    this.beside,
    this.tail,
    this.hidden = false,
    this.enabled = true,
    this.fills,
    this.keys,
    this.action,
    this.caps = TextCapitalization.none,
    this.onChanged,
    this.onDone,
    this.node,
    this.most,
    this.lines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context), small = lp.small, much = lines > 1, r = much ? AppRadius.mdR : BorderRadius.circular(AppRadius.control(52));
    final size = much ? (small ? 17.0 : lp.fit(18, 1.75, 3.1, 28)) : (small ? 16.5 : 17.0);
    final style = much
        ? AppTheme.serif(SerifRole.reading, t, fontSize: size, height: small ? 1.4 : 1.45, color: t.fg)
        : lp.sans(t, size, height: 1.3);
    OutlineInputBorder edge(Color c, double w) => OutlineInputBorder(borderRadius: r, borderSide: BorderSide(color: c, width: w));
    final least = small ? 48.0 : 54.0, pad = much ? (small ? 12.0 : 14.0) : math.max(0.0, (least - size * 1.3) / 2);
    final field = Semantics(
      label: label ?? hint,
      textField: true,
      child: TextField(
        controller: controller,
        focusNode: node,
        enabled: enabled,
        obscureText: hidden,
        autofillHints: enabled ? fills : null,
        keyboardType: keys ?? (much ? TextInputType.multiline : null),
        textInputAction: action ?? (much ? TextInputAction.newline : null),
        textCapitalization: caps,
        autocorrect: caps != TextCapitalization.none || much,
        enableSuggestions: caps != TextCapitalization.none || much,
        minLines: much ? lines : 1,
        maxLines: much ? null : 1,
        inputFormatters: most == null ? null : [LengthLimitingTextInputFormatter(most)],
        onChanged: onChanged,
        onSubmitted: onDone == null ? null : (_) => onDone!(),
        style: style,
        // the way on under it stays in sight over the keyboard
        scrollPadding: const EdgeInsets.fromLTRB(20, 24, 20, 76),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: t.surface,
          hoverColor: const Color(0x00000000),
          hintText: hint,
          hintStyle: style.copyWith(color: t.fgSubtle),
          contentPadding: EdgeInsets.fromLTRB(much ? (small ? 14 : 20) : 16, pad, tail == null ? 16 : 72, pad),
          enabledBorder: edge(lp.siteEdge(t), 2),
          disabledBorder: edge(lp.siteEdge(t), 2),
          focusedBorder: edge(t.fg, 3),
        ),
      ),
    );
    final whole = tail == null ? field : Stack(alignment: Alignment.centerRight, children: [field, Padding(padding: const EdgeInsets.only(right: 14), child: tail)]);
    if (label == null) return whole;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      ExcludeSemantics(excluding: beside == null, child: Row(children: [Expanded(child: Text(label!, style: lp.siteLabel(t))), ?beside])),
      SizedBox(height: beside is SiteWord ? 0 : 6),
      whole,
    ]);
  }
}

/// A box to tick, and what it does.
class SiteCheck extends StatelessWidget {
  final Lp lp;
  final bool on;
  final ValueChanged<bool> set;
  final String title, text;
  const SiteCheck({super.key, required this.lp, required this.on, required this.set, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
      checked: on,
      child: LandingTap(
        onTap: () => set(!on),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(color: on ? t.fg : null, borderRadius: BorderRadius.circular(6), border: Border.all(color: t.fg, width: 2)),
            child: on ? Center(child: KitIcon(Icons.check, size: 14, color: t.bg)) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: lp.sans(t, lp.small ? 16.5 : lp.fit(17, 1.35, 2.4, 21), height: 1.3, weight: FontWeight.w600)),
              const SizedBox(height: 3),
              Text(text, style: lp.siteSmall(t)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Google's "G", drawn. Four arcs and the bar; the colors are Google's, fixed by
/// brand on every ground.
class GoogleMark extends StatelessWidget {
  final double size;
  const GoogleMark({super.key, this.size = 18});

  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size, child: const CustomPaint(painter: _GooglePainter()));
}
class _GooglePainter extends CustomPainter {
  const _GooglePainter();

  // literal-ok: Google's brand blue — the G is Google's mark, fixed in both themes
  static const _blue = Color(0xFF4285F4);
  // literal-ok: Google's brand green — the G is Google's mark, fixed in both themes
  static const _green = Color(0xFF34A853);
  // literal-ok: Google's brand yellow — the G is Google's mark, fixed in both themes
  static const _yellow = Color(0xFFFBBC05);
  // literal-ok: Google's brand red — the G is Google's mark, fixed in both themes
  static const _red = Color(0xFFEA4335);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.2;
    final r = (s - stroke) / 2;
    final c = Offset(s / 2, s / 2);
    final rect = Rect.fromCircle(center: c, radius: r);
    Paint p(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    const deg = 3.14159265 / 180;
    // Clockwise from 3 o'clock, as Canvas angles run; the G's mouth is the
    // open quarter-eighth between the red arc's end and the bar.
    canvas.drawArc(rect, 0, 45 * deg, false, p(_blue));
    canvas.drawArc(rect, 45 * deg, 90 * deg, false, p(_green));
    canvas.drawArc(rect, 135 * deg, 90 * deg, false, p(_yellow));
    canvas.drawArc(rect, 225 * deg, 95 * deg, false, p(_red));
    // The bar, from the centre to the right edge of the ring.
    canvas.drawRect(
      Rect.fromLTWH(s / 2, s / 2 - stroke / 2, s / 2, stroke),
      Paint()..color = _blue,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
