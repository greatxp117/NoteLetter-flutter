import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/shared/notes.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/cloud_return.dart';
import 'package:flutter_app/shared/upload_types.dart';
import 'package:flutter_app/state/cloud_notifier.dart';
import 'package:flutter_app/state/documents_notifier.dart';
import 'package:flutter_app/state/tags_notifier.dart';
import 'package:flutter_app/state/upload_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';
import 'package:flutter_app/widgets/quick_add.dart';

import 'shelves_harness.dart';
import '../support/kit_icon_finder.dart';
import '../support/leaving.dart';

/// Quick add (F-152; web `overlays/QuickAdd.jsx`, `image-set-choice.test.js`):
/// the sheet's anatomy and words, the phone sheet and the wide dialog, the
/// one-source question (which files it is about, the order a set's pages go
/// in, the count, the cap), the rows a pick and a link make — the server's
/// words reaching a row, a refusal at the door with no request — and Connect
/// through the one entry point: a refusal said under the chips, a cancelled
/// session leaving the chip pressable, a held return moving the sheet.

/// Every request, recorded; answered with [body] at [status], or by
/// [answers] where a key ends the URL (a note's capture goes to Firestore).
class _Wire implements HttpClientAdapter {
  _Wire({this.status = 201, this.body = const {'docId': 'n1'}});
  final int status;
  final Map<String, dynamic> body;
  final answers = <String, (int, Map<String, dynamic>)>{};
  final sent = <({String path, Object? data})>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final d = options.data;
    sent.add((path: options.path, data: d is String ? jsonDecode(d) : d));
    final url = options.uri.toString();
    final hit = answers.entries.where((e) => url.endsWith(e.key)).firstOrNull;
    final (status, body) = hit?.value ?? (this.status, this.body);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

class _Picker extends FilePicker {
  _Picker(this.files);
  List<PlatformFile> files;
  final types = <FileType>[];

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    types.add(type);
    return FilePickerResult(files);
  }
}

/// Connect answers [answer]; [hold] parks a return first, as a session that
/// came back does.
class _Cloud extends CloudNotifier {
  _Cloud({this.answer, this.hold = false});
  final String? answer;
  final bool hold;
  final asked = <String>[];

  @override
  Future<void> loadIntegrations() async {}

  @override
  Future<String?> connect(String provider, {bool again = false}) async {
    asked.add(provider);
    if (hold) {
      CloudReturn.hold(
          CloudReturn('claim', claim: 'c-1', provider: provider));
    }
    return answer;
  }
}

/// A note capture's watch and its note's one read (5.114.0, ADR-307).
class _Captures extends FirestoreService {
  _Captures() : super.stub();
  final streams = <String, StreamController<Map<String, dynamic>?>>{};
  final cancelled = <String>[];
  final notes = <String, Map<String, dynamic>>{};

  @override
  Stream<Map<String, dynamic>?> subscribeCapture(String captureId) =>
      (streams[captureId] ??= StreamController<Map<String, dynamic>?>(
              onCancel: () => cancelled.add(captureId)))
          .stream;

  @override
  Future<NoteAnswer?> getNoteAnswer(String noteId) async {
    final n = notes[noteId];
    return n == null ? null : noteAnswerFromNote(n);
  }
}

/// A token shaped as Firebase's: a note's capture is written under its uid.
final String _jwt = 'h.${base64Url.encode(utf8.encode(jsonEncode({
      'user_id': 'u-1',
    }))).replaceAll('=', '')}.s';

PlatformFile _png(String name) =>
    PlatformFile(name: name, size: 4, bytes: Uint8List.fromList([1, 2, 3, 4]));

