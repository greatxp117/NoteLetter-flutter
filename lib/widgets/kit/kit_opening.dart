// Component kit §52 — the opening (features/opening.md; UI-only at 5.117.0;
// Xavier 2026-12-16: "a nice animation for the app, going from opening to
// loaded, maybe with the NoteLetter logo"). Web: index.html's #opening,
// styles/app-opening.css, shell/opening.js — the tracks below are that file's
// keyframes, in its milliseconds.
//
// The launch screen draws the quill at 44 in the screen's centre on --bg
// (ios/Runner/Base.lproj/LaunchScreen.storyboard, Android's launch_background),
// so the first frame continues it: the quill moves to the name's start, writes
// NOTELETTER in brick ink that dries to --fg, lifts and comes back over the
// name to rest before it — the logo — and the layer fades once the first
// screen's reads are in. Never later than [capMs]; under reduced motion the
// quill stands still, nothing writes, and it goes as soon as the page is ready.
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

/// `--ease-glide`.
const Cubic _glide = Cubic(0.37, 0, 0.63, 1);

/// The return's fall (web `cubic-bezier(0.55, 0, 0.75, 0.6)`).
const Cubic _fall = Cubic(0.55, 0, 0.75, 0.6);

/// CSS's default `ease`, which the wet ink's fade takes.
const Cubic _ease = Cubic(0.25, 0.1, 0.25, 1);

/// The signature's tracks (app-opening.css `op-x`, `op-y`, `op-r`, `op-wet`,
/// `op-dry`). x, y: the quill box's place in the mark (256 × 44); r: its turn
/// in degrees about the nib; wet, dry: how much of the name is inked (0..1);
/// fade: the wet ink's opacity.
abstract final class KitOpeningTracks {
  static const x = [
    KitKey(0, 106),
    KitKey(160, 106, AppMotion.easeQuill),
    KitKey(380, 58.4),
    KitKey(900, 255.3, _glide),
    KitKey(1300, 0),
  ];
  static const y = [
    KitKey(0, 0),
    KitKey(160, 0, AppMotion.easeQuill),
    KitKey(380, -10.5, _glide),
    KitKey(467, -12, _glide),
    KitKey(553, -10.5, _glide),
    KitKey(640, -12, _glide),
    KitKey(727, -10.5, _glide),
    KitKey(813, -12, _glide),
    KitKey(900, -10.5, AppMotion.easeOut),
    KitKey(1060, -30, _fall),
    KitKey(1300, 0),
  ];
  static const r = [
    KitKey(0, 0),
    KitKey(160, 0, AppMotion.easeQuill),
    KitKey(380, -6, _glide),
    KitKey(467, -3, _glide),
    KitKey(553, -7, _glide),
    KitKey(640, -3, _glide),
    KitKey(727, -7, _glide),
    KitKey(813, -3, _glide),
    KitKey(900, -6, AppMotion.easeOut),
    KitKey(1060, -14, _glide),
    KitKey(1300, 0),
  ];
  static const wet = [KitKey(380, 0), KitKey(900, 1)];
  static const fade = [KitKey(1120, 1, _ease), KitKey(1300, 0)];
  static const dry = [KitKey(600, 0), KitKey(1120, 1)];
}

/// The launch layer over the app (lib/app.dart's builder).
class KitOpening extends StatefulWidget {
  final Widget child;
  const KitOpening({super.key, required this.child});

  /// The signature: the quill back at rest before the name.
  static const int signMs = 1300;

  /// Never later than this after the first frame.
  static const int capMs = 2400;

  /// §40's quiet: the first screen's reads in, and one more beat.
  static const int quietMs = 64;

  /// The fade (`--dur-slow`).
  static const Duration out = AppMotion.durSlow;

  /// Whether this launch draws it: `main()` arms it. A widget test that pumps
  /// the app's tree never runs main, so it never waits on a launch layer.
  static bool armed = false;

  /// The mark's box: the quill at x 0 is the logo's place, at x 106 the
  /// screen's centre. The name is the wordmark at 0.26, from x 57.9, on a
  /// baseline 32.7 down; the quill's nib is 0.6 in and 43.2 down its box.
  static const Size mark = Size(256, 44);
  static const double inkScale = 0.26;
  static const Offset inkOrigin = Offset(57.9, 32.7);
  static const Offset nib = Offset(0.6, 43.2);

  /// Whether it goes now. Pure, as web's `openingDue`.
  static bool due({
    required int elapsed,
    required int? readyFor,
    required bool still,
  }) {
    if (elapsed >= capMs) return true;
    if (readyFor == null || readyFor < quietMs) return false;
    return still || elapsed >= signMs;
  }

  @override
  State<KitOpening> createState() => _KitOpeningState();
}

