// The five pages the afternoon reads (web `Day.jsx` PAGES): each as it was
// saved, and as NoteLetter wrote it down. Set in the stage's own pixels; the
// reading line crosses from the one to the other (landing_day.dart).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_shadows.dart';
import 'day_hand.g.dart';
import 'landing_bits.dart' show svgPath;
import 'landing_copy.dart';
import 'landing_parts.dart';

class LandingLeaf extends StatelessWidget {
  final Lt lt;
  final String kind;

  /// As it was read, rather than as it was saved.
  final bool read, tall;
  const LandingLeaf({super.key, required this.lt, required this.kind, required this.read, required this.tall});

  @override
  Widget build(BuildContext context) {
    return switch ((kind, read)) {
      ('podcast', false) => _wave(),
      ('podcast', true) => _lines([for (final (i, (t, q)) in LandingCopy.podcast.indexed) (t, null, q, i == 2)], tall ? 11 : 15),
      ('handwriting', false) => Stack(children: [
          Positioned(
            left: tall ? 54 : 84,
            top: 62,
            child: CustomPaint(size: Size(tall ? 224 : 310, (tall ? 224 : 310) * (handH + 8) / (handW + 14)), painter: _HandPainter(lt.t.fg, lt.t.accent, lt.t.border)),
          ),
        ]),
      ('handwriting', true) => _note(),
      ('screenshot', false) => _shot(),
      ('screenshot', true) => _text([_h4(LandingCopy.shotTitle), for (final p in LandingCopy.article) _p(p), _foot(LandingCopy.articleFoot)]),
      ('recipe', false) => _text([_h4(LandingCopy.storyTitle), for (final p in LandingCopy.story) _p(p, muted: true)]),
      ('recipe', true) => _recipe(),
      ('reel', false) => _clip(),
      _ => _lines([for (final (i, (t, k, q)) in LandingCopy.reel.indexed) (t, k, q, i == 1)], tall ? 11 : 15),
    };
  }

  EdgeInsets get _pad => tall ? const EdgeInsets.fromLTRB(54, 20, 14, 16) : const EdgeInsets.fromLTRB(86, 26, 32, 24);

