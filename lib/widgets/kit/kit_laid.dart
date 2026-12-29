import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/widgets.dart';

/// Says when its child is laid out again: what is measured off it (a page's line,
/// a menu's) is then measured again.
class KitLaid extends SingleChildRenderObjectWidget {
  final VoidCallback onLayout;
  const KitLaid({super.key, required this.onLayout, required super.child});

  @override
  RenderProxyBox createRenderObject(BuildContext context) =>
      _RenderLaid(onLayout);

  @override
  void updateRenderObject(BuildContext context, RenderProxyBox renderObject) =>
      (renderObject as _RenderLaid).onLayout = onLayout;
}

class _RenderLaid extends RenderProxyBox {
  VoidCallback onLayout;
  _RenderLaid(this.onLayout);

  @override
  void performLayout() {
    super.performLayout();
    onLayout();
  }
}
