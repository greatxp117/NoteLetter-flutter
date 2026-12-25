// F-57 — §1.2's brand lockup is the reference's: the quill mark and the
// small-caps wordmark, owned by the pattern; and the phone app bar carries the
// trailing search control `.app-mobile-header` draws.
//
// Every caller used to pass Material's `edit_note` beside a plain serif
// `NoteLetter`, so the lockup was a caller's choice three times over — and all
// three chose the same wrong glyph, which is why no frame looked "off" alone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/document.dart';
import 'package:provider/provider.dart';
import 'package:flutter_app/state/review_inbox.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/app_layout.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/kit_icon_finder.dart';

/// The wordmark's own span — `Text.rich` wraps it in the ambient style's root.
TextSpan wordmarkSpan(WidgetTester tester) {
  final rich = tester.widget<RichText>(find.descendant(
      of: find.byType(KitWordmark), matching: find.byType(RichText)));
  return (rich.text as TextSpan).children!.single as TextSpan;
}

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: Center(child: child)),
        ),
      );

  testWidgets('the lockup is the quill + NOTELETTER with raised initials',
      (tester) async {
    await pump(tester, const KitBrand());

    expect(find.byType(KitQuill), findsOneWidget);
    expect(findKitIcon(Icons.edit_note), findsNothing,
        reason: 'the notepad glyph is not the mark');

    final root = wordmarkSpan(tester);
    expect(root.toPlainText(), 'NOTELETTER');
    final spans = root.children!.cast<TextSpan>();
    final base = root.style!.fontSize!;
    expect(base, 15);
    expect(spans[0].text, 'N');
    expect(spans[0].style!.fontSize, closeTo(base * 1.24, 0.001));
    expect(spans[2].text, 'L');
    expect(spans[2].style!.fontSize, closeTo(base * 1.24, 0.001));
    // Tracked by the BASE size's em: the raised initials name only their size,
    // so they inherit the pixels, as CSS does.
    expect(root.style!.letterSpacing, closeTo(0.12 * base, 0.001));
    expect(spans[0].style!.letterSpacing, isNull);
    expect(root.style!.fontWeight, FontWeight.w700);
  });

  testWidgets('each surface keeps its reference metrics', (tester) async {
    await pump(tester, const KitBrand.appBar());
    expect(tester.getSize(find.byType(KitQuill)), const Size(20, 20));

    await pump(tester, const KitBrand.onboarding());
    expect(tester.getSize(find.byType(KitQuill)), const Size(24, 24));
    expect(wordmarkSpan(tester).style!.fontSize, 19);
  });

  testWidgets('KitGlyph draws the quill for its sentinel, Material otherwise',
      (tester) async {
    await pump(
      tester,
      const Column(mainAxisSize: MainAxisSize.min, children: [
        KitMark(KitQuill.icon),
        KitGlyph(Icons.search, size: 20, color: Color(0xFF000000)),
      ]),
    );
    expect(find.byType(KitQuill), findsOneWidget);
    expect(findKitIcon(Icons.search), findsOneWidget);
  });

  // Direction D (kit §30): the app header is the menu, the Search pill and the
  // page's settings — NO wordmark — and the tab bar sits at the foot.
  // §30.1 (ADR-309): at 1024 and under the plum app header is gone; every D
  // page draws the phone's bar over itself.
  const page = KitDPage(
    folio: '§ Library',
    title: 'Good evening',
    child: Text('library'),
  );

  testWidgets('the phone\'s bar: menu, Search, no wordmark, no plum header; '
      'the tab bar', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const AppLayout(child: page)),
      GoRoute(path: '/search', builder: (_, _) => const Text('search page')),
    ]);
    // The menu reads For your review's inbox for its attention dot (4.100.0)
    // and the shell starts it itself; an empty inbox draws none.
    await tester.pumpWidget(ChangeNotifierProvider<ReviewInbox>(
        create: (_) => _inbox(),
        child:
            MaterialApp.router(theme: AppTheme.light, routerConfig: router)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('menu-attention-dot')), findsNothing);

    expect(find.byType(KitAppHeader), findsNothing, reason: 'no plum header');
    expect(find.byType(KitPhoneBar), findsOneWidget);
    expect(find.byType(KitBrand), findsNothing,
        reason: 'the bar draws no wordmark');
    expect(find.byType(KitTabBar), findsOneWidget);
    final menu = find.byKey(const ValueKey('d-bar-menu'));
    expect(tester.getSize(menu), const Size(40, KitPhoneBar.height),
        reason: 'a 40 glyph square; its target the bar\'s whole 44');
    expect(tester.getRect(menu).center.dy, KitPhoneBar.height / 2,
        reason: 'the bar is 44 under the status bar (none here)');
    final search = find.byKey(const ValueKey('d-bar-search'));
    expect(search, findsOneWidget);
    expect(find.bySemanticsLabel('Search your library'), findsOneWidget);

    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(find.text('search page'), findsOneWidget);
  });

  // On a phone the rail lives in the drawer and is not built until it opens,
  // so the dot cannot wait for the rail to start the inbox: the shell starts
  // it. Until 2026-10-05 nothing did, and the dot never appeared.
  testWidgets('the shell starts the inbox and the bar\'s menu carries the dot',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const AppLayout(child: page)),
    ]);
    final failed = Document.fromJson('d1', {
      'user_id': 'u1',
      'title': 'corrupt.docx',
      'type': 'docx',
      'status': 'error',
    });
    await tester.pumpWidget(ChangeNotifierProvider<ReviewInbox>(
        create: (_) => _inbox(docs: [failed]),
        child:
            MaterialApp.router(theme: AppTheme.light, routerConfig: router)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('menu-attention-dot')), findsOneWidget);
    expect(find.bySemanticsLabel('Menu — something is waiting for your review'),
        findsOneWidget);
  });
}

ReviewInbox _inbox({List<Document> docs = const []}) => ReviewInbox(
      docs: () => Stream.value(docs),
      holds: () => Stream.value(const []),
      suggestions: () => Stream.value(const []),
      tasks: () => Stream.value(const []),
    );