  /// A page's words, cut at its foot as the page is.
  Widget _text(List<Widget> rows, {double top = 0}) => ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minHeight: 0,
          maxHeight: double.infinity,
          child: Padding(
            padding: _pad + EdgeInsets.only(top: top),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: rows),
          ),
        ),
      );

  Widget _h4(String s) {
    final z = tall ? 19.0 : 21.0;
    return Padding(
      padding: EdgeInsets.only(bottom: tall ? 9 : 12),
      child: Text(s, style: lt.serif(z, lt.t.fg, line: z * 1.18, w: FontWeight.w600, tracking: -.01)),
    );
  }

  TextStyle _pStyle(Color c) => tall ? lt.serif(14, c, line: 19.5) : lt.serif(14.5, c, line: 21);
  Widget _p(String s, {bool muted = false}) =>
      Padding(padding: EdgeInsets.only(bottom: tall ? 9 : 11), child: Text(s, style: _pStyle(muted ? lt.t.fgMuted : lt.t.fg)));
  Widget _foot(String s, {double? top}) => Padding(
        padding: EdgeInsets.only(top: top ?? (tall ? 1 : 5)),
        child: Text(s, style: lt.mono(11, .02, lt.t.accentText, height: 16 / 11, w: FontWeight.w400)),
      );

  Widget _wave() {
    final l = tall ? 54.0 : 86.0, r = tall ? 16.0 : 32.0, st = lt.mono(12, 0, lt.t.fgMuted, height: 1.4, w: FontWeight.w400);
    return Stack(children: [
      Positioned(left: l, right: r, top: 96, height: 130, child: CustomPaint(painter: _WavePainter(AppColors.shelfColor('plum-500', dark: lt.t.isDark)!))),
      Positioned(
        left: l,
        right: r,
        top: 252,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(LandingCopy.podcast[2].$1, style: st), Text(LandingCopy.podcastEnd, style: st)]),
      ),
    ]);
  }

  /// `.pg-lines`: a time, and what was said, shown or written at it.
  Widget _lines(List<(String, String?, String, bool)> rows, double gap) {
    final dt = lt.mono(11.5, 0, lt.t.accentText, height: 22 / 11.5, w: FontWeight.w400);
    return _text([
      for (final (i, (t, kind, q, on)) in rows.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: tall ? 38 : 44, child: Text(t, style: dt, softWrap: false, overflow: TextOverflow.visible)),
            SizedBox(width: tall ? 4 : 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (kind != null) Text(kind.toUpperCase(), style: lt.mono(10.5, .08, lt.t.fgSubtle, height: 16 / 10.5, w: FontWeight.w400)),
                Text(
                  q,
                  style: on
                      ? (tall ? lt.serif(17, lt.t.fg, line: 23) : lt.serif(18, lt.t.fg, line: 25)).copyWith(backgroundColor: lt.t.highlight)
                      : (tall ? lt.serif(15, lt.t.fgMuted, line: 20) : lt.serif(15.5, lt.t.fgMuted, line: 22)),
                ),
              ]),
            ),
          ]),
        ),
    ]);
  }

  Widget _note() {
    final n = LandingCopy.note, st = tall ? lt.serif(18, lt.t.fg, line: 27) : lt.serif(20, lt.t.fg, line: 30);
    Widget line(List<InlineSpan> s) => Padding(padding: EdgeInsets.only(bottom: tall ? 14 : 18), child: Text.rich(TextSpan(style: st, children: s)));
    return _text([
      line([TextSpan(text: '${n[0]} '), TextSpan(text: n[1], style: const TextStyle(fontStyle: FontStyle.italic)), const TextSpan(text: '.')]),
      line([TextSpan(text: '${n[2]} '), TextSpan(text: n[3], style: TextStyle(backgroundColor: lt.t.highlight)), const TextSpan(text: ',')]),
      line([TextSpan(text: n[4])]),
      _foot(LandingCopy.noteFoot, top: 0),
    ], top: 36);
  }

  Widget _recipe() {
    final has = LandingCopy.recipeHas, ul = tall ? lt.serif(14, lt.t.fg, line: 20) : lt.serif(15, lt.t.fg, line: 22), li = _pStyle(lt.t.fg);
    final col = [has[0], has[2]].map((s) => textWidth(s, ul)).reduce(math.max) + 26;
    return _text([
      _h4(LandingCopy.recipeTitle),
      Transform.translate(offset: const Offset(0, -6), child: _foot(LandingCopy.recipeFacts, top: 0)),
      SizedBox(height: tall ? 5 : 8),
      Container(
        padding: EdgeInsets.only(bottom: tall ? 10 : 13),
        margin: EdgeInsets.only(bottom: tall ? 11 : 14),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: lt.t.border))),
        child: Column(children: [
          for (var i = 0; i < has.length; i += 2)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 3),
              child: Row(children: [SizedBox(width: col, child: Text(has[i], style: ul)), Expanded(child: Text(has[i + 1], style: ul))]),
            ),
        ]),
      ),
      for (final (i, s) in LandingCopy.recipeSteps.indexed)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 18, child: Text('${i + 1}.', style: li.copyWith(color: lt.t.accentText))),
          Expanded(child: Text(s, style: li)),
        ]),
    ]);
  }

  /// A phone's picture of a headline: paper, as the kit's paper objects are,
  /// in either theme.
  Widget _shot() {
    const ink = AppColors.coverInk700;
    final sans = lt.sans(10.5, ink, height: 1.2);
    Widget pad(Widget c) => Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: c);
    return Stack(children: [
      Positioned(
        left: tall ? 66 : 128,
        top: tall ? 20 : 24,
        bottom: tall ? 20 : 24,
        width: 204,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.coverPaper50,
            borderRadius: const BorderRadius.all(Radius.circular(18)),
            boxShadow: [BoxShadow(color: lt.t.borderStrong, spreadRadius: 1), ...AppShadows.s2],
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(18)),
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minHeight: 0,
              maxHeight: double.infinity,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(height: 10),
                pad(Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(LandingCopy.shotTime, style: sans.copyWith(fontWeight: FontWeight.w700)),
                  Container(width: 18, height: 8, decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(2))),
                ])),
                const SizedBox(height: 22),
                pad(Text(LandingCopy.shotTitle, style: lt.serif(23, ink, line: 23 * 1.12, w: FontWeight.w600, tracking: -.01))),
                const SizedBox(height: 9),
                pad(Text(LandingCopy.shotBy, style: lt.sans(11, AppColors.coverInk400, height: 1.3))),
                const SizedBox(height: 12),
                Container(
                  height: 98,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: const Alignment(-.36, -1),
                      end: const Alignment(.36, 1),
                      colors: [AppColors.shelfColor('ink-400', dark: lt.t.isDark)!, AppColors.shelfColor('ink-300', dark: lt.t.isDark)!, AppColors.coverPaper200],
                      stops: const [0, .55, 1],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                pad(Text(LandingCopy.shotCut, style: lt.serif(14, ink, line: 20))),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }

  /// And a phone's video, lit in either theme.
  Widget _clip() {
    const paper = AppColors.coverPaper50;
    return Stack(children: [
      Positioned(
        left: tall ? 66 : 136,
        top: tall ? 20 : 24,
        bottom: tall ? 20 : 24,
        width: 190,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            gradient: LinearGradient(begin: Alignment(.36, -1), end: Alignment(-.36, 1), colors: [AppColors.secondaryAccent, AppColors.coverInk800]),
            boxShadow: AppShadows.s2,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(child: Container(height: 2, decoration: BoxDecoration(color: i == 0 ? paper : paper.withValues(alpha: .4), borderRadius: BorderRadius.circular(1)))),
              ],
            ]),
            const SizedBox(height: 92),
            Text('${LandingCopy.clip.$1}\n${LandingCopy.clip.$2}', textAlign: TextAlign.center, style: lt.sans(30, paper, height: 1.1, w: FontWeight.w700)),
            const Spacer(),
            Text(LandingCopy.clipCap, style: lt.sans(12, paper, height: 1.35)),
          ]),
        ),
      ),
    ]);
  }
}

