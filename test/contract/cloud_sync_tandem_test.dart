import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/models/chunk.dart';
import 'package:flutter_app/models/cloud_file.dart';
import 'package:flutter_app/models/cloud_integration.dart';
import 'package:flutter_app/models/import_job.dart';
import 'package:flutter_app/models/organization_settings.dart';
import 'package:flutter_app/models/organization_suggestion.dart';
import 'package:flutter_app/models/study.dart';
import 'package:flutter_app/pages/reader/reorganize_sheet.dart';
import 'package:flutter_app/pages/settings/sources_section.dart';
import 'package:flutter_app/pages/sources/cloud_sync_copy.dart';
import 'package:flutter_app/pages/sources/sync_settings_panel.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_app/shared/upload_types.dart';
import 'package:flutter_app/state/cloud_notifier.dart';
import 'package:flutter_app/state/org_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'sources_harness.dart';
import '../support/kit_icon_finder.dart';

/// The Flutter tandem of contracts 4.89.0–4.92.0 (the cloud-sync audit,
/// CS-1..CS-4, ADR-123..126; QUEUE F-48). The reference is
/// `NoteLetter-web@12daabd` and its `cloud-sync-tandem.test.js`. Each case is
/// a sentence or a control the backend now answers and this client did not
/// draw: a disconnect that promised a revocation OneDrive and Notion cannot
/// perform, a checkbox on a file the import classifier refuses, an import
/// refusal that was a toast, a `skipped` approve that blamed another tab when
/// the provider was gone, a reorganization that read "created" with no file
/// written, a stale plan whose 409 left the same button on screen, and an
/// approved move whose failure never reached the screen.

/// Answers each request from [reply] and records what was sent.
class _Recorder implements HttpClientAdapter {
  _Recorder(this.reply);

  final (int, Object) Function(RequestOptions o) reply;
  final List<RequestOptions> sent = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    sent.add(options);
    final (status, body) = reply(options);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Holds each request until [answer] — so a busy state can be looked at.
class _Held implements HttpClientAdapter {
  final List<RequestOptions> sent = [];
  final _reply = Completer<(int, Object)>();

  void answer(int status, Object body) => _reply.complete((status, body));

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    sent.add(options);
    final (status, body) = await _reply.future;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

/// A connected provider, without a network read.
class _ConnectedCloud extends QuietCloud {
  _ConnectedCloud(this.integration);
  final CloudIntegration integration;

  @override
  CloudIntegration? integrationFor(String provider) =>
      provider == integration.provider ? integration : null;
}

/// The Sources stub, plus the one-document suggestion listener.
class _OrgStub extends SourcesStubService {
  _OrgStub({super.suggestions, this.one});
  final Stream<OrganizationSuggestion?> Function(String id)? one;

