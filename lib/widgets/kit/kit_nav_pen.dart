import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/app_motion.dart';
import '../../theme/tokens.dart';
import 'kit_d_parts.dart' show KitD;
import 'kit_shell.dart' show KitQuill;
import 'pen.dart' show inkCap;

// The quill in the menu (component-kit §55): the page you are on has a straight
// line under its name, in its part's color, and the quill that drew the line
// stands at its end. There is one quill to a menu. Open another page and it lifts
// off, crosses to the new name, draws the line under it and stays there.
//
// Web's `shell/navFlight.js` and `shell/NavPen.jsx`: the shape of the move is
// theirs, number for number (`tool/pen_reference.mjs` →
// `test/contract/pen_reference_test.dart`).

/// The quill at one moment of its move: how far it is from where it will rest,
/// how it leans in degrees, how much of it is there, and how it goes on from
/// here to the next.
class NavPenStop {
  final double at, x, y, turn, opacity;
  final Curve curve;
  const NavPenStop(this.at, this.x, this.y,
      {this.turn = 0, this.opacity = 1, this.curve = NavFlight.steady});
}

/// The quill's move between two names in the menu.
class NavFlight {
  final int ms;
  final List<NavPenStop> pen;

  /// When the line starts to be drawn, as a share of the whole.
  final double draws;
  const NavFlight._(this.ms, this.pen, this.draws);

  static const int drawMs = 340;
  static const int setMs = 120;
  static const Cubic easeDraw = Cubic(0.4, 0, 0.1, 1);
  static const Cubic easeUp = Cubic(0.3, 0, 0.7, 1);

  /// CSS's `ease-out` and `linear`, by their numbers.
  static const Cubic easeSet = Cubic(0, 0, 0.58, 1);
  static const Cubic steady = Cubic(0, 0, 1, 1);

  /// How far it is off the page at the top of a crossing, and how it leans there.
  static const double rise = 9, tilt = -14;

  static double _cents(double v) => (v * 100 + 0.5).floorToDouble() / 100;

  /// How long the crossing takes: longer for a longer way, never long.
  static int crossing(double dx, double dy) =>
      (math.min(300, 170 + math.sqrt(dx * dx + dy * dy) * 0.55) + 0.5).floor();

  /// [from]: where the quill stood, or null when it was in no menu a moment
  /// ago. [to]: where it stands now, at the end of the new line. [width]: the
  /// new name's width, which is how far it draws.
  ///
  /// It lifts, crosses to the start of the line and sets down, then draws: the
  /// line grows from the left at the same pace as the quill goes to the right,
  /// so the nib is on the line's end the whole way.
  factory NavFlight({Offset? from, required Offset to, required double width}) {
    final start = _cents(-(width + 3));
    if (from == null) {
      const ms = setMs + drawMs, k = setMs / ms;
      return NavFlight._(ms, [
        NavPenStop(0, start, -rise, turn: tilt, opacity: 0, curve: easeSet),
        NavPenStop(k, start, 0, curve: easeDraw),
        const NavPenStop(1, 0, 0),
      ], k);
    }
    final dx = from.dx - to.dx, dy = from.dy - to.dy, s = -(width + 3);
    final over = crossing(dx - s, dy), ms = over + drawMs, k = over / ms;
    return NavFlight._(ms, [
      NavPenStop(0, _cents(dx), _cents(dy), curve: easeUp),
      NavPenStop(k / 2, _cents((dx + s) / 2), _cents(dy / 2 - rise),
          turn: tilt, curve: easeUp),
      NavPenStop(k, start, 0, curve: easeDraw),
      const NavPenStop(1, 0, 0),
    ], k);
  }

  /// The quill [u] of the way through.
  NavPenStop penAt(double u) {
    var i = 0;
    while (i < pen.length - 2 && pen[i + 1].at <= u) {
      i++;
    }
    final a = pen[i], b = pen[i + 1];
    final e = a.curve.transform(((u - a.at) / (b.at - a.at)).clamp(0.0, 1.0));
    double mix(double p, double q) => p + (q - p) * e;
    return NavPenStop(u, mix(a.x, b.x), mix(a.y, b.y),
        turn: mix(a.turn, b.turn), opacity: mix(a.opacity, b.opacity));
  }

  /// How much of the line is drawn [u] of the way through.
  double lineAt(double u) =>
      u <= draws ? 0 : easeDraw.transform(((u - draws) / (1 - draws)).clamp(0.0, 1.0));
}

/// The menu: everything one quill goes between. A quill it opens with is already
/// in place.
class KitNavPen extends StatefulWidget {
  final Widget child;
  const KitNavPen({super.key, required this.child});

  @override
  State<KitNavPen> createState() => _KitNavPenState();
}

class _KitNavPenState extends State<KitNavPen> {
  /// Where the quill was let go, until the end of this frame.
  Offset? _lifted;

  void _lift(Offset at) {
    _lifted = at;
    WidgetsBinding.instance.addPostFrameCallback((_) => _lifted = null);
  }

  RenderObject? get _box => mounted ? context.findRenderObject() : null;

  @override
  Widget build(BuildContext context) =>
      _NavPenMenu(menu: this, child: widget.child);
}

