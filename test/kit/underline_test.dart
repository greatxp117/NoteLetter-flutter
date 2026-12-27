import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

/// A link's underline stands 3 under the letters' baseline, as web's
/// `text-underline-offset: 3px` does, and under every line of a label that
/// wraps.
void main() {
  const ink = Color(0xFF123456);
  const style = TextStyle(fontSize: 14, height: 18 / 14);

  Future<RenderBox> pump(WidgetTester tester, double width) async {
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: const Align(
            alignment: Alignment.topLeft,
            heightFactor: 1,
            child: KitUnderline(
              color: ink,
              child: Text('Open this source', style: style),
            ),
          ),
        ),
      ),
    ));
    return tester.renderObject<RenderBox>(find.byType(KitUnderline));
  }

  testWidgets('one line has one stroke, 3 under its baseline', (tester) async {
    final box = await pump(tester, 600);
    final text = tester.renderObject<RenderBox>(find.byType(RichText));
    final y = tester.getBottomLeft(find.byType(RichText)).dy -
        text.size.height +
        text.getDryBaseline(
            BoxConstraints(maxWidth: 600), TextBaseline.alphabetic)! +
        3;
    expect(
      find.byType(KitUnderline),
      paints..rect(color: ink, rect: Rect.fromLTWH(0, y, box.size.width, 1)),
    );
  });

  testWidgets('a label that wraps has a stroke under each line',
      (tester) async {
    await pump(tester, 130);
    final lines = tester
        .renderObject<RenderBox>(find.byType(RichText))
        .size
        .height ~/ 18;
    expect(lines, greaterThan(1));
    expect(
      find.byType(KitUnderline),
      paintsExactlyCountTimes(#drawRect, lines),
    );
  });
}