  @override
  Stream<OrganizationSuggestion?> subscribeOrganizationSuggestion(String id) =>
      one?.call(id) ?? const Stream.empty();
}

const _xlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

void main() {
  setUp(() => ApiService.instance.tokenProvider = () async => 'test-token');
  tearDown(() {
    ApiService.instance.resetTestSeams();
    FirestoreService.resetInstance();
  });

  group('disconnect and the grant (4.89.0 ADR-123 §5, 4.90.0 ADR-124 §7)', () {
    test('the confirm never promises a revocation OneDrive or Notion cannot '
        'perform', () {
      for (final (id, name) in [('onedrive', 'OneDrive'), ('notion', 'Notion')]) {
        final copy = disconnectRevokeCopy(id, name)!;
        expect(copy, contains('doesn’t let apps remove their own access'));
        expect(copy, contains('until you remove it'));
      }
      for (final (id, name) in [
        ('google_drive', 'Google Drive'),
        ('dropbox', 'Dropbox')
      ]) {
        final copy = disconnectRevokeCopy(id, name)!;
        expect(copy, contains('asks $name to revoke'),
            reason: 'best-effort: the confirm says it will ASK');
        expect(copy, isNot(contains('revoked')));
      }
    });

    test('the confirm says downloaded files finish', () {
      final c = disconnectConsequences('Dropbox');
      expect(c, contains('haven’t downloaded yet'));
      expect(c, contains('Files that have already downloaded will finish'));
    });

    test('revoked true · false · null · absent are four sentences', () {
      expect(disconnectOutcome('google_drive', 'Google Drive', true),
          contains('confirmed NoteLetter’s access is revoked'));
      expect(disconnectOutcome('dropbox', 'Dropbox', false),
          contains('didn’t confirm'));
      expect(disconnectOutcome('notion', 'Notion', null),
          contains('keeps NoteLetter listed until you remove it'));
      expect(disconnectOutcome('notion', 'Notion', revokedAbsent),
          'Notion is disconnected.',
          reason: 'a backend that never asked says nothing about the grant');
    });

    test('the notifier keeps a JSON null apart from an absent key', () async {
      var body = <String, Object?>{'disconnected': 'notion', 'revoked': null};
      ApiService.instance.httpClientAdapter = _Recorder((_) => (200, body));
      final c = QuietCloud();
      expect(await c.disconnect('notion'), isNull);
      expect(c.lastDisconnect!.$1, 'notion');
      expect(c.lastDisconnect!.$2, isNull);

      body = {'disconnected': 'onedrive'};
      await c.disconnect('onedrive');
      expect(identical(c.lastDisconnect!.$2, revokedAbsent), isTrue);
      c.dispose();
    });

    // Disconnect is on the service's page since 5.59.0 (ADR-213), behind its
    // §18 confirm; on success the page leaves for the Library, whose note says
    // what the provider answered.
    testWidgets('Disconnect confirms on the page, and the page leaves',
        (tester) async {
      ApiService.instance.httpClientAdapter = _Recorder(
          (_) => (200, {'disconnected': 'google_drive', 'revoked': false}));
      final cloud = _ConnectedCloud(const CloudIntegration(
          provider: 'google_drive', tokenValid: true, folderIds: ['f1']));
      final router = await pumpServicePage(tester, SourcesStubService(),
          provider: 'google_drive', cloud: cloud);
      final row = find.widgetWithText(KitServiceRow, 'Google Drive');
      final disconnect =
          find.descendant(of: row, matching: find.widgetWithText(KitLibAct, 'Disconnect'));
      await tester.ensureVisible(disconnect);
      await tester.tap(disconnect);
      await tester.pumpAndSettle();
      expect(find.text('Disconnect Google Drive?'), findsOneWidget);
      expect(find.textContaining('asks Google Drive to revoke'), findsOneWidget);
      expect(find.textContaining('Files that have already downloaded will finish'),
          findsOneWidget);
      await tester.tap(find.widgetWithText(KitButton, 'Disconnect').last);
      await tester.pumpAndSettle();
      expect(routerPath(router), '/sources');
      expect(cloud.lastDisconnect!.$1, 'google_drive');
    });

    testWidgets('the outcome stands on the Library, not in a toast',
        (tester) async {
      await pumpSources(tester, SourcesStubService(),
          cloud: _DisconnectedCloud());
      expect(
          find.descendant(
              of: find.byType(KitLibNote),
              matching: find.textContaining('didn’t confirm')),
          findsOneWidget);
    });
  });

  group('the import picker (4.91.0, ADR-125)', () {
    test('a file the classifier refuses says why; an import it reads does not',
        () {
      CloudFile f(String name, String? mime, {bool exportable = false}) =>
          CloudFile(
              id: name,
              name: name,
              type: 'file',
              mimeType: mime,
              exportable: exportable);
      expect(cloudFileRefusal('google_drive', f('Budget.xlsx', _xlsx)),
          contains('isn’t a supported file type'));
      expect(cloudFileRefusal('google_drive', f('Old.doc', 'application/msword')),
          contains('Save it as .docx'));
      expect(
          cloudFileRefusal(
              'onedrive', f('Essay.docx', 'application/octet-stream')),
          isNull,
          reason: 'octet-stream is no type — the extension decides');
      expect(
          cloudFileRefusal('google_drive',
              f('Notes', 'application/vnd.google-apps.document', exportable: true)),
          isNull,
          reason: 'a Google-native file Drive exports is never classified');
      expect(cloudFileRefusal('notion', f('Page', null)), isNull);
      expect(
          cloudFileRefusal('google_drive',
              const CloudFile(id: 'd', name: 'Docs', type: 'folder')),
          isNull);
    });

    (int, Object) listing(RequestOptions o) {
      if (o.path.contains('fn_list_cloud_files')) {
        return (200, {
          'items': [
            {'id': 'a', 'name': 'Budget.xlsx', 'type': 'file', 'mime_type': _xlsx},
            {'id': 'b', 'name': 'Essay.pdf', 'type': 'file', 'mime_type': 'application/pdf'},
          ],
          'nextPageToken': null,
        });
      }
      return (400, {
        'error': 'Unknown keys: folder_idz. Accepted: provider, folder_ids, file_ids.',
        'error_code': 'UNKNOWN_KEYS',
      });
    }

    /// Opens the picker without awaiting it inside the fake-async zone, then
    /// lets the listing land with bounded pumps (the picker draws a spinner).
    Future<void> openPicker(WidgetTester tester, CloudNotifier c, String p) async {
      unawaited(c.openPicker(p));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('the Notion advisory stands on the IMPORT picker',
        (tester) async {
      ApiService.instance.httpClientAdapter = _Recorder(listing);
      final cloud = _ConnectedCloud(
          const CloudIntegration(provider: 'notion', tokenValid: true));
      await pumpServicePage(tester, SourcesStubService(),
          provider: 'notion', cloud: cloud);
      await openPicker(tester, cloud, 'notion');
      expect(find.textContaining('Notion only shares the pages you ticked'),
          findsOneWidget,
          reason: 'ADR-026 §3, as the sync picker has it');
      expect(find.textContaining('isn’t a supported file type'), findsNothing,
          reason: 'a Notion page is read as text, never classified');
    });

    testWidgets(
        'the picker is the reference\'s flat panel: a Root crumb and the '
        'counter, no title or close, Import N items + Cancel (F-61)',
        (tester) async {
      ApiService.instance.httpClientAdapter = _Recorder(listing);
      final drive = _ConnectedCloud(const CloudIntegration(
          provider: 'google_drive', tokenValid: true));
      await pumpServicePage(tester, SourcesStubService(),
          provider: 'google_drive', cloud: drive);
      await openPicker(tester, drive, 'google_drive');

      expect(find.text('Root'), findsOneWidget);
      // Files are uncapped since 5.56.0 (ADR-208): a count, not a fraction.
      expect(find.text('0/20 folders · 0 files'), findsOneWidget);
      expect(find.textContaining('Import from'), findsNothing,
          reason: 'no title row — Cancel is the way out');
      expect(find.byTooltip('Close'), findsNothing);
      // On a service's page (web `.lx-cloud`) the confirm and Cancel are
      // words, not buttons (F-207's folder-contents pair).
      final button = find.widgetWithText(KitProcLink, 'Import 0 items');
      expect(tester.widget<KitProcLink>(button).onTap, isNull,
          reason: 'disabled at zero — `!canConfirm`');
      expect(tester.widget<KitProcLink>(button).strong, isTrue);
      expect(find.widgetWithText(KitButton, 'Import 0 items'), findsNothing);
      // One line, Cancel after the confirm (web's phone frame).
      expect(tester.getTopLeft(find.text('Cancel')).dy,
          tester.getTopLeft(find.text('Import 0 items')).dy);
      expect(tester.getTopLeft(find.text('Cancel')).dx,
          greaterThan(tester.getTopRight(find.text('Import 0 items')).dx));

      await tester.ensureVisible(find.byType(KitCheckbox));
      await tester.tap(find.byType(KitCheckbox));
      await tester.pump();
      expect(find.text('0/20 folders · 1 file'), findsOneWidget);
      expect(
          tester
              .widget<KitProcLink>(
                  find.widgetWithText(KitProcLink, 'Import 1 item'))
              .onTap,
          isNotNull);

      await tester.ensureVisible(find.text('Cancel'));
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(drive.browseProvider, isNull);
    });

    testWidgets(
        'a refused file has no checkbox, and the import\'s 400 is inline, not '
        'a toast', (tester) async {
      ApiService.instance.httpClientAdapter = _Recorder(listing);
      final drive = _ConnectedCloud(const CloudIntegration(
          provider: 'google_drive', tokenValid: true));
      await pumpServicePage(tester, SourcesStubService(),
          provider: 'google_drive', cloud: drive);
      await openPicker(tester, drive, 'google_drive');

      expect(find.textContaining('isn’t a supported file type'), findsOneWidget);
      expect(find.byType(KitCheckbox), findsOneWidget,
          reason: 'only the PDF is offered a checkbox');
      await tester.ensureVisible(find.byType(KitCheckbox));
      await tester.tap(find.byType(KitCheckbox));
      await tester.pump();
      await tester.ensureVisible(find.text('Import 1 item'));
      await tester.tap(find.text('Import 1 item'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
          find.descendant(
              of: find.byType(KitFailureInline),
              matching: find.textContaining('Unknown keys')),
          findsOneWidget,
          reason: '§14.2: the refusal beside the control that sent it');
      expect(drive.browseProvider, 'google_drive',
          reason: 'a refused import keeps the picker and its selection');
    });
  });

  group('import rows (4.90.0, 4.91.0)', () {
    ImportJob job(String status, {String? skip, String? msg}) => ImportJob(
        id: 'j-$status-$skip',
        provider: 'google_drive',
        status: status,
        skipReason: skip,
        errorMessage: msg,
        providerFileName: 'Budget.xlsx',
        mimeType: _xlsx,
        createdAt: DateTime(2026, 9, 20).millisecondsSinceEpoch);

    test('unsupported_type is a skip with no control', () {
      final j = job('skipped', skip: 'unsupported_type');
      expect(j.isUnsupportedType, isTrue);
      expect(j.canRetry, isFalse,
          reason: 'a retry would meet the same classifier');
    });

    testWidgets('its sentence is drawn; pending and queued are named',
        (tester) async {
      final jobs = [
        job('skipped',
            skip: 'unsupported_type',
            msg: '“Budget.xlsx” isn’t a supported file type.'),
        job('pending'),
        job('queued'),
      ];
      await pumpServicePage(tester, SourcesStubService(jobs: Stream.value(jobs)),
          provider: 'google_drive',
          cloud: _ConnectedCloud(const CloudIntegration(
              provider: 'google_drive', tokenValid: true)));
      await tester.pumpAndSettle();
      // The §6.3 pill draws its word in caps, as `.proc-pill` does (F-102).
      expect(find.textContaining('Waiting'), findsWidgets);
      expect(find.text('Queued'), findsOneWidget,
          reason: '`queued` fell to the default branch and read "Waiting"');
      // A terminal row from before this session lives in Import history,
      // which stands open on the service's page (5.59.0, ADR-213).
      expect(find.textContaining('isn’t a supported file type'), findsWidgets);
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Import again'), findsNothing);
    });

    // 5.57.0 (ADR-209), reference NoteLetter-web@543861d: a duplicate draws
    // its sentence — a direct import's says whether its document is being
    // updated, kept for the reader's edits, or unchanged. Until 5.57.0 the
    // row drew only its pill, so those sentences reached no reader.
    testWidgets('a duplicate row draws its sentence under Already imported',
        (tester) async {
      const sentence =
          'Already in your library. Updating it to the version in Notion.';
      final jobs = [
        ImportJob(
            id: 'j-dup',
            provider: 'notion',
            status: 'skipped',
            skipReason: 'duplicate',
            documentId: 'doc-1',
            errorMessage: sentence,
            providerFileName: 'Homily notes',
            mimeType: 'application/x-notion-page',
            createdAt: DateTime(2026, 9, 20).millisecondsSinceEpoch),
      ];
      await pumpServicePage(tester, SourcesStubService(jobs: Stream.value(jobs)),
          provider: 'notion',
          cloud: _ConnectedCloud(const CloudIntegration(
              provider: 'notion', tokenValid: true)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Already imported'), findsWidgets);
      expect(find.text(sentence), findsOneWidget);
    });

    // 4.96.0 (ADR-129), reference NoteLetter-web@f0143dc `ImportJobRow`. The
    // seed has no cloud import rows, so the sources pair cannot show this row:
    // these cases are the proof.
    test('a kept refresh updates from source and never retries', () {
      ImportJob kept(String? skip, {String? doc = 'doc-1', String s = 'skipped'}) =>
          ImportJob(
              id: 'j', provider: 'google_drive', status: s,
              skipReason: skip, documentId: doc);
      for (final r in ['document_complete', 'document_unchanged']) {
        expect(kept(r).canUpdateFromSource, isTrue, reason: r);
        expect(kept(r).canRetry, isFalse,
            reason: '$r: a retry re-downloads and mints a second document');
        expect(kept(r, doc: null).canUpdateFromSource, isFalse,
            reason: 'no document_id, nothing to update');
        expect(kept(r, s: 'error').canUpdateFromSource, isFalse,
            reason: 'the rule is skipped + reason, not the reason alone');
      }
      for (final r in ['duplicate', 'size_limit', 'dismissed', 'plan_limit',
          'unsupported_type', 'no_text_content', null]) {
        expect(kept(r).canUpdateFromSource, isFalse, reason: '$r');
      }
    });

    testWidgets(
        'Update from source is on the row: busy Queuing, the request, and a '
        'refusal inline under the row', (tester) async {
      final held = _Held();
      ApiService.instance.httpClientAdapter = held;
      final jobs = [
        ImportJob(
            id: 'j-kept',
            provider: 'google_drive',
            status: 'skipped',
            skipReason: 'document_unchanged',
            documentId: 'doc-7',
            errorMessage: 'Google refused the request for this file. This document hasn\'t changed. Use Update from source to try again.',
            providerFileName: 'Notes.pdf',
            mimeType: 'application/pdf',
            createdAt: DateTime(2026, 9, 20).millisecondsSinceEpoch),
      ];
      await pumpServicePage(tester, SourcesStubService(jobs: Stream.value(jobs)),
          provider: 'google_drive',
          cloud: _ConnectedCloud(const CloudIntegration(
              provider: 'google_drive', tokenValid: true)));
      await tester.pumpAndSettle();

      expect(find.textContaining('Use Update from source'), findsOneWidget,
          reason: 'the row reads the server sentence');
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Import again'), findsNothing);
      // A `.set-link` on the import row (F-102), as the reference draws it.
      final control = find.widgetWithText(KitSettingLink, 'Update from source');
      expect(control, findsOneWidget);

      await tester.ensureVisible(control);
      await tester.tap(control);
      await tester.pump();
      expect(find.text('Queuing'), findsOneWidget);
      expect(tester.widget<KitSettingLink>(
              find.widgetWithText(KitSettingLink, 'Queuing')).onTap,
          isNull, reason: 'busy is not tappable twice');
      // The token read and Dio's interceptors are microtask hops away.
      for (var i = 0; i < 10 && held.sent.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(held.sent.single.path, endsWith('/fn_update_from_source'));
      expect(held.sent.single.data, {'document_id': 'doc-7'});

      held.answer(409, {
        'error': 'This document is already being processed.',
        'error_code': 'CONFLICT',
      });
      await tester.pumpAndSettle();
      expect(find.text('Update from source'), findsOneWidget,
          reason: 'a refusal gives the control back');
      final fail = find.ancestor(
          of: find.textContaining('already being processed'),
          matching: find.byType(KitFailureInline));
      expect(fail, findsOneWidget, reason: '§14.2, on the row, not a toast');
    });

    // reader.md §Supersession confirm: Update from source replaces what
    // changed, so the row owes the §18 confirm when a passage was edited — and
    // says so when it could not check. Since 5.12.0 (ADR-172) it keeps every
    // unchanged passage and its study schedule, so study membership is no
    // longer asked about. The case above is the no-confirm path.
    group('Update from source: the §Supersession confirm', () {
      final kept = [
        ImportJob(
            id: 'j-kept',
            provider: 'google_drive',
            status: 'skipped',
            skipReason: 'document_complete',
            documentId: 'doc-7',
            errorMessage: 'This document is unchanged — use Update from source.',
            providerFileName: 'Notes.pdf',
            mimeType: 'application/pdf',
            createdAt: DateTime(2026, 9, 20).millisecondsSinceEpoch),
      ];

      Future<void> openRow(WidgetTester tester, SourcesStubService svc) async {
        await pumpServicePage(tester, svc,
          provider: 'google_drive',
          cloud: _ConnectedCloud(const CloudIntegration(
              provider: 'google_drive', tokenValid: true)));
        await tester.pumpAndSettle();
        final control =
            find.widgetWithText(KitSettingLink, 'Update from source');
        await tester.ensureVisible(control);
        await tester.tap(control);
        await tester.pumpAndSettle();
      }

      testWidgets(
          'an edited passage (and a program): the edits named, the schedule '
          'not, danger confirm, a refusal stays in the panel, success closes '
          'it', (tester) async {
        var status = 409;
        final rec = _Recorder((_) => status == 409
            ? (409, {
                'error': 'This document is already being processed.',
                'error_code': 'CONFLICT'
              })
            : (202, {'queued': true}));
        ApiService.instance.httpClientAdapter = rec;
        await openRow(
            tester,
            SourcesStubService(
              jobs: Stream.value(kept),
              chunks: (_) => [
                Chunk.fromJson({
                  'chunk_id': 'c1',
                  'document_id': 'doc-7',
                  'chunk_index': 0,
                  'text': 'Edited.',
                  'user_edited': true,
                }),
              ],
              programs: Stream.value([
                const StudyProgram(
                    id: 'p1',
                    title: 'Notes',
                    documentIds: ['doc-7'],
                    enabled: true,
                    status: 'active'),
              ]),
            ));

        expect(find.text('Update from the source?'), findsOneWidget,
            reason: 'the confirm is owed before anything is sent');
        expect(rec.sent, isEmpty, reason: 'nothing leaves before the confirm');
        expect(find.textContaining('updated from Google Drive'),
            findsOneWidget);
        expect(
            find.textContaining('Your edits to these passages will be replaced '
                'by the version in Google Drive'),
            findsOneWidget);
        expect(find.textContaining('This source is in a study program'),
            findsNothing,
            reason: 'an update keeps the schedule (5.12.0, ADR-172)');
        final confirm = find.descendant(
            of: find.byType(KitConfirm),
            matching: find.widgetWithText(KitButton, 'Update from source'));
        expect(tester.widget<KitButton>(confirm).variant, KitButtonVariant.danger,
            reason: 'replacing authored passages is destructive');

        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(rec.sent.single.path, endsWith('/fn_update_from_source'));
        expect(rec.sent.single.data, {'document_id': 'doc-7'});
        expect(
            find.descendant(
                of: find.byType(KitConfirm),
                matching: find.textContaining('already being processed')),
            findsOneWidget,
            reason: '§18: a refusal renders in the panel, which stays open');

        status = 202;
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(find.byType(KitConfirm), findsNothing);
        expect(find.byType(KitFailureInline), findsNothing,
            reason: 'the panel reported the refusal; the row owes no copy');
      });

      testWidgets(
          'an edit read that failed says "could not check"; the program read is '
          'not made; Keep sends nothing', (tester) async {
        final rec = _Recorder((_) => (202, {'queued': true}));
        ApiService.instance.httpClientAdapter = rec;
        await openRow(
            tester,
            SourcesStubService(
              jobs: Stream.value(kept),
              chunks: (_) => null,
              programs: Stream.error(StateError('permission-denied')),
            ));
        expect(find.text('Update from the source?'), findsOneWidget,
            reason: 'an unread fact is not a "no"');
        expect(find.textContaining('couldn’t check whether you edited these passages'),
            findsOneWidget);
        expect(find.textContaining('could not check whether this source is in'),
            findsNothing,
            reason: 'Update from source does not ask about the schedule');
        await tester.tap(find.text('Keep it as it is'));
        await tester.pumpAndSettle();
        expect(rec.sent, isEmpty);
        expect(find.widgetWithText(KitSettingLink, 'Update from source'),
            findsOneWidget, reason: 'the control is given back');
      });
    });

    test('a skipped approve names both causes', () {
      final one = reviewSkippedNote(1);
      expect(one, contains('another tab or on another device'));
      expect(one, contains('its service is no longer connected'));
      expect(reviewSkippedNote(3), startsWith('3 files were skipped'));
    });
  });

  group('sync settings (TODO CS-5)', () {
    testWidgets('the preferred hour hides on Hourly', (tester) async {
      Future<void> pump(String freq) async {
        await tester.pumpWidget(ChangeNotifierProvider<CloudNotifier>.value(
          value: QuietCloud(),
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                child: SyncSettingsPanel(
                    key: ValueKey(freq),
                    providerId: 'google_drive',
                    integration: CloudIntegration(
                        provider: 'google_drive',
                        tokenValid: true,
                        syncFrequency: freq)),
              ),
            ),
          ),
        ));
        await tester.tap(findKitIcon(Icons.expand_more));
        await tester.pump();
      }

      await pump('daily');
      expect(find.textContaining(':00 UTC'), findsOneWidget);
      await pump('hourly');
      expect(find.textContaining(':00 UTC'), findsNothing,
          reason: '`_scheduled_sync_due` ignores the hour on hourly');
    });
  });

  group('organization (4.92.0, ADR-126)', () {
    testWidgets(
        'a settings refusal (4.93.0 UNKNOWN_KEYS) is inline in the section, '
        'not a toast', (tester) async {
      ApiService.instance.httpClientAdapter = _Recorder((_) => (400, {
            'error': 'Unknown keys: foo. Accepted: confidence_threshold, '
                'default_reorg_mode, providers.',
            'error_code': 'UNKNOWN_KEYS',
          }));
      // The settings live in Settings → Sources since 2026-10-09; this was
      // the Sources panel's test until they moved.
      FirestoreService.instance = SourcesStubService(
          orgSettings: const OrganizationSettings(providers: {
        'dropbox': OrgProviderConfig(enabled: true),
      }));
      addTearDown(FirestoreService.resetInstance);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<CloudNotifier>(create: (_) => _DropboxConnected()),
          ChangeNotifierProvider<OrgNotifier>(create: (_) => QuietOrg()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
              body: KitPage(
                  width: KitFrameWidth.reading, child: SourcesSection())),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Copy'));
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(KitFailureInline),
              matching: find.textContaining('Unknown keys')),
          findsOneWidget);
    });

    test('created_without_artifact says no file was written, and why', () {
      final sections = [
        {'section_id': 's1', 'title': 'Intro'}
      ];
      final dest = {'kind': 'folder', 'folder_id': 'f1', 'path': '/Work'};
      expect(
          operationOutcome({
            'section_id': 's1',
            'destination': dest,
            'result': 'created_without_artifact',
            'artifact_reason': 'organization is paused',
          }, sections),
          'Intro → a new document in your library, but no file was written '
          'to /Work — organization is paused.');
      expect(
          operationOutcome(
              {'section_id': 's1', 'destination': dest, 'result': 'created'},
              sections),
          'Intro → a new document, and a file in /Work.');
      expect(
          operationOutcome(
              {'section_id': 'sx', 'result': 'error: destination missing'},
              sections),
          'A section → error: destination missing.',
          reason: 'the vocabulary stays open');
    });

    testWidgets('a 409 offers Analyze again and disables the stale plan',
        (tester) async {
      FirestoreService.instance = SourcesStubService();
      var analyzed = 0;
      ApiService.instance.httpClientAdapter = _Recorder((o) {
        if (o.path.contains('fn_analyze_reorganization')) {
          analyzed++;
          return (200, {
            'plan_id': 'plan-1',
            'sections': [
              {
                'section_id': 's1',
                'chunk_ids': ['c1'],
                'title': 'Intro',
                'summary': 'x',
                'destinations': [
                  {'kind': 'folder', 'folder_id': 'f1', 'path': '/Work', 'confidence': 0.9}
                ],
              }
            ],
          });
        }
        return (409, {
          'error': 'This document changed after the plan was made. Analyze it again.',
          'error_code': 'CONFLICT',
        });
      });
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
            body: ReorganizeSheet(docId: 'd1', onExecuted: () {})),
      ));
      await tester.pumpAndSettle();
      expect(analyzed, 1);
      await tester.tap(find.widgetWithText(KitButton, 'Reorganize 1 section'));
      await tester.pumpAndSettle();
      // The default mode is split, so the destructive confirm comes first.
      await tester.tap(find.text('Yes, reorganize'));
      await tester.pumpAndSettle();

      expect(find.textContaining('changed after the plan was made'),
          findsOneWidget);
      final stale = tester.widget<KitButton>(
          find.widgetWithText(KitButton, 'Reorganize 1 section'));
      expect(stale.onPressed, isNull,
          reason: 'the stale plan could only 409 again');
      await tester.tap(find.text('Analyze again'));
      await tester.pumpAndSettle();
      expect(analyzed, 2);
      expect(find.textContaining('changed after the plan was made'),
          findsNothing);
    });

