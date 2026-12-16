// Kit §1.4 — a sideways scroller runs to the edge (UI-only at 5.117.0; web
// `.x-bleed` in app-redesign-d.css; Xavier 2026-12-16: "when there is a
// horizontal scroll, it should not be cut off from the edge").
//
// A declared sideways scroller in the page column does not stop at the
// column's margin, where its items were cut a gutter short of the screen. It
// takes the gutter as its own and insets its content by the same, so at rest
// its first item stands on the column's edge and a scrolled one leaves at the
// screen's edge. [KitDPage] says how far: both gutters where the column spans
// the frame, the trailing one only beside the sheet. A card says its padding.
//
// Drawing past the column is half of it. A box laid out wider than its parent
// is drawn there but is never HIT there: every column between it and the page
// tests a touch against its own width first, so a swipe begun in the gutter —
// at the screen's edge, where a thumb starts one — would scroll the page, not
// the row. [KitBleedHost] sits around the padded column, whose box does cover
// the gutter, and hands a touch there to the bleed under it.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// How far a [KitBleed] under it may run past its column, each side.
class KitBleedScope extends InheritedWidget {
  final double left;
  final double right;

  const KitBleedScope({
    super.key,
    required this.left,
    required this.right,
    required super.child,
  });

  /// The scope's inset, or null outside one (nothing to run out to).
  static EdgeInsets? of(BuildContext context) {
    final s = context.dependOnInheritedWidgetOfExactType<KitBleedScope>();
    if (s == null || (s.left == 0 && s.right == 0)) return null;
    return EdgeInsets.only(left: s.left, right: s.right);
  }

  @override
  bool updateShouldNotify(KitBleedScope old) =>
      old.left != left || old.right != right;
}

/// A sideways scroller that runs to the edge. [builder] builds the scroller
/// and pads its content by the inset it is given — the scope's, or null
/// outside a scope, where it keeps its own padding.
class KitBleed extends StatelessWidget {
  final Widget Function(BuildContext context, EdgeInsets? inset) builder;

  const KitBleed({super.key, required this.builder});

  @override
  Widget build(BuildContext context) {
    final inset = KitBleedScope.of(context);
    final child = builder(context, inset);
    if (inset == null) return child;
    return _BleedBox(left: inset.left, right: inset.right, child: child);
  }
}

/// Where a bleed's overhang can be touched: around the padded column whose
/// padding the bleeds under it run into (the page's gutter, a card's padding).
class KitBleedHost extends SingleChildRenderObjectWidget {
  const KitBleedHost({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBleedHost();
}

class _RenderBleedHost extends RenderProxyBox {
  final Set<_RenderBleedBox> _bleeds = {};

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTest(result, position: position)) return true;
    if (!size.contains(position)) return false;
    for (final b in _bleeds.toList().reversed) {
      if (!b.attached || !b.hasSize) continue;
      final hit = result.addWithPaintTransform(
        transform: b.getTransformTo(this),
        position: position,
        hitTest: (r, p) => b.hitTestOverhang(r, p),
      );
      if (hit) {
        result.add(BoxHitTestEntry(this, position));
        return true;
      }
    }
    return false;
  }
}

class _BleedBox extends SingleChildRenderObjectWidget {
  final double left;
  final double right;

  const _BleedBox({
    required this.left,
    required this.right,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBleedBox(left, right);

  @override
  void updateRenderObject(BuildContext context, _RenderBleedBox r) {
    r
      ..left = left
      ..right = right;
  }
}

/// Lays its child out wider than itself by the two insets and draws it from
/// the left inset, so the child spans the column and both gutters while this
/// box keeps the column's width in its parent's layout.
class _RenderBleedBox extends RenderShiftedBox {
  _RenderBleedBox(this._left, this._right) : super(null);

  double _left;
  double _right;
  _RenderBleedHost? _host;

  set left(double v) {
    if (v == _left) return;
    _left = v;
    markNeedsLayout();
  }

  set right(double v) {
    if (v == _right) return;
    _right = v;
    markNeedsLayout();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    for (RenderObject? a = parent; a != null; a = a.parent) {
      if (a is _RenderBleedHost) {
        _host = a.._bleeds.add(this);
        break;
      }
    }
  }

  @override
  void detach() {
    _host?._bleeds.remove(this);
    _host = null;
    super.detach();
  }

  @override
  void performLayout() {
    final c = constraints;
    final child = this.child;
    if (child == null) {
      size = c.smallest;
      return;
    }
    // A column of unbounded width has no edge to run past: lay out plainly.
    final bleed = c.hasBoundedWidth ? _left + _right : 0.0;
    final w = c.hasBoundedWidth ? c.maxWidth + bleed : c.maxWidth;
    child.layout(
      BoxConstraints(
        minWidth: c.hasBoundedWidth ? w : 0,
        maxWidth: w,
        minHeight: c.minHeight,
        maxHeight: c.maxHeight,
      ),
      parentUsesSize: true,
    );
    (child.parentData! as BoxParentData).offset = Offset(
      c.hasBoundedWidth ? -_left : 0,
      0,
    );
    size = c.constrain(
      Size(
        c.hasBoundedWidth ? c.maxWidth : child.size.width,
        child.size.height,
      ),
    );
  }

  /// A touch in the overhang, handed here by the host.
  bool hitTestOverhang(BoxHitTestResult result, Offset position) {
    if (position.dx < -_left ||
        position.dx > size.width + _right ||
        position.dy < 0 ||
        position.dy > size.height) {
      return false;
    }
    if (hitTestChildren(result, position: position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}
