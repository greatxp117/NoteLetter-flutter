// screens/library.md §Editing a shelf. Xavier, 2026-12-22: "we need to rethink
// how we edit the shelves, and there needs to be the ability to add a
// description, at least on mobile." One sheet, one Save, one fn_update_tag
// that carries only what changed.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/tags/shelf_edit_sheet.dart';
import 'package:flutter_app/pages/tags/shelf_page.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/shelf_passages_reads.dart';

class _Tags extends TagsNotifier {
  _Tags({this.description, this.answer});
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
      ];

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
  @override
  List<Document> get complete => const [];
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

  testWidgets('a desk keeps Shelf settings, with a Description saved on leaving '
      'the field', (tester) async {
    final tags = await _pump(tester, size: const Size(1280, 1800));
    expect(KitPageTools.instance.settings?.label, 'Shelf settings');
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