    // F-106, web `SuggestionCard` + `SuggestionQueue`: a `.proc-row` card —
    // the box, "Move **taxes.pdf** → /Docs/Finance" over "from {path} ·
    // {reason}", the confidence as a work pill with no spinner — and the
    // spec's batch select (≤20 a call) in the header.
    testWidgets('a move card is a proc card, and the batch resolves together',
        (tester) async {
      const a = OrganizationSuggestion(
        id: 's-a',
        provider: 'google_drive',
        type: 'move',
        confidence: 0.6,
        reason: 'Content matches the folder charter.',
        status: 'pending',
        payload: {
          'file_name': 'taxes.pdf',
          'from_path': '/Docs/Recipes',
          'to_path': '/Docs/Finance',
        },
      );
      const b = OrganizationSuggestion(
        id: 's-b',
        provider: 'google_drive',
        type: 'move',
        confidence: 0.9,
        reason: 'A recipe.',
        status: 'pending',
        payload: {'file_name': 'Pasta', 'to_path': '/Recipes'},
      );
      // Another service's suggestion waits on its own page (5.59.0,
      // ADR-213) and in For your review.
      const c = OrganizationSuggestion(
        id: 's-c',
        provider: 'notion',
        type: 'move',
        confidence: 0.9,
        reason: 'A hymn.',
        status: 'pending',
        payload: {'file_name': 'Hymn', 'to_path': '/Music'},
      );
      final rec = _Recorder(
          (_) => (200, {'approved': ['s-a', 's-b'], 'declined': [], 'skipped': []}));
      ApiService.instance.httpClientAdapter = rec;
      await pumpServicePage(
          tester, _OrgStub(suggestions: Stream.value(const [a, b, c])),
          provider: 'google_drive',
          cloud: _ConnectedCloud(const CloudIntegration(
              provider: 'google_drive', tokenValid: true)));
      await tester.pumpAndSettle();

      expect(find.byType(KitProcCard), findsWidgets);
      expect(find.text('Move taxes.pdf → /Docs/Finance'), findsOneWidget);
      expect(find.text('Move Pasta → /Recipes'), findsOneWidget);
      expect(find.textContaining('Hymn'), findsNothing,
          reason: 'Notion\'s suggestion is on Notion\'s page');
      expect(find.text('from /Docs/Recipes · Content matches the folder charter.'),
          findsOneWidget);
      final pill = tester.widget<KitProcPill>(find.byWidgetPredicate(
          (w) => w is KitProcPill && w.label == '60%'));
      expect((pill.tone, pill.spin), (KitProcTone.work, false));
      expect(find.textContaining('Approve 2'), findsNothing);

      for (final box in find.byType(KitCheckbox).evaluate().toList()) {
        await tester.ensureVisible(find.byWidget(box.widget));
        await tester.tap(find.byWidget(box.widget));
        await tester.pump();
      }
      expect(find.text('Approve 2'), findsOneWidget);
      expect(find.text('Decline 2'), findsOneWidget);
      await tester.ensureVisible(find.text('Approve 2'));
      await tester.tap(find.text('Approve 2'));
      // Bounded: each approval's outcome card spins its Applying pill, and a
      // live spinner never settles.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final resolves = rec.sent
          .where((o) => o.path.endsWith('/fn_resolve_organization_suggestions'))
          .toList();
      expect(resolves, hasLength(1), reason: 'one call for the batch');
      expect((resolves.single.data as Map)['action'], 'approve');
      expect((resolves.single.data as Map)['suggestion_ids'] as List,
          unorderedEquals(['s-a', 's-b']));
      expect(find.text('Approve 2'), findsNothing,
          reason: 'the selection clears once the batch is accepted');
    });

