// What closes is seen to leave (component-kit §40 *Leaving*), so what a test
// presses to close is still drawn, inert, for its exit. A test that reads the
// screen after it lets the exit play first.
import 'package:flutter_test/flutter_test.dart';

/// Lets what was just closed play its exit and go. For a screen that never
/// settles (a busy mark turning), where `pumpAndSettle` would wait for ever.
Future<void> letItLeave(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}
