// Component kit §52 — the opening (features/opening.md; redrawn 2026-12-29,
// UI-only at 5.127.0). Web: index.html's #opening, styles/app-opening.css,
// shell/opening.js — the tracks below are that file's, in its milliseconds, and
// the logo's own numbers are KitLogoCut's, from the logo's build.
//
// The launch screen draws the quill at 44 in the screen's centre on --bg
// (ios/Runner/Base.lproj/LaunchScreen.storyboard, Android's launch_background),
// so the first frame continues it. Then one move: the quill draws aside to its
// place in the logo, its line runs out from under it and uncovers the name, and
// the layer fades once the first screen's reads are in. Never later than [KitOpening.capMs]; under
// reduced motion the quill stands still, no name is drawn, and it goes as soon
// as the page is ready.
//
// Web's tracks run on the browser's compositor, clear of the app starting.
// Here the app's first builds and the opening share one thread, so the move
// (a) starts at a calm moment — the reads in, or [KitOpening.waitMs] gone, and
// three frames running on time — standing on the launch screen's own picture
// until then, and (b) runs on a clock no frame moves by more than
// [KitOpening.stepMs]: a frame that comes late holds it, it never jumps.
import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../state/ai_settings_notifier.dart';
import '../../state/auth_notifier.dart';
import '../../state/documents_notifier.dart';
import '../../state/settings_notifier.dart';
import '../../theme/app_motion.dart';
import '../../theme/tokens.dart';
import 'kit_d_parts.dart' show KitD;
import 'kit_logo.g.dart';
import 'kit_shell.dart' show KitQuill;
import 'kit_wordmark_path.g.dart';

/// One keyframe of a track: its time in the signature's milliseconds, its
/// value, and the curve from it to the next (CSS `animation-timing-function`
/// on a keyframe; none is CSS `linear`).
class KitKey {
  final double ms;
  final double v;
  final Curve? to;
  const KitKey(this.ms, this.v, [this.to]);
}

/// A track's value at [ms] (held before its first key and after its last).
double kitTrack(List<KitKey> keys, double ms) {
  if (ms <= keys.first.ms) return keys.first.v;
  for (var i = 1; i < keys.length; i++) {
    final b = keys[i];
    if (ms <= b.ms) {
      final a = keys[i - 1];
      final span = b.ms - a.ms;
      final f = span <= 0 ? 1.0 : (ms - a.ms) / span;
      final p = a.to?.transform(f) ?? f;
      return a.v + (b.v - a.v) * p;
    }
  }
  return keys.last.v;
}

/// The signature's tracks (app-opening.css `op-x`, `op-cover`, `op-r`).
/// move: how much is left of the way from the launch screen's quill to the
/// logo's; cover: how much of its own width the sheet of ground has slid off the
/// line and the name; r: the feather's turn in degrees about the shaft's end.
abstract final class KitOpeningTracks {
  static const move = [KitKey(100, 1, AppMotion.easeInOut), KitKey(960, 0)];
  static const cover = [KitKey(100, 0, AppMotion.easeInOut), KitKey(960, 1)];
  static const r = [
    KitKey(100, 0, AppMotion.easeGlide),
    KitKey(553.6, 9, AppMotion.easeGlide),
    KitKey(942.4, -2, AppMotion.easeGlide),
    KitKey(1180, 0),
  ];
}

/// The launch layer over the app (lib/app.dart's builder).
class KitOpening extends StatefulWidget {
  final Widget child;
  const KitOpening({super.key, required this.child});

  /// The signature: the line and the name out (at 960), the feather still (at
  /// 1180).
  static const int signMs = 1200;

  /// Where the tracks leave the launch screen's picture. The quill has stood
  /// there since the launch, so the clock starts here when the move does.
  static const int moveMs = 100;

  /// The longest the move waits for the reads: they may land, and the page is
  /// then ready when the move is over.
  static const int waitMs = 500;

  /// The longest it waits for three frames on time, whatever the app is doing:
  /// from here the move is over when [capMs] is.
  static const int calmMs = 1300;

  /// The most one frame moves the clock.
  static const double stepMs = 25;

  /// Never later than this after the first frame.
  static const int capMs = 2400;

  /// §40's quiet: the first screen's reads in, and one more beat.
  static const int quietMs = 64;