class _NavPenMenu extends InheritedWidget {
  final _KitNavPenState menu;
  const _NavPenMenu({required this.menu, required super.child});

  @override
  bool updateShouldNotify(_NavPenMenu old) => old.menu != menu;
}

/// An item's name, its line, and the quill if it is open. [quill] is its size:
/// 17 in the rail, 14 in the tab bar. The ink is the item's own part's: the rail
/// is dark in both themes and takes the lit step ([chrome]).
class KitNavLabel extends StatefulWidget {
  final bool on;
  final double quill;
  final bool chrome;
  final Widget child;
  const KitNavLabel({
    super.key,
    required this.on,
    required this.child,
    this.quill = 17,
    this.chrome = false,
  });

  @override
  State<KitNavLabel> createState() => _KitNavLabelState();
}

class _KitNavLabelState extends State<KitNavLabel>
    with TickerProviderStateMixin {
  late final AnimationController _go = AnimationController(vsync: this, value: 1);

  /// The line, once its page is left: it goes in `--dur-base`.
  late final AnimationController _here = AnimationController(
      vsync: this, duration: AppMotion.durBase, value: widget.on ? 1 : 0);

  _KitNavPenState? _menu;
  NavFlight? _flight;

  /// The page has just been opened: the move is planned when it is first drawn,
  /// where both ends of it are known.
  bool _opened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _menu = context.dependOnInheritedWidgetOfExactType<_NavPenMenu>()?.menu;
  }

  /// The quill's box at rest, from the label's own corner: 2 past its end, its
  /// foot 4 under it.
  Offset _rest(Size size) =>
      Offset(size.width + 2, size.height + 4 - widget.quill);

  Offset? _place() {
    final box = context.findRenderObject(), menu = _menu?._box;
    if (box is! RenderBox || !box.hasSize || !box.attached || menu == null) {
      return null;
    }
    return box.localToGlobal(_rest(box.size), ancestor: menu);
  }

  @override
  void didUpdateWidget(KitNavLabel old) {
    super.didUpdateWidget(old);
    if (old.on == widget.on) return;
    if (!widget.on) {
      // In the air or at rest: the next one leaves from there.
      final at = _place(), f = _flight, p = f?.penAt(_go.value);
      if (at != null) {
        _menu?._lift(p == null ? at : at + Offset(p.x, p.y));
      }
      _flight = null;
      _go.value = 1;
      _here.duration = KitD.dur(context, AppMotion.durBase);
      _here.reverse(from: 1);
      return;
    }
    _here.value = 1;
    _flight = null;
    _opened = !KitD.still(context) && _menu != null;
    if (!_opened) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final f = _flight;
      _opened = false;
      if (!mounted || f == null) return;
      _go.duration = Duration(milliseconds: f.ms);
      _go.forward(from: 0);
    });
  }

  /// Asked for as it is drawn, so the first frame of a move is already its first
  /// frame, and not the quill at its end.
  NavFlight? _plan(Size size) {
    if (!_opened || _flight != null) return _flight;
    final to = _place(), from = _menu?._lifted;
    if (to == null) return null;
    // Put back where it was.
    if (from != null && (from - to).distance < 2) {
      _opened = false;
      return null;
    }
    return _flight = NavFlight(from: from, to: to, width: size.width);
  }

  @override
  void dispose() {
    _go.dispose();
    _here.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return CustomPaint(
      foregroundPainter: _NavPenPainter(
        this,
        color: widget.chrome ? t.partLit : t.partLine,
        on: widget.on,
        quill: widget.quill,
      ),
      child: widget.child,
    );
  }
}

class _NavPenPainter extends CustomPainter {
  final _KitNavLabelState label;
  final Color color;
  final bool on;
  final double quill;
  _NavPenPainter(this.label,
      {required this.color, required this.on, required this.quill})
      : super(repaint: Listenable.merge([label._go, label._here]));

  @override
  void paint(Canvas canvas, Size size) {
    final there = 1 - AppMotion.easeOut.transform(1 - label._here.value);
    if (there == 0) return;
    final f = on ? label._plan(size) : null;
    final u = label._opened ? 0.0 : label._go.value;
    final drawn = f == null ? 1.0 : f.lineAt(u);
    if (drawn > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(0, size.height + 2, (size.width + 3) * drawn, 2),
            const Radius.circular(1)),
        Paint()..color = color.withValues(alpha: color.a * there),
      );
    }
    if (!on) return;
    final p = f?.penAt(u) ?? const NavPenStop(1, 0, 0);
    if (p.opacity == 0) return;
    final rest = label._rest(size), nib = inkCap * (quill / 512);
    canvas
      ..save()
      ..translate(rest.dx + p.x + nib.dx, rest.dy + p.y + nib.dy)
      ..rotate(p.turn * math.pi / 180)
      ..translate(-nib.dx, -nib.dy)
      ..scale(quill / 512)
      ..drawPath(KitQuill.path,
          Paint()..color = color.withValues(alpha: color.a * p.opacity))
      ..restore();
  }

  @override
  bool shouldRepaint(_NavPenPainter old) =>
      old.color != color || old.on != on || old.quill != quill || label._opened;
}
