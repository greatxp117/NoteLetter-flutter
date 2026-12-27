import 'dart:ui';

/// Draws [path] in a browser's dashes: three widths of the line on, two off
/// (CSS `dashed`, for a line under 3 wide). Every dashed edge in the app.
void drawDashed(Canvas canvas, Path path, Paint paint) {
  final w = paint.strokeWidth;
  for (final metric in path.computeMetrics()) {
    for (var at = 0.0; at < metric.length; at += 5 * w) {
      canvas.drawPath(metric.extractPath(at, at + 3 * w), paint);
    }
  }
}