/// An hour of talk, 46 bars of it (web's WAVE).
class _WavePainter extends CustomPainter {
  final Color c;
  const _WavePainter(this.c);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = c;
    const n = 46, gap = 3.0;
    final w = (size.width - gap * (n - 1)) / n;
    for (var i = 0; i < n; i++) {
      final h = size.height * (0.2 + 0.8 * (math.sin(i * 1.7) * math.cos(i * 0.43 + 1)).abs());
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(i * (w + gap), (size.height - h) / 2, w, h), const Radius.circular(2)), p);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.c != c;
}

/// The note, in a hand (day_hand.g.dart), on its ruled lines.
class _HandPainter extends CustomPainter {
  final Color ink, mark, rule;
  const _HandPainter(this.ink, this.mark, this.rule);
  static final List<(double, Path)> _lines = [for (final (b, d) in handLines) (b, svgPath(d))];
  static final Path _mark = svgPath(handMark);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / (handW + 14));
    canvas.translate(6, 4);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final (b, _) in _lines) {
      canvas.drawLine(Offset(-6, b + 5), Offset(handW + 8, b + 5), p..color = rule..strokeWidth = 1);
    }
    for (final (_, d) in _lines) {
      canvas.drawPath(d, p..color = ink..strokeWidth = 1.9);
    }
    canvas.drawPath(_mark, p..color = mark..strokeWidth = 2.4);
  }

  @override
  bool shouldRepaint(_HandPainter old) => old.ink != ink || old.mark != mark || old.rule != rule;
}