  /// The fade (`--dur-slow`).
  static const Duration out = AppMotion.durSlow;

  /// Whether this launch draws it: `main()` arms it. A widget test that pumps
  /// the app's tree never runs main, so it never waits on a launch layer.
  static bool armed = false;

  /// Whether the move starts now. Pure. [calm]: frames running on time.
  static bool starts({
    required int elapsed,
    required bool ready,
    required int calm,
  }) {
    if (elapsed >= calmMs) return true;
    return calm >= 3 && (ready || elapsed >= waitMs);
  }

  /// Whether it goes now. Pure, as web's `openingDue`; [played] is the
  /// signature's own clock.
  static bool due({
    required int elapsed,
    required double played,
    required int? readyFor,
    required bool still,
  }) {
    if (elapsed >= capMs) return true;
    if (readyFor == null || readyFor < quietMs) return false;
    return still || played >= signMs;
  }

  @override
  State<KitOpening> createState() => _KitOpeningState();
}

class _KitOpeningState extends State<KitOpening>
    with SingleTickerProviderStateMixin {
  // One ticker: the frames' own time. [_ms] is the signature's clock, [_gone01]
  // the lift's, 0 to 1.
  late final Ticker _clock = createTicker(_frame);
  Duration _elapsed = Duration.zero;
  final ValueNotifier<double> _ms = ValueNotifier(0);
  final ValueNotifier<double> _gone01 = ValueNotifier(0);
  int _calm = 0;
  bool _moving = false;
  final bool _armed = KitOpening.armed;
  late bool _on = _armed;
  bool _lifting = false;
  bool _still = false;
  int? _readySince;

  @override
  void initState() {
    super.initState();
    if (!_on) return;
    KitD.covered.value = true;
    _clock.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = KitD.still(context);
  }

  /// The first screen is ready: signed out, at once (the sign-in screen
  /// needs no read); signed in, once the reads Home draws from have answered
  /// — the library, the letter settings, the AI setting — whatever they said.
  bool _ready() {
    final auth = Provider.of<AuthNotifier?>(context, listen: false);
    if (auth == null || !auth.isLoggedIn) return true;
    final docs = Provider.of<DocumentsNotifier?>(context, listen: false);
    final letter = Provider.of<SettingsNotifier?>(context, listen: false);
    final ai = Provider.of<AiSettingsNotifier?>(context, listen: false);
    return (docs == null || !docs.loading) &&
        (letter == null ||
            letter.newsletter != null ||
            letter.readError != null) &&
        (ai == null || ai.genAI != GenAI.loading);
  }

  void _frame(Duration at) {
    if (!mounted || !_on) return;
    final dt = (at - _elapsed).inMicroseconds / 1000;
    _elapsed = at;
    if (_lifting) {
      // In real time: a late frame here shows the page sooner, not a jump.
      final g = _gone01.value + dt / KitOpening.out.inMilliseconds;
      if (g >= 1) return _gone();
      _gone01.value = g;
      return;
    }
    final now = at.inMilliseconds;
    final ready = _ready();
    _readySince = ready ? _readySince ?? now : null;
    if (!_still) {
      if (_moving) {
        _ms.value = math.min(
          _ms.value + math.min(dt, KitOpening.stepMs),
          KitOpening.signMs.toDouble(),
        );
      } else {
        _calm = dt > 0 && dt <= KitOpening.stepMs ? _calm + 1 : 0;
        if (KitOpening.starts(elapsed: now, ready: ready, calm: _calm)) {
          _moving = true;
          _ms.value = KitOpening.moveMs.toDouble();
        }
      }
    }
    if (!KitOpening.due(
      elapsed: now,
      played: _ms.value,
      readyFor: _readySince == null ? null : now - _readySince!,
      still: _still,
    )) {
      return;
    }
    _lifting = true;
    KitD.covered.value = false;
    if (_still) _gone();
  }

  void _gone() {
    _clock.stop();
    if (mounted) setState(() => _on = false);
  }

  @override
  void dispose() {
    if (_on && !_lifting) KitD.covered.value = false;
    _clock.dispose();
    _ms.dispose();
    _gone01.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_armed) return widget.child;
    final t = Tokens.of(context);
    // The app keeps its place in the tree when the layer goes: handing it back
    // bare would build all of it again, in the frame it is first seen.
    return Stack(
      fit: StackFit.expand,
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
        if (_on)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: ValueListenableBuilder(
                  valueListenable: _gone01,
                  builder: (context, g, mark) {
                    // The logo goes first (--dur-fast), so it is never read
                    // through the page; the ground after it (--dur-slow).
                    final slow = KitOpening.out.inMilliseconds;
                    final m = math.min(
                      1.0,
                      g * slow / AppMotion.durFast.inMilliseconds,
                    );
                    final ground = 1 - AppMotion.easeOut.transform(g);
                    return ColoredBox(
                      color: t.bg.withValues(alpha: t.bg.a * ground),
                      child: Opacity(
                        opacity: 1 - AppMotion.easeOut.transform(m),
                        child: mark,
                      ),
                    );
                  },
                  child: Center(
                    child: _Mark(ms: _ms, named: !_still, fg: t.fg, bg: t.bg),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The logo, played by [ms]. Each part is painted once and only moved.
class _Mark extends StatelessWidget {
  final ValueNotifier<double> ms;
  final bool named;
  final Color fg;
  final Color bg;

  const _Mark({
    required this.ms,
    required this.named,
    required this.fg,
    required this.bg,
  });

  static const Size size = KitLogoCut.openingSize;

  /// How far past the logo the sheet of ground reaches, for its soft edges.
  static const double _over = 2;

  @override
  Widget build(BuildContext context) {
    // A window narrower than the logo comes to a smaller one; the quill still
    // starts at the launch screen's size.
    final room = MediaQuery.sizeOf(context).width < 340 ? .84 : 1.0;
    return SizedBox.fromSize(
      size: size,
      child: ValueListenableBuilder(
        valueListenable: ms,
        builder: (context, v, logo) {
          final far = kitTrack(KitOpeningTracks.move, v);
          return Transform.scale(
            scale: 1 - (1 - room) * (1 - far),
            child: Transform.translate(
              offset: KitLogoCut.from * far,
              child: Transform.scale(
                scale: 1 + (KitLogoCut.alone - 1) * far,
                alignment: Alignment.topLeft,
                origin: KitLogoCut.nib,
                child: logo,
              ),
            ),
          );
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (named) ...[
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _NamePainter(fg)),
                ),
              ),
              // Web's .op-cover: the ground itself, over the line and the name.
              // Its edge is the end of the line. Gone once they are out: the
              // ground under it fades alone.
              Positioned.fill(
                left: -_over,
                top: -_over,
                right: -_over,
                bottom: -_over,
                child: ValueListenableBuilder(
                  valueListenable: ms,
                  builder: (context, v, sheet) =>
                      v >= KitOpeningTracks.cover.last.ms
                      ? const SizedBox.shrink()
                      : Transform.translate(
                          offset: Offset(
                            kitTrack(KitOpeningTracks.cover, v) *
                                (size.width + 2 * _over),
                            0,
                          ),
                          child: sheet,
                        ),
                  child: RepaintBoundary(child: ColoredBox(color: bg)),
                ),
              ),
            ],
            Positioned(
              left: KitLogoCut.openingQuill.dx,
              top: KitLogoCut.openingQuill.dy,
              child: ValueListenableBuilder(
                valueListenable: ms,
                builder: (context, v, quill) => Transform.rotate(
                  angle: kitTrack(KitOpeningTracks.r, v) * math.pi / 180,
                  alignment: Alignment.topLeft,
                  origin: KitLogoCut.nib - KitLogoCut.openingQuill,
                  child: quill,
                ),
                child: RepaintBoundary(
                  child: KitQuill(size: KitLogoCut.openingSide, color: fg),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The line, from the stem's own foot, and the name on it, in their place in
/// the logo.
class _NamePainter extends CustomPainter {
  final Color color;
  const _NamePainter(this.color);

  static final Path _name = kWordmarkPath().shift(KitLogoCut.name);

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = color;
    canvas.scale(KitLogoCut.opening / 100);
    canvas.translate(0, -KitLogoCut.top);
    canvas.drawPath(KitLogoCut.ink, ink);
    canvas.drawPath(_name, ink);
  }

  @override
  bool shouldRepaint(_NamePainter o) => o.color != color;
}
