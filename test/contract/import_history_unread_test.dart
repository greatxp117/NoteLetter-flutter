// Import history claims nothing it has not read (web
// `tests/contract/import-history-unread.test.js`; INV-24).
//
// "Nothing has come in from Notion yet." stood there before the read had
// answered, under a refused one, and under a full window of another service's
// jobs, which holds the newest fifty of every service together.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/cloud_integration.dart';
import 'package:flutter_app/models/import_job.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'sources_harness.dart';

const _notion = CloudIntegration(provider: 'notion', tokenValid: true);

class _Read extends QuietCloud {
  @override
  bool get integrationsLoaded => true;
  @override
  List<CloudIntegration> get integrations => const [_notion];
  @override
  CloudIntegration? integrationFor(String provider) =>
      provider == 'notion' ? _notion : null;
}

/// The listing answers at once; the import when the test lets it.
class _Api implements HttpClientAdapter {
  final import = Completer<(int, Object)>();
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final (status, body) = options.path.contains('fn_list_cloud_files')
        ? (
            200,
            <String, Object?>{
              'items': [
                {'id': 'f1', 'name': 'Sermon notes', 'type': 'file'},
              ],
              'nextPageToken': null,
            }
          )
        : await import.future;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

ImportJob _job(int i, String provider) => ImportJob(
      id: 'j$i',
      provider: provider,
      providerFileName: 'File $i',
      status: 'complete',
      mimeType: 'application/pdf',
      createdAt: DateTime.now().millisecondsSinceEpoch - i * 1000,
    );

void main() {
  late StreamController<List<ImportJob>> jobs;
  setUp(() {
    KitPageTools.instance.reset();
    jobs = StreamController<List<ImportJob>>.broadcast();
  });
  tearDown(() => ApiService.instance.resetTestSeams());

  final none = find.textContaining('Nothing has come in from Notion yet');

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<_Read> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cloud = _Read();
    await pumpServicePage(tester, SourcesStubService(jobs: jobs.stream),
        provider: 'notion', cloud: cloud);
    await frames(tester);
    return cloud;
  }

  testWidgets('it claims nothing before the read answers, then says there is '
      'nothing', (tester) async {
    await open(tester);
    expect(none, findsNothing);
    jobs.add(const []);
    await frames(tester);
    expect(none, findsOneWidget);
  });

  testWidgets('nor when the read is refused', (tester) async {
    await open(tester);
    jobs.addError(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
    await frames(tester);
    expect(none, findsNothing);
    expect(find.textContaining('Import status could not be read'),
        findsOneWidget);
  });

  testWidgets('it says how far it looked when a full window holds only '
      'another service\'s', (tester) async {
    await open(tester);
    jobs.add([for (var i = 0; i < 50; i++) _job(i, 'google_drive')]);
    await frames(tester);
    expect(none, findsNothing);
    expect(
        find.text('Nothing from Notion in the most recent 50 import jobs.'),
        findsOneWidget);
  });

  testWidgets('an import on its way holds Close, so its refusal has the picker '
      'to be said in', (tester) async {
    ApiService.instance.tokenProvider = () async => 'test-token';
    final api = ApiService.instance.httpClientAdapter = _Api();
    final cloud = await open(tester);
    jobs.add(const []);
    unawaited(cloud.openPicker('notion'));
    await frames(tester);
    await tester.tap(find.byType(KitCheckbox));
    await tester.pump();
    await tester.tap(find.text('Import 1 item'));
    await frames(tester);
    await tester.tap(find.widgetWithText(KitSettingLink, 'Close'),
        warnIfMissed: false);
    await frames(tester);
    api.import.complete((400, {'error': 'Notion did not answer.'}));
    await frames(tester);
    expect(find.text('Notion did not answer.'), findsOneWidget);
    await tester.tap(find.widgetWithText(KitSettingLink, 'Close'));
    await frames(tester);
    expect(cloud.browseProvider, isNull);
  });
}
