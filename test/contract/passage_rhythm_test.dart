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
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/serif_role.dart';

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

  // An author's own headings, read off `app-source.css`. The package's h1 is
  // twice the text around it, and its margins are in ems.
  testWidgets('a passage\'s headings are web\'s sizes, weight and margins',
      (tester) async {
    final css = File('../NoteLetter-web/src/styles/app-source.css')
        .readAsStringSync()
        .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '');
    double size(String tag) => double.parse(
        RegExp('\\.ms-body $tag \\{ font-size: (\\d+)px; \\}')
            .firstMatch(css)!
            .group(1)!);
    final shared = RegExp(r'\.ms-body h1, [^{]*\.ms-body h4 \{([^}]*)\}')
        .firstMatch(css)!
        .group(1)!;
    final margin = RegExp(r'margin: (\d+)px 0 (\d+)px')
        .firstMatch(shared)!
        .groups([1, 2]).map((m) => double.parse(m!)).toList();
    final role = webRole(
        RegExp(r'font-weight: ([^;]+);').firstMatch(shared)!.group(1)!);

    await tester.binding.setSurfaceSize(const Size(402, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ManuscriptPanel(
              docId: 'doc-1',
              doc: Document.fromJson('doc-1', {
                'user_id': 'u1',
                'title': 'Headings',
                'type': 'article',
                'status': 'complete',
              }),
              chunks: [
                _chunk('c0', 0, '<p>The drop cap opens this one.</p>'),
                _chunk(
                    'c1',
                    1,
                    '<h1>One</h1><p>Under one.</p><h2>Two</h2>'
                        '<h3>Three</h3><h4>Four</h4><p>Under <b>four</b>.</p>'),
                _chunk('c2', 2, '<p>Over five.</p><h2>Five</h2>'),
                _chunk('c3', 3, '<h2>Six</h2>'),
              ],
              onSaved: () async {},
              onChunksRead: (_) {},
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(seconds: 1));
      RenderParagraph para(String text) => tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .firstWhere((p) => p.text.toPlainText().trim() == text);
      Rect box(String text) =>
          para(text).localToGlobal(Offset.zero) & para(text).size;
      TextStyle drawn(String text) {
        TextStyle? found;
        void walk(InlineSpan span, TextStyle inherited) {
          final style = inherited.merge(span.style);
          if (span is TextSpan) {
            if (span.text?.trim() == text) found = style;
            for (final c in span.children ?? const <InlineSpan>[]) {
              walk(c, style);
            }
          }
        }

        for (final p in tester
            .renderObjectList<RenderParagraph>(find.byType(RichText))) {
          walk(p.text, const TextStyle());
        }
        return found!;
      }

      final t = theme.brightness == Brightness.dark ? Tokens.dark : Tokens.light;
      for (final (tag, text) in const [
        ('h1', 'One'),
        ('h2', 'Two'),
        ('h3', 'Three'),
        ('h4', 'Four'),
      ]) {
        final s = drawn(text);
        expect(s.fontSize, size(tag), reason: tag);
        expect(s.fontWeight, role.weight(t), reason: tag);
        expect(s.letterSpacing, closeTo(role.track! * size(tag), 1e-6),
            reason: tag);
        expect(box(text).height, moreOrLessEquals(size(tag) * 1.25, epsilon: 1),
            reason: tag);
      }
      expect(box('Under one.').top - box('One').bottom,
          moreOrLessEquals(margin[1], epsilon: 1));
      expect(box('Two').top - box('Under one.').bottom,
          moreOrLessEquals(margin[0], epsilon: 1),
          reason: 'the larger of the paragraph\'s 14 and the heading\'s 22');
      // The passage opens on its heading: no margin above it, as at the head
      // of a passage that opens on a paragraph.
      final caption = tester.getRect(find.descendant(
          of: find.byKey(const ValueKey('ms-readmark-c0')),
          matching: find.text('Mark as read')));
      expect(box('One').top - caption.bottom, moreOrLessEquals(10, epsilon: 2));
      expect(box('Five').top - box('Over five.').bottom,
          moreOrLessEquals(margin[0], epsilon: 1),
          reason: 'a passage that closes on a heading keeps the space over it');
      double foot(String id, String last) =>
          tester
              .getRect(find.descendant(
                  of: find.byKey(ValueKey('ms-readmark-$id')),
                  matching: find.text('Mark as read')))
              .top -
          box(last).bottom;
      expect(foot('c2', 'Five'), moreOrLessEquals(foot('c3', 'Six'), epsilon: 1),
          reason: 'its last block has no margin under it, alone or not');
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });

  // Two margins that meet are one, the larger (css): the foot of the passage
  // before keeps 4 under it, and the drop cap's paragraph 14.
  testWidgets('a passage opens as far under the one before as web\'s',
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
              'title': 'Edges',
              'type': 'article',
              'status': 'complete',
            }),
            chunks: [
              _chunk('c0', 0, '<p>The drop cap opens this one.</p><h2>Next</h2>'),
              _chunk('c1', 1, '<h4>Four</h4><p>Under four.</p>'),
              _chunk('c2', 2, '<pre>one = 1</pre><p>Under code.</p>'),
              _chunk('c3', 3, '<ul><li>An item</li><li>The last</li></ul>'),
              _chunk('c4', 4, '<p>One line.</p>'),
              _chunk('c5', 5, '<p>The end.</p>'),
            ],
            onSaved: () async {},
            onChunksRead: (_) {},
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    Rect box(String text) {
      final p = tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .firstWhere((p) => p.text.toPlainText().trim() == text);
      return p.localToGlobal(Offset.zero) & p.size;
    }

    Rect caption(String id) => tester.getRect(find.descendant(
        of: find.byKey(ValueKey('ms-readmark-$id')),
        matching: find.text('Mark as read')));
    // The caption's own 6, then the larger of the foot's 4 and the block's.
    expect(box('Four').top - caption('c0').bottom,
        moreOrLessEquals(6 + 22, epsilon: 2),
        reason: 'an h4 keeps its 22, and the foot\'s 4 is in it');
    // 1 of edge and 12 of padding stand over the code.
    expect(box('one = 1').top - caption('c1').bottom,
        moreOrLessEquals(6 + 6 + 13, epsilon: 2),
        reason: 'a block of code keeps 6');
    double foot(String id, String last) =>
        caption(id).top - box(last).bottom;
    expect(foot('c3', 'The last'),
        moreOrLessEquals(foot('c4', 'One line.'), epsilon: 1),
        reason: 'the last item of a list has no margin under it');
    // `.ms-chunk:last-child .ms-readfoot` stands 8 under its words, not 6.
    expect(foot('c5', 'The end.') - foot('c4', 'One line.'),
        moreOrLessEquals(2, epsilon: .5));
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
