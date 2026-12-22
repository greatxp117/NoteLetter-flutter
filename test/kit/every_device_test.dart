// F-240 (ADR-308; component-kit §26, §29, §30) — every screen fits the device
// it is on. Web measures it with `gate:devices` (every route on seventeen
// screens); here the kit's three rules are asserted at the item's sizes, in
// the shell the app draws at each (the compact shell — app header, pane, tab
// bar — at 1024 and under; the rail and the inset pane wider), with the
// BUNDLED faces loaded, since the test font draws every glyph a full em wide.
//
//   1. The running head is the WINDOW's at 1024 (was 680): a tablet in
//      portrait and a phone on its side draw the line under the app header,
//      never the sheet in the page, and the main column takes the width.
//   2. Wider than 1024 the sheet stays beside the column — a desk's own track
//      clamp(272, 24%, 340), gap clamp(32, 3.4%, 56); 240, gap clamp(24, 3.4%,
//      56) in a tight container (≤860) — down to a 640
//      container (an iPad on its side: 1180 leaves an ~836 container).
//   3. A short screen (≤1024 wide, ≤500 tall): the masthead's phone metrics
//      tightened for its height (2026-12-14: title 34, standfirst 16/24 8
//      below, rule 14 below) and the compact tab bar (52, each label beside
//      its glyph), so the first screen shows the page — the masthead's rule
//      above the tab bar, on the source page's shape and a two-line title.
//   Above 680 the line and the dropped sheet take the masthead's gutter.
//
// Each group fails on the pre-ADR-308 rule (mutation-proven when written).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/theme/app_spacing.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/kit_bar.dart';

Future<void> _loadFonts() async {
  const faces = {
    'Geist': [
      'Geist-Light.ttf',
      'Geist-Regular.ttf',
      'Geist-Medium.ttf',
      'Geist-SemiBold.ttf',
      'Geist-Bold.ttf',
    ],
    'Geist Mono': ['GeistMono-Regular.ttf', 'GeistMono-Medium.ttf'],
    'Source Serif 4': [
      'SourceSerif4-Variable.ttf',
      'SourceSerif4-Italic-Variable.ttf',
    ],
  };
  for (final e in faces.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

const _items = [
  KitContentsItem('recent', 'Recently added', count: '12'),
  KitContentsItem('shelves', 'The shelves'),
];

/// The page's gutter at a window [w] wide (§26: 18 on a phone, else
/// `clamp(20px, 3.2vw, 64px)`).
double _padH(double w) => w <= 680 ? 18 : (0.032 * w).clamp(20.0, 64.0);

/// A D page with a sheet — the source page's shape: a folio, a title, a
/// two-line standfirst, Contents, Figures and Also — whose main column is
/// keyed so its width can be read.
Widget _page(KitSections sec) => KitDPage(
  folio: '§ Library · 41 sources · 6 shelves',
  title: 'Good evening, *reader*',
  stand:
      'Everything you have added, in the order it arrived, with what you '
      'have read of each.',
  sections: sec,
  sheet: KitDSheet(
    label: 'On this page',
    foldOnPick: true,
    peek: KitSecPeek(items: _items, sections: sec),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const KitDLabel('Contents', first: true),
        KitContents(items: _items, sections: sec),
        const KitFigures(rows: [('Sources', '41'), ('Unread', '—')]),
        KitSheetAlso(
          children: [
            KitAlsoButton('Open the map', icon: Icons.map_outlined, onTap: () {}),
          ],
        ),
      ],
    ),
  ),
  child: Column(
    key: const ValueKey('main-col'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      KitSecHead(key: sec.keyOf('recent'), n: 0, title: 'Recently added'),
      const SizedBox(height: 1200),
      KitSecHead(key: sec.keyOf('shelves'), n: 1, title: 'The shelves'),
      const SizedBox(height: 600),
    ],
  ),
);

