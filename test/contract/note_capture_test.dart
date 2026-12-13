// F-239: a quick note is a capture (5.114.0, ADR-307; api/notes.md §A note as
// a capture; INV-45). Web `tests/contract/note-capture.test.js` and
// `note-capture-composer.test.js`, case for case.
//
// A capture is a Firestore write, not a function request, so the fixture
// suite (api_requests_test) cannot see it: a key the rules do not list would
// make every note a 403 and send it to fn_add_note — the slow path this change
// exists to leave — with nothing failing. So the document is asserted against
// firestore.rules itself: `captureNote`'s closed key set, the id form, the
// size. Then the write's answers (landed, "already exists", a 403 read against
// `captures/{id}` before the fallback, any other failure), the watch's (filed
// and read from the note, refused, failed, stopped), and §46's composer over
// both.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/tag.dart';
import 'package:flutter_app/services/api.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/note_capture.dart';
import 'package:flutter_app/shared/notes.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

const _commit = 'documents:commit';

/// A token shaped as Firebase's: its payload names the uid.
final String _jwt = 'h.${base64Url.encode(utf8.encode(jsonEncode({
      'user_id': 'u-1',
    }))).replaceAll('=', '')}.s';

/// Every request, with its method and whole URL, answered per URL ending.
/// [hold] keeps the commit's answer back.
class _Wire implements HttpClientAdapter {
  final requests = <({String method, String url, Map body})>[];
  final answers = <String, (int, Map<String, dynamic>)>{};
  Completer<void>? hold;

  /// Every GET of a capture answered 403 — the rules' word for one that is
  /// not there — whatever id was minted.
  bool refuseCaptureReads = false;

  List<String> get commitIds => [
        for (final r in requests)
          if (r.url.endsWith(_commit))
            ((r.body['writes'] as List).single as Map)['update']['name']
                .toString()
                .split('/')
                .last,
      ];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final d = options.data;
    final url = options.uri.toString();
    requests.add((
      method: options.method,
      url: url,
      body: d == null ? const {} : (d is String ? jsonDecode(d) : d) as Map,
    ));
    if (url.endsWith(_commit)) await hold?.future;
    if (refuseCaptureReads &&
        options.method == 'GET' &&
        url.contains('/documents/captures/')) {
      return ResponseBody.fromString('{"error":{"code":403}}', 403, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });
    }
    final hit = answers.entries.where((e) => url.endsWith(e.key)).firstOrNull;
    final (status, body) = hit?.value ?? (200, const <String, dynamic>{});
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Firestore, at the two reads a note capture makes: the capture's watch and
/// the note's one read.
class _Captures extends FirestoreService {
  _Captures() : super.stub();
  final streams = <String, StreamController<Map<String, dynamic>?>>{};
  final cancelled = <String>[];
  final notes = <String, Object>{};
  final noteReads = <String>[];
  Completer<void>? noteHold;

  @override
  Stream<Map<String, dynamic>?> subscribeCapture(String captureId) =>
      (streams[captureId] ??= StreamController<Map<String, dynamic>?>(
              onCancel: () => cancelled.add(captureId)))
          .stream;

  @override
  Future<NoteAnswer?> getNoteAnswer(String noteId) async {
    noteReads.add(noteId);
    await noteHold?.future;
    final n = notes[noteId];
    if (n is Exception) throw n;
    return n == null ? null : noteAnswerFromNote(n as Map<String, dynamic>);
  }
}

const _id = '0b6f6c1e-3a52-4d0c-9f1e-2a7d6c5b4e3f';

final _endpoint201 = <String, dynamic>{
  'noteId': 'n-endpoint',
  'tagIds': ['t1'],
  'chosenTagIds': ['t1'],
  'classifiedTagIds': <String>[],
  'classification': 'classified',
  'volumes': <Object>[],
};

String _rules() => File(
        '${Directory.current.parent.path}/NoteLetter-Firebase-Functions/firestore.rules')
    .readAsStringSync();

