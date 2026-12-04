import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A field that means to be bare is bare in every state.
///
/// `border: InputBorder.none` reads as "no border", but the app theme sets
/// `enabledBorder` and `focusedBorder` (and `filled`), and an
/// [InputDecoration] takes each one the field leaves null from the theme. So
/// the field still drew the theme's outlined, filled pill — a second field
/// inside the sign-in sheet's own frame, with its own focus ring, and an
/// outlined box around a passage the reader edits in place (web: a bare
/// `<input>` and `contentEditable`). It was seen first on an Android emulator
/// (F-123's proof, 2026-12-03); no frame had ever opened either state.
///
/// Each `InputDecoration(...)` is read as a balanced block, never a window of
/// lines (memory: window-instead-of-a-block): a block that says
/// `border: InputBorder.none` must also clear `enabledBorder` and
/// `focusedBorder`.
void main() {
  test('every InputDecoration that says border: none clears the theme borders',
      () {
    final offenders = <String>[];
    var bare = 0;
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final block in _decorations(src)) {
        if (!block.text.contains('border: InputBorder.none')) continue;
        bare++;
        final missing = [
          for (final k in ['enabledBorder:', 'focusedBorder:'])
            if (!block.text.contains(k)) k,
        ];
        if (missing.isNotEmpty) {
          offenders.add('${f.path}:${block.line} lacks ${missing.join(', ')}');
        }
      }
    }
    // A reader that finds nothing proves nothing (memory: a gate that reads
    // nothing) — 13 bare fields existed when this was written.
    expect(bare, greaterThanOrEqualTo(10),
        reason: 'the block reader found only $bare bare fields');
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}

class _Block {
  final int line;
  final String text;
  _Block(this.line, this.text);
}

/// Each `InputDecoration(` … its matching `)`, strings and comments skipped
/// only as far as parentheses inside them go.
Iterable<_Block> _decorations(String src) sync* {
  final open = RegExp(r'InputDecoration\(');
  for (final m in open.allMatches(src)) {
    var depth = 0;
    var i = m.end - 1;
    for (; i < src.length; i++) {
      final c = src[i];
      if (c == '(') depth++;
      if (c == ')') {
        depth--;
        if (depth == 0) break;
      }
    }
    final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
    yield _Block(line, src.substring(m.start, i + 1));
  }
}
