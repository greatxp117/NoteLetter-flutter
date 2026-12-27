import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/shared/passage_figure.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../contract/home_harness.dart' show loadHomeFonts;

/// Kit §42's shelf card (F-266; Xavier 2026-12-25: *"Tapping on the whole card
/// should open the shelf, and it doesn't need the description. Also, number of
/// words is more helpful than number of passages"*), and §30.1's line, whose
/// title is never cut to make room for its meta.

Tag _tag(String id, String title, {String? parent}) => Tag.fromJson(id, {
      'user_id': 'u1',
      'title': title,
      'color': 'brick-500',
      'description': 'A sentence about $title',
      if (parent != null) 'parent_tag_id': parent,
    });

Document _doc(String id, List<String> tags,
        {int? words = 1240, int? passages = 5, int views = 1}) =>
    Document(
      id: id,
      userId: 'u1',
      title: 'Volume $id',
      type: 'instagram',
      status: DocumentStatus.complete,
      createdAt: DateTime(2026, 12, 1).millisecondsSinceEpoch,
      chunkCount: passages,
      wordCount: words,
      viewCount: views,
      tagIds: tags,
    );

final _tags = [
  _tag('hob', 'Hobbies & Recreation'),
  _tag('knit', 'Knitting', parent: 'hob'),
  _tag('empty', 'Gardening'),
];

