/// The share sheet and the home-screen widgets are native code, so they hold the
/// app's colors a second time (Swift) and a third (Android's resources). Each is
/// read here and compared with the app's own (design-tokens.md): the share sheet
/// adds to the library, so its accent is the library's; the widget is the latest
/// letter, so it is drawn on the letter's sheet.
library;

import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_colors.dart';
import 'package:flutter_app/theme/tokens.dart';

/// `name` → its light and dark values, as `Color.token(light:dark:)` writes them
/// in the enum called [scope].
Map<String, (Color, Color)> _swift(String scope) {
  final src = File('ios/Share/Theme.swift').readAsStringSync();
  final body = src.split('enum $scope {')[1].split('\n}')[0];
  Color one(String hex, String? alpha) => Color(
    0xFF000000 | int.parse(hex, radix: 16),
  ).withValues(alpha: double.parse(alpha ?? '1'));
  final value = r'PlatformColor\(hex: "([0-9A-F]{6})"(?:, alpha: ([\d.]+))?\)';
  return {
    for (final m in RegExp(
      'static let (\\w+) = Color\\.token\\(light: $value, dark: $value\\)',
    ).allMatches(body))
      m[1]!: (one(m[2]!, m[3]), one(m[4]!, m[5])),
  };
}

Map<String, Color> _android(String folder) => {
  for (final m in RegExp(
    r'<color name="(\w+)">#([0-9A-F]{6,8})</color>',
  ).allMatches(
    File(
      'android/app/src/main/res/$folder/letter_widget.xml',
    ).readAsStringSync(),
  ))
    m[1]!: Color(int.parse(m[2]!.padLeft(8, 'F'), radix: 16)),
};

/// The same to the eye: 8-bit channels, and an alpha to a hundredth.
void _same(Color got, Color want, String what) {
  expect(got.a, closeTo(want.a, .005), reason: '$what: alpha');
  for (final (a, b) in [(got.r, want.r), (got.g, want.g), (got.b, want.b)]) {
    expect(a * 255, closeTo(b * 255, .51), reason: '$what: $got is not $want');
  }
}

Map<String, Color> _sheet(Tokens t) => {
  'bg': t.bg,
  'surface': t.surface,
  'surfaceRaised': t.surfaceRaised,
  'fg': t.fg,
  'fgMuted': t.fgMuted,
  'fgSubtle': t.fgSubtle,
  'fgLede': t.fgLede,
  'border': t.border,
  'borderStrong': t.borderStrong,
  'rule': t.rule,
  'hoverStrong': t.hoverStrong,
  'solid': t.solid,
  'solidFg': t.solidFg,
  'accent': t.accent,
  'positiveText': t.positiveText,
  'criticalText': t.criticalText,
};

Map<String, Color> _letter(Tokens t) => {
  'ground': t.ground,
  'fg': t.fg,
  'fgMuted': t.fgMuted,
  'border': t.border,
  'secondary': t.secondary,
};

void main() {
  void compare(
    Map<String, (Color, Color)> got,
    Map<String, Color> Function(bool dark) want,
  ) {
    expect(got.keys, unorderedEquals(want(false).keys));
    got.forEach((name, pair) {
      _same(pair.$1, want(false)[name]!, '$name by day');
      _same(pair.$2, want(true)[name]!, '$name at night');
    });
  }

  test('the share sheet draws in the app\'s colors, on the library\'s part', () {
    compare(
      _swift('Theme'),
      (dark) => _sheet(Tokens.forPart(AppPart.library, dark: dark)),
    );
  });

  test('the iPhone\'s widget is the letter\'s sheet', () {
    compare(
      _swift('LetterSheet'),
      (dark) => _letter(Tokens.forGround(AppGround.letter, dark: dark)),
    );
  });

  test('so is Android\'s', () {
    for (final (folder, dark) in [('values', false), ('values-night', true)]) {
      final want = _letter(Tokens.forGround(AppGround.letter, dark: dark));
      final got = _android(folder);
      const names = {
        'nl_ground': 'ground',
        'nl_fg': 'fg',
        'nl_fg_muted': 'fgMuted',
        'nl_border': 'border',
        'nl_secondary': 'secondary',
      };
      expect(got.keys, unorderedEquals(names.keys));
      got.forEach((name, c) => _same(c, want[names[name]]!, '$folder $name'));
    }
  });

  test('a shelf is the same color in the share sheet', () {
    final src = File('ios/Share/Theme.swift').readAsStringSync();
    final pairs = {
      for (final m in RegExp(
        r'"([\w-]+)": \("([0-9A-F]{6})", "([0-9A-F]{6})"\)',
      ).allMatches(src))
        m[1]!: (m[2]!, m[3]!),
    };
    expect(pairs.keys, unorderedEquals(AppColors.shelfColors.keys));
    pairs.forEach((name, p) {
      _same(
        Color(int.parse('FF${p.$1}', radix: 16)),
        AppColors.shelfColors[name]!,
        '$name by day',
      );
      _same(
        Color(int.parse('FF${p.$2}', radix: 16)),
        AppColors.shelfColorsDark[name]!,
        '$name at night',
      );
    });
  });
}
