import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/kit_icon_finder.dart';

/// The source page's D parts (F-142; screens/reader.md §Composition, kit
/// §26 byline slot, §29 Figures meter and skeleton, §30 running head's foot,
/// §31 the wrapping section, §35 the Filing form) — each pumped in BOTH
/// themes, and the behaviour its required parts name: the identity block
/// absent from the running head, the meter one count over its total, a
/// section that has not mounted draws nothing in its reserve, a jump mounts
/// what it passes, and the progress rule is the scroll's own fraction.

const _finance = Tag(id: 't1', userId: 'u1', title: 'Finance', color: 'teal');

Document _doc({String type = 'pdf', String title = 'Quarterly Tax Summary'}) =>
    Document.fromJson('d1', {
      'user_id': 'u1',
      'title': title,
      'type': type,
      'status': 'complete',
      'chunk_count': 2,
      'view_count': 1,
      'created_at': DateTime(2026, 7, 1).millisecondsSinceEpoch,
    });

void main() {
  setUp(() {
    KitPageTools.instance.reset();
    SharedPreferences.setMockInitialValues({});
    LocalFlags.resetForTest();
  });

  Future<void> pumpBoth(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(1280, 900),
    bool scroll = true,
    Future<void> Function(Brightness b)? check,
  }) async {
    for (final b in Brightness.values) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        MaterialApp(
          theme: b == Brightness.dark ? AppTheme.dark : AppTheme.light,
          home: Scaffold(
            body: scroll ? SingleChildScrollView(child: child) : child,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: 'threw in $b');
      if (check != null) await check(b);
    }
  }

  group('the identity block', () {
    testWidgets('a 52px cover, {kind} · {shelf}, two lines of title',
        (tester) async {
      await pumpBoth(
        tester,
        SizedBox(
          width: 300,
          child: KitReaderIdentity(doc: _doc(), shelf: _finance),
        ),
      );
      expect(find.text('Document · Finance'), findsOneWidget);
      // The cover draws its own title too; the block's is two lines at most.
      expect(tester.getSize(find.byType(KitCover)).width, 52);
      final titles = tester
          .widgetList<Text>(find.text('Quarterly Tax Summary'))
          .where((t) => t.maxLines == 2);
      expect(titles, hasLength(1));
    });

    testWidgets('unshelved, and absent from the dropped running head',
        (tester) async {
      await pumpBoth(tester, KitReaderIdentity(doc: _doc()));
      expect(find.text('Document · Unshelved'), findsOneWidget);
      await pumpBoth(
        tester,
        KitSheetScope(dock: true, child: KitReaderIdentity(doc: _doc())),
      );
      expect(find.byKey(const ValueKey('rx-identity')), findsNothing,
          reason: 'the masthead above says it; the running head drops it');
    });
  });

  group('§29 Figures meter', () {
    testWidgets('one count over its own total, and the tail subtler',
        (tester) async {
      await pumpBoth(
        tester,
        const SizedBox(
          width: 300,
          child: KitFigures.ledger(
            label: 'The catalog card',
            ledger: [
              KitFigureRow('Passages', '64'),
              KitFigureRow('Words', '—'),
              KitFigureRow('Passages read', '20', of: ' of 64', meter: 20 / 64),
            ],
          ),
        ),
        check: (b) async {
          final fill = tester.widget<FractionallySizedBox>(
              find.byType(FractionallySizedBox));
          expect(fill.widthFactor, closeTo(20 / 64, 1e-9));
          final ink = tester
              .widgetList<ColoredBox>(find.descendant(
                  of: find.byType(FractionallySizedBox),
                  matching: find.byType(ColoredBox)))
              .single
              .color;
          expect(ink, (b == Brightness.dark ? Tokens.dark : Tokens.light).accent);
        },
      );
      expect(find.text('The catalog card'), findsOneWidget);
      expect(find.text('20 of 64', findRichText: true), findsOneWidget);
      expect(find.byType(FractionallySizedBox), findsOneWidget,
          reason: 'only the row that carries a meter draws one');
    });
  });

  group('§26 the byline slot and the stacked crumb', () {
    testWidgets('the byline stands between the title and the rule',
        (tester) async {
      await pumpBoth(
        tester,
        const KitMasthead(
          folio: 'Finance · Document · Added Jul 1, 2026',
          title: 'Quarterly Tax Summary',
          byline: KitReaderByline(
            author: 'A. Writer',
            published: '3 January 2026',
            readingTime: '1 min read',
          ),
        ),
      );
      final by = find.textContaining('1 min read', findRichText: true);
      expect(by, findsOneWidget);
      expect(tester.getTopLeft(by).dy,
          greaterThan(tester.getBottomLeft(find.text('Quarterly Tax Summary')).dy));
    });

    testWidgets('on a phone the folio stands under the back control',
        (tester) async {
      await pumpBoth(
        tester,
        KitMasthead(
          folio: 'Finance · Document',
          title: 'Quarterly Tax Summary',
          back: KitDBackControl('Library', onTap: () {}),
          crumbStacks: true,
        ),
        size: const Size(390, 844),
      );
      final back = tester.getTopLeft(find.text('Library'));
      final folio = tester.getTopLeft(find.text('Finance\u00a0· Document'));
      expect(folio.dy, greaterThan(back.dy + 10));
      expect(folio.dx, lessThan(back.dx),
          reason: 'the folio starts the line, under the chevron');
    });

    testWidgets('a byline with nothing to say draws no words and keeps its '
        'room', (tester) async {
      await pumpBoth(tester, const KitReaderByline());
      expect(find.byType(RichText), findsNothing);
      expect(tester.getSize(find.byType(KitReaderByline)).height, 14,
          reason: '.rx-by { margin-top: 14px } stands with nothing in it');
    });

    testWidgets('a part of the byline never breaks; the next line starts with '
        'its dot', (tester) async {
      await pumpBoth(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            // The test's face is an em to a letter: the longest part is 340.
            width: 360,
            child: KitReaderByline(
              author: 'Marguerite Q. Writer',
              published: 'Mar 14, 2026',
              readingTime: '12 min read',
            ),
          ),
        ),
        size: const Size(390, 844),
      );
      final lines = {
        for (final part in [
          'Marguerite Q. Writer',
          'Mar 14, 2026',
          '12 min read',
        ])
          part: tester.getRect(find.text(part, findRichText: true).first),
      };
      for (final part in lines.entries) {
        expect(part.value.height, moreOrLessEquals(26, epsilon: .5),
            reason: '${part.key} stands on one line');
      }
      expect({for (final r in lines.values) r.top.round()}.length,
          greaterThan(1), reason: 'they do not all fit in 360');
      expect(find.text('·'), findsNWidgets(2));
      for (final dot in tester.widgetList<Text>(find.text('·'))) {
        final box = tester.getRect(find.byWidget(dot));
        final next = lines.values.where(
            (r) => r.top.round() == box.top.round() && r.left > box.left);
        expect(next, isNotEmpty, reason: 'a dot opens the part after it');
      }
    });
  });

  group('§17.2 a marker in a line', () {
    testWidgets('its gaps are letters, and the one before the label holds to '
        'it', (tester) async {
      await pumpBoth(
        tester,
        const KitMarkedText(
          'Paid each time. [Image: a desk at night]',
          style: TextStyle(fontSize: 15.5, height: 24 / 15.5),
        ),
      );
      final text = tester.widget<RichText>(find.byType(RichText)).text;
      expect(text.toPlainText(),
          'Paid each time. \u00a0Image\u00a0a desk at night\u00a0');
      final runs = <String, TextStyle>{};
      text.visitChildren((span) {
        if (span is TextSpan && span.text != null && span.style != null) {
          runs[span.text!] = span.style!;
        }
        expect(span, isNot(isA<WidgetSpan>()),
            reason: 'a box lets the label go to the next line without its gap');
        return true;
      });
      final body = runs['a desk at night']!;
      expect(body.fontSize, closeTo(.88 * 15.5, 1e-6));
      expect(body.fontSize! * body.height!, closeTo(24, 1e-6),
          reason: 'a line that holds only the body is as high as the rest');
    });
  });

  group('a list\'s disc', () {
    test('is where a browser hangs it', () {
      // Measured on the reference: 7 across, its left edge 20 before the
      // words of the manuscript and 6 across, 19 before, at the summary's 18.
      final page =
          KitListDisc.of(fontSize: 19, line: 19 * 1.68, serif: true);
      expect((page.size, page.before), (7.0, 20.0));
    });
  });

  group('§31 the wrapping section', () {
    testWidgets('unmounted: the head, then a reserve with nothing in it',
        (tester) async {
      final key = GlobalKey();
      await pumpBoth(
        tester,
        KitReaderSection(
          sectionKey: key,
          n: 2,
          title: 'Speed read',
          mounted: false,
          builder: (_) => const Text('the panel'),
        ),
        size: const Size(390, 800),
      );
      expect(find.text('§ III'), findsOneWidget);
      expect(find.text('the panel'), findsNothing);
      expect(tester.getSize(find.byKey(key)).height, greaterThan(400),
          reason: 'half the window is reserved');
    });

    testWidgets('mounted: the panel under the head, at most 940 wide',
        (tester) async {
      final key = GlobalKey();
      await pumpBoth(
        tester,
        KitReaderSection(
          sectionKey: key,
          n: 0,
          title: 'Summary',
          mounted: true,
          builder: (_) => const SizedBox(width: 2000, height: 10),
        ),
        size: const Size(1600, 900),
      );
      expect(tester.getSize(find.byType(SizedBox).last).width,
          lessThanOrEqualTo(940));
    });
  });

  group('KitSections, mounting on approach', () {
    testWidgets('only the eager ones at first; a scroll or a jump mounts',
        (tester) async {
      final sec = KitSections(['a', 'b', 'c'], eager: ['a']);
      final sc = ScrollController();
      addTearDown(sc.dispose);
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: KitDPage(
            folio: 'F',
            title: 'T',
            sections: sec,
            controller: sc,
            child: ListenableBuilder(
              listenable: sec,
              builder: (context, _) => Column(children: [
                for (final (i, id) in const ['a', 'b', 'c'].indexed)
                  KitReaderSection(
                    sectionKey: sec.keyOf(id),
                    n: i,
                    title: id,
                    mounted: sec.isMounted(id),
                    builder: (_) => SizedBox(
                        height: 1500, child: Text('body $id')),
                  ),
              ]),
            ),
          ),
        ),
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(sec.isMounted('a'), isTrue);
      // b's head is within NEAR of the viewport's foot once a is drawn.
      expect(sec.isMounted('c'), isFalse,
          reason: 'a section far below is a reserve until approached');
      sec.jump('c');
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(sec.isMounted('b'), isTrue, reason: 'a jump mounts what it passes');
      expect(sec.isMounted('c'), isTrue);
      expect(find.text('body c', skipOffstage: false), findsOneWidget);
      expect(sec.current, 'c');
    });
  });

  group('§30 the running head\'s reading-progress rule', () {
    testWidgets('the scroll\'s own fraction, nothing under it', (tester) async {
      final sc = ScrollController();
      addTearDown(sc.dispose);
      tester.view.physicalSize = const Size(390, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(children: [
            SizedBox(height: 2, child: KitReadProgress(controller: sc)),
            Expanded(
              child: SingleChildScrollView(
                controller: sc,
                child: const SizedBox(height: 1600),
              ),
            ),
          ]),
        ),
      ));
      double f() => tester
          .widget<FractionallySizedBox>(find.byKey(const ValueKey('rx-progress')))
          .widthFactor!;
      expect(f(), 0);
      sc.jumpTo(sc.position.maxScrollExtent / 2);
      await tester.pump();
      expect(f(), closeTo(0.5, 0.01));
      sc.jumpTo(sc.position.maxScrollExtent);
      await tester.pump();
      expect(f(), closeTo(1, 0.001));
    });
  });

  group('§35 the Filing form of the chip editor', () {
    testWidgets(
        "on a D page a chip is §35's label with its remove control inside; "
        "the add is the label's height", (tester) async {
      await pumpBoth(
        tester,
        KitDScope(
          child: KitShelfChipEditor(
            label: 'Shelves',
            chips: const [KitShelfChip(_finance)],
            addable: const [],
            onAdd: (_) {},
            onRemove: (_) {},
            onCreate: (_) {},
            removeLabel: (s) => 'Take this source off ${s.title}',
          ),
        ),
      );
      expect(find.byType(KitShelfTag), findsOneWidget);
      expect(find.bySemanticsLabel('Take this source off Finance'),
          findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(KitShelfTag),
          matching: findKitIcon(Icons.close),
        ),
        findsOneWidget,
        reason: 'the remove control is inside the label (web .hx-d .ms-shelf)',
      );
      expect(tester.getSize(find.byType(KitShelfTag)).height, 26);
      expect(find.text('Shelf'), findsOneWidget);
      expect(
        tester.getSize(find.ancestor(
          of: find.text('Shelf'),
          matching: find.byWidgetPredicate(
              (w) => w is Container && w.foregroundDecoration != null),
        ).first).height,
        26,
        reason: "the add control is the label's height (.hx-d .ms-shelf-plus)",
      );
    });

    testWidgets('off a D page it stays the chip', (tester) async {
      await pumpBoth(
        tester,
        KitShelfChipEditor(
          chips: const [KitShelfChip(_finance)],
          addable: const [],
          onAdd: (_) {},
          onRemove: (_) {},
          onCreate: (_) {},
          removeLabel: (s) => 'Take this source off ${s.title}',
        ),
      );
      expect(find.byType(KitShelfTag), findsNothing);
    });
  });

  group('§28 a Settings section reused in the panel', () {
    testWidgets('drops its header and row icon, and its rows go flat',
        (tester) async {
      Widget section() => const Column(children: [
            SectionHeader('Summaries'),
            KitRowList(raised: true, rows: [
              KitSettingRow(
                  icon: Icons.edit_outlined,
                  title: 'Summary style',
                  description: 'How each new source’s summary is written.'),
            ]),
          ]);
      await pumpBoth(tester, section());
      expect(find.text('Summaries'), findsOneWidget);
      expect(findKitIcon(Icons.edit_outlined), findsOneWidget);
      await pumpBoth(tester, KitPanelScope(child: section()));
      expect(find.text('Summaries'), findsNothing,
          reason: "the panel's own label names the group");
      expect(findKitIcon(Icons.edit_outlined), findsNothing);
      expect(find.text('Summary style'), findsOneWidget);
      expect(
          find.byWidgetPredicate((w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).boxShadow != null),
          findsNothing,
          reason: 'no card in the panel');
    });
  });

  group('§29 skeleton lines', () {
    testWidgets('the theme\'s own ink as an overlay — never --surface-sunken',
        (tester) async {
      await pumpBoth(
        tester,
        const SizedBox(width: 300, child: KitSkeletonLines()),
        check: (b) async {
          final t = b == Brightness.dark ? Tokens.dark : Tokens.light;
          final bars = tester
              .widgetList<Container>(find.descendant(
                  of: find.byType(KitSkeletonLines),
                  matching: find.byType(Container)))
              .map((c) => c.decoration)
              .whereType<BoxDecoration>()
              .toList();
          expect(bars, hasLength(3));
          // Set, not swept (2026-12-11): solid ink, no shine travelling it.
          for (final d in bars) {
            expect(d.gradient, isNull);
            expect(d.color, t.hoverStrong);
            expect(d.color, isNot(t.surfaceSunken));
          }
        },
      );
    });
  });

  testWidgets('the wait peek: In this volume in --fg-muted', (tester) async {
    await pumpBoth(tester, const KitPeekWait('In this volume'),
        check: (b) async {
      final t = b == Brightness.dark ? Tokens.dark : Tokens.light;
      expect(tester.widget<Text>(find.text('In this volume')).style!.color,
          t.fgMuted);
    });
  });

  testWidgets('Finish: full-width secondary, its note, its refusal',
      (tester) async {
    var pressed = 0;
    await pumpBoth(
      tester,
      SizedBox(
        width: 300,
        child: KitReaderFinish(
          label: 'Mark finished',
          note: 'Reaching the end marks this for you.',
          error: 'That did not save. Try again.',
          onPressed: () => pressed++,
        ),
      ),
    );
    final button = find.byType(KitButton);
    expect(tester.widget<KitButton>(button).variant, KitButtonVariant.secondary,
        reason: "the page's one brick button is its action");
    expect(tester.getSize(button).width, 300);
    expect(find.byType(KitFailureInline), findsOneWidget);
    await tester.tap(button);
    expect(pressed, 1);
  });
}
