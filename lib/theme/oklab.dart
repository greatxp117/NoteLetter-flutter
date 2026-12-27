import 'dart:math' as math;
import 'dart:ui' show Color;

// The reference works some of its colors out from others with CSS
// `color-mix(in oklab, …)` and `oklch(from …)`. Flutter has neither, so the
// conversion is here (Björn Ottosson's matrices, the ones CSS Color 4
// specifies), below the tokens that are made with it and the covers that are.

double _toLinear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _toGamma(double c) => c <= 0.0031308
    ? 12.92 * c
    : 1.055 * math.pow(c, 1 / 2.4).toDouble() - 0.055;

double _cbrt(double x) => x < 0
    ? -math.pow(-x, 1 / 3).toDouble()
    : math.pow(x, 1 / 3).toDouble();

/// sRGB → OKLab `(L, a, b)`.
(double, double, double) toOklab(Color c) {
  final r = _toLinear(c.r), g = _toLinear(c.g), b = _toLinear(c.b);
  final l = _cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = _cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = _cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return (
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  );
}

/// OKLab → sRGB, clamped into gamut a channel at a time, as a browser paints it.
Color fromOklab(double lightness, double a, double b, {double alpha = 1}) {
  final l0 = lightness + 0.3963377774 * a + 0.2158037573 * b;
  final m0 = lightness - 0.1055613458 * a - 0.0638541728 * b;
  final s0 = lightness - 0.0894841775 * a - 1.2914855480 * b;
  final l = l0 * l0 * l0, m = m0 * m0 * m0, s = s0 * s0 * s0;
  double ch(double v) => _toGamma(v).clamp(0.0, 1.0);
  return Color.from(
    alpha: alpha,
    red: ch(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    green: ch(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    blue: ch(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
  );
}

/// CSS `color-mix(in oklab, a share, b)`, premultiplied as CSS's is: a mix with
/// a translucent color comes out at the alpha the web draws it at.
Color mixOklab(Color a, Color b, double share) {
  final wa = a.a * share, wb = b.a * (1 - share);
  final alpha = wa + wb;
  if (alpha <= 0) return const Color(0x00000000);
  final (l1, a1, b1) = toOklab(a);
  final (l2, a2, b2) = toOklab(b);
  return fromOklab(
    (l1 * wa + l2 * wb) / alpha,
    (a1 * wa + a2 * wb) / alpha,
    (b1 * wa + b2 * wb) / alpha,
    alpha: alpha,
  );
}

/// CSS `color-mix(in oklab, a share, transparent)`: [a] at that alpha.
Color tint(Color a, double share) => a.withValues(alpha: a.a * share);

/// CSS `oklch(from c calc(l + by) c h)`: the same color, lighter or darker.
Color stepLightness(Color c, double by) {
  final (l, a, b) = toOklab(c);
  return fromOklab(l + by, a, b);
}