Future<List<String>> _pump(WidgetTester tester, List<Document> docs,
    {double width = 390}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final opened = <String>[];
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: KitShelfCovers(
          nodes: kitShelfModel(_tags, docs).roots,
          letterOn: false,
          actions: KitShelfActions(
            onOpenShelf: (n) => opened.add(n.id),
            onAsk: (_) => opened.add('ask'),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
  return opened;
}

Finder _card(String id) => find.byKey(ValueKey('cvs-$id'));
Finder _in(String id, Finder f) => find.descendant(of: _card(id), matching: f);

void main() {
  setUpAll(loadHomeFonts);

  testWidgets('the whole card opens the shelf: its title, a cover, the words '
      'under it, the bare card and its corners', (tester) async {
    final opened = await _pump(tester, [_doc('a', ['hob'])]);
    final box = tester.getRect(_card('hob'));
    final spots = {
      'the title': tester.getCenter(find.text('Hobbies & Recreation')),
      'a cover': tester.getCenter(_in('hob', find.byType(KitCoverObject))),
      'its words': tester.getCenter(_in('hob', find.text('1,240 words'))),
      'the bare card': Offset(box.right - 40, box.center.dy + 30),
      'the top corner': box.topLeft + const Offset(6, 6),
      'the foot': box.bottomRight - const Offset(6, 6),
    };
    for (final s in spots.entries) {
      opened.clear();
      await tester.tapAt(s.value);
      await tester.pump(const Duration(milliseconds: 400));
      expect(opened, ['hob'], reason: '${s.key} opens the shelf, once');
    }
  });

  testWidgets('a card holds its three newest covers, side by side to its '
      'edge, on a phone and on a computer', (tester) async {
    final docs = [for (var i = 0; i < 5; i++) _doc('d$i', ['hob'])];
    for (final width in [390.0, 1180.0]) {
      await _pump(tester, docs, width: width);
      final covers = _in('hob', find.byType(KitCoverObject));
      expect(covers, findsNWidgets(3), reason: '$width');
      final card = tester.getRect(_card('hob'));
      // Its padding and its 1px border.
      expect(tester.getRect(covers.first).left, closeTo(card.left + 17, 0.5));
      expect(tester.getRect(covers.last).right, closeTo(card.right - 17, 0.5));
    }
  });

  testWidgets('a sub-shelf\'s label opens the sub-shelf, and only it',
      (tester) async {
    final opened = await _pump(tester, [_doc('a', ['hob']), _doc('k', ['knit'])]);
    await tester.tap(_in('hob', find.byType(KitShelfTag)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(opened, ['knit']);
  });

  testWidgets('no description, no links, and words where passages were',
      (tester) async {
    await _pump(tester, [
      _doc('a', ['hob'], views: 0),
      _doc('b', ['hob'], words: 60),
    ]);
    expect(find.text('2 volumes · 1,300 words · 1 unread'), findsOneWidget);
    expect(find.textContaining('A sentence about'), findsNothing);
    expect(find.text('Open shelf →'), findsNothing);
    expect(find.text('Ask this shelf'), findsNothing,
        reason: 'it is the shelf page\'s own action');
    expect(find.textContaining('passage'), findsNothing);
    expect(_in('empty', find.text('Nothing on this shelf yet.')),
        findsOneWidget);
    expect(_in('empty', find.text('0 volumes')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ADR-109: a count never taken draws no figure, a measured 0 does',
      (tester) async {
    expect(wordsLabel(null), isNull);
    expect(wordsLabel(0), '0 words');
    expect(wordsLabel(1), '1 word');
    expect(wordsLabel(61240), '61,240 words');
    await _pump(tester, [_doc('a', ['hob'], words: null, passages: null)]);
    expect(find.text('1 volume'), findsOneWidget,
        reason: 'nobody counted this shelf, so it says no words');

    await _pump(tester, [
      _doc('a', ['hob'], words: null, passages: null),
      _doc('b', ['hob'], words: 0, passages: 0),
    ]);
    expect(find.text('2 volumes · 0 words'), findsOneWidget);
  });

  testWidgets('nothing under the covers and nothing over them: no board, no '
      'passage figure, on the card or in the wall', (tester) async {
    final docs = [_doc('a', ['hob'], passages: 1233), _doc('b', ['hob'])];
    await _pump(tester, docs);
    final cover = tester.getRect(find.byType(KitCover).first);
    final words = tester.getRect(find.text('1,240 words').first);
    expect(words.top - cover.bottom, 10, reason: 'its words, right under it');
    expect(find.textContaining('¶', findRichText: true), findsNothing);
    expect(KitCoverObject.wordsOf(docs.first), 'Volume a');
    // A line as wide as the covers' row, which the board was.
    final bars = find
        .descendant(of: _card('hob'), matching: find.byType(Container))
        .evaluate()
        .map((e) => e.size!)
        .where((z) => z.height <= 6 && z.width > cover.width * 2);
    expect(bars, isEmpty);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: KitLibWall(
              items: docs, homeOf: kitShelfModel(_tags, docs).homeOf),
        ),
      ),
    ));
    expect(find.byType(KitCoverItem), findsNWidgets(2));
    expect(find.textContaining('¶', findRichText: true), findsNothing);
    expect(tester.getRect(find.byType(KitCover).first).top,
        tester.getRect(find.byType(KitCoverItem).first).top,
        reason: 'no room kept over a cover for a tab');
  });

  testWidgets('a screen reader hears one button for the card, then its '
      'sub-shelves', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, [_doc('a', ['hob']), _doc('k', ['knit'])]);
    for (final label in [
      'Hobbies & Recreation, 2 volumes · 2,480 words',
      'Knitting, 1 volume',
    ]) {
      final data = tester.getSemantics(find.bySemanticsLabel(label))
          .getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue, reason: label);
      expect(data.hasAction(SemanticsAction.tap), isTrue, reason: label);
    }
    handle.dispose();
  });

  testWidgets('a labelled part of the kit can be pressed by what reads it: the '
      'label hides the detector, so the part carries the tap', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    Future<SemanticsNode> at(VoidCallback? onTap) async {
      await tester.pumpWidget(MaterialApp(
        home: KitDTap(
            label: 'Fold', onTap: onTap, builder: (_, _, _) => const Text('x')),
      ));
      return tester.getSemantics(find.bySemanticsLabel('Fold'));
    }

    final node = await at(() => taps++);
    node.owner!.performAction(node.id, SemanticsAction.tap);
    expect(taps, 1);
    expect((await at(null)).getSemanticsData().hasAction(SemanticsAction.tap),
        isFalse, reason: 'a held part offers nothing');
    handle.dispose();
  });

  testWidgets('a shelf\'s own page names only a sub-shelf under a cover',
      (tester) async {
    final docs = [_doc('a', ['hob']), _doc('k', ['knit'])];
    Future<void> wall(String? on) => tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: KitLibWall(
                  items: docs, homeOf: kitShelfModel(_tags, docs).homeOf, on: on),
            ),
          ),
        ));
    await wall('hob');
    expect(find.text('Hobbies & Recreation'), findsNothing);
    expect(find.text('Knitting'), findsOneWidget);
    await wall(null);
    expect(find.text('Hobbies & Recreation'), findsOneWidget);
  });

  testWidgets('six figures of words keep one line on a phone', (tester) async {
    await _pump(tester, [
      for (var i = 0; i < 78; i++) _doc('d$i', ['hob'], words: 2999, views: 0),
    ]);
    final meta = find.text('78 volumes · 233,922 words · 78 unread');
    expect(meta, findsOneWidget);
    expect(tester.getSize(meta).height, lessThan(20));
  });

  testWidgets('the bar\'s line: the title takes the room it needs, its meta '
      'what is left', (tester) async {
    Future<(double, bool)> at(double width, String title) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: KitLibPeek(
                  icon: Icons.add, title: title, meta: 'Recent', count: '4'),
            ),
          ),
        ),
      ));
      return (
        tester.getSize(find.text(title)).width,
        find.text('Recent').evaluate().isNotEmpty,
      );
    }

    final (natural, _) = await at(800, 'Hobbies & Recreation');
    // The two halves gave the title 116 here, of the 171 it needs.
    expect(await at(280, 'Hobbies & Recreation'), (natural, true));
    expect(await at(212, 'Hobbies & Recreation'), (natural, false),
        reason: 'no room for the meta: it goes, the name stays');
    await at(150, 'Hobbies & Recreation');
    expect(tester.takeException(), isNull);
  });
}