void main() {
  late UploadNotifier upload;
  late _Wire wire;
  late LiveTags tags;

  setUp(() {
    tags = LiveTags([shelf('a', 'Attention'), shelf('b', 'Birds')]);
    ApiService.instance.tokenProvider = () async => 'test-token';
    wire = _Wire();
    ApiService.instance.httpClientAdapter = wire;
    upload = UploadNotifier();
    // No platform picker exists under test; each case sets what it picks.
    FilePicker.platform = _Picker(const []);
    CloudReturn.take();
  });
  tearDown(() {
    ApiService.instance.resetTestSeams();
    CloudReturn.take();
  });

  Widget providers(Widget child, {CloudNotifier? cloud, bool dark = false}) =>
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UploadNotifier>.value(value: upload),
          ChangeNotifierProvider<CloudNotifier>.value(value: cloud ?? _Cloud()),
          ChangeNotifierProvider<TagsNotifier>.value(value: tags),
          ChangeNotifierProvider<DocumentsNotifier>(create: (_) => QuietDocs()),
        ],
        child: MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          home: child,
        ),
      );

  /// The body alone, at a phone's width, with its two moves recorded.
  Future<({List<String> moves})> pumpBody(WidgetTester tester,
      {CloudNotifier? cloud, List<PlatformFile> seed = const []}) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final moves = <String>[];
    await tester.pumpWidget(providers(
      Scaffold(
        body: SingleChildScrollView(
          child: QuickAdd(
            seed: seed,
            onMore: () => moves.add('more'),
            onReturn: () => moves.add('return'),
          ),
        ),
      ),
      cloud: cloud,
    ));
    await tester.pump();
    return (moves: moves);
  }

  group('which files the one-source question is about', () {
    test('images the allowlist would send, and nothing else', () {
      bool img(String name, [String mime = '']) =>
          isSetImage(name: name, size: 10, mimeType: mime);
      expect(img('a.png', 'image/png'), isTrue);
      expect(img('b.heic'), isTrue);
      expect(img('c.jpg', 'image/jpeg'), isTrue);
      expect(img('notes.pdf', 'application/pdf'), isFalse);
      expect(img('main.py', 'text/plain'), isFalse);
    });

    test('an untyped .heic declares image/heic', () {
      expect(imageMimeOf('IMG_1.HEIC'), 'image/heic');
      expect(imageMimeOf('x.png', 'image/png'), 'image/png');
      expect(imageMimeOf('x.pdf', 'application/pdf'), isNull);
    });

    test("a set's pages: oldest first, then natural filename order", () {
      final out = orderFrames(
        [('IMG_10.PNG', 3), ('IMG_9.PNG', 3), ('IMG_2.PNG', 1)],
        name: (f) => f.$1,
        lastModified: (f) => f.$2,
      );
      expect(out.map((f) => f.$1), ['IMG_2.PNG', 'IMG_9.PNG', 'IMG_10.PNG']);
      expect(naturalCompare('img_9', 'IMG_10'), lessThan(0));
    });
  });

  group('the question', () {
    Future<void> pumpChoice(WidgetTester tester, int count,
        {VoidCallback? one, VoidCallback? separate}) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: KitImageSetChoice(
            count: count,
            onOne: one ?? () {},
            onSeparate: separate ?? () {},
          ),
        ),
      ));
    }

    testWidgets('names the count, carries the hint verbatim, both answers work',
        (tester) async {
      var one = 0, separate = 0;
      await pumpChoice(tester, 4,
          one: () => one++, separate: () => separate++);
      expect(find.text('Add these 4 images as one source?'), findsOneWidget);
      expect(kScrollHint,
          'Screenshots of one long scroll are joined into one picture.');
      expect(find.text(kScrollHint), findsOneWidget);
      await tester.tap(find.text('One source'));
      await tester.tap(find.text('Separate sources'));
      expect((one, separate), (1, 1));
    });

    testWidgets('over $kImageSetMax images, One source is held and says why',
        (tester) async {
      var one = 0;
      await pumpChoice(tester, kImageSetMax + 1, one: () => one++);
      expect(find.text('One source holds up to $kImageSetMax images.'),
          findsOneWidget);
      await tester.tap(find.text('One source'), warnIfMissed: false);
      expect(one, 0);
    });
  });

  testWidgets('the anatomy, in web order, with touch copy', (tester) async {
    await pumpBody(tester);
    final words = [
      'Drop files, or tap to add one',
      uploadAcceptHelp,
      KitQaLinkRow.placeholder,
      'Add an image set (up to 20)',
      'or connect a service',
      'Google Drive',
      'OneDrive',
      'Notion',
      'Dropbox',
    ];
    var lastY = -1.0;
    for (final w in words) {
      final f = w == KitQaLinkRow.placeholder
          ? find.text(w, findRichText: true)
          : find.text(w);
      expect(f, findsWidgets, reason: 'quick add lacks "$w"');
      final y = tester.getTopLeft(f.first).dy;
      expect(y, greaterThanOrEqualTo(lastY), reason: '"$w" is out of order');
      lastY = y;
    }
    // Nothing is going yet, and Add is held on an empty field.
    expect(find.text('Going to your library'), findsNothing);
    expect(
        tester
            .widget<KitDTap>(find.ancestor(
                of: find.text('Add'), matching: find.byType(KitDTap)))
            .enabled,
        isFalse);
  });

  group('the sheet', () {
    Future<void> openFrom(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(providers(Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: KitButton('Add a source',
                onPressed: () => QuickAdd.show(context)),
          ),
        ),
      )));
      await tester.tap(find.text('Add a source'));
      await tester.pumpAndSettle();
    }

    testWidgets('a refusal is brought into view over the foot, once',
        (tester) async {
      await openFrom(tester, const Size(390, 640));
      await tester.ensureVisible(_linkField);
      await tester.enterText(_linkField, 'not a link');
      await tester.pumpAndSettle();
      final position = Scrollable.of(tester.element(_linkField)).position;
      final from = position.pixels;
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      final said = find
          .textContaining('That doesn’t look like a link NoteLetter can read');
      expect(tester.getBottomLeft(said).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byType(KitQaFoot)).dy));
      expect(position.pixels, greaterThan(from),
          reason: 'it had to be brought');
      // The reader may scroll away from it.
      position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(position.pixels, 0);
    });

    testWidgets('on a phone it rises from the foot, with its foot',
        (tester) async {
      await openFrom(tester, const Size(390, 844));
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text(QuickAdd.title), findsOneWidget);
      expect(find.text(QuickAdd.subtitle), findsOneWidget);
      // Verbatim (sources.md §Quick add, 5.105.0): the constant read back
      // proves nothing about its words — F-220 shipped without "write a note".
      expect(QuickAdd.subtitle,
          'Drop a file, paste a link, write a note, or connect a service.');
      expect(find.text('What can I add?'), findsOneWidget);
      expect(find.text('More options →'), findsOneWidget);
      // The foot is outside the scrolling body, at the sheet's foot.
      expect(
          find.ancestor(
              of: find.text('More options →'),
              matching: find.byType(SingleChildScrollView)),
          findsNothing);
      expect(tester.getBottomLeft(find.byType(KitQaFoot)).dy,
          closeTo(tester.getBottomLeft(find.byType(BottomSheet)).dy, 1));
      // ×, and it is gone.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(QuickAdd), findsNothing);
    });

    testWidgets(
        'on a phone it covers the whole screen: the ROOT navigator, never the '
        "shell's, whose sheet sat between the header and a live tab bar",
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const shell = ValueKey('shell-navigator');
      await tester.pumpWidget(providers(Navigator(
        key: shell,
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (context) => Scaffold(
            body: Center(
              child: KitButton('Add a source',
                  onPressed: () => QuickAdd.show(context)),
            ),
          ),
        ),
      )));
      await tester.tap(find.text('Add a source'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(
          find.ancestor(
              of: find.byType(BottomSheet), matching: find.byKey(shell)),
          findsNothing);
      // The link row is web's 42 (+ its 1px border), not the theme's field.
      expect(tester.getSize(find.byType(KitQaLinkRow)).height, closeTo(44, 0.5));
    });

    testWidgets("wider it is web's dialog, 540 wide", (tester) async {
      await openFrom(tester, const Size(1280, 900));
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.getSize(find.byType(QuickAdd)).width,
          lessThanOrEqualTo(540));
    });

    testWidgets('What can I add? opens the reference sheet over it',
        (tester) async {
      await openFrom(tester, const Size(390, 844));
      await tester.tap(find.text('What can I add?'));
      await tester.pumpAndSettle();
      expect(
          find.text('Every kind of source NoteLetter reads, and the clever bits.'),
          findsOneWidget);
      expect(find.byType(QuickAdd), findsOneWidget,
          reason: 'quick add stays under it');
    });
  });

  testWidgets('More options → is the body’s move to Add a source',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(providers(Scaffold(
      body: Builder(
        builder: (context) => KitButton('Add a source',
            onPressed: () => QuickAdd.show(context)),
      ),
    )));
    await tester.tap(find.text('Add a source'));
    await tester.pumpAndSettle();
    // No router here: the sheet closes and the move goes nowhere.
    await tester.tap(find.text('More options →'));
    await tester.pumpAndSettle();
    expect(find.byType(QuickAdd), findsNothing);
  });

  testWidgets(
      '2+ images in one pick wait for the question; the rest go now — a '
      'refusal at the door is a row with its reason and no request',
      (tester) async {
    FilePicker.platform = _Picker([
      _png('IMG_10.PNG'),
      _png('IMG_9.PNG'),
      _png('IMG_2.PNG'),
      PlatformFile(name: 'main.py', size: 4, bytes: Uint8List(4)),
    ]);
    await pumpBody(tester);
    await tester.tap(find.text('Drop files, or tap to add one'));
    await tester.pump();
    expect(find.text('Add these 3 images as one source?'), findsOneWidget);
    expect(find.text('Going to your library'), findsOneWidget);
    expect(find.text('main.py'), findsOneWidget);
    expect(find.text('Source code files aren’t supported (.py).'),
        findsOneWidget);
    expect(find.text('Error'), findsOneWidget);
    expect(find.text('0 of 1 filed'), findsOneWidget);
    expect(wire.sent, isEmpty, reason: 'nothing is sent before the answer');

    // One source: one set, its pages in a scroll's order, one row.
    await tester.tap(find.text('One source'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Add these 3 images as one source?'), findsNothing);
    expect(find.text('3 images — one source'), findsOneWidget);
    final set = wire.sent.firstWhere(
        (r) => r.path.endsWith('fn_create_multi_image_session'));
    final files = ((set.data as Map)['files'] as List)
        .map((f) => (f as Map)['filename'])
        .toList();
    expect(files, ['IMG_2.PNG', 'IMG_9.PNG', 'IMG_10.PNG']);
    expect(((set.data as Map)['files'] as List).first['mimeType'], 'image/png');
    // No title given, none sent: the server names the set (api.js
    // uploadImageSet; "Image set (3 images)"). The row's "3 images" is a
    // label on this screen, and once stored as the title it read "1 images".
    expect((set.data as Map).containsKey('title'), isFalse);
  });

  testWidgets('Separate sources sends each image as its own source',
      (tester) async {
    wire = _Wire(status: 400, body: {'error': 'Not today.'});
    ApiService.instance.httpClientAdapter = wire;
    FilePicker.platform =
        _Picker([_png('a.png'), _png('b.png')]);
    await pumpBody(tester);
    await tester.tap(find.text('Drop files, or tap to add one'));
    await tester.pump();
    await tester.tap(find.text('Separate sources'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final sessions =
        wire.sent.where((r) => r.path.endsWith('fn_create_upload_session'));
    expect(sessions.length, 2);
    // Quick add says where each came from (5.51.0, `upload_origin`): the
    // app's own picker is `phone`.
    expect(sessions.map((r) => (r.data as Map)['origin']), ['phone', 'phone']);
    // The server's words reach each row.
    expect(find.text('Not today.'), findsNWidgets(2));
    expect(find.text('0 of 2 filed'), findsOneWidget);
  });

  testWidgets('seeded files are filed as if picked here', (tester) async {
    await pumpBody(tester, seed: [_png('one.png'), _png('two.png')]);
    await tester.pump();
    expect(find.text('Add these 2 images as one source?'), findsOneWidget);
  });

  testWidgets('a link: a row that files, and the field clears', (tester) async {
    await pumpBody(tester);
    await tester.enterText(_linkField, 'https://example.com/essay');
    await tester.pump();
    await tester.tap(find.text('Add'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(wire.sent.single.path, endsWith('fn_ingest_url'));
    expect(find.text('example.com/essay'), findsOneWidget);
    expect(find.text('added — indexing will begin shortly'), findsOneWidget);
    expect(find.text('Filed'), findsOneWidget);
    expect(find.text('1 of 1 filed'), findsOneWidget);
    expect(tester.widget<TextField>(_linkField).controller!.text,
        isEmpty);
  });

  testWidgets('a link refused at the door says why, and sends nothing',
      (tester) async {
    await pumpBody(tester);
    await tester.enterText(_linkField, 'not a link');
    await tester.pump();
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(wire.sent, isEmpty);
    expect(find.textContaining('That doesn’t look like a link NoteLetter can read'),
        findsOneWidget);
    expect(find.text('Error'), findsOneWidget);
    // The words come back to be corrected, as a refused note's do.
    expect(tester.widget<TextField>(_linkField).controller!.text, 'not a link');
  });

  group('Write a note (5.105.0, ADR-297, F-220; a capture since 5.114.0, F-239)', () {
    Finder noteField() => find.descendant(
        of: find.byType(KitQaNoteRow), matching: find.byType(TextField));

    // Xavier 2026-12-10, on his iPhone: "the quick notes should be
    // multiple-line input". One line tall read as a one-line input. And
    // 2026-12-11: "the horizontal space could be used more effectively" —
    // the pen and Save note beside a three-line field left it half the card.
    testWidgets('the field is three lines tall while empty, Enter is a new '
        'line, and it spans the card with Save note in a bar under it '
        '(sources.md §Quick add 3n)', (tester) async {
      await pumpBody(tester);
      final f = tester.widget<TextField>(noteField());
      expect(f.minLines, 3);
      expect(f.maxLines, isNull);
      expect(f.textInputAction, TextInputAction.newline);
      final field = tester.getRect(noteField());
      expect(field.height, greaterThanOrEqualTo(3 * 20.0),
          reason: 'three 20-tall lines, empty');
      expect(find.descendant(
          of: find.byType(KitQaNoteRow),
          matching: findKitIcon(Icons.edit_outlined)), findsNothing,
          reason: 'no glyph leads the field');
      final row = tester.getRect(find.byType(KitQaNoteRow));
      expect(field.left - row.left, closeTo(12 + 1, 1),
          reason: 'the field starts at the card\'s padding');
      expect(row.right - field.right, closeTo(12 + 1, 1),
          reason: 'and runs to its other side');
      final save = tester.getRect(find.ancestor(
          of: find.descendant(
              of: find.byType(KitQaNoteRow), matching: find.text('Save note')),
          matching: find.byType(AnimatedContainer)).first);
      expect(save.top, greaterThanOrEqualTo(field.bottom + 6 - 0.5),
          reason: 'Save note sits in a bar 6 under the field');
      expect(save.right, closeTo(field.right, 0.5),
          reason: 'at the bar\'s trailing edge');
    });

    // Since 5.114.0 (ADR-307) a note is a capture: written to
    // captures/{id}, filed by fn_file_capture, answered on the capture.
    String captureId() {
      final c = wire.sent.firstWhere((r) => r.path.endsWith('documents:commit'));
      final w = ((c.data as Map)['writes'] as List).single as Map;
      return (w['update']['name'] as String).split('/').last;
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<_Captures> asCapture() async {
      final fs = _Captures();
      FirestoreService.instance = fs;
      addTearDown(FirestoreService.resetInstance);
      ApiService.instance.tokenProvider = () async => _jwt;
      return fs;
    }

    testWidgets('a note is a capture: Filing while it is unanswered, then '
        'Filed with where it went, read from the note (3n)', (tester) async {
      final fs = await asCapture();
      await pumpBody(tester);
      await tester.enterText(noteField(), 'Herons stand still to fish. ');
      await tester.pump();
      await tester.tap(find.text('Save note'));
      await settle(tester);
      final w = ((wire.sent.single.data as Map)['writes'] as List).single as Map;
      expect(w['update']['fields'], {
        'user_id': {'stringValue': 'u-1'},
        'status': {'stringValue': 'pending'},
        'kind': {'stringValue': 'note'},
        'text': {'stringValue': 'Herons stand still to fish. '},
      }, reason: 'the words as written; no shelves chosen, no tag_ids');
      expect(wire.sent.where((r) => r.path.contains('fn_')), isEmpty);
      expect(tester.widget<TextField>(noteField()).controller!.text, isEmpty,
          reason: 'the write landed: the words leave the field');
      expect(find.text('Filing'), findsOneWidget);
      expect(find.text('filing…'), findsOneWidget);
      final id = captureId();
      fs.streams[id]!.add({'status': 'filing'});
      await tester.pump();
      expect(find.text('Filing'), findsOneWidget);
      fs.notes[id] = {
        'tag_ids': ['b'],
        'chosen_tag_ids': <String>[],
        'classified_tag_ids': ['b'],
        'classification': 'classified',
      };
      fs.streams[id]!.add({'status': 'filed', 'note_id': id});
      await settle(tester);
      expect(find.text('Filed on Birds.'), findsOneWidget);
      expect(find.text('Filed'), findsOneWidget);
    });

    testWidgets('refused: the row is Error with the capture\'s sentence, and '
        'the words come back into the field', (tester) async {
      final fs = await asCapture();
      await pumpBody(tester);
      await tester.enterText(noteField(), 'x');
      await tester.pump();
      await tester.tap(find.text('Save note'));
      await settle(tester);
      expect(tester.widget<TextField>(noteField()).controller!.text, isEmpty);
      fs.streams[captureId()]!.add({
        'status': 'refused',
        'error_message': 'Write something to save as a note.',
        'error_code': 'VALIDATION_ERROR',
        'text': 'x',
      });
      await settle(tester);
      expect(find.text('Write something to save as a note.'), findsOneWidget);
      expect(find.text('Error'), findsOneWidget);
      expect(tester.widget<TextField>(noteField()).controller!.text, 'x');
    });

    testWidgets('a failed write is the row\'s Error, and the words stay',
        (tester) async {
      await asCapture();
      wire.answers['documents:commit'] = (503, {'error': {'code': 503}});
      await pumpBody(tester);
      await tester.enterText(noteField(), 'x');
      await tester.pump();
      await tester.tap(find.text('Save note'));
      await settle(tester);
      expect(find.text('Error'), findsOneWidget);
      expect(tester.widget<TextField>(noteField()).controller!.text, 'x');
      expect(wire.sent.where((r) => r.path.contains('fn_')), isEmpty);
    });

    testWidgets('closing the sheet stops the watch: a later refusal is the '
        'capture_refused event\'s', (tester) async {
      final fs = await asCapture();
      await pumpBody(tester);
      await tester.enterText(noteField(), 'x');
      await tester.pump();
      await tester.tap(find.text('Save note'));
      await settle(tester);
      final id = captureId();
      expect(fs.streams[id]!.hasListener, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(fs.cancelled, [id]);
    });

    testWidgets('no capture to write (no uid): fn_add_note files it, and its '
        'row says where it went, in the answer\'s terms', (tester) async {
      wire = _Wire(body: const {
        'noteId': 'note-1',
        'tagIds': ['b'],
        'chosenTagIds': <String>[],
        'classifiedTagIds': ['b'],
        'classification': 'classified',
        'volumes': [
          {'documentId': 'notes_b', 'tagId': 'b', 'created': true}
        ],
      });
      ApiService.instance.httpClientAdapter = wire;
      await pumpBody(tester);
      await tester.enterText(noteField(), 'Herons stand still to fish.');
      await tester.pump();
      await tester.tap(find.text('Save note'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final sent = wire.sent.single;
      expect(sent.path, endsWith('fn_add_note'));
      expect(sent.data, {'text': 'Herons stand still to fish.'},
          reason: 'no shelves chosen: no tagIds key at all');
      expect(find.text('Filed on Birds.'), findsOneWidget);
      expect(find.text('Filed'), findsOneWidget);
      expect(tester.widget<TextField>(noteField()).controller!.text, isEmpty);
    });

    testWidgets('fn_add_note\'s refusal keeps the words, and its row is the '
        'server\'s sentence', (tester) async {
      wire = _Wire(status: 400, body: {'error': 'A note needs words.'});
      ApiService.instance.httpClientAdapter = wire;
      await pumpBody(tester);
      await tester.enterText(noteField(), 'x');
      await tester.pump();
      await tester.tap(find.text('Save note'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('A note needs words.'), findsOneWidget);
      expect(find.text('Error'), findsOneWidget);
      expect(tester.widget<TextField>(noteField()).controller!.text, 'x');
    });

    testWidgets('over the cap it says so and sends nothing', (tester) async {
      await pumpBody(tester);
      await tester.enterText(noteField(), 'a' * (noteMaxChars + 1));
      await tester.pump();
      expect(find.text(noteOverSentence), findsOneWidget);
      await tester.tap(find.text('Save note'), warnIfMissed: false);
      await tester.pump();
      expect(wire.sent, isEmpty);
    });
  });

  group('Connect, through the one entry point', () {
    testWidgets("a refusal is said under the chips, by the service's name",
        (tester) async {
      final cloud = _Cloud(answer: signInLinkMissing());
      final r = await pumpBody(tester, cloud: cloud);
      await tester.tap(find.text('Google Drive'));
      await tester.pump();
      expect(cloud.asked, ['google_drive']);
      expect(
          find.text('Google Drive — The sign-in link did not come back. '
              'Try connecting again.'),
          findsOneWidget);
      expect(find.byType(KitFailureInline), findsOneWidget);
      expect(find.text('Google Drive'), findsOneWidget,
          reason: 'the chip is pressable again');
      expect(r.moves, isEmpty);
    });

    testWidgets('a cancelled session leaves the chip pressable, and moves nothing',
        (tester) async {
      final cloud = _Cloud();
      final r = await pumpBody(tester, cloud: cloud);
      await tester.tap(find.text('Dropbox'));
      await tester.pump();
      expect(cloud.asked, ['dropbox']);
      expect(find.text('Dropbox'), findsOneWidget);
      expect(find.byType(KitFailureInline), findsNothing);
      expect(r.moves, isEmpty);
    });

    testWidgets('a session that came back moves the sheet to the Library',
        (tester) async {
      final r = await pumpBody(tester, cloud: _Cloud(hold: true));
      await tester.tap(find.text('Notion'));
      await tester.pump();
      expect(r.moves, ['return']);
      expect(CloudReturn.pending.value?.provider, 'notion',
          reason: 'the return is held for the Library to spend');
    });
  });

  testWidgets('dark: the sheet builds on the dark tokens', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(providers(
      Scaffold(
        body: SingleChildScrollView(
          child: QuickAdd(onMore: () {}, onReturn: () {}),
        ),
      ),
      dark: true,
    ));
    expect(find.text('Drop files, or tap to add one'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('kit §20.3: shelves at add (5.73.0, ADR-238)', () {
    /// What each request to [path] said about shelves, in order.
    List<Object?> shelvesSent(String path) => [
          for (final r in wire.sent)
            if (r.path.endsWith(path)) (r.data as Map)['tagIds'],
        ];

    Future<void> choose(WidgetTester tester, String title) async {
      await tester.tap(find.bySemanticsLabel('Add a shelf'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text(title));
      await letItLeave(tester);
    }

    Future<void> addLink(WidgetTester tester, String url) async {
      await tester.enterText(_linkField, url);
      await tester.pump();
      await tester.tap(find.text('Add'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('the row stands after the link row, before what is going',
        (tester) async {
      await pumpBody(tester);
      await addLink(tester, 'https://example.com/a');
      final link = tester.getTopLeft(find.byType(KitQaLinkRow)).dy;
      final row = tester.getTopLeft(find.text('Shelves')).dy;
      final going = tester.getTopLeft(find.text('Going to your library')).dy;
      expect(link, lessThan(row));
      expect(row, lessThan(going));
      expect(tags.starts, 1, reason: 'quick add can open over any page');
    });

    testWidgets('none chosen: no key at all, on every kind of add',
        (tester) async {
      FilePicker.platform = _Picker([_png('a.png'), _png('b.png')]);
      await pumpBody(tester);
      await addLink(tester, 'https://example.com/a');
      await tester.tap(find.text('Drop files, or tap to add one'));
      await tester.pump();
      await tester.tap(find.text('Separate sources'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Drop files, or tap to add one'));
      await tester.pump();
      await tester.tap(find.text('One source'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final bodies = [
        for (final r in wire.sent)
          if (r.data is Map &&
              RegExp(r'fn_(ingest_url|create_upload_session|create_multi_image_session)$')
                  .hasMatch(r.path))
            r.data as Map,
      ];
      expect(bodies.length, 4, reason: 'a link, two files, a set');
      for (final b in bodies) {
        expect(b.containsKey('tagIds'), isFalse, reason: '$b');
      }
    });

    testWidgets('each add takes the row as it stood when pressed',
        (tester) async {
      await pumpBody(tester);
      await choose(tester, 'Attention');
      await addLink(tester, 'https://example.com/one');
      await choose(tester, 'Birds');
      await addLink(tester, 'https://example.com/two');
      await tester.tap(find.bySemanticsLabel('Take Attention off'));
      await tester.pump();
      await addLink(tester, 'https://example.com/three');
      expect(shelvesSent('fn_ingest_url'), [
        ['a'],
        ['a', 'b'],
        ['b'],
      ]);
      expect(find.text('Attention'), findsNothing);
      expect(find.text('Birds'), findsOneWidget, reason: 'the row stays live');
    });

    test('the notifier copies at the door: a later change cannot reach an add',
        () async {
      final live = ['a'];
      final going = upload.addUrl('https://example.com/one', tagIds: live);
      live
        ..add('b')
        ..remove('a');
      await going;
      expect(shelvesSent('fn_ingest_url'), [
        ['a'],
      ], reason: 'the request is built after the token is awaited');
    });

    testWidgets('a set takes the row when pressed, not when its frames are read',
        (tester) async {
      final dir = Directory.systemTemp.createTempSync('qa-set');
      addTearDown(() => dir.deleteSync(recursive: true));
      PlatformFile onDisk(String name) {
        final f = File('${dir.path}/$name')..writeAsBytesSync([1, 2, 3, 4]);
        return PlatformFile(name: name, size: 4, path: f.path);
      }

      FilePicker.platform = _Picker([onDisk('a.png'), onDisk('b.png')]);
      await pumpBody(tester);
      await choose(tester, 'Attention');
      await tester.tap(find.text('Drop files, or tap to add one'));
      await tester.pump();
      // In real time: the press starts a real read of a real file, which a test's
      // fake clock would never let finish.
      await tester.runAsync(() async {
        await tester.tap(find.text('One source'));
        await tester.pump();
        // The frames are being read from disk, and the row is live meanwhile.
        expect(wire.sent.where((r) => r.path.endsWith('session')), isEmpty);
        await tester.tap(find.bySemanticsLabel('Take Attention off'));
        await tester.pump();
        expect(find.text('Attention'), findsNothing);
        for (var i = 0;
            i < 200 &&
                !wire.sent.any(
                    (r) => r.path.endsWith('fn_create_multi_image_session'));
            i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      expect(shelvesSent('fn_create_multi_image_session'), [
        ['a'],
      ]);
    });

    testWidgets('a file and a set carry it too', (tester) async {
      FilePicker.platform = _Picker([
        _png('a.png'),
        _png('b.png'),
      ]);
      await pumpBody(tester);
      await choose(tester, 'Attention');
      await tester.tap(find.text('Drop files, or tap to add one'));
      await tester.pump();
      await tester.tap(find.text('One source'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(shelvesSent('fn_create_multi_image_session'), [
        ['a'],
      ]);
      await tester.tap(find.text('Drop files, or tap to add one'));
      await tester.pump();
      await tester.tap(find.text('Separate sources'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(shelvesSent('fn_create_upload_session'), [
        ['a'],
        ['a'],
      ]);
    });

    testWidgets('a shelf deleted since it was chosen goes, and is not sent',
        (tester) async {
      await pumpBody(tester);
      await choose(tester, 'Attention');
      await choose(tester, 'Birds');
      tags.deliver([shelf('b', 'Birds')]);
      await tester.pump();
      expect(find.text('Attention'), findsNothing);
      await addLink(tester, 'https://example.com/one');
      expect(shelvesSent('fn_ingest_url'), [
        ['b'],
      ]);
    });

    testWidgets(
        'a shelf just made goes on the next add before the read delivers it',
        (tester) async {
      wire = _Wire(body: const {'docId': 'n1', 'tagId': 'made'});
      ApiService.instance.httpClientAdapter = wire;
      await pumpBody(tester);
      await tester.tap(find.bySemanticsLabel('Add a shelf'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(
          find.byKey(const ValueKey('shelf-pick-search')), 'Field notes');
      await tester.pump();
      await tester.tap(find.textContaining('Create', findRichText: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('It goes on what you add next.'), findsOneWidget);
      expect(find.text('Find sources that belong here'), findsNothing,
          reason: 'the library holds no complete source');

      await tester.tap(find.text('Create shelf'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await letItLeave(tester);
      expect(find.text('It goes on what you add next.'), findsNothing,
          reason: 'the sheet closed, and the reader stayed');
      final made = wire.sent.singleWhere((r) => r.path.endsWith('fn_create_tag'));
      expect((made.data as Map)['title'], 'Field notes');

      // tags.shelves never had `made`: never a choice with no chip, and the add
      // carries it.
      expect(find.text('Field notes'), findsOneWidget);
      await addLink(tester, 'https://example.com/one');
      expect(shelvesSent('fn_ingest_url'), [
        ['made'],
      ]);

      tags.deliver([shelf('made', 'Field notes'), ...tags.shelves]);
      await tester.pump();
      expect(find.text('Field notes'), findsOneWidget, reason: 'the same chip');
    });

    testWidgets("a refused shelf is that row's own line, in the server's words",
        (tester) async {
      const sentence = 'One of the shelves you chose no longer exists. '
          'Take it off and try again.';
      wire = _Wire(status: 404, body: const {'error': sentence});
      ApiService.instance.httpClientAdapter = wire;
      await pumpBody(tester);
      await choose(tester, 'Attention');
      await addLink(tester, 'https://example.com/one');
      expect(find.text(sentence), findsOneWidget);
      expect(find.text('Attention'), findsOneWidget,
          reason: 'the chip stays, to be taken off');
    });

    testWidgets('a seeded opening sends what it was handed with none',
        (tester) async {
      await pumpBody(tester,
          seed: [PlatformFile(name: 'one.pdf', size: 4, bytes: Uint8List(4))]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final session =
          wire.sent.singleWhere((r) => r.path.endsWith('fn_create_upload_session'));
      expect((session.data as Map).containsKey('tagIds'), isFalse);
    });

    testWidgets('a second opening starts with nothing chosen', (tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(providers(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => QuickAdd.show(context),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await choose(tester, 'Attention');
      expect(find.text('Attention'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Shelves'), findsNothing, reason: 'closed');

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Shelves'), findsOneWidget);
      expect(find.text('Attention'), findsNothing,
          reason: 'closing the host drops the choice');
      await addLink(tester, 'https://example.com/one');
      expect(shelvesSent('fn_ingest_url'), [null]);
    });
  });

  group('kit §20.4: priority and pin at add (5.101.0, ADR-294)', () {
    /// Each add request's §20.4 keys, in order.
    List<Map<String, Object?>> weightSent() => [
          for (final r in wire.sent)
            if (r.data is Map &&
                RegExp(r'fn_(ingest_url|create_upload_session|create_multi_image_session)$')
                    .hasMatch(r.path))
              {
                for (final k in ['sourcePriority', 'includeInNextLetter'])
                  if ((r.data as Map).containsKey(k)) k: (r.data as Map)[k],
              },
        ];

    Future<void> addLink(WidgetTester tester, String url) async {
      await tester.enterText(_linkField, url);
      await tester.pump();
      await tester.tap(find.text('Add'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    Future<void> tapText(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pump();
      await tester.tap(find.text(text));
      await tester.pump();
    }

    testWidgets('the block stands under the shelves, Default lit and off',
        (tester) async {
      await pumpBody(tester);
      final shelves = tester.getTopLeft(find.text('Shelves')).dy;
      final label = tester.getTopLeft(find.text('Priority')).dy;
      expect(shelves, lessThan(label));
      expect(
          tester
              .widget<KitSlideSwitch<String>>(find.byType(KitSlideSwitch<String>))
              .value,
          'default');
      expect(tester.widget<KitCheckRow>(find.byType(KitCheckRow)).value, isFalse);
    });

    testWidgets('each add takes the choice as it stood when pressed',
        (tester) async {
      await pumpBody(tester);
      await addLink(tester, 'https://example.com/zero');
      await tapText(tester, 'High');
      await tapText(tester, KitAddPriority.pinTitle);
      await addLink(tester, 'https://example.com/one');
      await tapText(tester, 'Low');
      await tapText(tester, KitAddPriority.pinTitle);
      await addLink(tester, 'https://example.com/two');
      await tapText(tester, 'Default');
      await addLink(tester, 'https://example.com/three');
      expect(weightSent(), [
        <String, Object?>{},
        {'sourcePriority': 0.8, 'includeInNextLetter': true},
        {'sourcePriority': 0.2},
        <String, Object?>{},
      ]);
    });

    testWidgets('a file and a set carry it too', (tester) async {
      FilePicker.platform = _Picker([_png('a.png'), _png('b.png')]);
      await pumpBody(tester);
      await tapText(tester, 'Normal');
      await tester.tap(find.text('Drop files, or tap to add one'));
      await tester.pump();
      await tester.tap(find.text('One source'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      FilePicker.platform = _Picker([_png('c.png')]);
      await tester.tap(find.text('Drop files, or tap to add one'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(weightSent(), [
        {'sourcePriority': 0.5},
        {'sourcePriority': 0.5},
      ]);
    });

    testWidgets('a seeded opening sends what it was handed with neither',
        (tester) async {
      await pumpBody(tester,
          seed: [PlatformFile(name: 'one.pdf', size: 4, bytes: Uint8List(4))]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(weightSent(), [<String, Object?>{}]);
    });
  });
}

/// The link row's field: quick add also holds the note row's (5.105.0).
final _linkField = find.descendant(
    of: find.byType(KitQaLinkRow), matching: find.byType(TextField));
