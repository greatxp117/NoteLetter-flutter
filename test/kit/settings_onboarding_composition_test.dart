// F-80 — Settings' theme control against the reference (AppShell.jsx
// `ThemeToggle` + `.theme-toggle`). Setup's pages are setup_test.dart's.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/kit_icon_finder.dart';

Future<void> _pump(WidgetTester tester, Widget w, {double width = 402}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(body: SingleChildScrollView(child: w)),
  ));
}

void main() {
  testWidgets('the theme control is three glyphs named by their titles, no text',
      (tester) async {
    var chosen = 1;
    await _pump(
        tester,
        StatefulBuilder(
          builder: (context, set) => KitThemeToggle(
              selected: chosen, onChanged: (i) => set(() => chosen = i)),
        ));
    for (final word in ['Light', 'System', 'Dark']) {
      expect(find.text(word), findsNothing, reason: 'no label text');
      expect(find.byTooltip(word), findsOneWidget);
    }
    expect(findKitIcon(Icons.wb_sunny_outlined), findsOneWidget);
    expect(findKitIcon(Icons.desktop_windows_outlined), findsOneWidget);
    expect(findKitIcon(Icons.dark_mode_outlined), findsOneWidget);
    await tester.tap(findKitIcon(Icons.dark_mode_outlined));
    await tester.pump();
    expect(chosen, 2);
  });
}
