// The Library's own rules in the app's new look: which shelves the row over
// the catalog names, how far a quiet action answers a touch, what a source
// with nothing to open says, the note about an expired sign-in, the mark on a
// passage, and an even setting of words that never breaks one.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/pages/search/result_d.dart';
import 'package:flutter_app/pages/search/score_explainer.dart';
import 'package:flutter_app/pages/sources_page.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

KitShelfNode _shelf(String id, [List<KitShelfNode> kids = const []]) =>
    KitShelfNode(
      id: id,
      title: id,
      color: null,
      depth: 0,
      vols: const [],
      own: const [],
      kids: kids,
      passages: 0,
      unread: 0,
      mode: null,
      description: '',
    );

Future<void> _pump(WidgetTester tester, Widget child, {double width = 390}) =>
    tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: child),
        ),
      ),
    ));

void main() {
  group('the shelves over the catalog', () {
    final model = KitShelfModel(
      roots: [
        _shelf('Recipes', [
          _shelf('Baking', [_shelf('Bread')]),
          _shelf('Soups'),
        ]),
        _shelf('Finance', [_shelf('Taxes')]),
      ],
      unshelved: const [],
      unshelvedNode: null,
      homeOf: const {},
      complete: const [],
      passages: 0,
    );
    List<String> row(String? chosen) =>
        [for (final n in libraryShelfRow(model, chosen)) n.id];

    test('only the top ones while none is chosen', () {
      expect(row(null), ['Recipes', 'Finance']);
    });
    test('the chosen one opens its own, a level at a time', () {
      expect(row('Recipes'), ['Recipes', 'Baking', 'Soups', 'Finance']);
      expect(row('Baking'), ['Recipes', 'Baking', 'Bread', 'Soups', 'Finance']);
      expect(row('Bread'), ['Recipes', 'Baking', 'Bread', 'Soups', 'Finance']);
      expect(row('Taxes'), ['Recipes', 'Finance', 'Taxes']);
    });
  });

  group('a quiet action', () {
    testWidgets('lays out as its own line and answers a touch 12 past it',
        (tester) async {
      var pressed = 0;
      await _pump(
        tester,
        SizedBox(
          height: 200,
          child: Center(
            child: KitLibAct('Retry', strong: true, onTap: () => pressed++),
          ),
        ),
      );
      final box = tester.getRect(find.byType(KitLibAct));
      expect(box.height, 18);
      await tester.tapAt(Offset(box.center.dx, box.top - 10));
      expect(pressed, 1, reason: '10 over the words');
      await tester.tapAt(Offset(box.center.dx, box.bottom + 10));
      expect(pressed, 2, reason: '10 under them');
      await tester.tapAt(Offset(box.center.dx, box.top - 14));
      expect(pressed, 2, reason: '14 over them is somewhere else');
    });

    // Mutant: each action reaching over the one above it — a press on the
    // lower half of *Retry* pressed *Remove*.
    testWidgets('on two lines, each answers for its own words', (tester) async {
      for (final tight in [true, false]) {
        final pressed = <String>[];
        await _pump(
          tester,
          Padding(
            padding: const EdgeInsets.all(40),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 60,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(height: 20),
                  KitLibActs(tight: tight, children: [
                    for (final s in ['Retry', 'Remove'])
                      KitLibAct(s, onTap: () => pressed.add(s)),
                  ]),
                  const SizedBox(height: 20),
                ]),
              ),
            ),
          ),
        );
        Rect box(String s) => tester.getRect(find.widgetWithText(KitLibAct, s));
        expect(box('Remove').top, greaterThan(box('Retry').bottom),
            reason: 'the two stand on two lines');
        Future<List<String>> press(double dy) async {
          pressed.clear();
          await tester.tapAt(Offset(box('Retry').left + 8, dy));
          return [...pressed];
        }

        for (var y = 1.0; y < box('Retry').height; y += 4) {
          expect(await press(box('Retry').top + y), ['Retry'],
              reason: '$y down the first line');
          expect(await press(box('Remove').top + y), ['Remove'],
              reason: '$y down the second');
        }
        expect(await press(box('Retry').top - 10), ['Retry']);
        expect(await press(box('Remove').bottom + 10), ['Remove']);
      }
    });

    testWidgets('a source with nothing to open says so and offers nothing',
        (tester) async {
      await _pump(tester, const KitLibAct.said('No file to view'));
      final words = tester.widget<Text>(find.text('No file to view'));
      expect(words.style?.decoration, isNot(TextDecoration.underline));
      expect(find.byType(GestureDetector), findsNothing);
      expect(
          find.ancestor(
              of: find.text('No file to view'), matching: find.byType(Opacity)),
          findsNothing,
          reason: 'it is not a held control');
    });
  });

  testWidgets('an expired sign-in stands on the soft accent in its own ink, '
      'and Reconnect answers', (tester) async {
    for (final (theme, t) in [
      (AppTheme.light, Tokens.light),
      (AppTheme.dark, Tokens.dark),
    ]) {
      var pressed = 0;
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(t.isDark),
        theme: theme,
        home: Scaffold(
          body: KitReconnect(
            'Google Drive needs you to sign in again.',
            reason: 'The sign-in was withdrawn.',
            onReconnect: () => pressed++,
          ),
        ),
      ));
      final ground = tester
          .widget<Container>(find
              .descendant(
                  of: find.byType(KitReconnect), matching: find.byType(Container))
              .first)
          .decoration as BoxDecoration;
      final here = Tokens.of(tester.element(find.byType(KitReconnect)));
      expect(ground.color, here.accentSoft);
      final words = tester
          .widget<Text>(find.text('Google Drive needs you to sign in again.'));
      expect(words.style?.color, here.accentChipFg);
      expect(words.style?.color, isNot(here.criticalText));
      expect(find.text('The sign-in was withdrawn.'), findsOneWidget);
      await tester.tap(find.text('Reconnect'));
      expect(pressed, 1);
    }
  });

  testWidgets('the mark is a box to a line, clear of the next', (tester) async {
    const mark = Color(0xFF123456);
    await _pump(
      tester,
      const SearchMark(
        color: mark,
        fontSize: 17,
        child: Text('words over enough of the page to take three of its lines',
            style: TextStyle(fontSize: 17, height: 28 / 17)),
      ),
      width: 400,
    );
    final p = tester.renderObject<RenderParagraph>(find.descendant(
        of: find.byType(SearchMark), matching: find.byType(RichText)));
    final lines = (p.size.height / 28).round();
    expect(lines, greaterThan(1));
    var drawn = 0;
    expect(
      find.byType(SearchMark),
      paints
        ..everything((method, args) {
          if (method == #drawRRect &&
              (args[1] as Paint).color.toARGB32() == mark.toARGB32()) {
            drawn++;
            final box = args[0] as RRect;
            expect(box.height, closeTo(24, .01),
                reason: 'a line is 28 tall: 4 stay clear between two boxes');
          }
          return true;
        }),
    );
    expect(drawn, lines);
  });

  testWidgets('an even setting never breaks a word', (tester) async {
    const words = [
      'A Commonplace Encyclopedia',
      'Notes on Photosynthesis and light',
      'Connecting Google Drive',
      'On Counterrevolutionaries',
    ];
    for (final said in words) {
      for (var w = 130.0; w <= 330; w += 20) {
        await _pump(
          tester,
          KitBalance(child: Text(said, style: const TextStyle(fontSize: 10))),
          width: w,
        );
        final p = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.byType(KitBalance), matching: find.byType(RichText)));
        for (final word in RegExp(r'\S+').allMatches(said)) {
          // The test's letters are as wide as they are tall. A word longer than
          // the line is broken by any setting.
          if (word[0]!.length * 10 > w) continue;
          final tops = {
            for (final b in p.getBoxesForSelection(TextSelection(
                baseOffset: word.start, extentOffset: word.end)))
              b.top.round(),
          };
          expect(tops.length, 1, reason: '“${word[0]}” in “$said” at $w');
        }
      }
    }
  });

  testWidgets('a service’s note keeps to 64 characters in a column that '
      'stretches', (tester) async {
    await _pump(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [KitCloudNote('${'0' * 40} ${'0' * 40}')],
        ),
        width: 2000);
    final line = tester.renderObject<RenderParagraph>(find.byType(RichText));
    expect(line.size.width, lessThanOrEqualTo(64 * 14 + 1),
        reason: 'a stretching column hands down a fixed width, and the note '
            'took it');
    expect(line.size.height, closeTo(2 * 14 * 1.45, 1), reason: 'two lines');
  });

  testWidgets('a score takes its own room and no more, so it stands on its '
      'column’s edge', (tester) async {
    await _pump(
        tester,
        const Align(
          alignment: Alignment.centerRight,
          child: SearchScoreAnchor(
            score: 0.81,
            cosine: 0.6,
            sourcePriority: 0.5,
            child: Text('0.81'),
          ),
        ));
    expect(tester.getTopRight(find.text('0.81')).dx, 390,
        reason: 'the focus ring kept 5 beside it at all times');
    expect(tester.getSize(find.byType(KitAnchoredPopover)),
        tester.getSize(find.text('0.81')));
  });

  testWidgets('a passage’s action stands on a line of 24', (tester) async {
    await _pump(
        tester,
        Align(
            alignment: Alignment.topLeft,
            child: KitPassageAction.openSource(onTap: () {})));
    expect(tester.getSize(find.byType(KitPassageAction)).height, 24);
  });

  testWidgets('a fact stands beside its term, or under it once it is long: '
      'ending at the line’s end, and never on one stray word', (tester) async {
    await _pump(
        tester,
        const KitFigures(rows: [
          ('Up to', '2 GB'),
          ('Files', 'aaaa, bbbb, cccc, dddd, ee'),
          ('Links', 'one two three'),
        ]),
        width: 240);
    double base(String s) {
      final p = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.text(s, findRichText: true),
          matching: find.byType(RichText),
          matchRoot: true));
      return p.localToGlobal(Offset.zero).dy +
          p.getDryBaseline(p.constraints, TextBaseline.alphabetic)!;
    }

    expect(base('Up to'), closeTo(base('2 GB'), .01));
    expect(tester.getTopRight(find.text('2 GB')).dx, 240);
    // Its own lines: right-aligned, and the last one more than a word.
    final files = tester.renderObject<RenderParagraph>(find.descendant(
        of: find.text('aaaa, bbbb, cccc, dddd, ee', findRichText: true),
        matching: find.byType(RichText),
        matchRoot: true));
    final at = files.localToGlobal(Offset.zero).dx;
    // Each line's words, without the space it breaks at.
    final ends = <int, double>{};
    final starts = <int, double>{};
    for (final w in RegExp(r'\S+').allMatches('aaaa, bbbb, cccc, dddd, ee')) {
      for (final b in files.getBoxesForSelection(
          TextSelection(baseOffset: w.start, extentOffset: w.end))) {
        final line = b.top.round();
        ends[line] = b.right + at;
        starts.putIfAbsent(line, () => b.left + at);
      }
    }
    expect(ends.length, 2);
    for (final end in ends.values) {
      expect(end, closeTo(240, .01));
    }
    expect(ends.values.last - starts.values.last, greaterThan(3 * 15.5));
    expect(
        tester.getTopLeft(find.text('aaaa, bbbb, cccc, dddd, ee')).dy -
            tester.getBottomLeft(find.text('Files')).dy,
        closeTo(4, .01));
    // One line of its own starts under the term.
    expect(tester.getTopLeft(find.text('one two three')).dx, 0);
  });

  testWidgets('a switch on a short line gives up the room at its options’ '
      'sides before any of its words', (tester) async {
    Widget breadth() => Align(
          alignment: Alignment.topLeft,
          child: KitSlideSwitch<int>(
            label: 'Breadth',
            value: 1,
            onChanged: (_) {},
            options: const [
              KitSlideOption(0, 'Tighter'),
              KitSlideOption(1, 'Normal'),
              KitSlideOption(2, 'Broader'),
            ],
          ),
        );
    double words(String s) =>
        tester.getSize(find.text(s)).width - s.length * 12.5;
    await _pump(tester, breadth(), width: 390);
    final whole = tester.getSize(find.byType(KitSlideSwitch<int>)).width;
    expect(whole, 250 + 6 * 11 + 2 * 2 + 6);
    await _pump(tester, breadth(), width: 300);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(KitSlideSwitch<int>)).width,
        lessThanOrEqualTo(300));
    for (final s in ['Tighter', 'Normal', 'Broader']) {
      expect(words(s), closeTo(0, .01), reason: s);
    }
    await _pump(tester, breadth(), width: 192);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a glyph keeps its size in a tile that makes its child fill it',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Center(
        child: SizedBox(
          width: 36,
          height: 36,
          child: KitGlyph(Icons.layers_outlined,
              size: 18, color: Color(0xFF000000)),
        ),
      ),
    ));
    final tile = tester.getRect(find.byType(KitGlyph));
    final drawn = tester.getRect(find.descendant(
        of: find.byType(KitGlyph), matching: find.byType(CustomPaint)));
    expect(tile.size, const Size(36, 36));
    expect(drawn.size, const Size(18, 18));
    expect(drawn.center, tile.center);
  });
}
