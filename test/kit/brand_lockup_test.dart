// §56 — the logo is one drawing: the quill, its stem gone straight on into the
// line it is writing, and the name on that line; and the phone app bar carries the
// trailing search control `.app-mobile-header` draws.
//
// F-57: every caller used to pass Material's `edit_note` beside a plain serif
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
import 'package:flutter_app/widgets/kit/kit_logo.g.dart';
import 'package:flutter_app/widgets/kit/kit_quill_path.g.dart';
import 'package:flutter_app/widgets/kit/kit_wordmark_path.g.dart';
import '../support/kit_icon_finder.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: Center(child: child)),
        ),
      );

  testWidgets('the brand is the logo: one drawing, in the chrome\'s ink', (tester) async {
    await pump(tester, const KitBrand());
    final logo = tester.widget<KitLogo>(find.byType(KitLogo));
    expect(logo.part, KitLogoPart.whole);
    expect(logo.size, 17);
    expect(findKitIcon(Icons.edit_note), findsNothing,
        reason: 'the notepad glyph is not the mark');
    expect(find.bySemanticsLabel('NoteLetter'), findsOneWidget);
    final box = tester.getSize(find.byType(KitLogo));
    expect(box.width, closeTo(17 * KitLogoCut.width / 100, .01));
    expect(box.height, closeTo(17 * KitLogoCut.height / 100, .01));

    await pump(tester, const KitBrand.onboarding());
    expect(tester.widget<KitLogo>(find.byType(KitLogo)).size, 20);
  });

  // §56: "I just want them to be one object"; "just be extended down, not
  // curved in"; the quill "the same height as the letters, maybe slightly taller".
  test('the quill, the line and the name are one drawing', () {
    const ink = KitLogoCut.width, line = KitLogoCut.height + KitLogoCut.top;
    final quill = kQuillPath().transform((Matrix4.identity()
          ..translateByDouble(KitLogoCut.quill.dx, KitLogoCut.quill.dy, 0, 1)
          ..scaleByDouble(KitLogoCut.quillScale, KitLogoCut.quillScale, 1, 1))
        .storage);
    final whole = Path.combine(PathOperation.union, quill, KitLogoCut.ink);
    // from inside the feather's shaft to the far end of the line, never off the ink
    final outline = whole.computeMetrics().toList();
    expect(outline.where((m) => m.length > 400), hasLength(1),
        reason: 'one outline goes round both');
    expect(whole.contains(const Offset(ink - 3, line / 2)), isTrue);
    expect(quill.getBounds().bottom, closeTo(0, .5), reason: 'the quill ends where the line begins');
    final name = kWordmarkPath().shift(KitLogoCut.name).getBounds();
    expect(name.right, closeTo(ink, .5), reason: 'the line ends under the last letter');
    expect(name.left, greaterThan(quill.getBounds().right));
    final caps = KitLogoCut.name.dy - name.top;
    expect(-quill.getBounds().top, inInclusiveRange(caps * .98, caps * 1.35));
  });

  testWidgets('its two halves make it, and nothing between them is missing', (tester) async {
    await pump(tester, const Row(mainAxisSize: MainAxisSize.min, children: [
      KitLogo(size: 40, color: Color(0xFF000000), part: KitLogoPart.quill),
      KitLogo(size: 40, color: Color(0xFF000000), part: KitLogoPart.name),
    ]));
    final parts = find.byType(KitLogo);
    expect(tester.getSize(parts.at(0)).width + tester.getSize(parts.at(1)).width, closeTo(40 * KitLogoCut.width / 100, .01));
    expect(tester.getTopRight(parts.at(0)), tester.getTopLeft(parts.at(1)));
    expect(find.bySemanticsLabel('NoteLetter'), findsOneWidget, reason: 'said once');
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
    expect(find.bySemanticsLabel('Menu (something is waiting for your review)'),
        findsOneWidget);
  });
}

ReviewInbox _inbox({List<Document> docs = const []}) => ReviewInbox(
      docs: () => Stream.value(docs),
      holds: () => Stream.value(const []),
      suggestions: () => Stream.value(const []),
      tasks: () => Stream.value(const []),
    );
