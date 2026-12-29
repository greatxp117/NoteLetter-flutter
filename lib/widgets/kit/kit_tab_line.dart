import 'package:flutter/widgets.dart';

import '../../theme/tokens.dart';
import 'kit_d_parts.dart' show KitD;
import 'menu_line.dart' show tabSlideMs;

// The tab bar's line (component-kit §30, §55): the open tab's name has a plain
// line under it, in its part's color. Open another and the line slides along the
// bar to it, and stretches to its width. Web's `shell/TabLabel.jsx`.

typedef _Span = ({double left, double width});

/// The bar: everything one line goes between.
class KitTabLine extends StatefulWidget {
  final Widget child;
  const KitTabLine({super.key, required this.child});

  @override
  State<KitTabLine> createState() => _KitTabLineState();
}

class _KitTabLineState extends State<KitTabLine> {
  /// The name the line is under.
  _KitTabNameState? _at;

  @override
  Widget build(BuildContext context) => _BarScope(bar: this, child: widget.child);
}

class _BarScope extends InheritedWidget {
  final _KitTabLineState bar;
  const _BarScope({required this.bar, required super.child});

  @override
  bool updateShouldNotify(_BarScope old) => old.bar != bar;
}

/// A tab's name, and the line under it while it is the open one.
class KitTabName extends StatefulWidget {
  final bool on;
  final Widget child;
  const KitTabName({super.key, required this.on, required this.child});

  @override
  State<KitTabName> createState() => _KitTabNameState();
}

class _KitTabNameState extends State<KitTabName>
    with SingleTickerProviderStateMixin {
  static const Cubic _ease = Cubic(0.3, 0, 0.1, 1);
  late final AnimationController _go = AnimationController(vsync: this, value: 1);
  _KitTabLineState? _bar;

  /// Where the line comes from, while it is on its way.
  _Span? _from;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bar = context.dependOnInheritedWidgetOfExactType<_BarScope>()?.bar;
    if (widget.on) _bar?._at ??= this;
  }

  _Span? get _span {
    final box = mounted ? context.findRenderObject() : null;
    final bar = _bar != null && _bar!.mounted
        ? _bar!.context.findRenderObject()
        : null;
    if (box is! RenderBox || !box.attached || !box.hasSize || bar == null) {
      return null;
    }
    return (
      left: box.localToGlobal(Offset.zero, ancestor: bar).dx,
      width: box.size.width,
    );
  }

  /// Where the line is now: at its name, or part of the way there.
  _Span? get _here {
    final to = _span, from = _from;
    if (to == null || from == null || !_go.isAnimating) return to;
    final k = _ease.transform(_go.value);
    return (
      left: from.left + (to.left - from.left) * k,
      width: from.width + (to.width - from.width) * k,
    );
  }

  @override
  void didUpdateWidget(KitTabName old) {
    super.didUpdateWidget(old);
    if (old.on == widget.on || !widget.on) return;
    final was = _bar?._at;
    _bar?._at = this;
    _from = was == null || identical(was, this) || KitD.still(context)
        ? null
        : was._here;
    was?._go.value = 1;
    if (_from == null) {
      _go.value = 1;
      return;
    }
    // Where it goes to is known once this frame is laid out.
    _go.value = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final to = _span, from = _from;
      if (!mounted || !widget.on || to == null || from == null) return;
      _go.duration = Duration(milliseconds: tabSlideMs(to.left - from.left));
      _go.forward(from: 0);
    });
  }

  @override
  void dispose() {
    if (identical(_bar?._at, this)) _bar!._at = null;
    _go.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter:
        widget.on ? _TabLinePainter(this, Tokens.of(context).partLine) : null,
    child: widget.child,
  );
}

class _TabLinePainter extends CustomPainter {
  final _KitTabNameState name;
  final Color color;
  _TabLinePainter(this.name, this.color) : super(repaint: name._go);

  @override
  void paint(Canvas canvas, Size size) {
    var left = 0.0, width = size.width;
    final from = name._from, to = name._go.value < 1 ? name._span : null;
    if (from != null && to != null) {
      final k = _KitTabNameState._ease.transform(name._go.value);
      left = (from.left - to.left) * (1 - k);
      width = from.width + (to.width - from.width) * k;
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(left, size.height + 2, width, 2), const Radius.circular(1)),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_TabLinePainter old) =>
      old.color != color || !identical(old.name, name);
}
