/// **Draw from** (screens/letters.md §Draw from, 5.122.0, ADR-314, F-257; web
/// `letter-draw-from.test.js`): Letter settings' list of the shelves the daily
/// letter draws from IS each shelf's own *In your letter*. Xavier, 2026-12-24:
/// "two places for the same list".
///
/// Until 5.122.0 it stored shelf titles (`topicFilters`) that only tilted the
/// ranking: a shelf left off was still drawn from.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/pages/letters/draw_from.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

/// The shelves read and its one write, both answered by the test.
class _Tags extends TagsNotifier {
  _Tags(this._shelves, {this.refused});
  List<Tag> _shelves;
  final String? refused;
  final List<({String id, String? mode, bool clear, Completer<String?> answer})>
  writes = [];

  @override
  void start() {}
  @override
  List<Tag> get tags => _shelves;
  @override
  String? get error => refused;

  void bring(List<Tag> shelves) {
    _shelves = shelves;
    notifyListeners();
  }

  @override
  Future<String?> updateTag(
    String tagId, {
    String? title,
    String? description,
    String? color,
    String? letterMode,
    bool clearLetterMode = false,
    String? moveTo,
    bool toTopLevel = false,
  }) {
    final answer = Completer<String?>();
    writes.add((
      id: tagId,
      mode: letterMode,
      clear: clearLetterMode,
      answer: answer,
    ));
    return answer.future;
  }
}

Tag _shelf(String id, String title, {String? mode, String? parent}) =>
    Tag.fromJson(id, {
      'user_id': 'u1',
      'title': title,
      'color': 'sage-500',
      'letter_mode': ?mode,
      'parent_tag_id': ?parent,
    });

List<Tag> _shelves({String? stories}) => [
  _shelf('rec', 'Recipes', mode: 'lead'),
  _shelf('inv', 'Invoices', parent: 'tax'),
  _shelf('tax', 'Taxes', mode: 'muted'),
  _shelf('sto', 'Stories', mode: stories),
];

Future<_Tags> _pump(
  WidgetTester tester,
  List<Tag> shelves, {
  String? refused,
}) async {
  final tags = _Tags(shelves, refused: refused);
  await tester.pumpWidget(
    ChangeNotifierProvider<TagsNotifier>.value(
      value: tags,
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: SingleChildScrollView(child: LetterDrawFrom()),
        ),
      ),
    ),
  );
  return tags;
}

void main() {
  KitSourceToggle row(WidgetTester tester, String id) =>
      tester.widget(find.byKey(ValueKey('draw-from-$id')));
  Future<void> press(WidgetTester tester, String id) async {
    await tester.tap(
      find.descendant(
        of: find.byKey(ValueKey('draw-from-$id')),
        matching: find.byType(KitSwitch),
      ),
    );
    await tester.pump();
  }

  testWidgets('a switch shows the shelf’s own mode, or the one from above', (
    tester,
  ) async {
    await _pump(tester, _shelves());
    expect(
      [for (final id in ['rec', 'tax', 'inv', 'sto']) row(tester, id).value],
      [true, false, false, true],
    );
    expect(row(tester, 'rec').note, 'Lead');
    expect(row(tester, 'inv').note, 'Muted by Taxes');
    expect(row(tester, 'inv').path, 'Taxes › ');
    expect(row(tester, 'tax').note, isNull);
    expect(row(tester, 'sto').note, isNull);
    expect(find.text('2 of 4 shelves'), findsOneWidget);
    expect(find.bySemanticsLabel('Draw from Stories'), findsOneWidget);
    // Tree order: a sub-shelf under the shelf it is inside.
    expect(
      tester
          .widgetList<KitSourceToggle>(find.byType(KitSourceToggle))
          .map((r) => r.label),
      ['Recipes', 'Taxes', 'Invoices', 'Stories'],
    );
  });

  testWidgets('a press writes the shelf’s own mode and moves once it lands', (
    tester,
  ) async {
    final tags = await _pump(tester, _shelves());
    await press(tester, 'sto');
    expect((tags.writes.single.id, tags.writes.single.mode), ('sto', 'muted'));
    expect(row(tester, 'sto').value, isTrue, reason: 'nothing landed yet');
    expect(row(tester, 'sto').busy, isTrue);
    // The next shelf does not wait for this one.
    await press(tester, 'tax');
    expect((tags.writes[1].id, tags.writes[1].mode), ('tax', 'mixed'));
    tags.writes[0].answer.complete(null);
    tags.writes[1].answer.complete(null);
    await tester.pump();
    expect(row(tester, 'sto').value, isFalse);
    expect(row(tester, 'sto').busy, isFalse);
    expect(row(tester, 'tax').value, isTrue);
    expect(row(tester, 'inv').value, isTrue, reason: 'it follows its parent');
    expect(find.text('3 of 4 shelves'), findsOneWidget);
    // Stored, then changed on the shelf's own page.
    tags.bring(_shelves(stories: 'muted'));
    await tester.pump();
    expect(row(tester, 'sto').value, isFalse);
    tags.bring(_shelves());
    await tester.pump();
    expect(row(tester, 'sto').value, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a stored value that arrives before the response leaves nothing '
      'behind to answer for the shelf later', (tester) async {
    final tags = await _pump(tester, _shelves());
    await press(tester, 'sto');
    tags.bring(_shelves(stories: 'muted'));
    await tester.pump();
    tags.writes.single.answer.complete(null);
    await tester.pump();
    expect(row(tester, 'sto').value, isFalse);
    tags.bring(_shelves()); // cleared on the shelf's own page
    await tester.pump();
    expect(row(tester, 'sto').value, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a refusal is under its row and the switch stays', (
    tester,
  ) async {
    final tags = await _pump(tester, _shelves());
    await press(tester, 'sto');
    tags.writes.single.answer.complete('That shelf is being deleted.');
    await tester.pump();
    expect(row(tester, 'sto').value, isTrue);
    expect(row(tester, 'sto').busy, isFalse);
    expect(find.text('That shelf is being deleted.'), findsOneWidget);
    expect(row(tester, 'rec').error, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('all shelves, no shelves, and a read that was refused', (
    tester,
  ) async {
    await _pump(tester, [_shelf('a', 'Pasta'), _shelf('b', 'Stories')]);
    expect(find.text('all shelves'), findsOneWidget);
    await _pump(tester, const []);
    expect(find.text('DRAW FROM'), findsNothing);
    await _pump(tester, const [], refused: 'You are offline.');
    expect(find.text('DRAW FROM'), findsOneWidget);
    expect(
      find.text('Your shelves could not be read — You are offline.'),
      findsOneWidget,
    );
  });
}
