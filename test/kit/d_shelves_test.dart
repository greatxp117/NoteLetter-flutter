// F-143 — Shelves, a shelf and the shelf map in direction D
// (screens/library.md §Composition — Shelves and a shelf, §The shelf map's
// Composition; kit §26–§32, §42; web pages/ShelvesView.jsx, map/MapView.jsx).
//
// Real notifiers over a stubbed FirestoreService, in both themes, at a phone
// (402) and a wide (1280) window: the frames' parts in order, the sheet's
// shelf rows and their running head, the figures that wait for both reads,
// the shelf's settings in the panel and its delete as the sheet's last Also,
// and *Go to a shelf* re-centring the map already drawn.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/models/chunk.dart';
import 'package:flutter_app/shared/document_window.dart';
import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/newsletter.dart';
import 'package:flutter_app/models/newsletter_settings.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/tags/shelf_map_page.dart';
import 'package:flutter_app/pages/tags/shelf_page.dart';
import 'package:flutter_app/pages/tags_page.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/local_flags.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/newsletter_notifier.dart';
import 'package:flutter_app/state/settings_notifier.dart';
import 'package:flutter_app/state/shelf_meaning.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_app/shared/shelf_pick.dart';
import '../support/kit_bar.dart';

final _shelves = [
  Tag.fromJson('cook', {
    'user_id': 'u1',
    'title': 'Recipes',
    'color': 'brick-500',
    'description': 'Cooking, recipes and kitchen technique',
  }),
  Tag.fromJson('bake', {
    'user_id': 'u1',
    'title': 'Baking',
    'color': 'ochre-500',
    'parent_tag_id': 'cook',
  }),
  Tag.fromJson('story', {
    'user_id': 'u1',
    'title': 'Stories',
    'color': 'teal-500',
    'source': 'auto_created',
  }),
];

Document _doc(String id, String title, List<String> tags, {int day = 1}) =>
    Document(
      id: id,
      userId: 'u1',
      title: title,
      type: 'pdf',
      status: DocumentStatus.complete,
      createdAt: DateTime(2026, 7, day).millisecondsSinceEpoch,
      chunkCount: 3,
      wordCount: 700,
      tagIds: tags,
    );

final _docs = [
  _doc('d-pasta', 'Pasta Fundamentals', ['cook'], day: 5),
  _doc('d-bread', 'Bread at Home', ['bake'], day: 2),
  _doc('d-dragon', 'Dragon Story', ['story'], day: 3),
  _doc('d-loose', 'Loose Notes', const [], day: 4),
];

class _Reads extends FirestoreService {
  _Reads({
    this.shelves,
    this.tagsError,
    this.docsError,
    this.tagsOut = false,
    this.tagsLater = false,
  }) : super.stub();
  /// The shelf page's passages read (5.115.0): none.
  @override
  Future<List<Chunk>> listShelfPassages(Iterable<String> shelfIds) async =>
      const [];
  final List<Tag>? shelves;
  final Object? tagsError;
  /// F-206: the documents read refused, on its own.
  final Object? docsError;
  /// F-206: the shelves read still out (it never answers).
  final bool tagsOut;
  /// F-206: the shelves read answers, THEN is refused ([tagsError]).
  final bool tagsLater;
  bool _answeredOnce = false;
  @override
  String? get currentUid => 'u1';
  /// The live archive (round 3) answers what the one-shot read answers.
  @override
  Stream<List<Newsletter>> subscribeNewsletters({int limit = 30}) =>
      Stream.fromFuture(listAllNewsletters(limit: limit));

  @override
  Future<List<Newsletter>> listAllNewsletters({int limit = 30}) async =>
      const [];
  @override
  Stream<List<Document>> subscribeDocuments({int limit = documentWindow}) =>
      docsError != null ? Stream.error(docsError!) : Stream.value(_docs);
  @override
  Stream<List<Tag>> subscribeTags() {
    if (tagsOut) return const Stream.empty();
    // A refusal refuses again: the notifier drops a failed subscription, and
    // the next start() reads anew.
    if (tagsLater && !_answeredOnce) {
      _answeredOnce = true;
      return Stream.multi((c) {
        c.add(shelves ?? _shelves);
        c.addError(tagsError!);
      });
    }
    return tagsError != null
        ? Stream.error(tagsError!)
        : Stream.value(shelves ?? _shelves);
  }
}

class _Settings extends SettingsNotifier {
  @override
  Future<void> loadAll() async {}
  @override
  NewsletterSettings? get newsletter =>
      const NewsletterSettings(enabled: true);
}

