import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/cloud_integration.dart';
import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/shared/sync_state.dart';
import 'package:flutter_app/state/integrations_read.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

/// Kit §53 — the sync mark (5.118.0, ADR-311; F-244). Web's
/// `tests/contract/sync-mark.test.js`, in this client: the rule reads the
/// document's stamp AND the integration, never the document alone; the words
/// are web's, word for word; a refused or unread integrations read claims
/// nothing; the read is asked once per account, takes a published answer, and
/// is forgotten on an account switch; and every host draws the mark.

Document _doc({String? provider = 'google_drive', String? folder = 'f1', String id = 'd1'}) =>
    Document(
      id: id,
      userId: 'u1',
      title: 'Taxes',
      type: 'pdf',
      status: DocumentStatus.complete,
      createdAt: DateTime(2026, 12, 1).millisecondsSinceEpoch,
      viewCount: 1,
      chunkCount: 3,
      sourceIntegration: provider == null
          ? null
          : {
              'provider': provider,
              'job_id': 'j1',
              if (folder != null) 'sync_folder_id': folder,
            },
    );

CloudIntegration _integ({
  String provider = 'google_drive',
  List<String> folders = const ['f1'],
  bool auto = true,
  bool? autoUpdate,
  String status = 'connected',
  String? access,
}) =>
    CloudIntegration.fromJson({
      'provider': provider,
      'token_valid': true,
      'auto_sync_enabled': auto,
      'status': status,
      if (access != null) 'access': access,
      'sync_config': {
        'folder_ids': folders,
        if (autoUpdate != null) 'auto_update': autoUpdate,
      },
    });

