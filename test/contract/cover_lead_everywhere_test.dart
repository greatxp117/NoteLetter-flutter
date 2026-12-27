import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ADR-306 — a source is drawn as its object, never as a plate (web
/// `tests/contract/cover-lead-everywhere.test.js`). Kit §6.4's File badge was
/// a tinted plate whose PDF tint was the accent chip: a red box saying PDF,
/// on thirteen surfaces, while the Library drew the same PDF as a paper band.
///
/// The widget tests prove what a lead draws (`test/kit/cover_lead_test.dart`);
/// this proves WHERE: no file keeps the plate, and every host §33 lists leads
/// with the cover at its own width.
String _read(String path) => File(path).readAsStringSync();

// Spelled in two halves so this file is not a hit for the grep it stands in for.
const _plate =
    'KitFile'
    'Badge';
const _plateSize =
    'KitBadge'
    'Size';

void main() {
  test('no file in lib/ or test/ keeps the plate', () {
    final hits = <String>[];
    for (final dir in ['lib', 'test', 'integration_test']) {
      final root = Directory(dir);
      if (!root.existsSync()) continue;
      for (final f in root.listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart')) continue;
        final src = f.readAsStringSync();
        if (src.contains(_plate) || src.contains(_plateSize)) hits.add(f.path);
      }
    }
    expect(hits, isEmpty, reason: 'the plate is retired (component-kit §6.4)');
  });

  // §33's table, host by host: the file, and the width it draws at.
  const hosts = <String, String>{
    // row 30
    'lib/widgets/kit/kit_quick_add.dart': 'row',
    'lib/widgets/file_uploader.dart': 'row',
    'lib/pages/sources/source_sheet.dart': 'row',
    'lib/widgets/kit/kit_ask_answer.dart': 'row',
    'lib/pages/study/program_editor.dart': 'row',
    'lib/pages/sources/browse_section.dart': 'row',
    'lib/pages/sources/cloud_imports.dart': 'row',
    'lib/pages/sources/import_review_queue.dart': 'row',
    'lib/pages/sources/service_page.dart': 'row',
    // small 22
    'lib/pages/activity_page.dart': 'small',
    'lib/pages/search/cohesive_column.dart': 'small',
    'lib/pages/letters/scripture_day_page.dart': 'small',
  };

  for (final e in hosts.entries) {
    test('${e.key} leads with the Cover lead at ${e.value}', () {
      final src = _read(e.key);
      expect(src, contains('KitCoverLead('));
      if (e.value == 'row') {
        // `row` by name is only a card holding the lead's column.
        expect(
          RegExp(r'KitCoverLeadSize\.(?!row\.width\b)').hasMatch(src),
          isFalse,
          reason: 'a row host draws the default, 30',
        );
      } else {
        expect(src, contains('KitCoverLeadSize.${e.value}'));
      }
    });
  }

  test("the map: the identity 30, lists and the hover card 22, a relation's "
      'pill 16', () {
    final src = _read('lib/widgets/kit/kit_relationship_map.dart');
    expect(src, contains('KitCoverLead('));
    expect(
      'KitCoverLeadSize.row'.allMatches(src),
      hasLength(1),
      reason: 'the inspector identity',
    );
    expect(
      'KitCoverLeadSize.line'.allMatches(src),
      hasLength(1),
      reason: 'only the relation chip — a pill — is 16 (ADR-306 §2)',
    );
    expect(
      src,
      contains('this.size = KitCoverLeadSize.small'),
      reason: 'every other volume mark — a list, the hover card — is 22',
    );
  });

  test("Quick Add's rows draw what they will become", () {
    final src = _read('lib/widgets/quick_add.dart');
    expect(
      src,
      contains('uploadSourceType('),
      reason: 'a file by its MIME and then its extension',
    );
    expect(
      src,
      contains('pendingCoverType('),
      reason: "a link its detected type, a playlist YouTube's screen",
    );
    expect(src, contains("'image_set'"), reason: 'a set as its prints');
    expect(src, contains("'plain'"), reason: 'a note as a notebook');
    expect(
      src,
      isNot(contains("mime.contains('pdf')")),
      reason: "the plate's PDF-or-NOTE guess",
    );
  });

  test('the home-shelf lookup is provided once, at the root', () {
    expect(_read('lib/app.dart'), contains('HomeShelfScope('));
  });
}
