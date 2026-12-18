import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/guide/guide.dart';
import 'package:flutter_app/pages/guide_page.dart';
import 'package:flutter_app/pages/sources/sources_info_sheet.dart';
import 'package:flutter_app/theme/app_colors.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

/// The Guide (`spec/screens/guide.md`, UI-only at 5.118.1; web
/// `tests/contract/guide.test.js`): its words are the contract's file, byte
/// for byte; its types are §33's vocabulary in both directions (a bucket
/// nothing enumerates is a bucket that vanishes); the rail's foot and the
/// router reach it; each type is drawn as its specimen and each special case
/// leads with its Cover lead; *What can I add?* draws from the same file and
/// keeps no copy of its own.

const _contract = '../NoteLetter-contracts/spec/guide.json';
const _local = 'assets/contract/guide.json';

Map<String, dynamic> _json() =>
    jsonDecode(File(_local).readAsStringSync()) as Map<String, dynamic>;

Future<void> _settle(WidgetTester tester, [int frames = 6]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<GoRouter> _pump(
  WidgetTester tester, {
  Size size = const Size(1280, 1800),
  Brightness brightness = Brightness.light,
  String at = '/guide',
  Widget Function(BuildContext)? home,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/guide',
        builder: (_, _) => const Scaffold(body: GuidePage()),
      ),
      GoRoute(
        path: '/add',
        builder: (context, _) =>
            Scaffold(body: Builder(builder: home ?? (_) => const SizedBox())),
      ),
      GoRoute(
        path: '/study/how-it-works',
        builder: (_, _) => const Scaffold(body: Text('study-how')),
      ),
    ],
  );
  await tester.pumpWidget(
    MaterialApp.router(
      theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
      routerConfig: router,
    ),
  );
  await _settle(tester);
  return router;
}

