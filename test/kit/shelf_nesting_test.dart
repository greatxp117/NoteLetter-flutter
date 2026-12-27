// Nested shelves on the screens (contract 5.28.0, ADR-185, INV-33;
// library.md §Nested shelves): the index lists top-level shelves holding
// their subtree; a shelf page carries its breadcrumb, its Sub-shelves row,
// the subtree's volumes and an inherited letter mode said as inherited.
// The rule itself is test/contract/shelf_tree_test.dart's.
library;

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
import 'package:flutter_app/pages/tags/shelf_page.dart';
import 'package:flutter_app/pages/tags_page.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/newsletter_notifier.dart';
import 'package:flutter_app/state/settings_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/kit_bar.dart';

final _shelves = [
  Tag.fromJson('cat', {'user_id': 'u1', 'title': 'Catholic', 'letter_mode': 'muted'}),
  Tag.fromJson('mary', {'user_id': 'u1', 'title': 'Mary', 'parent_tag_id': 'cat'}),
  Tag.fromJson('app', {'user_id': 'u1', 'title': 'Apparitions', 'parent_tag_id': 'mary'}),
  Tag.fromJson('kit', {'user_id': 'u1', 'title': 'Kitchen'}),
];

Document _doc(String id, List<String> tags) => Document(
    id: id,
    userId: 'u1',
    title: 'On $id',
    type: 'pdf',
    status: DocumentStatus.complete,
    createdAt: 1757000000000,
    chunkCount: 2,
    wordCount: 300,
    tagIds: tags);

class _Reads extends FirestoreService {
  _Reads() : super.stub();
  /// The shelf page's passages read (5.115.0): none.
  @override
  Future<List<Chunk>> listShelfPassages(Iterable<String> shelfIds) async =>
      const [];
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
      Stream.value([
        _doc('d-cat', ['cat']),
        _doc('d-mary', ['mary']),
        _doc('d-app', ['app']),
        _doc('d-kit', ['kit']),
      ]);
  @override
  Stream<List<Tag>> subscribeTags() => Stream.value(_shelves);
}

class _Settings extends SettingsNotifier {
  @override
  Future<void> loadAll() async {}
  @override
  NewsletterSettings? get newsletter => const NewsletterSettings(enabled: true);
}

Future<void> _pump(WidgetTester tester, Widget page,
    {double width = 1200}) async {
  tester.view.physicalSize = Size(width, 3600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FirestoreService.instance = _Reads();
  final letters = NewsletterNotifier();
  await letters.load();
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DocumentsNotifier()),
      ChangeNotifierProvider(create: (_) => TagsNotifier()),
      ChangeNotifierProvider<NewsletterNotifier>.value(value: letters),
      ChangeNotifierProvider<SettingsNotifier>(create: (_) => _Settings()),
    ],
    child: MaterialApp(theme: AppTheme.light, home: Scaffold(body: page)),
  ));
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(FirestoreService.resetInstance);

  testWidgets('the index lists top-level shelves, each holding its subtree',
      (tester) async {
    await _pump(tester, const ShelvesPage());
    // A card for each top-level shelf, its sub-shelves labels on it.
    expect(find.byKey(const ValueKey('cvs-cat')), findsOneWidget);
    expect(find.byKey(const ValueKey('cvs-kit')), findsOneWidget);
    expect(find.byKey(const ValueKey('cvs-mary')), findsNothing);
    expect(find.byKey(const ValueKey('cvs-app')), findsNothing);
    // §42: Catholic holds its own volume, Mary's and Apparitions': 3, once
    // each.
    expect(find.textContaining('3 volumes · 900 words'), findsOneWidget);
    expect(find.textContaining('1 volume · 300 words'), findsOneWidget);
    // So does the list a phone's bar drops.
    await _pump(tester, const ShelvesPage(), width: 402);
    await dropSheet(tester);
    expect(find.byKey(const ValueKey('shelves-sheet-cat')), findsOneWidget);
    expect(find.byKey(const ValueKey('shelves-sheet-kit')), findsOneWidget);
    expect(find.byKey(const ValueKey('shelves-sheet-mary')), findsNothing);
    expect(find.byKey(const ValueKey('shelves-sheet-app')), findsNothing);
  });

  testWidgets('a sub-shelf page: crumb, Sub-shelves, subtree volumes',
      (tester) async {
    // The test font sets every letter an em wide, so the crumb needs more room
    // than it does in the app before the toolbar beside it can stand.
    await _pump(tester, const ShelfPage(shelfId: 'mary'), width: 1400);
    // The crumb: All shelves, then each ancestor, outermost first.
    expect(find.text('All shelves'), findsOneWidget);
    expect(find.text('Catholic'), findsOneWidget);
    // The sheet's Sub-shelves: the direct children, then New sub-shelf.
    expect(find.text('Sub-shelves'), findsOneWidget);
    expect(find.byKey(const ValueKey('sub-shelf-app')), findsOneWidget);
    expect(find.text('New sub-shelf'), findsOneWidget);
    expect(find.text('The volumes'), findsOneWidget);
    expect(find.text('On d-app'), findsOneWidget);
    expect(find.text('On d-mary'), findsOneWidget);
    expect(find.text('On d-cat'), findsNothing); // the scope runs down
  });

  testWidgets('an inherited letter mode is said as inherited', (tester) async {
    await _pump(tester, const ShelfPage(shelfId: 'app'));
    expect(KitPageTools.instance.openSettings(), isTrue);
    await tester.pump();
    expect(
        find.text('This shelf is muted — passages only on muted shelves '
            'stay out of your letter. Muted by Catholic.'),
        findsOneWidget);
    // It has no mode of its own, so there is nothing to clear.
    expect(find.text('Use the parent’s setting'), findsNothing);
  });
}
