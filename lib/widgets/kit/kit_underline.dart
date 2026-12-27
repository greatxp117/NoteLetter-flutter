import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A link's underline where web draws it: 3 under the baseline
/// (`text-underline-offset: 3px`), clear of the letters. A [TextDecoration]
/// has no offset, and its line runs through every *y* and *g*.
///
/// One stroke under each line of [child], which is text all of one size.
class KitUnderline extends SingleChildRenderObjectWidget {
  final Color color;
  final double thickness;

  const KitUnderline({
    super.key,
    required this.color,
    this.thickness = 1,
    required Widget super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderUnderline(color, thickness);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderUnderline)
        ..color = color
        ..thickness = thickness;
}

class _RenderUnderline extends RenderProxyBox {
  _RenderUnderline(this._color, this._thickness);

  Color _color;
  set color(Color v) {
    if (v == _color) return;
    _color = v;
    markNeedsPaint();
  }

  double _thickness;
  set thickness(double v) {
    if (v == _thickness) return;
    _thickness = v;
    markNeedsPaint();
  }

  /// Where the first line's letters stand, read as the child is laid out: a
  /// child that lays out again brings this box with it.
  double? _baseline;

  @override
  void performLayout() {
    super.performLayout();
    _baseline = child?.getDistanceToBaseline(
      TextBaseline.alphabetic,
      onlyReal: true,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final baseline = _baseline;
    if (baseline == null) return;
    final ink = Paint()..color = _color;
    void under(double left, double right, double down) =>
        context.canvas.drawRect(
          offset + Offset(left, baseline + down + 3) &
              Size(right - left, _thickness),
          ink,
        );
    final lines = _lines();
    if (lines.length < 2) return under(0, size.width, 0);
    for (final l in lines) {
      under(l.left, l.right, l.top - lines.first.top);
    }
  }

  /// Where each line of the text stands, in this box.
  List<Rect> _lines() {
    final text = _text(child);
    if (text == null) return const [];
    final at = text.localToGlobal(Offset.zero, ancestor: this);
    final lines = <Rect>[];
    for (final b in text.getBoxesForSelection(
      TextSelection(
        baseOffset: 0,
        extentOffset: text.text.toPlainText().length,
      ),
    )) {
      final r = b.toRect().shift(at);
      if (lines.isEmpty || r.top > lines.last.top + 1) {
        lines.add(r);
      } else {
        lines.last = lines.last.expandToInclude(r);
      }
    }
    return lines;
  }

  static RenderParagraph? _text(RenderObject? o) {
    if (o is RenderParagraph) return o;
    RenderParagraph? found;
    o?.visitChildren((c) => found ??= _text(c));
    return found;
  }
}
