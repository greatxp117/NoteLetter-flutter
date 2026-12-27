// The part of the app a page belongs to (component-kit §1.6, ADR-319): the same
// addresses, the same six, as web. A page this gets wrong is drawn in another
// part's color, or in plain ink, and nothing else says so.
import 'dart:io';

import 'package:flutter_app/shared/part.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Web's own table, by address: `tests/contract/parts.test.js`.
  final web = File('../NoteLetter-web/tests/contract/parts.test.js')
      .readAsStringSync();

  test('every address is of the part web says it is', () {
    final rows = [
      for (final m in RegExp(r"\['(/[^']*)', '([a-z]+)'\]").allMatches(web))
        (m[1]!, m[2]!),
    ];
    expect(rows.length, greaterThan(14), reason: 'web\'s table was read');
    expect({for (final r in rows) r.$2}, {for (final p in AppPart.values) p.name});
    for (final (path, part) in rows) {
      expect(partOfPath(path)?.name, part, reason: path);
    }
    // The share sheet adds a source, as `/sources/add` does.
    expect(partOfPath('/share'), partOfPath('/sources/add'));
  });

  test('a page about the app is of no part', () {
    final list = RegExp(r"it\.each\(\[((?:'/[^']*',?\s*)+)\]\)\(").firstMatch(web);
    final paths = [
      for (final m in RegExp(r"'([^']*)'").allMatches(list![1]!)) m[1]!,
    ];
    expect(paths, contains('/settings'));
    for (final path in paths) {
      expect(partOfPath(path), isNull, reason: path);
    }
    // The app's own: its settings are pages.
    for (final path in ['/settings/appearance', '/settings/account', '/branding']) {
      expect(partOfPath(path), isNull, reason: path);
    }
  });
}
