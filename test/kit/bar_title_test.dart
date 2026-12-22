// Kit §30.1: once a page's title has gone under the bar, the bar shows it — and
// on a page with a sheet the running line takes a SECOND ROW under it. Xavier,
// 2026-12-21: "Need to be able to see title of a source in the header more
// clearly in mobile app", and 2026-12-22: "Does it make sense for the headers
// on scroll to go to two lines so that it's less cramped at the top?" Until the
// first the line stood there alone; until the second both shared 44 points
// between the way back and the tools.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/kit_bar.dart';

const _phone = Size(390, 844);

final _barTitle = find.byKey(const ValueKey('d-bar-title'));

Future<void> _page(WidgetTester tester,
    {bool sheet = true, bool names = false, bool field = false}) async {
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
            ? KitDSheet(
                label: 'In this volume',
                namesPage: names,
                peek: const Text('§ I Summary'),
                body: const SizedBox(height: 120),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < 60; i++)
              SizedBox(
                height: 60,
                child: field && i == 20
                    ? const TextField(key: ValueKey('field'))
                    : Text('Column row $i'),
              ),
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
  testWidgets('scrolled, a sheet page\'s bar is two rows: its title, then its '
      'running line across the bar', (tester) async {
    await _page(tester);
    expect(_barTitle, findsNothing, reason: 'at rest the masthead has it');
    expect(barLine, findsNothing, reason: 'and the bar is one row');
    expect(_backWords(), findsOneWidget, reason: 'at rest the back is named');

    await _scrollDown(tester);
    expect(tester.widget<Text>(_barTitle).data, 'Quarterly Tax Summary');
    expect(tester.getRect(_barTitle).bottom,
        lessThanOrEqualTo(KitPhoneBar.height));
    final line = tester.getRect(barLine);
    expect(line.top, KitPhoneBar.height, reason: 'a row of its own');
    expect(line.height, KitPhoneBar.lineHeight);
    expect(line.width, _phone.width);
    expect(find.descendant(of: barLine, matching: find.text('§ I Summary')),
        findsOneWidget);
    expect(_backWords(), findsNothing, reason: 'the title has the room');
    expect(find.bySemanticsLabel('Library'), findsWidgets,
        reason: 'the back keeps its name for a screen reader');

    // The line still drops the sheet.
    await tester.tap(barLine);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(KitSheetScope), findsWidgets);
  });

  testWidgets('back at the top the second row is gone', (tester) async {
    await _page(tester);
    await _scrollDown(tester);
    expect(barLine, findsOneWidget);
    await tester.drag(pageScroller(), const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(barLine, findsNothing);
    expect(_barTitle, findsNothing);
  });

  testWidgets('a line that names the page stands under the controls alone, '
      'and the back keeps its words', (tester) async {
    await _page(tester, names: true);
    await _scrollDown(tester);
    expect(barLine, findsOneWidget);
    expect(_barTitle, findsNothing, reason: 'the line says it already');
    expect(_backWords(), findsOneWidget);
  });

  testWidgets('what is brought into view clears the second row',
      (tester) async {
    await _page(tester, field: true);
    final row = find.text('Column row 30');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(barLine, findsOneWidget);
    expect(tester.getTopLeft(row).dy,
        greaterThanOrEqualTo(tester.getRect(barLine).bottom - .5));
    // From below: the cursor lands in a field above the view.
    await tester.showKeyboard(find.byKey(const ValueKey('field')));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(EditableText)).dy,
        greaterThanOrEqualTo(tester.getRect(barLine).bottom - .5));
  });

  testWidgets('a page with no sheet keeps one row: the centered title and a '
      'named back', (tester) async {
    await _page(tester, sheet: false);
    await _scrollDown(tester);
    expect(_barTitle, findsOneWidget);
    expect(barLine, findsNothing);
    expect(_backWords(), findsOneWidget);
  });
}