void main() {
  group('the rule: the stamp AND the integration', () {
    test('kept in sync: the stamp names a synced folder, auto sync on, updates on, not picked', () {
      final s = syncStateOf(_doc(), [_integ()])!;
      expect(s.state, KitSync.synced);
      expect(s.name, 'Google Drive');
    });

    test('paused: kept, but the integration needs reconnecting', () {
      expect(syncStateOf(_doc(), [_integ(status: 'reconnect_required')])!.state, KitSync.paused);
    });

    test('from the service, changed only when asked: every way the sync does not hold', () {
      for (final i in [
        _integ(folders: const ['other']),
        _integ(auto: false),
        _integ(autoUpdate: false),
        _integ(access: 'picked'),
      ]) {
        final s = syncStateOf(_doc(), [i])!;
        expect(s.state, KitSync.from);
        expect(s.detail, KitSyncDetail.manual);
      }
      final unstamped = syncStateOf(_doc(folder: null), [_integ()])!;
      expect(unstamped.detail, KitSyncDetail.manual);
    });

    test('a service no longer connected is gone; a read that is out claims nothing', () {
      expect(syncStateOf(_doc(), [_integ(provider: 'dropbox')])!.detail, KitSyncDetail.gone);
      final unread = syncStateOf(_doc(), null)!;
      expect(unread.state, KitSync.from);
      expect(unread.detail, KitSyncDetail.unknown);
    });

    test('a source with no source_integration has no state; an unknown service is "your service"', () {
      expect(syncStateOf(_doc(provider: null), [_integ()]), isNull);
      expect(syncStateOf(_doc(provider: 'box'), null)!.name, 'your service');
    });
  });

  group('the words are web’s', () {
    final synced = syncStateOf(_doc(), [_integ()]);
    final paused = syncStateOf(_doc(), [_integ(status: 'reconnect_required')]);
    final manual = syncStateOf(_doc(), [_integ(auto: false)]);
    final gone = syncStateOf(_doc(), const []);
    final unread = syncStateOf(_doc(), null);

    test('the mark’s label', () {
      expect(syncLabel(synced), 'Kept in sync with Google Drive');
      expect(syncLabel(paused), 'Sync with Google Drive is paused. Reconnect it');
      expect(syncLabel(manual), 'From Google Drive');
      expect(syncLabel(unread), 'From Google Drive');
      expect(syncLabel(null), isNull);
    });

    test('the Original bar’s sentence', () {
      expect(syncSentence(synced), 'Kept in sync with Google Drive. When the file changes there, it updates here.');
      expect(syncSentence(synced, edited: true),
          'In a folder kept in sync with Google Drive. You’ve edited this source, so a sync won’t replace it.');
      expect(syncSentence(paused), 'Sync with Google Drive is paused until you reconnect it.');
      expect(syncSentence(manual), 'Imported from Google Drive. It only changes here when you update it.');
      expect(syncSentence(gone), 'Imported from Google Drive, which is no longer connected.');
      expect(syncSentence(unread), 'Imported from Google Drive');
    });

    test('the catalog card’s figure', () {
      expect(syncFigure(synced), 'In sync');
      expect(syncFigure(synced, edited: true), 'Held by your edits');
      expect(syncFigure(paused), 'Sync paused');
      expect(syncFigure(manual), 'Imported');
      expect(syncFigure(gone), 'Disconnected');
      expect(syncFigure(unread), '—');
    });
  });

  group('one read per account', () {
    test('asked once, however many marks ask', () async {
      var asks = 0;
      final r = IntegrationsRead(uid: () => 'u1', fetch: () async {
        asks++;
        return [_integ()];
      });
      r.want();
      r.want();
      await Future<void>.delayed(Duration.zero);
      r.want();
      expect(asks, 1);
      expect(r.list!.single.provider, 'google_drive');
    });

    test('a refused read leaves nothing claimed', () async {
      final r = IntegrationsRead(uid: () => 'u1', fetch: () => Future.error(Exception('denied')));
      r.want();
      await Future<void>.delayed(Duration.zero);
      expect(r.list, isNull);
      expect(r.error, isNotNull);
    });

    test('a published answer is the read; an account switch forgets it and asks again', () async {
      var who = 'u1';
      var asks = 0;
      final r = IntegrationsRead(uid: () => who, fetch: () async {
        asks++;
        return const <CloudIntegration>[];
      });
      r.publish([_integ()]);
      r.want();
      expect(asks, 0, reason: 'a published answer is not asked again');
      expect(r.list, hasLength(1));
      who = 'u2';
      expect(r.list, isNull, reason: 'another account’s services are never drawn');
      r.want();
      await Future<void>.delayed(Duration.zero);
      expect(asks, 1);
      expect(r.list, isEmpty);
    });

    test('signed out: nothing asked, nothing published', () {
      var asks = 0;
      final r = IntegrationsRead(uid: () => null, fetch: () async {
        asks++;
        return const <CloudIntegration>[];
      });
      r.want();
      r.publish([_integ()]);
      expect(asks, 0);
      expect(r.list, isNull);
    });
  });

  group('the mark', () {
    Future<void> pump(WidgetTester tester, Widget child) async {
      for (final b in Brightness.values) {
        await tester.pumpWidget(MaterialApp(
          theme: b == Brightness.dark ? AppTheme.dark : AppTheme.light,
          home: Scaffold(body: Center(child: child)),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'threw in $b');
      }
    }

    testWidgets('draws its state, named by its words, and follows the read', (tester) async {
      final done = Completer<List<CloudIntegration>>();
      final r = IntegrationsRead(uid: () => 'u1', fetch: () => done.future);
      await pump(tester, KitSyncMark(doc: _doc(), read: r));
      expect(find.byKey(const ValueKey('sync-mark-from')), findsOneWidget,
          reason: 'unread: the service alone, never a claimed sync');
      done.complete([_integ()]);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('sync-mark-synced')), findsOneWidget);
      expect(find.bySemanticsLabel('Kept in sync with Google Drive'), findsOneWidget);
    });

    testWidgets('says which service by its own logo, and the turn beside it '
        'only while it stays in sync (Xavier 2026-12-25)', (tester) async {
      Finder icon(IconData i) => find.byWidgetPredicate((w) => w is KitIcon && w.icon == i);
      Future<IntegrationsRead> read(List<CloudIntegration> l) async {
        final r = IntegrationsRead(uid: () => 'u1', fetch: () async => l)..publish(l);
        return r;
      }

      for (final size in KitSyncMarkSize.values) {
        for (final p in ['google_drive', 'onedrive', 'dropbox', 'notion']) {
          await pump(tester, KitSyncMark(
              doc: _doc(provider: p), size: size, read: await read([_integ(provider: p, auto: false)])));
          expect(tester.widget<KitProviderLogo>(find.byType(KitProviderLogo)).provider, p);
          expect(icon(Icons.cloud_outlined), findsNothing, reason: '$p, $size');
          expect(icon(Icons.sync_rounded), findsNothing, reason: 'nothing is kept in sync');
        }
        for (final status in ['connected', 'reconnect_required']) {
          await pump(tester, KitSyncMark(doc: _doc(), size: size, read: await read([_integ(status: status)])));
          expect(find.byType(KitProviderLogo), findsOneWidget);
          expect(icon(Icons.sync_rounded), findsOneWidget, reason: status);
        }
        // A service this release has no logo for keeps the cloud.
        await pump(tester, KitSyncMark(doc: _doc(provider: 'box'), size: size, read: await read(const [])));
        expect(find.byType(KitProviderLogo), findsNothing);
        expect(icon(Icons.cloud_outlined), findsOneWidget);
      }
    });

    testWidgets('a source from nowhere draws nothing', (tester) async {
      final r = IntegrationsRead(uid: () => 'u1', fetch: () async => [_integ()]);
      await pump(tester, KitSyncMark(doc: _doc(provider: null), read: r));
      expect(find.byType(Tooltip), findsNothing);
    });

    testWidgets('the catalog card’s figure and the Original bar’s sentence', (tester) async {
      final r = IntegrationsRead(uid: () => 'u1', fetch: () async => [_integ(status: 'reconnect_required')]);
      await pump(tester, Column(children: [
        KitSyncFigure(doc: _doc(), read: r),
        KitSyncSentence(doc: _doc(), read: r),
      ]));
      await tester.pump();
      expect(find.text('Sync paused'), findsOneWidget);
      expect(find.textContaining('Sync with Google Drive is paused until you reconnect it.'), findsOneWidget);
      expect(find.byKey(const ValueKey('sync-mark-paused')), findsNWidgets(2));
      // The sentence is web's `.panel-note`: the app's own words, upright, in
      // the lede ink.
      final rich = tester.widget<RichText>(find
          .descendant(of: find.byType(KitSyncSentence), matching: find.byType(RichText))
          .first);
      expect(
          tester.widget<Text>(find.descendant(of: find.byType(KitSyncSentence), matching: find.byType(Text)).last).style,
          KitText.said(tester.element(find.byType(KitSyncSentence)), fontSize: 14.5, height: 1.5));
      expect(rich.text.style?.fontStyle, isNot(FontStyle.italic));
    });

    testWidgets('hosts: after a register row’s title, none on a row still being read, a seal on a Grid cover',
        (tester) async {
      final reading = Document(
        id: 'p1',
        userId: 'u1',
        title: 'Reading',
        type: 'pdf',
        status: DocumentStatus.processing,
        sourceIntegration: const {'provider': 'google_drive', 'job_id': 'j'},
      );
      await pump(tester, SizedBox(
        width: 900,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          KitRegisterRow(doc: _doc(id: 'row')),
          KitRegisterRow(doc: reading),
          KitRegisterRow(doc: _doc(id: 'plain', provider: null)),
          KitCoverItem(doc: _doc(id: 'cover')),
        ]),
      ));
      // Signed out in a test: the read is not asked, so each mark is the
      // service's logo alone — one on the row, one on the cover, none on the others.
      expect(find.byKey(const ValueKey('sync-mark-from')), findsNWidgets(2));
      expect(find.bySemanticsLabel(RegExp(r'^Taxes — From Google Drive$')), findsOneWidget,
          reason: 'the cover is hidden, so its item says the words after the title');
    });
  });
}
