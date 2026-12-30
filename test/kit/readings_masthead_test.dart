// The readings letter's head on a phone (web `.rl-paper .masthead`): its date is
// one line that never breaks, so where it does not fit beside the title it goes
// under it. *Wednesday, September 30* ran 25px past the column until 2026-12-29.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit_letter.dart';

void main() {
  setUpAll(() async {
    for (final (family, files) in [
      ('Geist', ['Geist-Variable.ttf']),
      (
        'Source Serif 4',
        ['SourceSerif4-Variable.ttf', 'SourceSerif4-Italic-Variable.ttf'],
      ),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        loader.addFont(rootBundle.load('assets/fonts/$f'));
      }
      await loader.load();
    }
  });

  Future<Rect> dateAt(WidgetTester tester, String date, double width) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Material(
        child: SingleChildScrollView(
          child: KitLetterSheet(
            title: 'The Readings',
            marker: date,
            markerWhole: true,
            sealText: 'Sent.',
            children: const [],
          ),
        ),
      ),
    ));
    return tester.getRect(find.text(date));
  }

  testWidgets('the longest date stays in the column of a phone', (tester) async {
    final date = await dateAt(tester, 'Wednesday, September 30', 390);
    final paper = tester.getRect(find.byType(KitLetterSheet));
    expect(date.right, lessThanOrEqualTo(paper.right - 26));
    expect(tester.takeException(), isNull);
  });

  testWidgets('with room, it stands at the right of the title', (tester) async {
    final date = await dateAt(tester, 'May 4', 900);
    expect(date.left, greaterThan(500));
  });

  test('a mark on a card is the chrome by day and lighter than it at night', () {
    expect(Tokens.light.plate, Tokens.light.chrome);
    expect(Tokens.dark.plate, const Color(0xFF453C44));
  });
}
