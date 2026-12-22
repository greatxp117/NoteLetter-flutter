// The small SVG path reader the landing draws the reference's own strokes with:
// the note's handwriting (day_hand.g.dart) and a remark's stroke of the quill.
import 'dart:ui' show Offset, Path;

import 'package:flutter/rendering.dart' show RenderAbstractViewport, RenderBox;
import 'package:flutter/widgets.dart' show BuildContext, Scrollable;

/// A reader for the absolute `M`/`L`/`Q`/`C`/`S` subset the reference's paths
/// are written in. Anything else is a thrown error, not a silently
/// dropped segment: a curve that loses a command still draws, wrongly.
Path svgPath(String d) {
  final tokens = RegExp(r'[MLQCS]|-?\d*\.?\d+')
      .allMatches(d)
      .map((m) => m.group(0)!)
      .toList();
  final leftovers = d.replaceAll(RegExp(r'[MLQCS]|-?\d*\.?\d+|[\s,]'), '');
  if (leftovers.isNotEmpty) {
    throw FormatException('svgPath reads M/L/Q/C/S only; found "$leftovers"');
  }
  final path = Path();
  var i = 0;
  String? cmd;
  var cur = Offset.zero;
  Offset? lastCtrl;
  double n() => double.parse(tokens[i++]);
  Offset p() {
    final x = n();
    return Offset(x, n());
  }

  while (i < tokens.length) {
    if (RegExp(r'^[MLQCS]$').hasMatch(tokens[i])) cmd = tokens[i++];
    switch (cmd) {
      case 'M':
        cur = p();
        path.moveTo(cur.dx, cur.dy);
        lastCtrl = null;
        cmd = 'L'; // implicit repeats of M are line-tos
      case 'L':
        cur = p();
        path.lineTo(cur.dx, cur.dy);
        lastCtrl = null;
      case 'Q':
        final c = p(), e = p();
        path.quadraticBezierTo(c.dx, c.dy, e.dx, e.dy);
        lastCtrl = null;
        cur = e;
      case 'C':
        final c1 = p(), c2 = p(), e = p();
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
        lastCtrl = c2;
        cur = e;
      case 'S':
        final c1 = lastCtrl == null ? cur : cur * 2 - lastCtrl;
        final c2 = p(), e = p();
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
        lastCtrl = c2;
        cur = e;
      default:
        throw FormatException('svgPath: no command before "${tokens[i]}"');
    }
  }
  return path;
}

/// How far down the window [context]'s box stands, in logical pixels; null
/// before it is laid out or outside a scroll view. It is read off the scroll
/// offset, not off where the box was last painted: a scroll listener runs
/// before the frame it belongs to is laid out, so a painted place is the last
/// frame's.
double? landingTop(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  final view = RenderAbstractViewport.maybeOf(box), at = Scrollable.maybeOf(context)?.position;
  if (view == null || at == null || !at.hasPixels) return null;
  return view.getOffsetToReveal(box, 0).offset - at.pixels;
}
