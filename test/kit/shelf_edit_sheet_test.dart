// screens/library.md §Editing a shelf. Xavier, 2026-12-22: "we need to rethink
// how we edit the shelves, and there needs to be the ability to add a
// description, at least on mobile." One sheet, one Save, one fn_update_tag
// that carries only what changed. And the next day: "the subshelf stuff and the
// other shelf options are separate, which makes them hard to find" — so the
// sheet also holds the sub-shelves, finding sources, the split and the delete.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/tags/shelf_edit_sheet.dart';
import 'package:flutter_app/pages/tags/shelf_page.dart';
import 'package:flutter_app/pages/tags/shelf_sheet.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/shelf_passages_reads.dart';

class _Tags extends TagsNotifier {
  _Tags({this.description, this.answer, this.sub = false});
  final String? description;

  /// A write that is still out.
  final Completer<String?>? answer;
  String? refusal;
  final writes = <Map<String, Object?>>[];

  @override
  void start() {}
  @override
  bool get loading => false;
  @override
  String? get error => null;
  @override
  List<Tag> get tags => [
        Tag.fromJson('s1', {
          'user_id': 'u1',
          'title': 'Psalms',
          'color': 'teal-500',
          'description': ?description,
        }),
        Tag.fromJson('s2', {'user_id': 'u1', 'title': 'Scripture'}),
        if (sub)
          Tag.fromJson(
              's3', {'user_id': 'u1', 'title': 'Laments', 'parent_tag_id': 's1'}),
      ];

  /// Psalms has a sub-shelf, Laments.
  final bool sub;

  @override
  Future<String?> updateTag(String tagId,
      {String? title,
      String? description,
      String? color,
      String? letterMode,
      bool clearLetterMode = false,
      String? moveTo,
      bool toTopLevel = false}) async {
    if (answer case final a?) return a.future;
    writes.add({
      'title': ?title,
      'description': ?description,
      'color': ?color,
      'letterMode': ?letterMode,
      if (clearLetterMode) 'clearLetterMode': true,
      'moveTo': ?moveTo,
      if (toTopLevel) 'toTopLevel': true,
    });
    return refusal;
  }
}

class _Docs extends DocumentsNotifier {
  @override
  void start() {}
  @override
  bool get loading => false;
  @override
  String? get error => null;
  _Docs({this.volumes = const []});
  final List<Document> volumes;
  @override
  List<Document> get complete => volumes;
}

/// What the backend answers, and what it was asked.
class _Backend implements HttpClientAdapter {
  final asked = <(String, dynamic)>[];
  int status = 202;
  Map<String, dynamic> answer = {'taskId': 'tsk-1', 'status': 'queued'};

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? req,
      Future<void>? cancel) async {
    final bytes = <int>[];
    if (req != null) {
      await for (final p in req) {
        bytes.addAll(p);
      }
    }
    asked.add(
        (o.uri.path, bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes))));
    return ResponseBody.fromString(jsonEncode(answer), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Psalms, with a sub-shelf and one volume, on a router and a backend.
Future<(_Tags, _Backend, GoRouter)> _pumpRouted(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final backend = _Backend();
  ApiService.instance.tokenProvider = () async => 'test-token';
  ApiService.instance.httpClientAdapter = backend;
  addTearDown(ApiService.instance.resetTestSeams);
  final tags = _Tags(sub: true);
  final router = GoRouter(initialLocation: '/shelves/s1', routes: [
    GoRoute(
        path: '/shelves/:id',
        builder: (_, s) =>
            Scaffold(body: ShelfPage(shelfId: s.pathParameters['id']!))),
  ]);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<TagsNotifier>.value(value: tags),
      ChangeNotifierProvider<DocumentsNotifier>(
          create: (_) => _Docs(volumes: [
                Document.fromJson('d1', {
                  'user_id': 'u1',
                  'title': 'Psalm 88',
                  'status': 'complete',
                  'type': 'article',
                  'tag_ids': ['s3'],
                  'chunk_count': 2,
                }),
              ])),
    ],
    child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
  ));
  await tester.pump();
  return (tags, backend, router);
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<_Tags> _pump(WidgetTester tester,
    {String? description, Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final tags = _Tags(description: description);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<TagsNotifier>.value(value: tags),
      ChangeNotifierProvider<DocumentsNotifier>(create: (_) => _Docs()),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: ShelfPage(shelfId: 's1')),
    ),
  ));
  await tester.pump();
  return tags;
}

final _name = find.descendant(
    of: find.byKey(const ValueKey('shelf-edit-name')),
    matching: find.byType(TextField));