void main() {
  late Guide g;
  setUp(() {
    KitPageTools.instance.reset();
    SharedPreferences.setMockInitialValues({});
    g = Guide.fromJson(_json());
    Guide.prime(g);
  });

  group('the words (spec/guide.json)', () {
    test('the embedded copy is the contract’s, byte for byte', () {
      expect(File(_local).readAsBytesSync(), File(_contract).readAsBytesSync());
    });

    test('pubspec bundles it', () {
      expect(
        File('pubspec.yaml').readAsStringSync(),
        contains('    - assets/contract/\n'),
      );
    });

    test('the types are §33’s vocabulary, both directions', () {
      final guide = {for (final t in g.types) t.type};
      final covers = {...kCovers.keys}..remove('url');
      expect(
        guide.difference(covers),
        isEmpty,
        reason: 'a Guide type with no Cover draws nothing',
      );
      expect(
        covers.difference(guide),
        isEmpty,
        reason: 'a Cover type the Guide never lists vanishes from it',
      );
      expect(g.types.length, guide.length, reason: 'no type twice');
    });

    test('groups, cloths, ways in and sections are closed sets', () {
      expect({for (final x in g.groups) x.id}, {...kGuideGroupCloth.keys});
      for (final t in g.types) {
        expect(kGuideGroupCloth, contains(t.group), reason: t.type);
        expect(['link', 'file', 'note'], contains(t.via), reason: t.type);
      }
      for (final c in kGuideGroupCloth.values) {
        expect(AppColors.shelfColor(c, dark: false), isNotNull, reason: c);
        expect(AppColors.shelfColor(c, dark: true), isNotNull, reason: c);
      }
      expect([for (final s in g.sections) s.id], GuidePage.sectionIds);
      final types = {for (final t in g.types) t.type};
      for (final c in g.cases) {
        expect(types, contains(c.type), reason: c.name);
      }
    });
  });

  group('reached', () {
    test('the router serves /guide with the page', () {
      final src = File('lib/router.dart').readAsStringSync();
      expect(src, contains("path: '/guide',"));
      expect(src, contains('const GuidePage()'));
    });

    test('analytics names it as web does (screen_name guide)', () {
      expect(
        File('lib/services/analytics.dart').readAsStringSync(),
        contains("'/guide': 'guide',"),
      );
    });

    test('the rail’s foot holds the Guide row above the Reader’s card', () {
      final src = File('lib/widgets/sidebar.dart').readAsStringSync();
      final foot = src.indexOf('footer: Column(');
      expect(foot, greaterThan(0));
      final row = src.indexOf("label: 'Guide',", foot);
      final card = src.indexOf('_ReaderCard(route:', foot);
      expect(row, greaterThan(foot));
      expect(card, greaterThan(row), reason: 'the row stands above the card');
      final item = src.substring(row - 120, row + 160);
      expect(item, contains('Icons.book_outlined'));
      expect(item, contains("active: route == '/guide'"));
      expect(item, contains("go('/guide')"));
    });
  });

  group('the page (screens/guide.md §Composition)', () {
    testWidgets('masthead, Contents sheet and the seven numbered heads, in '
        'both themes', (tester) async {
      for (final b in Brightness.values) {
        KitPageTools.instance.reset();
        await _pump(tester, brightness: b);
        expect(find.text(g.title), findsOneWidget);
        expect(find.text(g.stand), findsOneWidget);
        final contents = tester.widget<KitContents>(
          find.byKey(GuidePage.contentsKey),
        );
        expect(
          [for (final i in contents.items) i.label],
          [for (final s in g.sections) s.label],
        );
        final heads = tester
            .widgetList<KitSecHead>(find.byType(KitSecHead))
            .toList();
        expect(
          [for (final h in heads) h.title],
          [for (final s in g.sections) s.label],
        );
        expect([for (final h in heads) h.n], [0, 1, 2, 3, 4, 5, 6]);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });

    testWidgets('every type is its specimen: the Cover, read, titled with '
        'its name, in its group’s cloth, hidden from assistive technology', (
      tester,
    ) async {
      await _pump(tester, size: const Size(1280, 6000));
      final specs = tester
          .widgetList<KitGuideSpecimen>(find.byType(KitGuideSpecimen))
          .toList();
      expect(
        [for (final s in specs) s.type],
        [
          for (final grp in g.groups)
            for (final t in g.types.where((t) => t.group == grp.id)) t.type,
        ],
      );
      for (final s in specs) {
        final t = g.types.firstWhere((t) => t.type == s.type);
        expect((s.name, s.adds, s.reads), (t.name, t.adds, t.reads));
        expect(s.cloth, kGuideGroupCloth[t.group]);
        final cover = tester.widget<KitCover>(
          find.descendant(
            of: find.byWidget(s),
            matching: find.byType(KitCover),
          ),
        );
        expect(cover.doc.type, t.type);
        expect(cover.doc.title, t.name);
        expect(cover.doc.viewCount, 1, reason: 'read: no ribbon');
        expect(cover.shelf, AppColors.shelfColor(s.cloth, dark: false));
      }
      // A group's eyebrow over its specimens, in the file's group order.
      expect(
        tester
            .widgetList<KitGuideGroup>(find.byType(KitGuideGroup))
            .map((e) => e.label),
        [for (final grp in g.groups) grp.label],
      );
      // Two columns at desk width.
      final xs = {
        for (final e in find.byType(KitGuideSpecimen).evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dx.round(),
      };
      expect(xs.length, 2);
    });

    testWidgets('a special case leads with its type’s Cover lead in the '
        'group cloth', (tester) async {
      await _pump(tester, size: const Size(1280, 8000));
      final leads = tester
          .widgetList<KitCoverLead>(find.byType(KitCoverLead))
          .toList();
      expect(
        [for (final l in leads) l.type],
        [for (final c in g.cases) c.type],
      );
      for (final (i, l) in leads.indexed) {
        expect(l.size, KitCoverLeadSize.row);
        expect(
          l.shelf,
          AppColors.shelfColor(g.clothOf(g.cases[i].type!), dark: false),
        );
      }
    });

    testWidgets('the formulas scroll inside themselves; Study’s entry links '
        'How Deep Study Works', (tester) async {
      final router = await _pump(tester, size: const Size(1280, 9000));
      final formulas = [
        for (final a in g.algorithm)
          if (a.formula != null) a.formula!,
      ];
      expect(formulas, hasLength(3));
      expect(
        tester
            .widgetList<KitGuideFormula>(find.byType(KitGuideFormula))
            .map((f) => f.text),
        formulas,
      );
      for (final f in find.byType(KitGuideFormula).evaluate()) {
        expect(
          find.descendant(
            of: find.byWidget(f.widget),
            matching: find.byType(SingleChildScrollView),
          ),
          findsOneWidget,
        );
      }
      await tester.tap(find.text('How Deep Study Works'));
      await _settle(tester);
      expect(router.state.uri.path, '/study/how-it-works');
    });

    testWidgets('a phone: one column, the cover 72, nothing wider than the '
        'screen', (tester) async {
      await _pump(tester, size: const Size(402, 9000));
      final xs = {
        for (final e in find.byType(KitGuideSpecimen).evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dx.round(),
      };
      expect(xs, hasLength(1));
      final cover = find.byType(KitCover).first;
      expect(tester.getSize(cover).width, 72);
      expect(tester.takeException(), isNull, reason: 'no overflow');
    });
  });

  group('What can I add? (screens/guide.md §The info sheet)', () {
    testWidgets('rows and cases are the Guide’s; Read the guide goes there', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        at: '/add',
        size: const Size(1280, 3000),
        home: (context) => TextButton(
          onPressed: () => SourcesInfoSheet.show(context),
          child: const Text('open'),
        ),
      );
      await tester.tap(find.text('open'));
      await _settle(tester, 12);
      final rows = tester
          .widgetList<KitSettingRow>(find.byType(KitSettingRow))
          .toList();
      final link = g.types.where((t) => t.via == 'link').toList();
      final file = g.types.where((t) => t.via == 'file').toList();
      final cases = g.cases.where((c) => c.brief).toList();
      expect(
        [for (final r in rows) r.title],
        [
          for (final t in link) t.name,
          for (final t in file) t.name,
          for (final c in cases) c.name,
        ],
      );
      expect(
        [for (final r in rows) r.description],
        [
          for (final t in link) t.reads,
          for (final t in file) t.reads,
          for (final c in cases) c.text,
        ],
      );
      final leads = [
        for (final r in rows.take(link.length + file.length))
          r.leading! as KitCoverLead,
      ];
      expect(
        [for (final l in leads) l.type],
        [
          for (final t in [...link, ...file]) t.type,
        ],
      );
      expect(find.text('Back to adding'), findsOneWidget);
      await tester.tap(find.text('Read the guide'));
      await _settle(tester, 12);
      expect(router.state.uri.path, '/guide');
      expect(
        find.text('What can I add?'),
        findsNothing,
        reason: 'the sheet closed on its way',
      );
    });

    test('the sheet keeps no copy of its own', () {
      final src = File(
        'lib/pages/sources/sources_info_sheet.dart',
      ).readAsStringSync();
      expect(src, contains('GuideBuilder('));
      for (final t in g.types) {
        expect(src, isNot(contains("'${t.reads}")), reason: t.type);
      }
      for (final stale in [
        'Web articles & blog posts',
        'Audio recordings',
        'Publisher transcripts preferred',
      ]) {
        expect(src, isNot(contains(stale)));
      }
    });
  });
}
