// A bucket nothing enumerates is a bucket that vanishes (umbrella CLAUDE.md).
// The kind vocabulary (`kKindByType`, component-kit §6.4.1) is half of what a
// short word needs; the label table that RENDERS each kind is the other half,
// and nothing tied them together — `video` mapped to its own kind from 4.13.0
// while the plate had no label for it, so every uploaded video read DOC. The
// plate is retired (ADR-306); its words are `kKindLabels`, and the reader's
// Original jump still reads them.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/widgets/kit/kit.dart';

void main() {
  final kinds = kKindByType.values.toSet();

  test('every kind the vocabulary produces has a short word', () {
    final unlabelled = kinds.where((k) => !kKindLabels.containsKey(k));
    expect(unlabelled, isEmpty,
        reason: 'a kind with no word reads DOC with no error');
  });

  test('every short word is for a kind the vocabulary produces', () {
    final orphan = kKindLabels.keys.where((k) => !kinds.contains(k));
    expect(orphan, isEmpty, reason: 'a label no type can reach is dead vocabulary');
  });

  test("the label table is the reference's LABELS (shared/FileBadge.jsx)", () {
    final src = File('../NoteLetter-web/src/shared/FileBadge.jsx').readAsStringSync();
    final body = RegExp(r'const LABELS = \{([^}]*)\}').firstMatch(src)?.group(1);
    expect(body, isNotNull, reason: 'web LABELS not found — the reader read nothing');
    final web = {
      for (final m in RegExp(r"(\w+):\s*'([^']*)'").allMatches(body!))
        m.group(1)!: m.group(2)!,
    };
    expect(web, isNotEmpty);
    expect(kKindLabels, equals(web));
  });

  test('a video document reads VIDEO, never DOC', () {
    expect(kitKindLabel('video'), 'VIDEO');
    expect(kitKindLabel('social_video'), 'VIDEO');
    expect(kitKindLabel('no_such_type'), 'NOTE',
        reason: 'an unknown type falls through its kind (note), never DOC');
  });
}
