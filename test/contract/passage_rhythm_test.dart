/// **The Manuscript's rhythm** (F-224; `screens/reader.md` §Reading state,
/// web `.ms-body`, `.ms-readfoot`). Measured, against web's own CSS:
///
/// - a line is `--ms-size × --ms-leading` (19 × 1.68 = 31.9) — flutter_html
///   stores `LineHeight.number/.em/.rem/.percent` as n × 1.2, so the body
///   drew 38.3 and every passage ran a fifth looser than web's;
/// - paragraphs are 14 apart (`.ms-body p { margin: 0 0 14px }`), not
///   flutter_html's default `1em 0`;
/// - the foot's caption sits 12 under the passage's last line (its 14, the
///   foot's −8 borrowed, the control's 6) and the next passage starts 10
///   under the caption (6 + 4), so the foot costs one caption line.
///
/// Before F-224 those two measured 26.5 and 29.2 — a seam a paragraph wide
/// on both sides of every foot, in every reader frame since the foot shipped.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_app/models/chunk.dart';
import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/pages/reader/manuscript_panel.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoReads extends FirestoreService {
  _NoReads() : super.stub();
  @override
  Future<List<String>> logChunksRead(String documentId, List<String> ids) =>
      Completer<List<String>>().future;
}

Chunk _chunk(String id, int index, String html) => Chunk.fromJson({
      'chunk_id': id,
      'document_id': 'doc-1',
      'chunk_index': index,
      'text': html.replaceAll(RegExp('<[^>]+>'), ' ').trim(),
      'html': html,
    });

void main() {
  setUp(() {
    FirestoreService.instance = _NoReads();
    ManuscriptPanel.debugPauseDwell = true;
  });
  tearDown(() {
    FirestoreService.resetInstance();
    ManuscriptPanel.debugPauseDwell = false;
  });

  testWidgets('lines, paragraphs and the foot measure as web\'s',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(402, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ManuscriptPanel(
            docId: 'doc-1',
            doc: Document.fromJson('doc-1', {
              'user_id': 'u1',
              'title': 'Three passages',
              'type': 'article',
              'status': 'complete',
            }),
            chunks: [
              _chunk('c0', 0, '<p>The drop cap opens this one.</p>'),
              _chunk('c1', 1,
                  '<p>A first paragraph of the middle passage.</p>'
                      '<p>A second paragraph, long enough to wrap onto a '
                      'second line at a phone\'s width.</p>'),
              _chunk('c2', 2, '<p>The last passage.</p>'),
            ],
            onSaved: () async {},
            onChunksRead: (_) {},
          ),
        ),
      ),
    ));
    await tester.pump();

    RenderParagraph para(String startsWith) => tester
        .renderObjectList<RenderParagraph>(find.byType(RichText))
        .firstWhere((p) => p.text.toPlainText().startsWith(startsWith));
    Rect box(RenderParagraph p) => p.localToGlobal(Offset.zero) & p.size;
    Rect caption(String id) => tester.getRect(find.descendant(
        of: find.byKey(ValueKey('ms-readmark-$id')),
        matching: find.text('Mark as read')));

    final first = para('A first paragraph');
    final second = para('A second paragraph');
    expect(first.getFullHeightForCaret(const TextPosition(offset: 0)),
        moreOrLessEquals(19 * 1.68, epsilon: 0.5),
        reason: '--ms-size × --ms-leading, not × 1.2 again');
    expect(box(second).top - box(first).bottom, moreOrLessEquals(14, epsilon: 1),
        reason: '.ms-body p { margin: 0 0 14px }');

    // c1's foot: under its last line, over c2's first.
    final next = para('The last passage');
    expect(caption('c1').top - box(second).bottom,
        moreOrLessEquals(12, epsilon: 2.5),
        reason: 'the foot borrows 8 of the last paragraph\'s 14');
    expect(box(next).top - caption('c1').bottom,
        moreOrLessEquals(10, epsilon: 2),
        reason: 'the control\'s 6 under it and the foot\'s 4');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });

  test('no line height through flutter_html\'s × 1.2 factories', () {
    // `LineHeight.number(1.68)` is 2.016 — the factories multiply; the plain
    // constructor `LineHeight(n)` is the number written.
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final code = lines[i].split('//').first;
        if (RegExp(r'LineHeight\.(number|em|rem|percent)\(').hasMatch(code)) {
          hits.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(hits, isEmpty,
        reason: 'flutter_html stores these as n × 1.2: use LineHeight(n)');
  });
}
