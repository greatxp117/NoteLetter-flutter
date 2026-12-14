// screens/library.md §Splitting a shelf from a stored proposal (4.102.0,
// ADR-136), mirroring web's SplitReview: the apply names each kept part by its
// index with the reader's title — never document ids; what left the shelf
// meanwhile is said before Done; a 409 STALE is drawn in the sheet.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/pages/tags/split_shelf_sheet.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

const _proposal = {
  'tagId': 't1',
  'title': 'Politics',
  'documentCount': 9,
  'rationale': 'Two subjects.',
  'unassignedDocumentIds': ['d9'],
  'parts': [
    {'title': 'US politics', 'description': 'Elections.', 'color': 'sage-500', 'documentIds': ['d1', 'd2']},
    {'title': 'Geopolitics', 'description': 'States.', 'color': 'plum-500', 'documentIds': ['d3']},
    {'title': 'Media', 'description': '', 'color': null, 'documentIds': ['d4']},
  ],
};

Future<List<List<Map<String, dynamic>>>> _mount(WidgetTester tester,
    Future<Map<String, dynamic>> Function(List<Map<String, dynamic>>) answer) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final sent = <List<Map<String, dynamic>>>[];
  // Over a home, as the app opens it: the sheet pops its own route when it is
  // done, and a navigator's only route is not one it may pop.
  final nav = GlobalKey<NavigatorState>();
  await tester.pumpWidget(MaterialApp(
    navigatorKey: nav,
    theme: AppTheme.light,
    home: const SizedBox(),
  ));
  unawaited(nav.currentState!.push(MaterialPageRoute<void>(
    builder: (_) => Scaffold(
      body: SplitShelfSheet(
        title: 'Politics',
        proposal: _proposal,
        apply: (parts) {
          sent.add(parts);
          return answer(parts);
        },
      ),
    ),
  )));
  await tester.pumpAndSettle();
  return sent;
}

void main() {
  testWidgets('the kept parts go by index and title — never document ids',
      (tester) async {
    final sent = await _mount(tester, (_) async => {'created': ['a', 'b'], 'skipped': {'moved_away': []}});
    await tester.tap(find.text('Skip').last); // skip Media
    await tester.pump();
    await tester.tap(find.text('Create 2 shelves'));
    await tester.pumpAndSettle();
    expect(sent, [
      [
        {'index': 0, 'title': 'US politics', 'description': 'Elections.'},
        {'index': 1, 'title': 'Geopolitics', 'description': 'States.'},
      ]
    ]);
  });

  testWidgets('sources that left the shelf meanwhile are said before Done',
      (tester) async {
    await _mount(tester, (_) async => {
          'created': ['a', 'b', 'c'],
          'skipped': {'moved_away': ['d3']},
        });
    await tester.tap(find.text('Create 3 shelves'));
    await tester.pumpAndSettle();
    // Web's words: the shelf in the lede's italic, not in quotes.
    expect(
        find.textContaining('Created 3 shelves. 1 source had left Politics '
            'since this was suggested and was not moved.'),
        findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
  });

  // Xavier 2026-12-14, found by the new `review-split` frame: the stored
  // split drew a bare bottom sheet in pre-D words whose ground was read once
  // at open. It is web's SplitReview in a §15 sheet now: the lede, the
  // rationale, each part's label with its count and Skip, the sentence of
  // what moves and stays, Create / Not now.
  testWidgets('it reads as web’s SplitReview', (tester) async {
    await _mount(tester, (_) async => {});
    expect(find.text('Politics could become 3 shelves.'), findsOneWidget);
    expect(find.text('Two subjects.'), findsOneWidget);
    expect(find.text('2 volumes'), findsOneWidget);
    expect(find.text('1 volume'), findsNWidgets(2));
    expect(find.text('Skip'), findsNWidgets(3));
    expect(
        find.text('4 of 9 volumes move; 5 stay on “Politics”, which is kept '
            'either way — you can delete it separately afterwards. The 4 '
            'oldest volumes weren’t considered and stay where they are.'),
        findsOneWidget);
    expect(find.text('Create 3 shelves'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
    for (final gone in ['Cancel', 'Every part is editable']) {
      expect(find.textContaining(gone), findsNothing, reason: gone);
    }
    // Skipping a part takes its volumes out of the sentence and the count.
    await tester.tap(find.text('Skip').first);
    await tester.pump();
    expect(find.text('Include'), findsOneWidget);
    expect(find.textContaining('2 of 9 volumes move; 7 stay'), findsOneWidget);
    expect(find.text('Create 2 shelves'), findsOneWidget);
  });

  testWidgets('the stored review opens in a §15 sheet, Split {shelf}',
      (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      theme: AppTheme.light,
      home: const Scaffold(body: SizedBox()),
    ));
    unawaited(SplitShelfSheet.showStored(nav.currentContext!,
        title: 'Politics', proposal: _proposal, apply: (_) async => {}));
    await tester.pumpAndSettle();
    expect(find.byType(KitOverlaySheet), findsOneWidget);
    expect(find.text('Split Politics'), findsOneWidget);
    expect(find.text('Nothing changes until you create the shelves.'),
        findsOneWidget);
    await tester.ensureVisible(find.text('Not now'));
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.byType(SplitShelfSheet), findsNothing);
  });

  testWidgets('a 409 STALE is drawn in the sheet, which stays', (tester) async {
    await _mount(tester, (_) async => throw const ApiException(409,
        'This shelf changed since the split was suggested, so it no longer divides as proposed. Run it again.',
        errorCode: 'STALE'));
    await tester.tap(find.text('Create 3 shelves'));
    await tester.pumpAndSettle();
    expect(find.textContaining('no longer divides as proposed'), findsOneWidget);
    expect(find.text('Create 3 shelves'), findsOneWidget);
  });
}
