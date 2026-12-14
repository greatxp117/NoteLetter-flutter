// The app moves on ONE scale (design-tokens.md §Motion; ADR-309's sweep):
// `--ease-out`, `--ease-in-out`, `--ease-quill` and 120 / 200 / 360ms, mirrored
// as `AppMotion`. Before the sweep twenty animations settled on Flutter's own
// `Curves.easeOut` — a different curve with the same name — and scroll-tos and
// slides ran at 180, 300, 320, 400 and 420ms, so things in one screen came to
// rest in different ways. Nothing failed: each was a plausible number.
//
// This reads the app's source (lib/widgets, lib/pages), not lib/site: the
// landing's film keeps its own score (reel_motion.dart), which solves the same
// tokens itself.
//
//   - no `Curves.*` at all: a curve is an AppMotion token;
//   - no literal 120 / 200 / 360ms: those ARE the tokens, by name;
//   - a literal duration handed to an animation is either a LOOP or a stand
//     (a second or longer: web's keyframe cycles, a toast's stand) or it is
//     listed below with the web rule it copies.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Transitions under a second that are not on the scale, each with the web
/// rule it copies. A new entry needs one too.
const _named = {
  // web `.ms-body.ms-linked` / app-notes.css: `transition: background 600ms`.
  'lib/widgets/kit/kit_note_entry.dart': [600],
  // web `.lx-stage.hold`'s dot pulse.
  'lib/widgets/kit/kit_d_library.dart': [800],
  // The landing hero's word cycle (no caller in the app since the reel).
  'lib/widgets/word_cycle.dart': [500],
};

Iterable<File> _source() => [
      for (final d in ['lib/widgets', 'lib/pages'])
        ...Directory(d)
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart')),
    ];

String _code(String line) {
  final i = line.indexOf('//');
  return i < 0 ? line : line.substring(0, i);
}

void main() {
  test('no Curves.* in the app: every curve is an AppMotion token', () {
    final hits = <String>[];
    for (final f in _source()) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (RegExp(r'\bCurves\.\w+').hasMatch(_code(lines[i]))) {
          hits.add('${f.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(hits, isEmpty,
        reason: 'use AppMotion.easeOut / easeInOut / easeQuill');
  });

  test('120 / 200 / 360ms are named, never typed', () {
    final hits = <String>[];
    final typed = RegExp(r'Duration\(milliseconds:\s*(120|200|360)\)');
    for (final f in _source()) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (typed.hasMatch(_code(lines[i]))) {
          hits.add('${f.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(hits, isEmpty,
        reason: 'use AppMotion.durFast / durBase / durSlow');
  });

  test('an animation under a second is on the scale, or names its web rule',
      () {
    final arg = RegExp(
        r'(duration|reverseDuration|transitionDuration|reverseTransitionDuration)'
        r'\s*:\s*(?:KitD\.dur\(context,\s*)?(?:const )?Duration\((milliseconds|seconds):\s*(\d+)\)');
    final hits = <String>[];
    for (final f in _source()) {
      final path = f.path;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        for (final m in arg.allMatches(_code(lines[i]))) {
          final n = int.parse(m.group(3)!);
          final ms = m.group(2) == 'seconds' ? n * 1000 : n;
          if (ms == 0 || ms >= 1000) continue; // a loop, or a stand
          if (_named[path]?.contains(ms) ?? false) continue;
          hits.add('$path:${i + 1}: ${ms}ms');
        }
      }
    }
    expect(hits, isEmpty,
        reason: 'use AppMotion.dur*, or list the web rule it copies');
  });

  test('the gate reads something', () {
    // A gate over an empty tree is green on anything (a-gate-that-reads-
    // nothing): the kit alone has well over a hundred files.
    expect(_source().length, greaterThan(150));
    final all = _source().map((f) => f.readAsStringSync()).join();
    expect(RegExp(r'AppMotion\.(easeOut|easeQuill|durFast|durBase|durSlow)')
        .allMatches(all)
        .length, greaterThan(60));
  });
}
