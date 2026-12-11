/// An overlay opens over the whole screen, never inside the shell (kit §15,
/// §30: an open overlay's scrim covers the tab bar).
///
/// The app's screens live in a `ShellRoute`, so the NEAREST navigator is the
/// shell's: a sheet opened on it sits between the app header and a live tab
/// bar, and the shorter space clips its body. `showDialog` and
/// `showGeneralDialog` go to the root navigator by default; `showModalBottomSheet`
/// does NOT, and must say so. `KitOverlay` learned it and fixed itself; the
/// split-shelf sheet, opened from For your review, never did. The web's twin
/// (2026-12-11): `.main` isolates its stacking, so a §15 sheet rendered in
/// the routed view drew under the dock's head and the tab bar on a phone
/// (web `tests/contract/overlay-stacking.test.js`).
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The argument list of each call to [fn] in [src], balanced over parens.
Iterable<String> _calls(String src, String fn) sync* {
  for (final m in RegExp('\\b$fn\\s*(<[^>(]*>)?\\(').allMatches(src)) {
    var depth = 0;
    for (var i = m.end - 1; i < src.length; i++) {
      final c = src[i];
      if (c == '(') depth++;
      if (c == ')' && --depth == 0) {
        yield src.substring(m.end, i);
        break;
      }
    }
  }
}

void main() {
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .map((f) => MapEntry(f.path,
          f.readAsStringSync().replaceAll(RegExp(r'^\s*///?.*$', multiLine: true), '')));

  test('every bottom sheet opens on the root navigator', () {
    final wrong = <String>[];
    var seen = 0;
    for (final f in files) {
      for (final args in _calls(f.value, 'showModalBottomSheet')) {
        seen++;
        if (!RegExp(r'useRootNavigator:\s*true').hasMatch(args)) wrong.add(f.key);
      }
    }
    expect(seen, greaterThanOrEqualTo(2), reason: 'the reader read nothing');
    expect(wrong, isEmpty,
        reason: 'on the shell navigator the sheet sits under the tab bar');
  });

  test('no dialog is sent back into the shell', () {
    final wrong = <String>[];
    for (final f in files) {
      for (final fn in ['showDialog', 'showGeneralDialog', 'showModalBottomSheet']) {
        for (final args in _calls(f.value, fn)) {
          if (RegExp(r'useRootNavigator:\s*false').hasMatch(args)) wrong.add('${f.key} $fn');
        }
      }
    }
    expect(wrong, isEmpty);
  });
}
