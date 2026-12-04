/// A shared slide is where the document OPENS (4.58.0, ADR-095; F-209) — and
/// it is still where the reader is once the page above it has finished laying
/// out. The landing runs once, on the first frame that has the passage; on a
/// device the sections over the manuscript and the passages before it kept
/// growing after it, so a cold open of the seed's carousel scrolled 1679 px
/// and left the marked slide 340 px below a phone's screen. Web never drifts
/// because the browser's scroll anchoring holds the element; this client
/// holds the landing itself (`ManuscriptPanel._holdAnchor`) until the reader
/// moves the page, or for 3 s.
library;

import 'package:flutter/material.dart';
import 'package:flutter_app/models/chunk.dart';
import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/pages/reader/manuscript_panel.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:visibility_detector/visibility_detector.dart';

String _long(String w) => List.filled(60, w).join(' ');

Chunk _chunk(String id, int index, String html) => Chunk.fromJson({
      'chunk_id': id,
      'document_id': 'doc-1',
      'chunk_index': index,
      'text': html.replaceAll(RegExp(r'<[^>]+>'), ''),
      'html': html,
      'view_count': 1,
    });

/// The page: [above] stands for whatever lays out over the manuscript after
/// the landing (a section that arrives late, a slide that sizes itself).
class _Page extends StatefulWidget {
  const _Page({super.key});
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  double above = 100;
  final scroll = ScrollController();

  void grow(double by) => setState(() => above += by);

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        controller: scroll,
        child: Column(children: [
          SizedBox(height: above),
          ManuscriptPanel(
            docId: 'doc-1',
            doc: Document.fromJson('doc-1', {
              'user_id': 'u1',
              'title': 'A carousel',
              'type': 'article',
              'status': 'complete',
            }),
            chunks: [
              _chunk('c0', 0, '<p>${_long('first')}</p>'),
              _chunk('c1', 1, '<p>${_long('second')}</p>'),
              _chunk('c2', 2, '<figure data-shared=""><p>The slide.</p></figure>'
                  '<p>${_long('third')}</p>'),
              _chunk('c3', 3, '<p>${_long('fourth')}</p>'),
            ],
            onSaved: () async {},
          ),
        ]),
      );
}

void main() {
  setUp(() {
    FirestoreService.instance = _Quiet();
    ManuscriptPanel.debugPauseDwell = true;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
  });
  tearDown(() {
    FirestoreService.resetInstance();
    ManuscriptPanel.debugPauseDwell = false;
    VisibilityDetectorController.instance.updateInterval =
        const Duration(milliseconds: 500);
  });

  final page = GlobalKey<_PageState>();
  final shared = find.byKey(const Key('dwell-c2'));

  Future<double> land(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: _Page(key: page)),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(page.currentState!.scroll.offset, greaterThan(0),
        reason: 'the shared slide did not land');
    // Its TOP at 8% of the scroller, however tall the passage is.
    final top = tester.getTopLeft(shared).dy;
    expect(top, closeTo(64, 1), reason: 'the passage\'s top is not 8% down');
    return top;
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('the page above grows after the landing: the slide stays where '
      'it landed', (tester) async {
    final landed = await land(tester);
    page.currentState!.grow(900);
    await tester.pump();
    expect(tester.getTopLeft(shared).dy, greaterThan(landed + 800),
        reason: 'the growth moved the slide down (the frame before the hold)');
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getTopLeft(shared).dy, closeTo(landed, 1),
        reason: 'the landing was not held');
    page.currentState!.grow(300);
    // The test clock fires a timer BEFORE the frame lays the growth out (a
    // device lays out first): one frame, then a tick.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getTopLeft(shared).dy, closeTo(landed, 1));
    await unmount(tester);
  });

  testWidgets('the reader moves the page: the hold lets go', (tester) async {
    final landed = await land(tester);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -120));
    await tester.pump(const Duration(milliseconds: 150));
    final moved = tester.getTopLeft(shared).dy;
    expect(moved, lessThan(landed - 60));
    page.currentState!.grow(500);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getTopLeft(shared).dy, closeTo(moved + 500, 1),
        reason: 'the hold pulled a page the reader had moved');
    await unmount(tester);
  });

  testWidgets('the hold ends: growth after 3 s is the page\'s own',
      (tester) async {
    final landed = await land(tester);
    await tester.pump(const Duration(seconds: 4));
    page.currentState!.grow(500);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getTopLeft(shared).dy, closeTo(landed + 500, 1));
    await unmount(tester);
  });
}

class _Quiet extends FirestoreService {
  _Quiet() : super.stub();
  @override
  Future<List<String>> logChunksRead(String documentId, List<String> chunkIds) async =>
      chunkIds;
}