/// The shelf map's standfirst, naming [gesture] (Hover or Tap).
String _mapStand(String gesture) =>
    'Every shelf as a place, its volumes the dots inside it. A volume on two '
    'shelves sits between them. $gesture a shelf to see what is on it.';

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  double width = 1280,
  double height = 2400,
  bool dark = false,
  _Reads? reads,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FirestoreService.instance = reads ?? _Reads();
  final letters = NewsletterNotifier();
  await letters.load();
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DocumentsNotifier()),
      ChangeNotifierProvider(create: (_) => TagsNotifier()),
      ChangeNotifierProvider<NewsletterNotifier>.value(value: letters),
      ChangeNotifierProvider<SettingsNotifier>(create: (_) => _Settings()),
    ],
    child: MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      home: Scaffold(body: page),
    ),
  ));
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

Finder _rich(String text) => find.text(text, findRichText: true);

/// `fn_shelf_map` (5.108.0, ADR-301), answered by [reply]; every request
/// kept.
class _MapServer implements HttpClientAdapter {
  (int, Object) Function() reply;
  final List<(RequestOptions, Object?)> sent = [];

  _MapServer(this.reply);

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    Object? body;
    if (requestStream != null) {
      final bytes = <int>[];
      await for (final part in requestStream) {
        bytes.addAll(part);
      }
      final text = utf8.decode(bytes);
      body = text.isEmpty ? null : jsonDecode(text);
    }
    sent.add((options, body));
    final (status, out) = reply();
    return ResponseBody.fromString(jsonEncode(out), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

const _placed = {
  'positions': [
    {'tagId': 'cook', 'x': -0.7, 'y': 0.2},
    {'tagId': 'bake', 'x': -0.6, 'y': 0.3},
    {'tagId': 'story', 'x': 0.8, 'y': -0.5},
  ],
  'shelves': 3,
  'placed': 3,
  'passages': 4,
};

void main() {
  late _MapServer server;
  setUp(() {
    SharedPreferences.setMockInitialValues({LocalFlags.sourceViewKey: 'list'});
    LocalFlags.resetForTest();
    LocalFlags.sourceView.value = 'list';
    ShelfMeaning.clearSession();
    ApiService.instance.tokenProvider = () async => 'test-token';
    server = _MapServer(() => (200, _placed));
    ApiService.instance.httpClientAdapter = server;
  });
  tearDown(FirestoreService.resetInstance);
  tearDown(ApiService.instance.resetTestSeams);

  group('Shelves (/shelves)', () {
    for (final dark in [false, true]) {
      testWidgets('the frame: folio, title, standfirst, New shelf, one column '
          '(${dark ? 'dark' : 'light'})', (tester) async {
        await _pump(tester, const ShelvesPage(), dark: dark);
        expect(find.text('The shelves · 3 shelves · 4 volumes'),
            findsOneWidget);
        expect(find.text('Shelves'), findsOneWidget);
        expect(
            find.text('Group your volumes by subject, project, or year — each '
                'shelf can feed your letter on its own. 4 volumes, shelved.'),
            findsOneWidget);
        expect(KitPageTools.instance.action?.label, 'New shelf');
        expect(KitPageTools.instance.action?.short, 'New shelf');
        expect(KitPageTools.instance.settings, isNull,
            reason: 'Shelves has no settings');
        // One column: the listing is the list of shelves, so no sheet stands
        // beside it, and Suggest shelves is in the listing's head.
        expect(find.byType(KitShelfRow), findsNothing);
        expect(tester.getTopLeft(find.byType(KitShelfCatalogue)).dx,
            tester.getTopLeft(find.text('Shelves')).dx);
        expect(
            find.descendant(
                of: find.byType(KitSectionHead),
                matching: find.widgetWithText(KitHxLink, 'Suggest shelves')),
            findsOneWidget);
        expect(find.text('Suggest shelves'), findsOneWidget);
        // 5.107.0 (ADR-300): the map is the rail action and the column's
        // toggle.
        expect(find.text('The shelf map'), findsNothing);
        expect(find.byType(KitToolButton), findsOneWidget);
        expect(find.text('Shelf map'), findsOneWidget);
        // The column: On the shelves with the shelves' toggle, then §42's
        // catalogue.
        expect(find.text('On the shelves'), findsOneWidget);
        expect(find.byType(KitShelvesViewToggle), findsOneWidget);
        expect(find.byType(KitViewToggle), findsNothing);
        expect(find.text('Map'), findsOneWidget);
        expect(find.byType(KitShelfCatalogue), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a phone: the bar\'s line names the shelf in view, i of N; '
        'choosing a shelf moves the page and folds it', (tester) async {
      await _pump(tester, const ShelvesPage(), width: 402, height: 874);
      expect(find.byType(KitPhoneBar), findsOneWidget);
      await showBarLine(tester);
      expect(_rich('1 of 3'), findsOneWidget);
      // Drop the sheet (unless showing the line did), choose Stories.
      if (find.byKey(const ValueKey('shelves-sheet-story')).hitTestable()
          .evaluate().isEmpty) {
        await tester.tap(_rich('1 of 3'));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 600));
      // The sheet: the top-level shelves, then Unshelved; never a sub-shelf.
      // Suggest shelves is its, and not in the listing's head as well.
      for (final id in ['cook', 'story', '_un']) {
        expect(find.byKey(ValueKey('shelves-sheet-$id')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('shelves-sheet-bake')), findsNothing);
      expect(find.widgetWithText(KitAlsoButton, 'Suggest shelves'),
          findsOneWidget);
      expect(find.widgetWithText(KitHxLink, 'Suggest shelves'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('shelves-sheet-story')));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(_rich('1 of 3'), findsNothing,
          reason: 'the page moved on from Recipes to the shelf chosen (or '
              'past it, at the end of the scroll)');
      expect(tester.takeException(), isNull);
    });

    testWidgets('while a read is out every figure is the dash and nothing is '
        'drawn as empty', (tester) async {
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FirestoreService.instance = _Reads();
      // No snapshot yet: the notifiers are never started.
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<DocumentsNotifier>(create: (_) => _Unread()),
          ChangeNotifierProvider<TagsNotifier>(create: (_) => _UnreadTags()),
          ChangeNotifierProvider<SettingsNotifier>(create: (_) => _Settings()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: ShelvesPage()),
        ),
      ));
      await tester.pump();
      expect(find.text('The shelves · — shelves · — volumes'),
          findsOneWidget);
      expect(find.text('No shelves yet'), findsNothing);
      expect(find.text('None yet.'), findsNothing);
      expect(find.byType(KitSkeletonLines), findsWidgets);
    });

    testWidgets('a refused read says so in the listing\'s place, never No '
        'shelves yet', (tester) async {
      await _pump(tester, const ShelvesPage(),
          reads: _Reads(tagsError: 'Missing or insufficient permissions.'));
      // The shelves read alone was refused: it is the read named (kit §14.3,
      // F-206), never the library the documents read answered.
      expect(find.textContaining('Your shelves could not be read — '),
          findsOneWidget);
      expect(find.textContaining('Your library could not be read'),
          findsNothing);
      expect(find.text('No shelves yet'), findsNothing);
      expect(find.text('The shelves · — shelves · — volumes'),
          findsOneWidget);
    });

    testWidgets('No shelves yet: the §37 empty state and its offers',
        (tester) async {
      await _pump(tester, const ShelvesPage(),
          reads: _Reads(shelves: const []));
      expect(find.text('No shelves yet'), findsOneWidget);
      expect(find.text('Make your first shelf'), findsOneWidget);
      expect(find.text('Have NoteLetter suggest shelves from your library'),
          findsOneWidget,
          reason: 'only with complete volumes — there are four');
      expect(find.text('Shelf map'), findsNothing,
          reason: 'only with shelves');
      expect(find.byType(KitShelvesViewToggle), findsNothing,
          reason: 'only with shelves');
    });

    testWidgets('No shelves yet on a phone: the sheet says None yet.',
        (tester) async {
      await _pump(tester, const ShelvesPage(),
          width: 402, height: 874, reads: _Reads(shelves: const []));
      await dropSheet(tester);
      expect(find.text('None yet.'), findsOneWidget);
    });
  });

  group('A shelf (/shelves/{id})', () {
    for (final dark in [false, true]) {
      testWidgets('the frame: crumb, folio, Ask this shelf, Edit shelf, '
          'the sheet in order (${dark ? 'dark' : 'light'})', (tester) async {
        await _pump(tester, const ShelfPage(shelfId: 'bake'), dark: dark);
        // The crumb: All shelves, then the ancestors, outermost first.
        expect(find.text('All shelves'), findsOneWidget);
        expect(find.text('Recipes'), findsOneWidget);
        expect(find.text('Shelf · 1 volume · 700 words'),
            findsOneWidget);
        expect(find.text('Baking'), findsWidgets);
        expect(KitPageTools.instance.action?.label, 'Ask this shelf');
        expect(KitPageTools.instance.action?.short, 'Ask shelf');
        expect(KitPageTools.instance.settings?.label, 'Edit shelf');
        // The sheet: the mark, Order, Sub-shelves, The shelf, Also — in
        // that order down the card.
        final order = [
          find.byKey(const ValueKey('shelf-identity')),
          find.text('Order'),
          find.text('Sub-shelves'),
          find.text('The shelf'),
          find.text('Also'),
        ];
        for (var i = 1; i < order.length; i++) {
          expect(tester.getTopLeft(order[i]).dy,
              greaterThan(tester.getTopLeft(order[i - 1]).dy));
        }
        expect(find.text('New sub-shelf'), findsOneWidget);
        // What changes the shelf is Edit shelf, all of it (2026-12-23).
        expect([
          for (final b in tester
              .widgetList<KitAlsoButton>(find.byType(KitAlsoButton)))
            b.label,
        ], ['Edit shelf', 'See on map']);
        expect(find.text('The volumes'), findsOneWidget);
        expect(find.text('Bread at Home'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('auto-created reads in the folio and the mark', (tester) async {
      await _pump(tester, const ShelfPage(shelfId: 'story'));
      expect(find.text('Shelf · auto-created · 1 volume · 700 '
              'words'),
          findsOneWidget);
      expect(find.text('Shelf · auto-created'), findsOneWidget,
          reason: 'the mark\'s kicker');
    });

    testWidgets('the subtree is the page: Recipes counts Baking\'s volume, '
        'and Order re-sorts it', (tester) async {
      await _pump(tester, const ShelfPage(shelfId: 'cook'));
      expect(find.text('Shelf · 2 volumes · 1,400 words'),
          findsOneWidget);
      double y(String t) => tester.getTopLeft(find.text(t)).dy;
      // Recent first: Pasta (Jul 5) above Bread (Jul 2).
      expect(y('Pasta Fundamentals'), lessThan(y('Bread at Home')));
      await tester.tap(find.text('A–Z'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(y('Bread at Home'), lessThan(y('Pasta Fundamentals')),
          reason: 'A–Z files Bread under B, before Pasta under P');
      // The sub-shelf row carries its rolled-up count and opens nothing here.
      expect(find.byKey(const ValueKey('sub-shelf-bake')), findsOneWidget);
    });

    testWidgets('Edit shelf wider than 1024 is the panel, everything that '
        'changes a shelf in the sheet\'s order', (tester) async {
      await _pump(tester, const ShelfPage(shelfId: 'cook'));
      // The sheet's own row opens it too.
      await tester.tap(find.text('Edit shelf'));
      await tester.pumpAndSettle();
      final panel = find.byType(KitSettingsPanel);
      expect(panel, findsOneWidget);
      double y(String t) => tester
          .getTopLeft(find.descendant(of: panel, matching: find.text(t)))
          .dy;
      const order = [
        'Name', 'Description', 'Color', 'Inside', 'Sub-shelves', //
        'Baking', 'New sub-shelf', 'In your letter', 'Feed today’s letter',
        'Also', 'Find sources for this shelf', 'Delete shelf',
      ];
      for (var i = 1; i < order.length; i++) {
        expect(y(order[i]), greaterThan(y(order[i - 1])), reason: order[i]);
      }
      expect(find.text('Split this shelf'), findsNothing,
          reason: 'only at five volumes filed directly');
      expect(find.text('Save'), findsNothing,
          reason: 'the panel\'s controls write themselves');
      expect(tester.takeException(), isNull);
    });

    testWidgets('loading is the skeleton frame, never Shelf Not Found',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<DocumentsNotifier>(create: (_) => _Unread()),
          ChangeNotifierProvider<TagsNotifier>(create: (_) => _UnreadTags()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: ShelfPage(shelfId: 'cook')),
        ),
      ));
      await tester.pump();
      expect(find.text('Shelf Not Found'), findsNothing);
      expect(find.text('All shelves'), findsOneWidget);
      expect(find.text('Shelf'), findsOneWidget);
      expect(find.byType(KitSkeletonLines), findsWidgets);
    });

    testWidgets('a sub-shelf opened in place carries nothing of the shelf '
        'left: its order, its name in the field', (tester) async {
      // The router hands the SAME State a new shelfId when a crumb or a
      // sub-shelf opens another shelf (web keys ShelfDetail by id).
      final id = ValueNotifier('cook');
      await _pump(
        tester,
        ValueListenableBuilder<String>(
          valueListenable: id,
          builder: (_, v, _) => ShelfPage(shelfId: v),
        ),
      );
      await tester.tap(find.text('A–Z'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(KitPageTools.instance.openSettings(), isTrue);
      await tester.pump();
      String field() => tester
          .widget<TextField>(find
              .descendant(
                  of: find.byType(KitTextField),
                  matching: find.byType(TextField))
              .first) // Name, then Description
          .controller!
          .text;
      expect(field(), 'Recipes');
      expect(tester.widget<KitLibOrder>(find.byType(KitLibOrder)).value,
          'title');

      id.value = 'bake';
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(tester.widget<KitLibOrder>(find.byType(KitLibOrder)).value,
          'recent', reason: 'the order chosen on Recipes stayed on Baking');
      if (!KitPageTools.instance.settings!.open) {
        KitPageTools.instance.openSettings();
        await tester.pump();
      }
      expect(field(), 'Baking',
          reason: 'a blur would have renamed Baking to the name left');
    });

    testWidgets('a phone: the bar\'s line is the mark, the name and the count, '
        'and never the order (Xavier 2026-12-25: "It cuts off the title")', (tester) async {
      await _pump(tester, const ShelfPage(shelfId: 'cook'),
          width: 402, height: 874);
      await showBarLine(tester);
      final head = barLine;
      expect(head, findsOneWidget);
      final peek = tester.widget<KitLibPeek>(
          find.descendant(of: head, matching: find.byType(KitLibPeek)));
      expect(peek.title, 'Recipes');
      expect(peek.meta, isNull);
      expect(peek.count, '2');
      expect(peek.mark, isA<KitShelfMark>());
      expect(find.descendant(of: head, matching: find.text('Recent')),
          findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('The shelf map (/shelves/map)', () {
    // Kit §24, screens/library.md (2026-12-14): the standfirst names the
    // gesture this pointer has, by the inspector's rule — Hover only with a
    // mouse on a window wider than a phone. It said Hover on every phone.
    // Mutants: the standfirst back to its one Hover sentence — red on the
    // three Tap cases; KitMapGesture without its width test — red on the
    // mouse on a phone-width window.
    for (final (name, width, mouse, says) in [
      ('a finger on a tablet', 1180.0, false, 'Tap'),
      ('a finger on a phone', 390.0, false, 'Tap'),
      ('a mouse on a phone-width window', 600.0, true, 'Tap'),
      ('a mouse on a desktop window', 1280.0, true, 'Hover'),
    ]) {
      testWidgets('the standfirst and the inspector name one gesture: $name',
          (tester) async {
        TestGesture? pointer;
        if (mouse) {
          pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
          await pointer.addPointer(location: const Offset(1, 1));
        }
        await _pump(tester, const ShelfMapPage(), width: width, height: 1600);
        await tester.pump(const Duration(milliseconds: 50)); // the call lands
        expect(find.text(_mapStand(says)), findsOneWidget);
        expect(find.text(_mapStand(says == 'Hover' ? 'Tap' : 'Hover')),
            findsNothing);
        final hint =
            tester.widget<Text>(find.byKey(const Key('relmap-help'))).data!;
        expect(hint, startsWith('$says a shelf to see what is on it'));
        await pointer?.removePointer();
      });
    }

    // Kit §29 (5.60.0, ADR-214; web sheet-way-back.test.js §the map's sheet):
    // what picks what the page shows comes before the figures about it.
    // Mutant: the Figures back above the list — red.
    testWidgets('the list that picks a shelf leads, then the figures, then Also',
        (tester) async {
      await _pump(tester, const ShelfMapPage(), height: 1600);
      double y(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(y('Go to a shelf'), lessThan(y('On the map')));
      expect(y('On the map'), lessThan(y('Also')));
      await tester.pump(const Duration(milliseconds: 50)); // the call lands
    });

    // `.rm-stage`: between a phone and a computer the map is what the window
    // leaves it under the bar, never less than 440.
    for (final (width, height, map) in [
      (390.0, 844.0, 844 * 0.7),
      (820.0, 1180.0, 1180.0 - 196),
      (820.0, 600.0, 440.0),
      (1180.0, 820.0, 820.0 - 120),
    ]) {
      testWidgets('the map is $map tall in a window of $width by $height',
          (tester) async {
        await _pump(tester, const ShelfMapPage(), width: width, height: height);
        await tester.pump(const Duration(milliseconds: 50)); // the call lands
        expect(
            tester
                .getSize(find.byType(KitRelationshipMap, skipOffstage: false))
                .height,
            closeTo(map, 0.5));
      });
    }

    testWidgets('with nothing read yet there is no list, and the figures draw '
        'the dash', (tester) async {
      await _pump(tester, const ShelfMapPage(),
          height: 1600, reads: _Reads(tagsError: Exception('denied')));
      expect(find.text('Go to a shelf'), findsNothing);
      expect(find.text('On the map'), findsOneWidget);
      expect(find.text('Also'), findsOneWidget);
      expect(find.text('—'), findsWidgets);
    });

    testWidgets('the frame, the figures, Go to a shelf in tree order; a pick '
        're-centres the map already drawn', (tester) async {
      await _pump(tester, const ShelfMapPage(), height: 1600);
      expect(find.text('All shelves'), findsNWidgets(2),
          reason: 'the way back over the title, and the sheet\'s Also');
      expect(find.text('Shelf map · 3 shelves'), findsOneWidget);
      expect(find.text('The Shelf Map'), findsOneWidget);
      expect(KitPageTools.instance.action, isNull);
      expect(KitPageTools.instance.settings, isNull);
      expect(find.text('On the map'), findsOneWidget);
      expect(find.text('Go to a shelf'), findsOneWidget);
      // Figures: Shared where Links stood until 5.107.0 (ADR-300).
      expect(find.text('Shared'), findsOneWidget);
      expect(find.text('Links'), findsNothing);
      // No mouse in a test: the standfirst names the tap (kit §24's rule).
      expect(find.text(_mapStand('Tap')), findsOneWidget);
      // The column: On the shelves, the shelves' toggle with Map on.
      expect(find.text('On the shelves'), findsOneWidget);
      expect(
          tester
              .widget<KitShelvesViewToggle>(find.byType(KitShelvesViewToggle))
              .map,
          isTrue);
      // Tree order: Recipes, then Baking under it, then Stories.
      double y(String id) =>
          tester.getTopLeft(find.byKey(ValueKey('map-go-$id'))).dy;
      expect(y('cook'), lessThan(y('bake')));
      expect(y('bake'), lessThan(y('story')));
      int n() => tester
          .widget<KitRelationshipMap>(find.byType(KitRelationshipMap))
          .focusN;
      expect(n(), 0);
      await tester.tap(find.byKey(const ValueKey('map-go-story')));
      await tester.pump();
      expect(n(), 1);
      expect(
          tester
              .widget<KitRelationshipMap>(find.byType(KitRelationshipMap))
              .focusKey,
          'shelf:story');
      // The same shelf again centres it again.
      await tester.tap(find.byKey(const ValueKey('map-go-story')));
      await tester.pump();
      expect(n(), 2);
      await tester.pump(const Duration(milliseconds: 50)); // the call lands
      expect(tester.takeException(), isNull);
    });

    // 5.108.0 (ADR-301; web shelfMeaning.js): fn_shelf_map's points seed the
    // field, asked once per session per set of shelves.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    KitRelationshipMap map(WidgetTester tester) =>
        tester.widget<KitRelationshipMap>(find.byType(KitRelationshipMap));

    testWidgets('by meaning: asked once with no fields, the points handed to '
        'the map, the legend says so; coming back asks nothing', (
      tester,
    ) async {
      await _pump(tester, const ShelfMapPage(), height: 1600);
      await settle(tester);
      expect(server.sent, hasLength(1));
      expect(server.sent.single.$1.path, endsWith('/fn_shelf_map'));
      expect(server.sent.single.$1.method, 'POST');
      expect(server.sent.single.$2, <String, dynamic>{});
      expect(map(tester).arranging, 'ok');
      expect(map(tester).meaning, {
        'cook': (-0.7, 0.2),
        'bake': (-0.6, 0.3),
        'story': (0.8, -0.5),
      });
      expect(find.text('Placed by meaning'), findsOneWidget);
      expect(find.textContaining('could not be read'), findsNothing);

      // The same set again — the map left and opened anew — is the session's.
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, const ShelfMapPage(), height: 1600);
      await settle(tester);
      expect(server.sent, hasLength(1));
      expect(map(tester).arranging, 'ok');
      expect(tester.takeException(), isNull);
    });

    testWidgets('refused: the map stays by size under the §14.1 block, whose '
        'Try again asks again', (tester) async {
      server.reply = () => (
            500,
            {
              'error': 'The shelf map could not be computed.',
              'error_code': 'INTERNAL',
              'request_id': 'req-123',
            },
          );
      await _pump(tester, const ShelfMapPage(), height: 1600);
      await settle(tester);
      expect(
          find.text('The shelves are drawn by size — their meaning could not '
              'be read.'),
          findsOneWidget);
      expect(find.text('The shelf map could not be computed.'),
          findsOneWidget);
      expect(map(tester).meaning, isNull);
      expect(map(tester).arranging, 'failed');
      // The block stands between the section head and the map.
      double y(Finder f) => tester.getTopLeft(f).dy;
      expect(y(find.text('On the shelves')),
          lessThan(y(find.byType(KitFailureBlock))));
      expect(y(find.byType(KitFailureBlock)),
          lessThan(y(find.byType(KitRelationshipMap))));

      server.reply = () => (200, _placed);
      await tester.ensureVisible(find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(server.sent, hasLength(2));
      expect(find.byType(KitFailureBlock), findsNothing);
      expect(map(tester).arranging, 'ok');
      expect(tester.takeException(), isNull);
    });

    testWidgets('one shelf: nothing to arrange, no call, no legend entry', (
      tester,
    ) async {
      await _pump(tester, const ShelfMapPage(),
          height: 1600, reads: _Reads(shelves: [_shelves.last]));
      await settle(tester);
      expect(server.sent, isEmpty);
      expect(map(tester).arranging, 'none');
      expect(find.text('Placing by meaning…'), findsNothing);
      expect(find.text('Placed by meaning'), findsNothing);
    });
  });

  group("kit §32: the shelves' toggle (5.107.0, ADR-300)", () {
    Future<void> pumpToggle(WidgetTester tester, Widget toggle) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: Center(child: toggle)),
      ));
      await tester.pump();
    }

    testWidgets('on the index: Map opens the map and stores nothing; Grid '
        'is the stored choice', (tester) async {
      var opened = 0;
      await pumpToggle(
          tester, KitShelvesViewToggle(onMap: () => opened++));
      await tester.tap(find.text('Map'));
      await tester.pump();
      expect(opened, 1);
      expect(LocalFlags.sourceView.value, 'list',
          reason: 'Map is a page, never a value of nl-source-view');
      await tester.tap(find.text('Grid'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(LocalFlags.sourceView.value, 'grid');
      expect(opened, 1);
    });

    testWidgets('on the map: Map is on; Grid writes the choice, then returns '
        'to the index', (tester) async {
      var left = 0;
      final order = <String>[];
      LocalFlags.sourceView.addListener(() => order.add('stored'));
      await pumpToggle(
          tester,
          KitShelvesViewToggle(
            map: true,
            onMap: () {},
            onLeave: () {
              left++;
              order.add('left');
            },
          ));
      expect(
          tester
              .widget<KitSlideSwitch<String>>(
                  find.byType(KitSlideSwitch<String>))
              .value,
          'map');
      await tester.tap(find.text('Grid'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(LocalFlags.sourceView.value, 'grid');
      expect(left, 1);
      expect(order, ['stored', 'left'], reason: 'write before you move');
    });
  });

  // F-206 (kit §14.3, *the naming line names the read that was refused*;
  // web 02e4341): each screen stands on the documents read and the shelves
  // read, and said the documents read's sentence for either.
  group('The read that was refused is the read named (F-206)', () {
    const denied = 'Missing or insufficient permissions.';

    test('the rule: the documents read whenever it was refused', () {
      expect(refusedRead(null, null), isNull);
      expect(refusedRead('a', null), LibraryRead.documents);
      expect(refusedRead('a', 'b'), LibraryRead.documents);
      expect(refusedRead(null, 'b'), LibraryRead.shelves);
      expect(libraryReadLine(null, 'b', 'Your sources could not be read'),
          'Your shelves could not be read — b');
      expect(libraryReadLine('a', 'b', 'Your sources could not be read'),
          'Your sources could not be read — a');
      expect(libraryReadSentence(null, 'b', 'Your sources could not be read.'),
          'Your shelves could not be read.');
      expect(libraryReadSentence('a', null, 'Your sources could not be read.'),
          'Your sources could not be read.');
      expect(libraryReadLine(null, null, 'x'), isNull);
    });

    testWidgets('the Shelves index, the documents read refused: the library',
        (tester) async {
      await _pump(tester, const ShelvesPage(),
          reads: _Reads(docsError: StateError(denied)));
      expect(find.textContaining('Your library could not be read — '),
          findsOneWidget);
      expect(find.textContaining('Your shelves could not be read'),
          findsNothing);
    });

    testWidgets('a shelf, the documents read refused with the shelf drawn: '
        'the sources line under its masthead, never the shelf', (tester) async {
      await _pump(tester, const ShelfPage(shelfId: 'cook'),
          reads: _Reads(docsError: StateError(denied)));
      expect(find.text('Recipes'), findsWidgets);
      expect(find.textContaining('Your sources could not be read — '),
          findsOneWidget);
      expect(find.textContaining('This shelf could not be read'),
          findsNothing);
    });

    testWidgets('a shelf, the shelves read refused after it was drawn: the '
        'shelves line', (tester) async {
      await _pump(tester, const ShelfPage(shelfId: 'cook'),
          reads: _Reads(tagsError: StateError(denied), tagsLater: true));
      expect(find.textContaining('Your shelves could not be read — '),
          findsOneWidget);
      expect(find.textContaining('This shelf could not be read'),
          findsNothing);
    });

    testWidgets('a shelf, the shelves read refused before: Shelf, and This '
        'shelf could not be read.', (tester) async {
      await _pump(tester, const ShelfPage(shelfId: 'cook'),
          reads: _Reads(tagsError: StateError(denied)));
      expect(find.text('This shelf could not be read.'), findsOneWidget);
      expect(find.text('Shelf Not Found'), findsNothing);
    });

    testWidgets('a shelf, the documents read refused and the shelves read '
        'answered without it: Shelf Not Found', (tester) async {
      await _pump(tester, const ShelfPage(shelfId: 'gone'),
          reads: _Reads(docsError: StateError(denied)));
      expect(find.text('Shelf Not Found'), findsOneWidget);
      expect(find.text('This shelf could not be read.'), findsNothing);
    });

    testWidgets('a shelf, the documents read refused and the shelves read '
        'still out: the skeleton, claiming nothing', (tester) async {
      await _pump(tester, const ShelfPage(shelfId: 'cook'),
          reads: _Reads(docsError: StateError(denied), tagsOut: true));
      expect(find.byType(KitSkeletonLines), findsWidgets);
      expect(find.text('Shelf Not Found'), findsNothing);
      expect(find.textContaining('could not be read'), findsNothing);
    });

    testWidgets('the map, the documents read refused: the sources', (
      tester,
    ) async {
      await _pump(tester, const ShelfMapPage(),
          height: 1600, reads: _Reads(docsError: StateError(denied)));
      expect(find.text('Your sources could not be read.'), findsOneWidget);
      expect(find.text('Your shelves could not be read.'), findsNothing);
    });

    testWidgets('the map, the shelves read refused: the shelves', (
      tester,
    ) async {
      await _pump(tester, const ShelfMapPage(),
          height: 1600, reads: _Reads(tagsError: StateError(denied)));
      expect(find.text('Your shelves could not be read.'), findsOneWidget);
      expect(find.text('Your sources could not be read.'), findsNothing);
    });

  });

  group('kit §42: the catalog\'s columns', () {
    // `repeat(auto-fit, minmax(min(100%, 320px), 1fr))`, 48 apart.
    for (final (shelves, width, columns) in [
      (2, 1160.0, 2),
      (3, 1160.0, 3),
      (4, 1160.0, 3),
      (3, 764.0, 2),
      (3, 354.0, 1),
    ]) {
      testWidgets('$shelves shelves in $width stand in $columns, and share all '
          'of it', (tester) async {
        tester.view.physicalSize = Size(width, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: KitShelfCatalogue(
                nodes: kitShelfModel([
                  for (var i = 0; i < shelves; i++)
                    Tag.fromJson('s$i', {'user_id': 'u1', 'title': 'Shelf $i'}),
                ], [
                  for (var i = 0; i < shelves; i++)
                    _doc('v$i', 'Volume $i', ['s$i']),
                ]).roots,
                letterOn: false,
                actions: KitShelfActions(onOpenShelf: (_) {}),
              ),
            ),
          ),
        ));
        final at = [
          for (var i = 0; i < shelves; i++)
            tester.getRect(find.byKey(ValueKey('cat-s$i'))),
        ];
        final first = at.where((r) => (r.top - at.first.top).abs() < 1);
        expect(first, hasLength(columns));
        final each = (width - 48 * (columns - 1)) / columns;
        for (final r in at) {
          expect(r.width, closeTo(each, 0.5));
        }
      });
    }
  });

  group('kit: the shelf row and the mark', () {
    testWidgets('in a dropped sheet the rows wrap as words, from the page\'s '
        'own margin', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: KitSheetScope(
              lines: true,
              dock: true,
              child: KitShelfRows(children: [
                for (final s in ['Recipes', 'Baking', 'Stories'])
                  KitShelfRow(
                      title: s,
                      color: Colors.red,
                      count: '2',
                      on: s == 'Recipes',
                      onTap: () {}),
              ]),
            ),
          ),
        ),
      ));
      final marks = find.byType(KitShelfMark);
      expect(tester.getTopLeft(marks.first).dx, 20);
      double y(String s) => tester.getCenter(find.text(s)).dy;
      expect(y('Baking'), y('Recipes'), reason: 'on one line');
      expect(tester.getTopLeft(marks.at(1)).dx,
          greaterThan(tester.getTopRight(find.text('Recipes')).dx));
    });

    testWidgets('the current row carries the dot; a facet\'s chosen row is '
        'inert; New sub-shelf has no swatch and no count', (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: KitShelfRows(children: [
              KitShelfRow(
                  title: 'Recipes',
                  count: '2',
                  on: true,
                  chosenInert: true,
                  onTap: () => taps++),
              KitShelfRow(title: 'Baking', count: '1', sub: true, onTap: () {}),
              KitShelfRow.create(title: 'New sub-shelf', onTap: () {}),
            ]),
          ),
        ),
      ));
      await tester.tap(find.text('Recipes'));
      expect(taps, 0, reason: 'pressing the chosen facet row does nothing');
      expect(find.byType(KitShelfMark), findsNWidgets(2));
      // A sub-shelf is as upright as its shelf, and stands 18 in from it.
      final sub = tester.widget<Text>(find.text('Baking'));
      expect(sub.style?.fontStyle, isNot(FontStyle.italic));
      double x(String t) => tester.getTopLeft(find.text(t)).dx;
      expect(x('Baking') - x('Recipes'), 18);
    });

    testWidgets('the mark: four spines, 22 tall at most, 5 wide',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Center(child: KitShelfSpines(Colors.red)),
      ));
      final spines = find.descendant(
          of: find.byType(KitShelfSpines), matching: find.byType(Container));
      expect(spines, findsNWidgets(4));
      for (final e in spines.evaluate()) {
        final s = (e.renderObject! as RenderBox).size;
        expect(s.width, 5);
        expect(s.height, lessThanOrEqualTo(22));
      }
    });
  });
}

class _Unread extends DocumentsNotifier {
  @override
  void start() {}
}

class _UnreadTags extends TagsNotifier {
  @override
  void start() {}
}
