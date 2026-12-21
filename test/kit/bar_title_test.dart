// Kit §30.1 (ADR-309): the bar's middle on a page with a sheet is two lines
// once it shows — the page's title over its running line — and the way back
// folds to its chevron to give them the room. Xavier, 2026-12-21: "Need to be
// able to see title of a source in the header more clearly in mobile app."
// Until then the bar's middle on a sheet page was the running line alone, so
// a source's title left the screen with the masthead and never came back.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/kit_bar.dart';

const _phone = Size(390, 844);

final _peekTitle = find.byKey(const ValueKey('d-bar-peek-title'));
final _plainTitle = find.byKey(const ValueKey('d-bar-title'));

Future<void> _page(WidgetTester tester, {bool sheet = true}) async {
  tester.view.physicalSize = _phone;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: KitDPage(
        folio: 'Finance · Document',
        title: 'Quarterly Tax Summary',
        back: KitDBackControl('Library', onTap: () {}),
        sheet: sheet
            ? const KitDSheet(
                label: 'In this volume',
                peek: Text('§ I Summary'),
                body: SizedBox(height: 120),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < 60; i++)
              SizedBox(height: 60, child: Text('Column row $i')),
          ],
        ),
      ),
    ),
  ));
  await tester.pump();
}

/// The back's words, inside the bar's way back.
Finder _backWords() =>
    find.descendant(of: barBack, matching: find.text('Library'));

Future<void> _scrollDown(WidgetTester tester) async {
  await tester.drag(pageScroller(), const Offset(0, -700));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets(
      'scrolled, a sheet page\'s bar shows its title over the running line, '
      'and the way back folds to its chevron', (tester) async {
    await _page(tester);
    expect(_peekTitle, findsNothing, reason: 'at rest the masthead has it');
    expect(_backWords(), findsOneWidget, reason: 'at rest the back is named');

    await _scrollDown(tester);
    expect(_peekTitle, findsOneWidget);
    expect(tester.widget<Text>(_peekTitle).data, 'Quarterly Tax Summary');
    final line = find.descendant(of: barLine, matching: find.text('§ I Summary'));
    expect(line, findsOneWidget, reason: 'the running line still updates');
    expect(tester.getTopLeft(line).dy,
        greaterThan(tester.getBottomLeft(_peekTitle).dy - 1),
        reason: 'the line stands under the title');
    expect(_backWords(), findsNothing, reason: 'the title has the room');
    expect(find.bySemanticsLabel('Library'), findsWidgets,
        reason: 'the back keeps its name for a screen reader');

    // The two lines still drop the sheet.
    await tester.tap(barLine);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(KitSheetScope), findsWidgets);
  });

  testWidgets('a page with no sheet keeps the centred title and a named back',
      (tester) async {
    await _page(tester, sheet: false);
    await _scrollDown(tester);
    expect(_plainTitle, findsOneWidget);
    expect(_peekTitle, findsNothing);
    expect(_backWords(), findsOneWidget);
  });
}