class _KitOpeningState extends State<KitOpening> with TickerProviderStateMixin {
  // The opening's clock is the frames': elapsed since the first one drawn.
  late final Ticker _clock = createTicker((d) {
    _elapsed = d;
    _check();
  });
  Duration _elapsed = Duration.zero;
  late final AnimationController _sign = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: KitOpening.signMs),
  );
  late final AnimationController _out = AnimationController(
    vsync: this,
    duration: KitOpening.out,
  );
  bool _on = KitOpening.armed;
  bool _lifting = false;
  bool _started = false;
  bool _still = false;
  int? _readySince;
  List<Listenable> _heard = const [];

  @override
  void initState() {
    super.initState();
    if (!_on) return;
    _out.addStatusListener((s) {
      if (s == AnimationStatus.completed) _gone();
    });
    // Checked each frame: the reads, the signature and the cap.
    _clock.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_on) return;
    _still = KitD.still(context);
    if (!_started) {
      _started = true;
      if (!_still) _sign.forward();
    }
    for (final l in _heard) {
      l.removeListener(_check);
    }
    _heard = [
      ?Provider.of<AuthNotifier?>(context, listen: false),
      ?Provider.of<DocumentsNotifier?>(context, listen: false),
      ?Provider.of<SettingsNotifier?>(context, listen: false),
      ?Provider.of<AiSettingsNotifier?>(context, listen: false),
    ];
    for (final l in _heard) {
      l.addListener(_check);
    }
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

  void _check() {
    if (!mounted || !_on || _lifting) return;
    final now = _elapsed.inMilliseconds;
    if (_ready()) {
      _readySince ??= now;
    } else {
      _readySince = null;
    }
    final still = _still;
    if (!KitOpening.due(
      elapsed: now,
      readyFor: _readySince == null ? null : now - _readySince!,
      still: still,
    )) {
      return;
    }
    _lifting = true;
    if (still) {
      _gone();
    } else {
      _out.forward();
    }
  }

  void _gone() {
    if (_clock.isActive) _clock.stop();
    for (final l in _heard) {
      l.removeListener(_check);
    }
    _heard = const [];
    if (mounted) setState(() => _on = false);
  }

  @override
  void dispose() {
    _clock.dispose();
    for (final l in _heard) {
      l.removeListener(_check);
    }
    _sign.dispose();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_on) return widget.child;
    final t = Tokens.of(context);
    final still = KitD.still(context);
    final narrow = MediaQuery.sizeOf(context).width < 340;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: Listenable.merge([_sign, _out]),
                builder: (context, _) {
                  final o = AppMotion.easeOut.transform(_out.value);
                  return Opacity(
                    opacity: 1 - o,
                    child: ColoredBox(
                      color: t.bg,
                      child: Center(
                        child: Transform.translate(
                          offset: Offset(0, -6 * o),
                          child: Transform.scale(
                            scale: narrow ? 0.86 : 1,
                            child: _Mark(
                              ms: still ? 0 : _sign.value * KitOpening.signMs,
                              ink: !still,
                              fg: t.fg,
                              wet: t.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The mark at [ms] into the signature.
class _Mark extends StatelessWidget {
  final double ms;
  final bool ink;
  final Color fg;
  final Color wet;

  const _Mark({
    required this.ms,
    required this.ink,
    required this.fg,
    required this.wet,
  });

  @override
  Widget build(BuildContext context) {
    final x = kitTrack(KitOpeningTracks.x, ms);
    final y = kitTrack(KitOpeningTracks.y, ms);
    final r = kitTrack(KitOpeningTracks.r, ms);
    return SizedBox.fromSize(
      size: KitOpening.mark,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (ink)
            Positioned.fill(
              child: CustomPaint(
                painter: _NamePainter(
                  wet: kitTrack(KitOpeningTracks.wet, ms),
                  fade: kitTrack(KitOpeningTracks.fade, ms),
                  dry: kitTrack(KitOpeningTracks.dry, ms),
                  wetColor: wet,
                  dryColor: fg,
                ),
              ),
            ),
          Positioned(
            left: 0,
            top: 0,
            child: Transform.translate(
              offset: Offset(x, y),
              child: Transform.rotate(
                angle: r * math.pi / 180,
                alignment: Alignment.topLeft,
                origin: KitOpening.nib,
                child: KitQuill(size: 44, color: fg),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The name in two inks, each revealed from its left edge (CSS `clip-path:
/// inset(0 N% 0 0)` over the ink's box, 198.12 wide from x 57.9).
class _NamePainter extends CustomPainter {
  final double wet;
  final double fade;
  final double dry;
  final Color wetColor;
  final Color dryColor;

  _NamePainter({
    required this.wet,
    required this.fade,
    required this.dry,
    required this.wetColor,
    required this.dryColor,
  });

  static final Path _name = kWordmarkPath();

  /// The ink box's width (web `.op-ink`): the viewBox's 762 at 0.26.
  static const double _box = 762 * KitOpening.inkScale;

  void _ink(Canvas canvas, double reveal, Color color) {
    if (reveal <= 0 || color.a == 0) return;
    const o = KitOpening.inkOrigin;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(o.dx, -40, _box * reveal, 120));
    canvas.translate(o.dx, o.dy);
    canvas.scale(KitOpening.inkScale);
    canvas.drawPath(_name, Paint()..color = color);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    _ink(canvas, wet, wetColor.withValues(alpha: wetColor.a * fade));
    _ink(canvas, dry, dryColor);
  }

  @override
  bool shouldRepaint(_NamePainter o) =>
      o.wet != wet ||
      o.fade != fade ||
      o.dry != dry ||
      o.wetColor != wetColor ||
      o.dryColor != dryColor;
}
