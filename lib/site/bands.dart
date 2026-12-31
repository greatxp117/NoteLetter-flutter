// The landing's eight colors as the app's own tokens (ADR-317, contracts
// spec/design-tokens.md §The landing's colors; web's landing-page.css).
//
// A band takes a color by name. From its three (the ground, the words on it, the
// line of ink down it) it names the app's semantic tokens again for everything
// standing on it, so a button, a cover and the film itself read right on pink
// and on cobalt, in either theme, with nothing there that knows which.
import 'package:flutter/material.dart';

import '../theme/oklab.dart';
import '../theme/tokens.dart';

enum Band { paper, pink, mint, cobalt, coral, plum, ice, marigold }

class BandTokens extends Tokens {
  @override
  final Color bg, fg, fgMuted, fgSubtle, accent, accentText, accentFg, accentSoft, highlight, seal;
  @override
  final Color surface, surfaceRaised, surfaceSunken, border, rule;

  /// The app's failure color is mixed into the band's own words: alone it was
  /// 1.4 to 1 on the blue by day, and nobody could read it.
  @override
  final Color criticalText;

  BandTokens._(Tokens app, Color ground, Color words, Color line, {double? leaf, double? raised})
      : bg = ground,
        fg = words,
        fgMuted = mixOklab(words, ground, .82),
        fgSubtle = mixOklab(words, ground, .70),
        accent = line,
        accentText = line,
        accentFg = ground,
        accentSoft = line.withValues(alpha: .16),
        highlight = line.withValues(alpha: .20),
        seal = line,
        surface = mixOklab(ground, Colors.white, leaf ?? app.siteLeaf),
        surfaceRaised = mixOklab(ground, Colors.white, raised ?? app.siteLeafRaised),
        criticalText = mixOklab(app.criticalText, words, .35),
        surfaceSunken = mixOklab(ground, words, .92),
        border = words.withValues(alpha: .13),
        rule = words.withValues(alpha: .10),
        super.over(app.brightness);

  /// A band is a part of the page as a part of the app is: its line is its color.
  @override
  Color get part => accent;
  @override
  Color get partFg => bg;

  static BandTokens _make(Band b, Tokens t) => switch (b) {
        Band.paper => BandTokens._(t, t.sitePaper, t.sitePaperInk, t.sitePaperLine),
        Band.pink => BandTokens._(t, t.sitePink, t.sitePinkInk, t.sitePinkLine),
        Band.mint => BandTokens._(t, t.siteMint, t.siteMintInk, t.siteMintLine),
        Band.cobalt => BandTokens._(t, t.siteCobalt, t.siteCobaltInk, t.siteCobaltLine),
        Band.coral => BandTokens._(t, t.siteCoral, t.siteCoralInk, t.siteCoralLine),
        Band.plum => BandTokens._(t, t.sitePlum, t.sitePlumInk, t.sitePlumLine),
        Band.ice => BandTokens._(t, t.siteIce, t.siteIceInk, t.siteIceLine),
        Band.marigold => BandTokens._(t, t.siteMarigold, t.siteMarigoldInk, t.siteMarigoldLine),
      };

  static final _light = [for (final b in Band.values) _make(b, Tokens.light)];
  static final _dark = [for (final b in Band.values) _make(b, Tokens.dark)];

  /// Made once, so a band's tokens are the same object at every build.
  static BandTokens of(Band b, {required bool dark}) => (dark ? _dark : _light)[b.index];

  static BandTokens _blue(Tokens t) => BandTokens._(t, t.siteCobalt, t.siteCobaltInk, t.siteCobaltLine, leaf: .86, raised: .78);
  static final _blues = [_blue(Tokens.light), _blue(Tokens.dark)];

  /// A page's own, for the ones that are filled in (sign in, setup). On the blue
  /// the words are light by day as well, so what is laid on it is a lighter blue
  /// and not a white with blue in it.
  static BandTokens page(Band b, {required bool dark}) => b == Band.cobalt ? _blues[dark ? 1 : 0] : of(b, dark: dark);

  /// Whether the ground is a dark one, whatever the theme: cobalt and plum are
  /// dark by day too. The phone's own clock and battery stand on it.
  bool get deep => bg.computeLuminance() < .25;
}
