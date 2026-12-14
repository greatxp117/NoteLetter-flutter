// A pin that failed says so (screens/letters.md §Pinned sources 4,
// features/a-failed-pin-says-so.md; web tests/contract/pinned-failed.test.js).
// A source at `error` or `skipped` has no passages, so the letter build skips
// it in EVERY letter and never consumes the pin (api/newsletter.md §Pinned
// documents; fn_build_newsletter counts only pins with chunks against the cap).
// Until 2026-12-14 this client's row said "This source could not be indexed, so
// it cannot be included." while the sentence and the overflow marks still
// counted it as a source the letter would carry; web's said "still being read".
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/models/newsletter_settings.dart';
import 'package:flutter_app/pages/letters/pinned_sources.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

Document _doc(String id, String? status) => Document.fromJson(id, {
      'user_id': 'u1',
      'title': id,
      'type': 'pdf',
      'status': ?status,
    });

List<String?> _notes(List<Document> docs, int? cap) =>
    [for (final r in planPinnedRows(docs, cap)) r.note];

class _Pinned extends FirestoreService {
  _Pinned(this.docs) : super.stub();
  final List<Document> docs;
  @override
  String? get currentUid => 'u1';
  @override
  Stream<List<Document>> subscribePinnedDocuments() => Stream.value(docs);
}

void main() {
  tearDown(FirestoreService.resetInstance);

  group('a pinned source’s state', () {
    test('error and skipped fail; complete is ready; anything else waits, an '
        'unknown status included', () {
      expect(pinState(_doc('a', 'error')), PinState.failed);
      expect(pinState(_doc('a', 'skipped')), PinState.failed);
      expect(pinState(_doc('a', 'complete')), PinState.ready);
      for (final s in ['queued', 'processing', 'pending_upload',
          'a_status_from_later', null]) {
        expect(pinState(_doc('a', s)), PinState.waiting, reason: '$s');
      }
    });
  });

  group('the sentence counts only the pins that can arrive (web, verbatim)', () {
    test('none failed: unchanged', () {
      expect(pinnedSentence([_doc('a', 'complete')], 2),
          'One source will be carried, ahead of everything else.');
      expect(pinnedSentence([_doc('a', 'complete'), _doc('b', 'queued')], 2),
          'All 2 sources will be carried, ahead of everything else.');
      expect(
          pinnedSentence([
            _doc('a', 'complete'),
            _doc('b', 'complete'),
            _doc('c', 'complete'),
          ], 2),
          '2 of 3 will be carried — a letter is never more than half pins. '
          'The other one arrives in the letter after.');
    });

    test('a failed pin is not among the carried, and the sentence says how '
        'many could not be read', () {
      expect(
          pinnedSentence([
            _doc('a', 'error'),
            _doc('b', 'complete'),
            _doc('c', 'complete'),
          ], 2),
          '2 sources will be carried, ahead of everything else. One couldn’t '
          'be read.');
      expect(pinnedSentence([_doc('a', 'error'), _doc('b', 'complete')], 2),
          'One source will be carried, ahead of everything else. One '
          'couldn’t be read.');
      expect(
          pinnedSentence([
            _doc('a', 'error'),
            _doc('b', 'skipped'),
            _doc('c', 'complete'),
            _doc('d', 'complete'),
            _doc('e', 'complete'),
          ], 2),
          '2 of 3 will be carried — a letter is never more than half pins. '
          'The other one arrives in the letter after. 2 couldn’t be read.');
    });

    test('every pin failed: nothing is promised, cap or none', () {
      expect(pinnedSentence([_doc('a', 'error')], 2),
          'It couldn’t be read, so it won’t be carried.');
      expect(pinnedSentence([_doc('a', 'error'), _doc('b', 'skipped')], null),
          'None of them could be read, so none will be carried.');
    });

    test('the cap unread: no promise while one could arrive', () {
      expect(pinnedSentence([_doc('a', 'error'), _doc('b', 'complete')], null),
          isNull);
    });
  });

  group('each row says what will happen to it', () {
    test('a failed row says it will not be carried, and pushes nothing into '
        'the overflow', () {
      expect(_notes([_doc('a', 'error'), _doc('b', 'complete')], 1),
          [pinFailedNote, null]);
      expect(
          _notes([
            _doc('a', 'error'),
            _doc('b', 'complete'),
            _doc('c', 'complete'),
          ], 1),
          [pinFailedNote, null, pinLaterNote]);
    });

    test('a row still being read, or of a status this client does not know, '
        'waits', () {
      expect(
          _notes([_doc('a', 'processing'), _doc('b', 'a_status_from_later')],
              2),
          [pinWaitingNote, pinWaitingNote]);
    });

    testWidgets('pumped: the failed row is dimmed and says so in the '
        'critical ink; the sentence is the plan’s', (tester) async {
      FirestoreService.instance = _Pinned([
        _doc('Broken link', 'error'),
        _doc('Pasta', 'complete'),
        _doc('Fresh upload', 'processing'),
      ]);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: PinnedSources(
            settings: NewsletterSettings(enabled: true, itemsPerNewsletter: 4),
          ),
        ),
      ));
      await tester.pump();
      expect(
          find.text('2 sources will be carried, ahead of everything else. '
              'One couldn’t be read.'),
          findsOneWidget);
      final rows = tester.widgetList<KitPinnedRow>(find.byType(KitPinnedRow))
          .toList();
      expect([for (final r in rows) r.failed], [true, false, false]);
      expect([for (final r in rows) r.note],
          [pinFailedNote, null, pinWaitingNote]);
      final t = Tokens.of(tester.element(find.byType(KitPinnedRow).first));
      expect(tester.widget<Text>(find.text(pinFailedNote)).style!.color,
          t.criticalText);
      expect(tester.widget<Text>(find.text('Broken link')).style!.color,
          t.fgMuted);
      expect(tester.widget<Text>(find.text(pinWaitingNote)).style!.color,
          t.fgSubtle);
    });
  });
}