String _captureNoteRule() {
  final m = RegExp(r'function captureNote\(d\)\s*\{([\s\S]*?)\n\s*\}')
      .firstMatch(_rules());
  expect(m, isNotNull, reason: 'firestore.rules defines captureNote');
  return m!.group(1)!;
}

final _shelves = [
  Tag(id: 't1', userId: 'u-1', title: 'Cooking'),
  Tag(id: 't2', userId: 'u-1', title: 'Budget'),
];

void main() {
  late _Wire wire;
  late _Captures fs;

  setUp(() {
    wire = _Wire();
    fs = _Captures();
    ApiService.instance.httpClientAdapter = wire;
    ApiService.instance.tokenProvider = () async => _jwt;
    FirestoreService.instance = fs;
  });
  tearDown(() {
    ApiService.instance.resetTestSeams();
    FirestoreService.resetInstance();
  });

  group('the capture document is what the rules admit (captureNote)', () {
    List<String> allowed() {
      final list = RegExp(r'hasOnly\(\[([^\]]*)\]\)')
          .firstMatch(_captureNoteRule())!
          .group(1)!;
      return [for (final m in RegExp("'([^']+)'").allMatches(list)) m.group(1)!]
        ..sort();
    }

    // created_at is the commit's REQUEST_TIME transform, not a field.
    List<String> written(Map<String, dynamic> fields) =>
        [...fields.keys, 'created_at']..sort();

    test('its keys are the rules\' closed key set exactly: with shelves, all '
        'of it; with none, all but tag_ids', () {
      expect(allowed().length, greaterThan(4), reason: 'the key list was read');
      expect(written(noteCaptureFields('u1', 'Lentils.', ['t1'])), allowed());
      expect(written(noteCaptureFields('u1', 'Lentils.', const [])),
          allowed().where((k) => k != 'tag_ids').toList());
      expect(written(noteCaptureFields('u1', 'Lentils.', null)),
          allowed().where((k) => k != 'tag_ids').toList());
    });

    test('carries what the create rule asks: its owner, pending, kind note — '
        'and nothing a source carries', () {
      final f = noteCaptureFields('u-1', 'Lentils.', ['t1', 't2']);
      expect(f['user_id'], {'stringValue': 'u-1'});
      expect(f['status'], {'stringValue': 'pending'});
      expect(f['kind'], {'stringValue': 'note'});
      expect(f['tag_ids'], {
        'arrayValue': {
          'values': [
            {'stringValue': 't1'},
            {'stringValue': 't2'},
          ],
        },
      });
      expect(f.containsKey('source_priority'), isFalse);
      expect(f.containsKey('include_in_next_letter'), isFalse);
    });

    test('the words go as written, untrimmed: trimming is the core\'s', () {
      expect(noteCaptureFields('u1', '  Lentils twice a week.\n\n', null)['text'],
          {'stringValue': '  Lentils twice a week.\n\n'});
    });

    test('the rules hold the words to the size the composer holds them to', () {
      final cap = RegExp(r'd\.text\.size\(\)\s*<=\s*(\d+)')
          .firstMatch(_captureNoteRule())!;
      expect(int.parse(cap.group(1)!), noteMaxChars);
    });

    test('the id is the form the rules take, lowercase v4', () {
      final form = RegExp(r"captureId\.matches\('([^']+)'\)")
          .firstMatch(_rules())!
          .group(1)!;
      final v4 = RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
      for (var i = 0; i < 20; i++) {
        final id = mintCaptureId();
        expect(RegExp('^$form\$').hasMatch(id), isTrue);
        expect(v4.hasMatch(id), isTrue);
      }
    });
  });

  group('captureNote — the write, then what its answer means', () {
    test('a write that lands is captured: one create at captures/{id}, the '
        'request time on created_at, and no function request', () async {
      expect(await Api.instance.captureNote(_id, 'Lentils.', tagIds: ['t1']),
          isTrue);
      final r = wire.requests.single;
      expect(r.method, 'POST');
      expect(r.url, endsWith(_commit));
      final w = (r.body['writes'] as List).single as Map;
      expect(w['update']['name'],
          'projects/noteletter-7a111/databases/(default)/documents/captures/$_id');
      expect(w['update']['fields'], noteCaptureFields('u-1', 'Lentils.', ['t1']));
      expect(w['currentDocument'], {'exists': false});
      expect(w['updateTransforms'], [
        {'fieldPath': 'created_at', 'setToServerValue': 'REQUEST_TIME'},
      ]);
    });

    test('"already exists" is landed: a resend of a write whose answer was '
        'lost', () async {
      wire.answers[_commit] = (409, {
        'error': {'code': 409, 'status': 'ALREADY_EXISTS'},
      });
      expect(await Api.instance.captureNote(_id, 'Lentils.'), isTrue);
      expect(wire.requests, hasLength(1));
      wire.answers[_commit] = (400, {
        'error': {'code': 400, 'status': 'FAILED_PRECONDITION'},
      });
      expect(await Api.instance.captureNote(_id, 'Lentils.'), isTrue);
    });

    test('a 403 whose capture is there is landed — a second create the rules '
        'see as an update', () async {
      wire.answers[_commit] = (403, {
        'error': {'code': 403, 'status': 'PERMISSION_DENIED'},
      });
      wire.answers['captures/$_id'] = (200, {
        'name': 'x',
        'fields': {
          'user_id': {'stringValue': 'u-1'},
          'status': {'stringValue': 'pending'},
        },
      });
      expect(await Api.instance.captureNote(_id, 'Lentils.'), isTrue);
      expect([for (final r in wire.requests) r.method], ['POST', 'GET']);
      expect(wire.requests.last.url, endsWith('/documents/captures/$_id'));
    });

    test('a 403 whose capture is not there (refused, or 404) is the fallback',
        () async {
      wire.answers[_commit] = (403, {'error': {'code': 403}});
      wire.answers['captures/$_id'] = (403, {'error': {'code': 403}});
      expect(await Api.instance.captureNote(_id, 'Lentils.'), isFalse);
      wire.answers['captures/$_id'] = (404, {'error': {'code': 404}});
      expect(await Api.instance.captureNote(_id, 'Lentils.'), isFalse);
    });

    test('a 403 whose read then fails says nothing either way: it throws',
        () async {
      wire.answers[_commit] = (403, {'error': {'code': 403}});
      wire.answers['captures/$_id'] = (503, {'error': {'code': 503}});
      await expectLater(
          Api.instance.captureNote(_id, 'Lentils.'), throwsA(isA<ApiException>()));
    });

    test('any other failed write throws', () async {
      wire.answers[_commit] = (503, {'error': {'code': 503}});
      await expectLater(
          Api.instance.captureNote(_id, 'Lentils.'), throwsA(isA<ApiException>()));
      expect(wire.requests, hasLength(1));
    });

    test('no uid to write under is the fallback, and nothing is written',
        () async {
      ApiService.instance.tokenProvider = () async => 'not-a-jwt';
      expect(await Api.instance.captureNote(_id, 'Lentils.'), isFalse);
      expect(wire.requests, isEmpty);
    });
  });

  group('NoteCapture.save — the fallback and one id per note\'s words', () {
    test('landed: captured, nothing posted', () async {
      final out = await NoteCapture(mint: () => _id).save('Lentils.', ['t1']);
      expect(out.captured, isTrue);
      expect(out.id, _id);
      expect(out.res, isNull);
      expect(wire.requests.where((r) => r.url.contains('fn_')), isEmpty);
    });

    test('a 403 not there goes to fn_add_note with the same words and shelves',
        () async {
      wire.answers[_commit] = (403, {'error': {'code': 403}});
      wire.answers['captures/$_id'] = (403, {'error': {'code': 403}});
      wire.answers['fn_add_note'] = (201, _endpoint201);
      final out =
          await NoteCapture(mint: () => _id).save('  Lentils. ', ['t1']);
      expect(out.captured, isFalse);
      expect(out.res!.noteId, 'n-endpoint');
      final post = wire.requests.last;
      expect(post.url, endsWith('fn_add_note'));
      expect(post.body, {
        'text': '  Lentils. ',
        'tagIds': ['t1'],
      });
    });

    test('fn_add_note\'s refusal is the answer: thrown, with its sentence',
        () async {
      wire.answers[_commit] = (403, {'error': {'code': 403}});
      wire.answers['captures/$_id'] = (403, {'error': {'code': 403}});
      wire.answers['fn_add_note'] =
          (400, {'error': 'Write something to save as a note.'});
      await expectLater(
          NoteCapture(mint: () => _id).save(' ', const []),
          throwsA(isA<ApiException>().having((e) => e.message, 'message',
              'Write something to save as a note.')));
    });

    test('a failed write keeps the id for those words; other words, or a '
        'landed write, take a new one', () async {
      var n = 0;
      final notes = NoteCapture(mint: () => 'id-${++n}');
      wire.answers[_commit] = (503, {'error': {'code': 503}});
      await expectLater(notes.save('A', const []), throwsA(anything));
      await expectLater(notes.save('A', const []), throwsA(anything));
      expect(wire.commitIds, ['id-1', 'id-1']);
      await expectLater(notes.save('B', const []), throwsA(anything));
      expect(wire.commitIds.last, 'id-2');
      wire.answers.remove(_commit);
      expect((await notes.save('B', const [])).id, 'id-2');
      expect((await notes.save('B', const [])).id, 'id-3',
          reason: 'landed: the same words again are a new note');
    });
  });

  group('NoteCapture.watch — answered once, from the capture and then the note',
      () {
    test('waits through pending and filing, then reads notes/{id} once and '
        'answers in fn_add_note\'s terms', () async {
      fs.notes[_id] = {
        'tag_ids': ['t1', 't2'],
        'chosen_tag_ids': ['t1', 'gone'],
        'classified_tag_ids': ['t2', 'gone-too'],
        'classification': 'classified',
      };
      final got = <NoteCaptureAnswer?>[];
      NoteCapture().watch(_id, (a, err) => got.add(a));
      fs.streams[_id]!
        ..add(null)
        ..add({'status': 'pending'})
        ..add({'status': 'filing'});
      await pumpEventQueue();
      expect(got, isEmpty);
      expect(fs.noteReads, isEmpty);
      fs.streams[_id]!.add({'status': 'filed', 'note_id': _id});
      await pumpEventQueue();
      expect(fs.noteReads, [_id]);
      expect(fs.cancelled, [_id], reason: 'the capture is not watched after');
      final a = got.single!;
      expect(a.refused, isFalse);
      expect(a.answer!.tagIds, ['t1', 't2']);
      expect(a.answer!.chosenTagIds, ['t1']);
      expect(a.answer!.classifiedTagIds, ['t2']);
      expect(noteFiledSentence(a.answer!, _shelves),
          'Filed on Cooking — NoteLetter added Budget.');
    });

    test('a note gone by then, or refused, is still Saved: the answer is null',
        () async {
      final got = <NoteCaptureAnswer?>[];
      NoteCapture().watch(_id, (a, err) => got.add(a));
      fs.streams[_id]!.add({'status': 'filed', 'note_id': _id});
      await pumpEventQueue();
      expect(got.single!.refused, isFalse);
      expect(got.single!.answer, isNull);
      fs.notes['n2'] = Exception('permission-denied');
      NoteCapture().watch('n2', (a, err) => got.add(a));
      fs.streams['n2']!.add({'status': 'filed', 'note_id': 'n2'});
      await pumpEventQueue();
      expect(got.last!.answer, isNull);
    });

    test('refused carries the endpoint\'s envelope and the words, kept on the '
        'capture', () async {
      final got = <NoteCaptureAnswer?>[];
      NoteCapture().watch(_id, (a, err) => got.add(a));
      fs.streams[_id]!.add({
        'status': 'refused',
        'error_message':
            'One of the shelves you chose no longer exists. Take it off and try again.',
        'error_code': 'NOT_FOUND',
        'request_id': 'r-1',
        'text': 'Lentils.',
      });
      await pumpEventQueue();
      final a = got.single!;
      expect(a.refused, isTrue);
      expect(a.message,
          'One of the shelves you chose no longer exists. Take it off and try again.');
      expect(a.code, 'NOT_FOUND');
      expect(a.requestId, 'r-1');
      expect(a.text, 'Lentils.');
      expect(fs.noteReads, isEmpty);
      expect(NoteCaptureAnswer.fromRefused(const {'status': 'refused'}).message,
          'This note could not be saved. Save it again.');
    });

    test('a failed watch hands its error on', () async {
      final got = <(NoteCaptureAnswer?, Object?)>[];
      NoteCapture().watch(_id, (a, err) => got.add((a, err)));
      fs.streams[_id]!.addError(Exception('permission-denied'));
      await pumpEventQueue();
      expect(got.single.$1, isNull);
      expect(got.single.$2, isA<Exception>());
    });

    test('stopped, it says nothing — not even a filing whose note read was '
        'already out', () async {
      final got = <NoteCaptureAnswer?>[];
      final notes = NoteCapture();
      fs.noteHold = Completer<void>();
      notes.watch(_id, (a, err) => got.add(a));
      fs.streams[_id]!.add({'status': 'filed', 'note_id': _id});
      await pumpEventQueue();
      expect(fs.noteReads, [_id]);
      notes.stopAll();
      fs.noteHold!.complete();
      await pumpEventQueue();
      expect(got, isEmpty);
    });
  });

  group('the pure halves', () {
    test('noteAnswerFromNote: an older note has no classification_error', () {
      final a = noteAnswerFromNote({
        'tag_ids': ['t1'],
        'classification': 'unavailable',
      });
      expect(a.classificationError, isNull);
      expect(a.chosenTagIds, isEmpty);
      expect(
          noteAnswerFromNote({
            'tag_ids': <String>[],
            'classification': 'unavailable',
            'classification_error': 'The classifier could not be reached.',
          }).classificationError,
          'The classifier could not be reached.');
    });

    test('noteIdFor: one id per note\'s words until the write is known to '
        'have landed', () {
      var n = 0;
      String mint() => 'new-${++n}';
      expect(noteIdFor(null, 'a', mint), 'new-1');
      expect(noteIdFor((id: 'x', words: 'a'), 'a', mint), 'x');
      expect(noteIdFor((id: 'x', words: 'a'), 'a ', mint), 'new-2');
    });

    test('wordsBack: refused words go after anything written since, on a new '
        'line', () {
      expect(wordsBack('', 'Lentils.'), 'Lentils.');
      expect(wordsBack('Beans', 'Lentils.'), 'Beans\nLentils.');
      expect(wordsBack('Beans\n', 'Lentils.'), 'Beans\nLentils.');
    });
  });

  group('§46 composer — a note is written, then said', () {
    Finder field() => find.descendant(
        of: find.byType(KitNoteComposer), matching: find.byType(TextField));
    TextField fieldW(WidgetTester t) => t.widget<TextField>(field());

    Future<List<NoteAnswer?>> pump(WidgetTester tester,
        {List<String> tagIds = const ['t1']}) async {
      final saved = <NoteAnswer?>[];
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: KitNoteComposer(
            tagIds: tagIds,
            shelves: _shelves,
            onSaved: saved.add,
          ),
        ),
      ));
      return saved;
    }

    /// Dio's chain (the token, the interceptor) settles over a few frames.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> write(WidgetTester tester, String words) async {
      await tester.enterText(field(), words);
      await tester.pump();
      await tester.tap(find.text('Save note'));
      await settle(tester);
    }

    testWidgets('the words stay, read-only, under Saving until the write '
        'lands; then the field clears with Saved.', (tester) async {
      wire.hold = Completer<void>();
      await pump(tester);
      await write(tester, 'Lentils twice a week.');
      expect(find.text('Saving'), findsOneWidget);
      expect(fieldW(tester).readOnly, isTrue);
      expect(fieldW(tester).controller!.text, 'Lentils twice a week.');
      final w = (wire.requests.single.body['writes'] as List).single as Map;
      expect(w['update']['fields']['tag_ids'], {
        'arrayValue': {
          'values': [
            {'stringValue': 't1'},
          ],
        },
      }, reason: 'the host\'s shelf');
      wire.hold!.complete();
      await settle(tester);
      expect(fieldW(tester).controller!.text, isEmpty);
      expect(fieldW(tester).readOnly, isFalse);
      expect(find.text('Saved.'), findsOneWidget);
      expect(find.text('Save note'), findsOneWidget);
      expect(wire.requests.where((r) => r.url.contains('fn_')), isEmpty);
    });

    testWidgets('filed: says where the note went, from the note, and tells '
        'the host', (tester) async {
      final saved = await pump(tester);
      await write(tester, 'Lentils.');
      await tester.pump();
      final id = wire.commitIds.single;
      fs.notes[id] = {
        'tag_ids': ['t1', 't2'],
        'chosen_tag_ids': ['t1'],
        'classified_tag_ids': ['t2'],
        'classification': 'classified',
      };
      fs.streams[id]!.add({'status': 'filed', 'note_id': id});
      await tester.pump();
      await tester.pump();
      expect(find.text('Filed on Cooking — NoteLetter added Budget.'),
          findsOneWidget);
      expect(saved.single!.tagIds, ['t1', 't2']);
    });

    testWidgets('filed with the note gone by then: Saved. stays',
        (tester) async {
      await pump(tester);
      await write(tester, 'Lentils.');
      await tester.pump();
      final id = wire.commitIds.single;
      fs.streams[id]!.add({'status': 'filed', 'note_id': id});
      await tester.pump();
      await tester.pump();
      expect(find.text('Saved.'), findsOneWidget);
    });

    testWidgets('refused: the words come back after anything written since, '
        'with the capture\'s sentence', (tester) async {
      await pump(tester);
      await write(tester, 'Lentils.');
      await tester.pump();
      final id = wire.commitIds.single;
      await tester.enterText(field(), 'Beans');
      await tester.pump();
      fs.streams[id]!.add({
        'status': 'refused',
        'error_message': 'This note could not be saved. Save it again.',
        'text': 'Lentils.',
      });
      await tester.pump();
      expect(fieldW(tester).controller!.text, 'Beans\nLentils.');
      expect(find.widgetWithText(KitFailureInline,
              'This note could not be saved. Save it again.'),
          findsOneWidget);
      expect(find.text('Saved.'), findsNothing);
    });

    testWidgets('a capture the rules refused and fn_add_note saved: its 201 is '
        'the answer at once, and nothing is watched', (tester) async {
      wire.answers[_commit] = (403, {'error': {'code': 403}});
      wire.refuseCaptureReads = true;
      wire.answers['fn_add_note'] = (201, _endpoint201);
      final saved = await pump(tester);
      await write(tester, 'Lentils.');
      await tester.pump();
      await tester.pump();
      expect(find.text('Filed on Cooking.'), findsOneWidget);
      expect(fieldW(tester).controller!.text, isEmpty);
      expect(saved.single!.noteId, 'n-endpoint');
      expect(fs.streams, isEmpty, reason: 'nothing is watched');
    });

    testWidgets('a failed write keeps the words with its sentence, and sending '
        'them again reuses the id', (tester) async {
      wire.answers[_commit] = (503, {'error': {'code': 503}});
      await pump(tester);
      await write(tester, 'Lentils.');
      await tester.pump();
      expect(fieldW(tester).controller!.text, 'Lentils.');
      expect(find.byType(KitFailureInline), findsOneWidget);
      await tester.tap(find.text('Save note'));
      await settle(tester);
      expect(wire.commitIds, hasLength(2));
      expect(wire.commitIds.toSet(), hasLength(1));
      await tester.enterText(field(), 'Lentils, red.');
      await tester.pump();
      await tester.tap(find.text('Save note'));
      await settle(tester);
      expect(wire.commitIds.toSet(), hasLength(2),
          reason: 'other words take a new id');
    });

    testWidgets('the watch stops when the composer goes away', (tester) async {
      await pump(tester);
      await write(tester, 'Lentils.');
      await tester.pump();
      final id = wire.commitIds.single;
      expect(fs.streams[id]!.hasListener, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(fs.cancelled, [id]);
    });
  });
}
