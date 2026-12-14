// The phone's bar (component-kit §30.1, ADR-309) for tests: at a window of
// 1024 or less the sheet's line (`d-peek`, the running head's line until
// ADR-309) is in the bar's middle once the masthead's title has gone under
// it, or while the sheet is dropped. At rest the bar carries the sheet's
// button (`d-bar-sheet`) instead.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_test/flutter_test.dart';

/// The sheet's line in the bar.
final barLine = find.byKey(const ValueKey('d-peek'));

/// The bar's button that drops the sheet (shown while the line is not).
final barSheet = find.byKey(const ValueKey('d-bar-sheet'));

/// The bar's way back.
final barBack = find.byKey(const ValueKey('d-bar-back'));

/// The page's own scroller (the primary one, under the bar).
Finder pageScroller() => find
    .descendant(of: find.byType(KitDPage), matching: find.byType(Scrollable))
    .first;

/// Scrolls the page until its masthead's rule stands at the bar's foot, so
/// the title has gone under the bar and the bar shows the sheet's line — the
/// first section still the current one. A page too short to scroll that far
/// drops the sheet instead (the line heads it).
Future<void> showBarLine(WidgetTester tester) async {
  if (barLine.evaluate().isNotEmpty) return;
  final scroller = pageScroller();
  final pos = tester.state<ScrollableState>(scroller).position;
  final rule = find.byKey(const ValueKey('d-mast-rule'));
  if (rule.evaluate().isNotEmpty) {
    final dy = tester.getTopLeft(rule).dy - tester.getTopLeft(scroller).dy;
    pos.jumpTo(math.min(pos.maxScrollExtent, math.max(0, pos.pixels + dy)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
  if (barLine.evaluate().isEmpty) await dropSheet(tester);
}

/// Drops the sheet from the bar's button.
Future<void> dropSheet(WidgetTester tester) async {
  await tester.tap(barSheet);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}
