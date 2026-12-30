// The landing's eight colors (contracts spec/design-tokens.md §The landing's
// colors, ADR-317), as this client has them: the spec's table, both themes, and
// what a band makes of its three.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_app/site/bands.dart';
import 'package:flutter_app/site/landing_menu.dart' show landingBands;
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_test/flutter_test.dart';

final _spec = File('../NoteLetter-contracts/spec/design-tokens.md').readAsStringSync();

/// `#AABBCC` / `#AABBCC`, light and dark.
final _pair = RegExp(r'`#([0-9A-F]{6})` / `#([0-9A-F]{6})`');
String _hex(Color c) => (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

void main() {
  test('every band\'s ground, words and line are the spec\'s, in both themes', () {
    final rows = {
      for (final m in RegExp(r'^\| `(\w+)` \| (`#.*`) \|$', multiLine: true).allMatches(_spec)) m[1]!: _pair.allMatches(m[2]!).toList(),
    };
    expect(rows.keys.toSet(), {for (final b in Band.values) b.name});
    for (final b in Band.values) {
      final [ground, words, line] = rows[b.name]!;
      for (final (dark, k) in [(false, 1), (true, 2)]) {
        final t = BandTokens.of(b, dark: dark);
        expect([_hex(t.bg), _hex(t.fg), _hex(t.accent)], [ground[k], words[k], line[k]], reason: '${b.name} ${dark ? 'dark' : 'light'}');
        expect(t.isDark, dark);
      }
    }
  });

  test('and so are the marked words, the sample letter, the papers and the tabs', () {
    final said = _spec.substring(_spec.indexOf('The rest: `--site-marked`')).split('\n\n').first;
    final [marked, sheet, ink] = _pair.allMatches(said).toList();
    final leaves = RegExp(r'(\d+)% / (\d+)%').allMatches(said).toList();
    for (final (t, k) in [(Tokens.light, 1), (Tokens.dark, 2)]) {
      expect([_hex(t.siteMarked), _hex(t.siteSheet), _hex(t.siteSheetInk)], [marked[k], sheet[k], ink[k]]);
      expect([(t.siteLeaf * 100).round(), (t.siteLeafRaised * 100).round(), (t.siteTab * 100).round()], [for (final m in leaves) int.parse(m[k]!)]);
    }
  });

  test('each color is given to one band, the app\'s own paper first and marigold last', () {
    expect(landingBands.toSet(), Band.values.toSet());
    expect(landingBands, hasLength(Band.values.length));
    expect([landingBands.first, landingBands.last], [Band.paper, Band.marigold]);
  });

  test('its words are 4.5 to 1 on their ground, quiet ones too, and its line is 3 to 1', () {
    for (final dark in [false, true]) {
      for (final b in Band.values) {
        final t = BandTokens.of(b, dark: dark), why = '${b.name} ${dark ? 'dark' : 'light'}';
        expect(_contrast(t.fg, t.bg), greaterThanOrEqualTo(4.5), reason: why);
        expect(_contrast(t.fgMuted, t.bg), greaterThanOrEqualTo(4.5), reason: '$why, quiet');
        expect(_contrast(t.accent, t.bg), greaterThanOrEqualTo(3), reason: '$why, the line');
      }
      // the film's small print is in the line's color, on every paper of its band
      final film = BandTokens.of(landingBands.first, dark: dark);
      for (final paper in [film.bg, film.surface, film.surfaceRaised]) {
        for (final ink in [film.fg, film.fgMuted, film.accentText]) {
          expect(_contrast(ink, paper), greaterThanOrEqualTo(4.5), reason: '${_hex(ink)} on ${_hex(paper)}');
        }
      }
    }
  });

  test('a part\'s name reads on its tab, whichever part is up', () {
    for (final dark in [false, true]) {
      for (final b in Band.values) {
        final t = BandTokens.of(b, dark: dark);
        expect(_contrast(t.fg, t.tab), greaterThanOrEqualTo(4.5), reason: '${b.name} ${dark ? 'dark' : 'light'}');
        expect(_hex(t.tab) == _hex(t.bg), !dark, reason: b.name);
      }
    }
  });

  test('by day too, cobalt and plum are deep, and the rest are not', () {
    expect({for (final b in Band.values) if (BandTokens.of(b, dark: false).deep) b}, {Band.cobalt, Band.plum});
    expect(Band.values.every((b) => BandTokens.of(b, dark: true).deep), isTrue);
  });
}