final _desc = find.descendant(
    of: find.byKey(const ValueKey('shelf-edit-description')),
    matching: find.byType(TextField));
final _sheet = find.byType(KitOverlaySheet);

Future<void> _open(WidgetTester tester) async {
  expect(KitPageTools.instance.settings?.label, 'Edit shelf');
  await tester.tap(find.byKey(const ValueKey('d-bar-settings')));
  await tester.pumpAndSettle();
  expect(_sheet, findsOneWidget);
}

KitButton _button(WidgetTester tester, String label) => tester.widget<KitButton>(
    find.ancestor(of: find.text(label), matching: find.byType(KitButton)).first);

void main() {
  useShelfPassagesReads();

  testWidgets('Save is one write of only what changed, and closes the sheet',
      (tester) async {
    final tags = await _pump(tester, description: 'Songs.');
    await _open(tester);
    expect(_button(tester, 'Save').onPressed, isNull,
        reason: 'nothing to save yet');
    await tester.enterText(_name, '  Psalter ');
    await tester.enterText(_desc, 'Songs, prayers and laments.');
    await tester.pump();
    expect(tags.writes, isEmpty, reason: 'nothing is written until Save');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(tags.writes, [
      {'title': 'Psalter', 'description': 'Songs, prayers and laments.'},
    ]);
    expect(_sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an emptied description is cleared', (tester) async {
    final tags = await _pump(tester, description: 'Songs.');
    await _open(tester);
    await tester.enterText(_desc, '');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(tags.writes, [
      {'description': ''},
    ]);
  });

  testWidgets('a refusal is said over the buttons and keeps every edit',
      (tester) async {
    final tags = await _pump(tester);
    tags.refusal = 'A shelf called “Scripture” already exists.';
    await _open(tester);
    await tester.enterText(_name, 'Scripture');
    await tester.enterText(_desc, 'Kept.');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(_sheet, findsOneWidget);
    expect(find.text(tags.refusal!), findsOneWidget);
    expect(tester.widget<TextField>(_name).controller!.text, 'Scripture');
    expect(tester.widget<TextField>(_desc).controller!.text, 'Kept.');
  });

  testWidgets('a shelf must have a name', (tester) async {
    await _pump(tester);
    await _open(tester);
    await tester.enterText(_name, '   ');
    await tester.pump();
    expect(_button(tester, 'Save').onPressed, isNull);
  });

  testWidgets('leaving with edits asks; keeping them keeps them',
      (tester) async {
    final tags = await _pump(tester);
    await _open(tester);
    await tester.enterText(_desc, 'Half a thought');
    await tester.pump();
    // The scrim, the close button and Cancel are all the same question.
    for (final leave in [
      () => tester.tapAt(const Offset(195, 20)),
      () => tester.tap(find.byTooltip('Close')),
      () => tester.tap(find.text('Cancel')),
    ]) {
      await leave();
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(_sheet, findsOneWidget);
      expect(tester.widget<TextField>(_desc).controller!.text, 'Half a thought');
    }
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard changes'));
    await tester.pumpAndSettle();
    expect(_sheet, findsNothing);
    expect(tags.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('an answer that comes after the sheet is gone changes nothing',
      () async {
    // A sign-out takes the whole screen from under a write in flight.
    final answer = Completer<String?>();
    final tags = _Tags(answer: answer);
    final edit = ShelfEdit(tags.tags.first, tags);
    edit.name.text = 'Kitchen';
    final saved = edit.save();
    expect(edit.busy, isTrue);
    edit.dispose();
    answer.complete(null);
    expect(await saved, isTrue);
  });

  testWidgets('unchanged, it closes without a word', (tester) async {
    await _pump(tester);
    await _open(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsNothing);
    expect(_sheet, findsNothing);
  });

  testWidgets('a shelf with no description offers one, and it opens there',
      (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Add a description'));
    await tester.pumpAndSettle();
    expect(_sheet, findsOneWidget);
    expect(tester.widget<TextField>(_desc).focusNode!.hasFocus, isTrue);
  });

  testWidgets('a shelf with one shows it and offers nothing', (tester) async {
    await _pump(tester, description: 'Songs.');
    expect(find.text('Songs.'), findsOneWidget);
    expect(find.text('Add a description'), findsNothing);
  });

  testWidgets('everything that changes a shelf is in the sheet, in order',
      (tester) async {
    await _pumpRouted(tester);
    await _open(tester);
    double y(String t) => tester
        .getTopLeft(find.descendant(of: _sheet, matching: find.text(t)))
        .dy;
    const order = [
      'NAME', 'DESCRIPTION', 'COLOR', 'INSIDE', 'SUB-SHELVES', 'Laments', //
      'New sub-shelf', 'IN YOUR LETTER', 'ALSO', 'Find sources for this shelf',
      'Delete shelf',
    ];
    for (var i = 1; i < order.length; i++) {
      expect(y(order[i]), greaterThan(y(order[i - 1])), reason: order[i]);
    }
  });

  testWidgets('opening a sub-shelf asks about an edit first, then goes',
      (tester) async {
    final (tags, _, router) = await _pumpRouted(tester);
    await _open(tester);
    await tester.enterText(_desc, 'Half written');
    await tester.pump();
    await _tap(tester, 'Laments');
    expect(find.text('Discard your changes?'), findsOneWidget);
    await _tap(tester, 'Keep editing');
    expect(router.state.matchedLocation, '/shelves/s1');
    expect(tester.widget<TextField>(_desc).controller!.text, 'Half written');
    await _tap(tester, 'Laments');
    await _tap(tester, 'Discard changes');
    expect(router.state.matchedLocation, '/shelves/s3');
    expect(_sheet, findsNothing);
    expect(tags.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with nothing edited a sub-shelf opens at once', (tester) async {
    final (_, _, router) = await _pumpRouted(tester);
    await _open(tester);
    await _tap(tester, 'Laments');
    expect(find.text('Discard your changes?'), findsNothing);
    expect(router.state.matchedLocation, '/shelves/s3');
    expect(_sheet, findsNothing);
  });

  testWidgets('a new sub-shelf is made over the sheet, the edits kept',
      (tester) async {
    final (_, backend, router) = await _pumpRouted(tester);
    backend
      ..status = 201
      ..answer = {'tagId': 'new', 'title': 'Praise'};
    await _open(tester);
    await tester.enterText(_desc, 'Half written');
    await tester.pump();
    await _tap(tester, 'New sub-shelf');
    expect(find.text('New sub-shelf in Psalms'), findsOneWidget);
    await tester.enterText(
        find
            .descendant(
                of: find.byType(ShelfFormFields),
                matching: find.byType(TextField))
            .first,
        'Praise');
    await tester.pump();
    await _tap(tester, 'Create shelf');
    final made = backend.asked.firstWhere((a) => a.$1 == '/fn_create_tag').$2;
    expect(made['title'], 'Praise');
    expect(made['parentTagId'], 's1');
    expect(find.text('New sub-shelf in Psalms'), findsNothing);
    expect(router.state.matchedLocation, '/shelves/s1');
    expect(_sheet, findsOneWidget);
    expect(tester.widget<TextField>(_desc).controller!.text, 'Half written');
  });

  testWidgets('finding sources says where it was pressed what came of it',
      (tester) async {
    final (_, backend, _) = await _pumpRouted(tester);
    backend
      ..status = 429
      ..answer = {'error': 'Try again in an hour.', 'error_code': 'COOLDOWN'};
    await _open(tester);
    await _tap(tester, 'Find sources for this shelf');
    expect(
        find.descendant(
            of: _sheet, matching: find.text('Try again in an hour.')),
        findsOneWidget);
    backend
      ..status = 202
      ..answer = {'taskId': 'tsk-1', 'status': 'queued'};
    await _tap(tester, 'Find sources for this shelf');
    expect(find.descendant(of: _sheet, matching: find.text('Try again in an hour.')),
        findsNothing);
    expect(
        find.descendant(
            of: _sheet,
            matching: find.textContaining('Finding sources in the background')),
        findsOneWidget);
    expect(find.text('Find sources for this shelf'), findsNothing);
  });

  testWidgets('Delete shelf ends the sheet, and only opens its confirmation',
      (tester) async {
    await _pump(tester);
    await _open(tester);
    await tester.ensureVisible(find.text('Delete shelf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete shelf'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Delete the “Psalms” shelf?'), findsOneWidget);
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();
    expect(_sheet, findsOneWidget);
  });

  testWidgets('a desk edits in the panel, with a Description saved on leaving '
      'the field', (tester) async {
    final tags = await _pump(tester, size: const Size(1280, 1800));
    expect(KitPageTools.instance.settings?.label, 'Edit shelf');
    await tester.tap(find.text('Add a description'));
    await tester.pump();
    await tester.pump();
    final field = find.descendant(
        of: find.byKey(const ValueKey('shelf-description')),
        matching: find.byType(TextField));
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    await tester.enterText(field, 'Songs.');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.pump();
    expect(tags.writes, [
      {'description': 'Songs.'},
    ]);
  });
}
