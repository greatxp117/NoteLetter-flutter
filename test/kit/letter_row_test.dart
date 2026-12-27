// letters.md §Composition *Archive*: every letter in the archive is one row
// (web `kit/d/LetterRow.jsx`, `.dp-lrow`), the daily one and the readings one
// alike: its number, its title over what it said, the covers of what it drew
// from, its figures, its day and what became of it. In a column of 700 or less
// the figures go, and the covers stand under the words with the badge at the
// trailing edge.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

Future<void> _loadFonts() async {
  const faces = {
    'Geist': ['Geist-Variable.ttf'],
    'Geist Mono': ['GeistMono-Regular.ttf', 'GeistMono-Medium.ttf'],
    'Source Serif 4': [
      'SourceSerif4-Variable.ttf',
      'SourceSerif4-Italic-Variable.ttf',
    ],
  };
  for (final e in faces.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

const _title = 'Thursday of week 23 in Ordinary Time';
const _refs = 'Col 3:12-17  ·  Ps 150:1-6  ·  Lk 6:27-38';
const _figures = '5 of 23 passages';

Widget _rows({
  int? number,
  List<String> docIds = const ['d1', 'd2', 'd3', 'd4'],
  VoidCallback? onTap,
}) => KitLetterRows(
  rows: [
    KitLetterRow(
      number: number,
      title: _title,
      lede: _refs,
      docIds: docIds,
      figures: _figures,
      date: 'Sep 11',
      badge: 'Delivered',
      settled: true,
      onTap: onTap ?? () {},
    ),
  ],
);

Future<void> _pump(WidgetTester tester, double width, Widget child,
    {ThemeData? theme}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: theme ?? AppTheme.light,
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: child,
      ),
    ),
  ));
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('the title in the serif, what it said in the app\'s own sans, '
      'upright', (tester) async {
    await _pump(tester, 1200, _rows());
    final title = tester.widget<Text>(find.text(_title)).style!;
    expect(title.fontFamily, AppTheme.fontSerif);
    final said = tester.widget<Text>(find.text(_refs)).style!;
    expect(said.fontFamily, AppTheme.fontSans);
    expect(said.fontStyle, isNot(FontStyle.italic));
    expect(said.color, Tokens.of(tester.element(find.text(_refs))).fgLede);
  });

  testWidgets('a number only where the letter has one', (tester) async {
    await _pump(tester, 1200, _rows(number: 3));
    expect(find.text('3'), findsOneWidget);
    await _pump(tester, 1200, _rows());
    expect(find.text('3'), findsNothing);
  });

  testWidgets('wide: the covers of three sources at most, then the figures, '
      'the day and the badge on one line', (tester) async {
    await _pump(tester, 1200, _rows());
    final covers = find.byType(KitSourceCover);
    expect(covers, findsNWidgets(3), reason: 'four sources, three covers');
    final line = [
      find.text(_title),
      covers.first,
      find.text(_figures),
      find.text('Sep 11'),
      find.text('Delivered'),
    ];
    for (var i = 1; i < line.length; i++) {
      expect(tester.getTopLeft(line[i]).dx,
          greaterThan(tester.getTopRight(line[i - 1]).dx));
    }
  });

  testWidgets('a letter with no sources named draws no covers', (tester) async {
    await _pump(tester, 1200, _rows(docIds: const []));
    expect(find.byType(KitSourceCover), findsNothing);
  });

  testWidgets('a phone: no figures; the covers under the words, the badge at '
      'the trailing edge', (tester) async {
    await _pump(tester, 390, _rows(number: 3));
    expect(find.text(_figures), findsNothing);
    final covers = find.byType(KitSourceCover);
    expect(covers, findsNWidgets(3));
    expect(tester.getTopLeft(covers.first).dy,
        greaterThan(tester.getBottomLeft(find.text(_refs)).dy));
    expect(tester.getTopLeft(covers.first).dx,
        tester.getTopLeft(find.text(_title)).dx,
        reason: 'the covers stand on the words\' edge');
    final row = tester.getRect(find.byType(KitLetterRow));
    expect(row.right - tester.getRect(find.byType(KitLetterBadge)).right, 8);
    expect(tester.getCenter(find.text('Sep 11')).dy,
        lessThan(tester.getTopLeft(covers.first).dy));
  });

  testWidgets('a list under a head with no rule opens on the page\'s border, '
      'never full ink', (tester) async {
    await _pump(tester, 390, _rows());
    final t = Tokens.of(tester.element(find.text(_title)));
    final box = tester.widget<Container>(find
        .descendant(
            of: find.byType(KitLetterRows), matching: find.byType(Container))
        .first);
    final top = ((box.decoration! as BoxDecoration).border! as Border).top;
    expect((top.width, top.color), (1.0, t.border));
  });

  testWidgets('an informational row takes no tap', (tester) async {
    await _pump(
      tester,
      390,
      const KitLetterRow(
        number: null,
        title: 'Nothing new',
        date: 'Jul 2',
        badge: 'Nothing new',
        settled: true,
      ),
    );
    expect(tester.widget<KitRowHover>(find.byType(KitRowHover)).onTap, isNull);
  });

  for (final width in [402.0, 320.0]) {
    for (final dark in [false, true]) {
      testWidgets('a readings row lays out whole at $width '
          '(${dark ? 'dark' : 'light'})', (tester) async {
        await _pump(tester, width, _rows(),
            theme: dark ? AppTheme.dark : AppTheme.light);
        expect(tester.takeException(), isNull);
        expect(tester.getTopRight(find.byType(KitLetterBadge)).dx,
            lessThanOrEqualTo(width - 20));
      });
    }
  }
}