void main() {
  setUpAll(_loadFonts);

  setUp(() {
    KitPageTools.instance.reset();
    SharedPreferences.setMockInitialValues({});
    LocalFlags.resetForTest();
    LocalFlags.sourceView.value = 'list';
  });

  /// The app's shell at [size] (`AppLayout`): wider than 1024 the rail
  /// (260) beside the inset pane; at 1024 and under the app header over the
  /// pane and the tab bar at its foot. [pane] replaces the page (to set a
  /// container width).
  Future<void> pumpShell(
    WidgetTester tester,
    Size size, {
    Brightness b = Brightness.light,
    Widget? pane,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final page = pane ?? _page(KitSections(['recent', 'shelves']));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        theme: b == Brightness.dark ? AppTheme.dark : AppTheme.light,
        home: size.width > KitD.chromeMax
            ? Scaffold(
                body: KitShell(rail: const SizedBox.expand(), child: page),
              )
            : Scaffold(
                // §30.1 (ADR-309): no app header; the page draws the bar.
                body: KitShellCompact(
                  child: KitDShell(
                    openSearch: () {},
                    openAdd: () {},
                    child: page,
                  ),
                ),
                bottomNavigationBar: KitTabBar(
                  route: '/',
                  onGo: (_) {},
                  onAdd: () {},
                  aiOn: true,
                ),
              ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull, reason: 'threw at $size');
  }

  final peek = find.byKey(const ValueKey('d-peek'));
  final main = find.byKey(const ValueKey('main-col'));
  final rule = find.byKey(const ValueKey('d-mast-rule'));
  final bar = find.byKey(const ValueKey('d-tabbar'));

  // ── 1 · the phone's bar is the window's at 1024 ──────────────────────────
  group('§30.1 the phone\'s bar at a window of 1024 or less (ADR-309)', () {
    for (final size in const [
      Size(820, 1180), // an iPad in portrait
      Size(844, 390), // a phone on its side
      Size(1024, 1366), // an iPad Pro 13" in portrait
      Size(717, 512), // a foldable open on its side
      Size(390, 844), // a phone
    ]) {
      testWidgets('${size.width.toInt()}×${size.height.toInt()}: the bar over '
          'the page, the sheet dropped from it, no sheet in the page, the '
          'column the width', (tester) async {
        for (final b in Brightness.values) {
          await pumpShell(tester, size, b: b);
          expect(find.byType(KitPhoneBar), findsOneWidget, reason: '$b');
          expect(find.byType(KitAppHeader), findsNothing);
          expect(barSheet, findsOneWidget, reason: 'the sheet\'s button');
          expect(peek, findsNothing, reason: 'the title is in view');
          expect(
            find.byType(KitSheetCard),
            findsNothing,
            reason: 'no sheet stands in (or above) the page',
          );
          // The bar's row: 44 at the top (no status bar in the harness).
          final menu = find.byKey(const ValueKey('d-bar-menu'));
          expect(tester.getRect(menu).bottom,
              lessThanOrEqualTo(KitPhoneBar.height));
          // At rest the page starts at the bar's foot: nothing hides there.
          expect(
            tester.getTopLeft(find.byType(KitMasthead)).dy,
            greaterThanOrEqualTo(KitPhoneBar.height),
          );
          // The main column takes the grid's whole width.
          expect(
            tester.getSize(main).width,
            closeTo(size.width - 2 * _padH(size.width), 0.5),
          );
          // Gone under the bar, the title gives the bar the sheet's line.
          await showBarLine(tester);
          expect(peek, findsOneWidget);
          // A row of its own under the controls, the bar's whole width.
          expect(tester.getRect(peek).top, KitPhoneBar.height);
          expect(tester.getRect(peek).bottom,
              KitPhoneBar.height + KitPhoneBar.lineHeight);
          expect(tester.getSize(peek).width, size.width);
        }
      });
    }
  });

  // ── 2 · wider than 1024 the sheet stays beside the column ────────────────
  group('§29 the sheet beside the column down to a 640 container', () {
    for (final size in const [
      Size(1180, 820), // an iPad on its side: an ~836 container
      Size(1366, 1024), // an iPad Pro on its side
      Size(1440, 900), // the desktop window
    ]) {
      testWidgets('${size.width.toInt()}×${size.height.toInt()}: beside, track '
          '240 in a tight container, a desk\'s own track wider', (tester) async {
        await pumpShell(tester, size);
        expect(peek, findsNothing);
        final card = find.byType(KitSheetCard);
        expect(card, findsOneWidget);
        // The pane: the window less the rail and the shell's inset.
        final pane = size.width - AppSpacing.railWidth - AppSpacing.shellInset;
        final cw = pane - 2 * _padH(size.width);
        // A desk keeps its own track (272–340, gap 32–56); a tight container
        // (≤860) narrows to 240, gap 24–56 (ADR-308).
        final tight = cw <= 860;
        final track = tight ? 240.0 : (0.24 * cw).clamp(272.0, 340.0);
        final gap = (0.034 * cw).clamp(tight ? 24.0 : 32.0, 56.0);
        expect(tester.getSize(card).width, closeTo(track, 0.5));
        final sheetRight = tester.getTopRight(card).dx;
        final mainLeft = tester.getTopLeft(main).dx;
        expect(mainLeft - sheetRight, closeTo(gap, 0.5), reason: 'beside');
        expect(
          tester.getTopLeft(card).dy,
          closeTo(tester.getTopLeft(main).dy, 0.5),
          reason: 'top-aligned, not stacked',
        );
        expect(
          tester.getSize(main).width,
          closeTo(cw - track - gap, 0.5),
        );
      });
    }

    for (final (box, stacked) in const [(760.0, false), (700.0, true)]) {
      testWidgets('a ${box.toInt()} page at 1280: '
          '${stacked ? 'one column, the sheet above' : 'still beside'}', (
        tester,
      ) async {
        await pumpShell(
          tester,
          const Size(1280, 900),
          pane: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: box,
              child: _page(KitSections(['recent', 'shelves'])),
            ),
          ),
        );
        final card = find.byType(KitSheetCard);
        expect(card, findsOneWidget);
        // 760 − 2 × 40.96 = 678 (> 640, beside); 700 leaves 618 (stacked).
        if (stacked) {
          expect(
            tester.getBottomLeft(card).dy,
            lessThan(tester.getTopLeft(main).dy),
          );
        } else {
          expect(
            tester.getTopRight(card).dx,
            lessThan(tester.getTopLeft(main).dx),
          );
        }
      });
    }
  });

  // ── the bar's controls and the dropped sheet take the masthead's gutter ──
  group('§30.1 the bar\'s gutter (web --dock-x)', () {
    for (final size in const [Size(820, 1180), Size(844, 390), Size(390, 844)]) {
      testWidgets('${size.width.toInt()}: the menu\'s glyph stands over the '
          'page\'s first letter; the dropped body is set in by dock-x',
          (tester) async {
        await pumpShell(tester, size);
        final x = size.width <= 680
            ? 20.0
            : (0.032 * size.width).clamp(20.0, 64.0);
        // The row's side is dock-x − 14; the 22 glyph is centred in its 40,
        // so its box starts at dock-x − 5 and the menu's strokes (3 of 24 in)
        // at dock-x − 2, as the running head's line did.
        final glyph = find.descendant(
          of: find.byKey(const ValueKey('d-bar-menu')),
          matching: find.byType(KitIcon),
        );
        expect(tester.getTopLeft(glyph).dx, closeTo(x - 5, 0.5));
        if (size.width > 680) {
          // …which is where the masthead's folio starts.
          expect(
            tester.getTopLeft(find.byType(KitMasthead)).dx,
            closeTo(x, 0.5),
          );
        }
        await dropSheet(tester);
        final label = find.descendant(
          of: find.byType(KitPhoneBar),
          matching: find.text('CONTENTS'),
        );
        expect(label, findsOneWidget);
        expect(tester.getTopLeft(label).dx, closeTo(x, 0.5));
      });
    }
  });

  // ── 3 · a short screen ───────────────────────────────────────────────────
  group('§26 + §30 a short screen (≤1024 wide, ≤500 tall)', () {
    double titleSize(WidgetTester tester) => tester
        .widget<Text>(
          find.byWidgetPredicate(
            (w) =>
                w is Text &&
                (w.textSpan?.toPlainText().startsWith('Good evening') ?? false),
          ),
        )
        .textSpan!
        .style!
        .fontSize!;

    for (final size in const [Size(844, 390), Size(667, 375), Size(932, 430)]) {
      testWidgets('${size.width.toInt()}×${size.height.toInt()}: the phone\'s '
          'masthead, a 52 tab bar with each label beside its glyph, and the '
          'rule above the bar', (tester) async {
        for (final b in Brightness.values) {
          await pumpShell(tester, size, b: b);
          expect(KitD.short(tester.element(bar)), isTrue);
          // §26's phone metrics tightened for a short screen: title 34, the
          // standfirst 16/24 8 under it, the rule 14 under the standfirst.
          expect(titleSize(tester), 34);
          final standText = find.textContaining('Everything you have added');
          expect(tester.widget<Text>(standText).style!.fontSize, 16);
          final title = find.byWidgetPredicate(
            (w) =>
                w is Text &&
                (w.textSpan?.toPlainText().startsWith('Good evening') ?? false),
          );
          expect(
            tester.getTopLeft(standText).dy - tester.getBottomLeft(title).dy,
            closeTo(8, 0.5),
            reason: 'the standfirst 8 under the title',
          );
          // The rule's rect carries its margin: its 6px body ends the rect.
          expect(
            tester.getBottomLeft(rule).dy - 6 - tester.getBottomLeft(standText).dy,
            closeTo(14, 0.5),
            reason: 'the rule 14 under the standfirst',
          );
          // The compact bar: 4 + 44 + 4 = 52 under its 1px rule — 53, as
          // web draws `.mnav` (no bottom inset in the harness).
          expect(tester.getSize(bar).height, 53);
          for (final label in ['Home', 'Library', 'Letters', 'Ask']) {
            final tab = find.byKey(ValueKey('d-tab-$label'));
            final text = find.descendant(of: tab, matching: find.text(label));
            final glyph = find.descendant(of: tab, matching: find.byType(KitGlyph));
            expect(
              tester.getTopLeft(text).dx,
              greaterThanOrEqualTo(tester.getTopRight(glyph).dx + 7 - 0.5),
              reason: '$label stands beside its glyph, 7 after it',
            );
            expect(
              tester.getCenter(text).dy,
              closeTo(tester.getCenter(glyph).dy, 1.5),
            );
            expect(
              tester.widget<Text>(text).style!.fontSize,
              11,
            );
            expect(tester.getSize(tab).height, greaterThanOrEqualTo(44));
          }
          expect(
            tester.getSize(find.byKey(const ValueKey('d-tab-action-pill'))),
            const Size(36, 26),
          );
          // The first screen shows the page: the masthead's rule ends at
          // least 24 above the tab bar (web gate:devices' second layout
          // rule, `fromTop > floor - 24` is red).
          expect(
            tester.getBottomLeft(rule).dy,
            lessThanOrEqualTo(tester.getTopLeft(bar).dy - 24),
            reason: 'the rule above the tab bar ($b)',
          );
        }
      });
    }

    // What web's gate:devices found red at the phone's metrics (2026-12-14):
    // the source page — crumb, title, byline and its freshness notice — and a
    // study session's two-line title under a crumb, each opening on nothing
    // but its masthead on a phone on its side.
    Widget mastPage({
      required KitSections sec,
      required String title,
      String? stand,
      bool notice = false,
    }) =>
        Builder(
          builder: (context) => KitDPage(
            folio: 'Finance · Document · Added Jul 1, 2026',
            back: KitDBackControl('Library', onTap: () {}),
            crumbStacks: true,
            title: title,
            stand: stand,
            byline: notice
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const KitReaderByline(readingTime: '1 min read'),
                      KitReaderMastNote(
                        child: KitProcNote(
                          'The original file is no longer at Google Drive — '
                          'this imported copy is the surviving record.',
                          padding: EdgeInsets.only(
                            top: KitReaderMastNote.gap(context),
                          ),
                        ),
                      ),
                    ],
                  )
                : null,
            // A sheet, as all three of web's pages have.
            sheet: KitDSheet(
              label: 'In this volume',
              foldOnPick: true,
              peek: KitSecPeek(items: _items, sections: sec),
              body: KitContents(items: _items, sections: sec),
            ),
            sections: sec,
            child: Column(
              key: const ValueKey('main-col'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KitSecHead(key: sec.keyOf('recent'), n: 0, title: 'Summary'),
                const SizedBox(height: 1200),
                KitSecHead(key: sec.keyOf('shelves'), n: 1, title: 'Text'),
              ],
            ),
          ),
        );
    for (final size in const [Size(667, 375), Size(844, 390)]) {
      for (final (name, page) in [
        (
          'the source page (byline and notice)',
          mastPage(
            sec: KitSections(['recent', 'shelves']),
            title: 'Quarterly Tax Summary',
            notice: true,
          ),
        ),
        (
          'a two-line title and a standfirst',
          mastPage(
            sec: KitSections(['recent', 'shelves']),
            title: 'Cooking fundamentals, the long-titled program of '
                'weeknight technique',
            stand: '2 new, 1 for review.',
          ),
        ),
      ]) {
        testWidgets('${size.width.toInt()}×${size.height.toInt()}: $name — '
            'the rule above the bar', (tester) async {
          await pumpShell(tester, size, pane: page);
          expect(barSheet, findsOneWidget, reason: 'the bar is drawn');
          expect(
            tester.getBottomLeft(rule).dy,
            lessThanOrEqualTo(tester.getTopLeft(bar).dy - 24),
            reason: 'the first screen shows the page',
          );
        });
      }
    }

    for (final size in const [Size(390, 844), Size(820, 1180)]) {
      testWidgets('${size.width.toInt()}×${size.height.toInt()} is not short: '
          'the tab bar keeps its column items and 38×30 pill', (tester) async {
        await pumpShell(tester, size);
        expect(KitD.short(tester.element(bar)), isFalse);
        expect(tester.getSize(bar).height, greaterThan(60));
        final tab = find.byKey(const ValueKey('d-tab-Home'));
        final text = find.descendant(of: tab, matching: find.text('Home'));
        final glyph = find.descendant(of: tab, matching: find.byType(KitGlyph));
        expect(
          tester.getTopLeft(text).dy,
          greaterThan(tester.getBottomLeft(glyph).dy),
          reason: 'the label under its glyph',
        );
        expect(tester.widget<Text>(text).style!.fontSize, 10);
        expect(
          tester.getSize(find.byKey(const ValueKey('d-tab-action-pill'))),
          const Size(38, 30),
        );
        // A phone keeps the phone's title; a tablet in portrait its own.
        final cw = size.width - 2 * _padH(size.width);
        expect(
          titleSize(tester),
          size.width <= 680 ? 40 : (0.05 * cw).clamp(44.0, 80.0),
        );
      });
    }

    // An iPhone on its side gives its sides to the sensor housing and the
    // rounded corners (the safe area's left and right insets, 62 on a 17
    // Pro). Safari sets a page inside them; nothing here did, so the page's
    // first letters and the menu sat under the island. The bars' fills run
    // to the screen's edges (Xavier, 2026-12-14: "it should extend out all
    // the way to the edges").
    testWidgets('874×402 with 62 side insets: the bar\'s controls, the page '
        'and the tab bar stand inside the safe area', (tester) async {
      tester.view.padding = const FakeViewPadding(left: 62, right: 62, bottom: 21);
      addTearDown(tester.view.resetPadding);
      await pumpShell(tester, const Size(874, 402));
      final x = (0.032 * 874).clamp(20.0, 64.0);
      expect(tester.getTopLeft(find.byType(KitMasthead)).dx, closeTo(62 + x, 0.5));
      expect(tester.getTopRight(find.byType(KitMasthead)).dx,
          closeTo(874 - 62 - x, 0.5));
      expect(tester.getTopLeft(find.bySemanticsLabel('Menu')).dx,
          greaterThanOrEqualTo(62));
      expect(tester.getTopRight(find.byKey(const ValueKey('d-bar-search'))).dx,
          lessThanOrEqualTo(874 - 62));
      expect(tester.getTopLeft(find.byKey(const ValueKey('d-tab-Home'))).dx,
          greaterThanOrEqualTo(62));
      expect(tester.getTopRight(find.byKey(const ValueKey('d-tab-Ask'))).dx,
          lessThanOrEqualTo(874 - 62));
      // The bar: 4 + 44 + 4 under its rule, over the home indicator's 21.
      expect(tester.getSize(bar).height, 53 + 21);
      // The tab bar still runs to the screen's edges, and so does the
      // phone's bar, its fill and its hairline (§30.1).
      expect(tester.getSize(bar).width, 874);
      final fill = find.byKey(const ValueKey('d-bar-fill'));
      expect(tester.getTopLeft(fill).dx, 0);
      expect(tester.getTopRight(fill).dx, 874);
      expect(tester.getRect(rule).bottom,
          lessThanOrEqualTo(tester.getTopLeft(bar).dy - 24));
      // The sheet drops edge to edge, its words inside the safe area.
      await tester.tap(find.byKey(const ValueKey('d-bar-sheet')));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(fill).dx, 0);
      expect(tester.getTopRight(fill).dx, 874);
      expect(tester.getTopLeft(find.byType(KitContents)).dx,
          greaterThanOrEqualTo(62 + 20));
    });

    testWidgets('the short-screen rule needs both: 1024×500 is short, '
        '1024×501 and 1100×400 are not', (tester) async {
      Future<bool> at(Size s) async {
        tester.view.physicalSize = s;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        late bool v;
        await tester.pumpWidget(
          Builder(
            builder: (context) {
              v = KitD.short(context);
              return const SizedBox();
            },
          ),
        );
        return v;
      }

      expect(await at(const Size(1024, 500)), isTrue);
      expect(await at(const Size(1024, 501)), isFalse);
      expect(await at(const Size(1100, 400)), isFalse);
    });
  });
}