    testWidgets('a Notion move is a copy, on Notion\'s page', (tester) async {
      const n = OrganizationSuggestion(
        id: 's-n',
        provider: 'notion',
        type: 'move',
        confidence: 0.9,
        reason: 'A recipe.',
        status: 'pending',
        payload: {'file_name': 'Pasta', 'to_path': '/Recipes'},
      );
      await pumpServicePage(
          tester, _OrgStub(suggestions: Stream.value(const [n])),
          provider: 'notion',
          cloud: _ConnectedCloud(
              const CloudIntegration(provider: 'notion', tokenValid: true)));
      await tester.pumpAndSettle();
      expect(find.text('Copy Pasta → /Recipes'), findsOneWidget,
          reason: 'a Notion move is a copy (ADR-005 §3)');
    });

    testWidgets(
        'a readme card says it adopts; a failed approval stays with the '
        'worker\'s sentence', (tester) async {
      const card = OrganizationSuggestion(
        id: 's-readme',
        provider: 'dropbox',
        type: 'readme',
        confidence: 0.8,
        reason: 'You edited the README',
        status: 'pending',
        payload: {'folder_id': 'f1', 'proposed_charter_text': 'Tax papers'},
      );
      final one = StreamController<OrganizationSuggestion?>();
      addTearDown(one.close);
      ApiService.instance.httpClientAdapter = _Recorder(
          (_) => (200, {'approved': ['s-readme'], 'declined': [], 'skipped': []}));
      await pumpServicePage(
          tester,
          _OrgStub(
              suggestions: Stream.value(const [card]),
              one: (_) => one.stream),
          provider: 'dropbox',
          cloud: _ConnectedCloud(
              const CloudIntegration(provider: 'dropbox', tokenValid: true)));
      await tester.pumpAndSettle();
      expect(find.text('Adopt README edits'), findsOneWidget);
      expect(find.text('“Tax papers”'), findsOneWidget);
      expect(find.textContaining('Nothing in Dropbox changes'),
          findsOneWidget);

      await tester.ensureVisible(find.text('Approve'));
      await tester.tap(find.text('Approve'));
      // Bounded: the outcome's Applying pill spins until the worker answers.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Use your README edits as the charter'), findsOneWidget);

      one.add(card.withStatus('failed',
          resolutionError: 'interrupted — check the file\'s location'));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(KitFailureInline),
              matching: find.textContaining('interrupted')),
          findsOneWidget);
      await tester.ensureVisible(find.text('Clear'));
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(find.textContaining('interrupted'), findsNothing);
    });
  });

  // 4.94.0 (ADR-125 §Note; cloud-storage.md §fn_list_cloud_files, uploads.md).
  // Web reference NoteLetter-web@42160c1 (`cloudExportLabel`, `uploadTypes.js`).
  group('Google-native files (4.94.0)', () {
    const pptx =
        'application/vnd.openxmlformats-officedocument.presentationml.presentation';
    CloudFile f(String name, String? mime, {bool exportable = false}) =>
        CloudFile(
            id: name,
            name: name,
            type: 'file',
            mimeType: mime,
            exportable: exportable);

    test('an exportable row is labelled by what it imports AS', () {
      expect(cloudExportLabel(f('Notes', 'application/pdf', exportable: true)),
          'Exports as PDF');
      expect(cloudExportLabel(f('Deck', pptx, exportable: true)),
          'Exports as PowerPoint',
          reason: 'a Slides deck lists with the PowerPoint mime');
      expect(
          cloudExportLabel(f('Old', 'application/vnd.google-apps.document',
              exportable: true)),
          'Exports as PDF',
          reason: 'a pre-4.94.0 backend listed Docs by their native mime');
      expect(
          cloudExportLabel(
              f('Odd', 'application/vnd.something', exportable: true)),
          isNull,
          reason: 'an unnamed mime gets no label, never a guessed one');
      expect(cloudExportLabel(f('Essay.pdf', 'application/pdf')), isNull,
          reason: 'only an exportable row says it exports');
    });

    test('the upload rule refuses every Google-native mime', () {
      for (final kind in ['presentation', 'spreadsheet', 'drawing', 'form']) {
        expect(
            uploadRejection(
                name: 'Thing', size: 0,
                mimeType: 'application/vnd.google-apps.$kind'),
            '“Thing” isn’t a supported file type. $uploadAcceptHelp.',
            reason: '`google-apps.presentation` matched "contains presentation"');
      }
      expect(uploadRejection(name: 'Deck.pptx', size: 0, mimeType: pptx),
          isNull,
          reason: 'the export type itself is still accepted');
      expect(
          cloudFileRefusal('google_drive',
              f('Budget', 'application/vnd.google-apps.spreadsheet')),
          contains('isn’t a supported file type'),
          reason: 'a native kind Drive does not export is refused in the picker');
    });

    (int, Object) listing(RequestOptions o) => (200, {
          'items': [
            {'id': 'd', 'name': 'Notes', 'type': 'file',
             'mime_type': 'application/pdf', 'exportable': true},
            {'id': 's', 'name': 'Deck', 'type': 'file',
             'mime_type': pptx, 'exportable': true},
            {'id': 'x', 'name': 'Budget', 'type': 'file',
             'mime_type': 'application/vnd.google-apps.spreadsheet',
             'exportable': false},
            {'id': 'u', 'name': 'Odd', 'type': 'file',
             'mime_type': 'application/vnd.something', 'exportable': true},
          ],
          'nextPageToken': null,
        });

    testWidgets(
        'the import picker says PDF or PowerPoint by mime, and refuses a '
        'native kind', (tester) async {
      ApiService.instance.httpClientAdapter = _Recorder(listing);
      final drive = _ConnectedCloud(const CloudIntegration(
          provider: 'google_drive', tokenValid: true));
      await pumpServicePage(tester, SourcesStubService(),
          provider: 'google_drive', cloud: drive);
      unawaited(drive.openPicker('google_drive'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(find.text('Exports as PDF'), findsOneWidget);
      expect(find.text('Exports as PowerPoint'), findsOneWidget,
          reason: 'the deck was labelled PDF before 4.94.0');
      expect(find.textContaining('Exports as'), findsNWidgets(2),
          reason: 'the unmapped exportable row carries no label');
      expect(find.text('“Budget” isn’t a supported file type. $uploadAcceptHelp.'),
          findsOneWidget);
      expect(find.byType(KitCheckbox), findsNWidgets(3),
          reason: 'the refused native spreadsheet is offered no checkbox');
    });
  });
}

/// One connected provider, read — so Settings → Sources is drawn at all.
class _DropboxConnected extends QuietCloud {
  @override
  CloudIntegration? integrationFor(String provider) => provider == 'dropbox'
      ? const CloudIntegration(provider: 'dropbox', tokenValid: true)
      : null;
}

/// A disconnect that has answered (`revoked: false`) — what the service's
/// page leaves behind for the Library to say (4.89.0, ADR-123 §5).
class _DisconnectedCloud extends QuietCloud {
  @override
  (String, Object?)? get lastDisconnect => ('google_drive', false);
}
