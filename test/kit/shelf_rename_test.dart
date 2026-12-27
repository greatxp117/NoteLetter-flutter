import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/tags/shelf_page.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import '../support/shelf_passages_reads.dart';

/// A refused rename puts the field back (component-kit §Rules, the text-field
/// clause of *write before you move*, 4.75.2; QUEUE F-32).
///
/// The save was already pessimistic — `_savedName` moved only on success — but
/// the controller kept the refused text, so the field showed a name the shelf
/// does not have under a sentence saying it could not be saved. Both
/// directions are asserted: a revert that also fired on SUCCESS would undo
/// every rename, which is worse than no revert at all.
class _Tags extends TagsNotifier {
  _Tags(this.answer, {this.gate});
  final String? answer;

  /// Holds every write until the test lets it go.
  final Future<void>? gate;
  final titles = <String?>[];

  @override
  void start() {}
  @override
  bool get loading => false;
  @override
  String? get error => null;
  @override
  List<Tag> get tags =>
      [
        Tag.fromJson('s1', {'user_id': 'u1', 'title': 'Psalms'}),
        Tag.fromJson('s2', {'user_id': 'u1', 'title': 'Proverbs'}),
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
    titles.add(title);
    if (gate != null) await gate;
    return answer;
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

Widget _page(_Tags tags, String id) => MultiProvider(
      providers: [
        ChangeNotifierProvider<TagsNotifier>.value(value: tags),
        ChangeNotifierProvider<DocumentsNotifier>(create: (_) => _Docs()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: ShelfPage(shelfId: id)),
      ),
    );

Future<_Tags> _rename(WidgetTester tester, String? answer,
    {Future<void>? gate}) async {
  tester.view.physicalSize = const Size(1200, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final tags = _Tags(answer, gate: gate);
  await tester.pumpWidget(_page(tags, 's1'));
  await tester.pump();
  // Direction D: the name is in Edit shelf, the page's §28 panel.
  expect(KitPageTools.instance.openSettings(), isTrue);
  await tester.pump();

  final field = find.descendant(
      of: find.byType(KitTextField), matching: find.byType(TextField));
  await tester.tap(field.first);
  await tester.pump();
  await tester.enterText(field.first, 'Psalter');
  // Leave the field: the save runs on blur, as the reference's does.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  await tester.pump();
  return tags;
}

String _fieldText(WidgetTester tester) => tester
    .widget<TextField>(find.descendant(
        of: find.byType(KitTextField), matching: find.byType(TextField)).first)
    .controller!
    .text;

void main() {
  useShelfPassagesReads();
  testWidgets('a refused rename reverts to the name the server holds',
      (tester) async {
    const refusal = 'A shelf called “Psalter” already exists.';
    final tags = await _rename(tester, refusal);
    expect(tags.titles, ['Psalter'], reason: 'the rename was sent');
    expect(_fieldText(tester), 'Psalms',
        reason: 'the field showed a name the shelf does not have');
    expect(
        find.descendant(
            of: find.byType(KitFailureInline), matching: find.text(refusal)),
        findsOneWidget,
        reason: 'the server\'s sentence, inline (§14.2)');
  });

  testWidgets('a refusal that arrives after another shelf is opened is not '
      'said on that one', (tester) async {
    const refusal = 'A shelf called “Psalter” already exists.';
    final gate = Completer<void>();
    final tags = await _rename(tester, refusal, gate: gate.future);
    expect(tags.titles, ['Psalter']);
    await tester.pumpWidget(_page(tags, 's2'));
    await tester.pump();
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(_fieldText(tester), 'Proverbs');
    expect(find.text(refusal), findsNothing);
  });

  testWidgets('an accepted rename keeps the new text', (tester) async {
    final tags = await _rename(tester, null);
    expect(tags.titles, ['Psalter']);
    expect(_fieldText(tester), 'Psalter',
        reason: 'a revert that fires on success undoes every rename');
    expect(find.byType(KitFailureInline), findsNothing);
  });
}
