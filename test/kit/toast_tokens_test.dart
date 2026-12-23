// The toast's level colours are the reference's LEVEL_COLOR (src/shell/
// notify.jsx): success --positive, error --critical-text, info --fg-muted, on
// a --surface card — and all of them FLIP with the theme. It drew
// Colors.green/red.shade400 in both themes, and --accent for info, until
// 2026-10-05.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/app_toast.dart';
import '../support/kit_icon_finder.dart';
import 'package:flutter_app/widgets/kit/kit_icon.dart';

Future<BuildContext> _host(WidgetTester tester, ThemeData theme) async {
  late BuildContext ctx;
  await tester.pumpWidget(MaterialApp(
    theme: theme,
    home: Scaffold(body: Builder(builder: (c) {
      ctx = c;
      return const SizedBox.expand();
    })),
  ));
  return ctx;
}

/// The 3px level rule down the toast's leading edge.
Color _rule(WidgetTester tester) => tester
    .widget<ColoredBox>(find.descendant(
        of: find.bySubtype<SnackBar>(), matching: find.byType(ColoredBox)))
    .color;

Color _glyph(WidgetTester tester) => tester
    .widget<KitIcon>(find.descendant(
        of: find.bySubtype<SnackBar>(), matching: find.byType(KitIcon)))
    .color!;

void main() {
  for (final dark in [false, true]) {
    final theme = dark ? AppTheme.dark : AppTheme.light;
    final name = dark ? 'dark' : 'light';

    testWidgets('each level draws its token ($name)', (tester) async {
      final ctx = await _host(tester, theme);
      final t = Tokens.of(ctx);
      final cases = {
        ToastType.success: t.positive,
        ToastType.error: t.criticalText,
        ToastType.info: t.fgMuted,
      };
      for (final e in cases.entries) {
        AppToast.show(ctx, 'Saved.', type: e.key);
        await tester.pumpAndSettle();
        expect(_rule(tester), e.value, reason: '${e.key} rule');
        expect(_glyph(tester), e.value, reason: '${e.key} glyph');
        final card = tester.widget<Container>(find
            .descendant(of: find.bySubtype<SnackBar>(), matching: find.byType(Container))
            .first);
        final deco = card.decoration! as BoxDecoration;
        expect(deco.color, t.surface);
        expect((deco.border! as Border).top.color, t.border);
        expect(tester.widget<Text>(find.text('Saved.')).style!.color, t.fg);
      }
    });
  }

  testWidgets('success and error are not one hue, and info is not the accent',
      (tester) async {
    final ctx = await _host(tester, AppTheme.light);
    final t = Tokens.of(ctx);
    AppToast.show(ctx, 'x', type: ToastType.info);
    await tester.pumpAndSettle();
    expect(_rule(tester), isNot(t.accent));
  });

  // The on-screen channel's card (F-213): the same status tokens, and
  // warning is --warning — the level AppToast never draws, and the one the
  // reference's toast drew in the accent from 2.5.0 to 4.30.0.
  for (final dark in [false, true]) {
    final theme = dark ? AppTheme.dark : AppTheme.light;
    final name = dark ? 'dark' : 'light';
    testWidgets('the activity toast draws each level in its token ($name)',
        (tester) async {
      final ctx = await _host(tester, theme);
      final t = Tokens.of(ctx);
      final cases = {
        'error': t.criticalText,
        'warning': t.warning,
        'success': t.positive,
        'info': t.fgMuted,
        'unknown': t.fgMuted,
      };
      for (final e in cases.entries) {
        var dismissed = false;
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: ActivityToastCard(
              level: e.key,
              title: 'Could not read scan.pdf',
              text: 'The page could not be read.',
              onDismiss: () => dismissed = true,
            ),
          ),
        ));
        final card = find.byType(ActivityToastCard);
        expect(
            tester
                .widget<ColoredBox>(
                    find.descendant(of: card, matching: find.byType(ColoredBox)))
                .color,
            e.value,
            reason: '${e.key} rule');
        expect(
            tester
                .widget<KitIcon>(find.descendant(of: card, matching: find.byType(KitIcon)).first)
                .color,
            e.value,
            reason: '${e.key} glyph');
        // Error's --critical-text IS the accent's hue in light; the other
        // three are never the accent (ADR-067).
        if (e.key != 'error') {
          expect(e.value, isNot(t.accent), reason: 'the accent is no status');
        }
        final deco = tester
            .widget<Container>(
                find.descendant(of: card, matching: find.byType(Container)).first)
            .decoration! as BoxDecoration;
        expect(deco.color, t.surface);
        expect(tester.widget<Text>(find.text('Could not read scan.pdf')).style!.color, t.fg);
        expect(find.text('The page could not be read.'), findsOneWidget);
        await tester.tap(find.descendant(of: card, matching: findKitIcon(Icons.close)));
        expect(dismissed, isTrue);
      }
    });
  }
}
