// 5.10.0 (ADR-170) — a stitched scroll, as this client draws it (F-117), and
// since 5.112.0 (ADR-305, F-230) where it is drawn.
//
// An image set whose pages were one continuous scroll is re-typed `image` with
// a `stitch` record by the run that joined them. Its Original is the
// screenshots that were uploaded: a document carrying `stitch` is `set`-shaped
// (§6.4.2 rule 2), so the tray says View images and both surfaces draw the
// §15.2 gallery; the joined picture is offered beneath it (§15.2 rule 5). What
// the contract suite cannot see is the drawing: §15.1 rule 4 (a tall picture
// is READ at the stage's width in a stage that scrolls, decoded at the width
// it is drawn — never fitted into a sliver, never decoded at 200 MB), the
// caption and its control under the grid, and the hint sentence on the set
// entry.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/pages/sources/source_sheet.dart';
import 'package:flutter_app/shared/upload_types.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

// `NetworkImage` reaches for the network in a widget test; every image here is
// a 1x1 PNG (kit_smoke_test.dart's reason).
final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
    'YPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

class _Overrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? _) => _Client();
}

class _Client implements HttpClient {
  @override
  bool autoUncompress = true;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _Request();
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Request implements HttpClientRequest {
  @override
  final HttpHeaders headers = _Headers();
  @override
  Future<HttpClientResponse> close() async => _Response();
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Response implements HttpClientResponse {
  @override
  int get statusCode => HttpStatus.ok;
  @override
  int get contentLength => _png.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(_png).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Headers implements HttpHeaders {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  setUpAll(() => HttpOverrides.global = _Overrides());
  tearDownAll(() => HttpOverrides.global = null);

  Future<void> pump(WidgetTester tester, Widget child,
      {Brightness brightness = Brightness.light,
      Size size = const Size(800, 1000)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MaterialApp(
      theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
  }

  group('documents.stitch', () {
    test('read when it is a real record, dropped when it is not', () {
      final s = DocumentStitch.fromJson(
          {'frame_count': 6, 'order': 'given', 'width': 1170, 'height': 11646, 'joins': []});
      expect(s!.frameCount, 6);
      expect(s.tall, isTrue);
      expect(DocumentStitch.fromJson(null), isNull);
      expect(DocumentStitch.fromJson({'frame_count': 0}), isNull,
          reason: '"Joined from 0 screenshots" is worse than no caption');
      final doc = Document.fromJson('d1', {
        'type': 'image', 'mime_type': 'image_set', 'status': 'complete',
        'stitch': {'frame_count': 3, 'width': 390, 'height': 3120},
      });
      expect(doc.stitch!.frameCount, 3);
      expect(Document.fromJson('d2', {'type': 'image'}).stitch, isNull);
    });
  });

  group('§6.4.2 rule 2 — a document carrying stitch is a set (ADR-305)', () {
    const st = DocumentStitch(frameCount: 6, width: 390, height: 3120);
    test('the shape is read from stitch, ahead of the type table', () {
      expect(kitSourceShape(type: 'image', gcsPath: 'raw/u/s/stitched.png',
              stitch: st), 'set');
      expect(kitSourceShape(type: 'image', gcsPath: 'raw/u/p.jpg',
              stitch: null), 'file',
          reason: 'an ordinary picture keeps the file shape');
      expect(kitSourceShape(type: 'image_set', stitch: null), 'set',
          reason: 'a set a later run put back stays a set');
      // Whatever the type: the condition is `stitch`, never `type`.
      expect(kitSourceShape(type: 'pdf', stitch: st), 'set');
    });

    test('its kind stays the image\'s; the tray offers View images', () {
      final doc = Document.fromJson('d1', {
        'title': 'A long thread, six screenshots',
        'type': 'image', 'mime_type': 'image_set', 'status': 'processing',
        'gcs_path': 'raw/u/image_sets/d1/stitched.png',
        'stitch': {'frame_count': 6, 'width': 390, 'height': 3120},
      });
      expect(kitDocKind(doc.type), kitDocKind('image'));
      expect(SourceSheet.labelFor(doc), 'View images');
      expect(SourceSheet.iconFor(doc), Icons.layers_outlined);
      final plain = Document.fromJson('d2', {
        'title': 'photo.jpg', 'type': 'image', 'status': 'complete',
        'gcs_path': 'raw/u/image/d2.jpg',
      });
      expect(SourceSheet.labelFor(plain), 'View file');
    });

    test('the joined part is built from the record, and only for a stitch', () {
      final doc = Document.fromJson('d1', {
        'title': 'A long thread', 'type': 'image', 'status': 'complete',
        'stitch': {'frame_count': 6, 'width': 390, 'height': 3120},
      });
      final j = KitJoinedPicture.of(doc, url: 'https://x.test/stitched.png')!;
      expect(j.frameCount, 6);
      expect((j.width, j.height), (390, 3120));
      expect(KitJoinedPicture.of(doc, url: null)!.url, isNull);
      expect(KitJoinedPicture.of(doc, url: '')!.url, isNull,
          reason: 'an empty signed_url is no picture');
      expect(
          KitJoinedPicture.of(
              Document.fromJson('d3', {'type': 'image_set', 'status': 'complete'}),
              url: null),
          isNull);
    });
  });

  group('§15.2 rule 5 — the screenshots, and the joined picture beneath them', () {
    const frames = [
      KitSetMember(name: 'IMG_2040.PNG', signedUrl: 'https://x.test/0.png'),
      KitSetMember(name: 'IMG_2041.PNG', signedUrl: 'https://x.test/1.png'),
    ];
    const joined = KitJoinedPicture(
      url: 'https://x.test/stitched.png',
      frameCount: 6,
      width: 1170,
      height: 11646,
      title: 'A long thread',
    );
    final inGallery = find.byType(KitSourceSetGallery);
    Finder stage() => find.descendant(
        of: inGallery, matching: find.byType(SingleChildScrollView));

    testWidgets('caption and View joined picture under the grid; pressed, the '
        'picture in place, tall and decoded downsampled; pressed again, gone',
        (tester) async {
      for (final b in Brightness.values) {
        await pump(
          tester,
          const KitSourceSetGallery(members: frames, joined: joined),
          brightness: b,
          size: const Size(2400, 3600),
        );
        // The frames are the gallery: two tiles, the count, no picture yet.
        expect(find.text('IMG_2040.PNG'), findsOneWidget);
        expect(find.text('2 pages'), findsOneWidget);
        expect(find.text('Joined from 6 screenshots of one scroll.'),
            findsOneWidget);
        expect(find.text('View joined picture'), findsOneWidget);
        expect(stage(), findsNothing,
            reason: 'the picture waits for the press');
        // The caption sits UNDER the grid.
        expect(
            tester.getTopLeft(find.text('Joined from 6 screenshots of one scroll.')).dy,
            greaterThan(tester.getBottomLeft(find.text('IMG_2041.PNG')).dy));

        await tester.ensureVisible(find.text('View joined picture'));
        await tester.tap(find.text('View joined picture'));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(tester.takeException(), isNull);
        expect(find.text('Hide joined picture'), findsOneWidget);
        expect(stage(), findsOneWidget, reason: 'the tall stage must scroll');
        final img = tester.widget<Image>(find.descendant(
            of: stage(), matching: find.byType(Image)));
        // Drawn at the stage's width (never past its own 1170 px), decoded
        // at that width x at most 2 — not at the picture's full size.
        expect(img.fit, BoxFit.fitWidth);
        expect(img.image, isA<ResizeImage>(),
            reason: 'Image.network with cacheWidth wraps it in a ResizeImage');
        final w = (img.image as ResizeImage).width!;
        expect(w, lessThanOrEqualTo(1170 * 2));
        expect(w, greaterThan(0));
        // Never the full-size view: a 1:15 picture fitted is a sliver.
        expect(find.byType(KitLightbox), findsNothing);

        await tester.tap(find.text('Hide joined picture'));
        await tester.pump(const Duration(milliseconds: 50));
        expect(stage(), findsNothing);
        expect(find.text('View joined picture'), findsOneWidget);
      }
    });

    testWidgets('the revealed stage scrolls under a real drag before its bytes '
        'decode — the record reserves its height', (tester) async {
      // The 1x1 test PNG is not tall: the height is the RECORD's (web's
      // width/height attributes), so the stage has something to scroll from
      // its first frame. Inside a scrolling body, as the §15 sheet holds it.
      await pump(tester,
          const KitSourceSetGallery(members: frames, joined: joined),
          size: const Size(2400, 3600));
      await tester.ensureVisible(find.text('View joined picture'));
      await tester.tap(find.text('View joined picture'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final img = tester.widget<Image>(
          find.descendant(of: stage(), matching: find.byType(Image)));
      expect(img.height, isNotNull);
      expect(img.height! / img.width!, closeTo(11646 / 1170, 0.01));
      final inner = tester.state<ScrollableState>(find
          .descendant(of: stage(), matching: find.byType(Scrollable))
          .first);
      // Only a real gesture proves a pane scrolls.
      await tester.drag(stage(), const Offset(0, -200));
      await tester.pump(const Duration(milliseconds: 300));
      expect(inner.position.pixels, greaterThan(0),
          reason: 'the stage, not the body around it, takes the drag');
    });

    testWidgets('narrow: the control drops under the sentence, at the end',
        (tester) async {
      // 500 logical px wide, where the two do not fit on one line in the
      // test font (Ahem: every glyph a 1em square) — a phone sheet's gallery
      // (web `.srcset-joined { flex-wrap: wrap }`, the control's
      // `margin-left: auto`).
      await pump(tester,
          const KitSourceSetGallery(members: frames, joined: joined),
          size: const Size(1500, 3000));
      final sentence = find.text('Joined from 6 screenshots of one scroll.');
      final control = find.text('View joined picture');
      expect(tester.getTopLeft(control).dy,
          greaterThan(tester.getBottomLeft(sentence).dy),
          reason: 'the control wraps to its own line');
      final gallery = tester.getRect(inGallery);
      expect(gallery.right - tester.getTopRight(control).dx, lessThan(20),
          reason: 'and keeps to the end of it (14px inset)');
    });

    testWidgets('no signed_url: the caption stays and the control is not drawn',
        (tester) async {
      await pump(
        tester,
        const KitSourceSetGallery(
          members: frames,
          joined: KitJoinedPicture(url: null, frameCount: 6),
        ),
        size: const Size(2400, 3600),
      );
      expect(find.text('Joined from 6 screenshots of one scroll.'),
          findsOneWidget);
      expect(find.textContaining('joined picture'), findsNothing);
    });

    testWidgets('an image set that is not a scroll draws no joined part',
        (tester) async {
      await pump(tester, const KitSourceSetGallery(members: frames),
          size: const Size(2400, 3600));
      expect(find.textContaining('Joined from'), findsNothing);
      expect(find.textContaining('joined picture'), findsNothing);
    });
  });

  group('§15.1 — the file view carries no stitched caption since 5.112.0', () {
    testWidgets('an ordinary photo keeps the fit-inside rule and no caption',
        (tester) async {
      await pump(
        tester,
        const KitSourceFileView(
          title: 'photo.jpg',
          url: 'https://x.test/photo.jpg',
          stage: KitStage.image,
        ),
      );
      expect(find.textContaining('Joined from'), findsNothing);
      final img = tester.widget<Image>(find.descendant(
          of: find.byType(KitSourceFileView), matching: find.byType(Image)));
      expect(img.fit, BoxFit.contain);
    });
  });

  test('the hint sentence is the spec\'s, verbatim', () {
    expect(kScrollHint, 'Screenshots of one long scroll are joined into one picture.');
  });
}
