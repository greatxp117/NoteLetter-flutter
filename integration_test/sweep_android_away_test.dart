// F-125 S5 (DEVICE, owed since S5b/S5c): the camera-roll sweep on ANDROID
// with the app DEAD, on the emulator's real MediaStore against the EMULATOR
// suite. Run through `tool/sweep_android_test.sh away`, which runs this file
// once per phase with `flutter test --no-uninstall` — so the ledger, the
// uploader's written-down results and WorkManager's own database carry from
// one run to the next — and between runs does what no test can do to its own
// process:
//
//   kill        one photo approved with its upload HELD by
//               tool/sweep_hold_proxy.py; on SWEEP:KILL the script SIGKILLs
//               the process mid-upload, as the low-memory killer would, and
//               waits for WorkManager to run the upload again with the app
//               dead (the proxy counts a second arrival);
//   after       the next launch: the photo reached the same terminal state as
//               a foreground filing — recorded `ingested`, its card gone, one
//               document for its key, its bytes stored (feature §5 rule 1: a
//               result written down while the app was dead reaches the ledger
//               at the next launch);
//   background  the sweep on, automatic, its first catch-up done, the
//               periodic work scheduled DUE NOW (debugScheduleDue: WorkManager
//               runs no periodic work before it is due, forced or not) with
//               the emulator unplugged, so it waits for a charger; on
//               SWEEP:AWAY-READY the script sends the app home, kills it and
//               forces the job (`cmd jobscheduler run -f`). The job starts an
//               engine of its own on the app's sweepBackgroundMain — no activity, no
//               test — and that engine's host runs one pass;
//   check       relaunched: every candidate in the window recorded `ingested`
//               with one document and its bytes, every photo with no text
//               recorded `noText` — the background pass's work.
//
// Each phase that files clears the seed user's camera-roll documents first,
// so its filings are fresh uploads whatever ran before in this suite.
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/firebase_options.dart';
// Not called here: the job's engine starts the app's sweepBackgroundMain by
// library (SweepBackground.kt), and a library this build does not import is
// not in it ("Dart_LookupLibrary: library 'package:flutter_app/main.dart' not
// found").
// ignore: unused_import
import 'package:flutter_app/main.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/services/camera_sweep_bridge.dart';
import 'package:flutter_app/services/camera_sweep_service.dart';
import 'package:flutter_app/services/sweep_background.dart';
import 'package:flutter_app/services/sweep_ledger.dart';
import 'package:flutter_app/services/sweep_uploader.dart';
import 'package:flutter_app/services/sweep_words.dart';
import 'package:flutter_app/state/camera_sweep_host.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import 'sweep_emulator_upload.dart';

const seedEmail = 'seed@noteletter.test';
const seedPassword = 'seed-password-1';

const holdProxy = String.fromEnvironment('SWEEP_HOLD_PROXY');
const holdMs = int.fromEnvironment('SWEEP_HOLD_MS', defaultValue: 20000);

/// The test photos are dated 2026-10-01..05 (tool/sweep_test_photos.py).
final _since = DateTime.utc(2026, 9, 1);

/// What one phase leaves for the next, in the app's own files directory —
/// kept by `--no-uninstall` and by the next phase's install, an UPDATE, which
/// empties `code_cache/` (Dart's systemTemp on Android).
Future<File> _note(String name) async =>
    File('${(await getApplicationSupportDirectory()).path}/$name');

/// Which phase this run is, written there by the script before each run: one
/// build serves all four (a define would make each its own build).
Future<String> _phase() async {
  final f = await _note('sweep-away-phase');
  return await f.exists() ? (await f.readAsString()).trim() : '';
}

Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _captures(String uid) async =>
    (await FirebaseFirestore.instance
            .collection('documents')
            .where('user_id', isEqualTo: uid)
            .where('source_capture.source', isEqualTo: 'camera_roll')
            .get())
        .docs;

String _keyOf(QueryDocumentSnapshot<Map<String, dynamic>> d) =>
    (d.data()['source_capture'] as Map)['asset_key'] as String;

/// The emulator's Firestore as its owner: rules do not apply.
Dio _rest() => Dio(
  BaseOptions(
    baseUrl:
        'http://${ApiService.emulatorHost}:${ApiService.firestorePort}'
        '/v1/projects/${DefaultFirebaseOptions.currentPlatform.projectId}'
        '/databases/(default)/documents',
    headers: {'Authorization': 'Bearer owner'},
  ),
);

/// Every camera-roll document of the seed user, gone: what this phase files
/// is then a fresh upload, never a replay of an earlier run's.
Future<void> _clearCaptures(String uid) async {
  final rest = _rest();
  for (final d in await _captures(uid)) {
    await rest.delete('/documents/${d.id}');
  }
}

/// SweepBackground.kt's `debugScheduleDue`, on the background channel: the
/// app's periodic work under its own conditions, due now rather than an hour
/// out (debug builds only). Called here, not through [NativeSweepBackground],
/// so the class every screen reaches carries no test hook.
Future<Map<Object?, Object?>> _scheduleDue() async {
  final raw = await const MethodChannel(NativeSweepBackground.channelName)
      .invokeMethod<Object?>('debugScheduleDue');
  if (raw is! Map || raw['scheduled'] is! bool) {
    throw FormatException('camera sweep background: debugScheduleDue answered $raw');
  }
  return raw;
}

/// Where a document's bytes are read back from the storage emulator.
String _readBack(Map<String, dynamic> doc) =>
    '${EmulatorPutStandIn.storageOrigin}/storage/v1/b/'
    '${DefaultFirebaseOptions.currentPlatform.storageBucket}/o/'
    '${Uri.encodeComponent(doc['gcs_path'] as String)}?alt=media';

/// The real uploader, noting each hand-off.
class _Started implements SweepUploader {
  _Started(this.real);
  final SweepUploader real;
  final List<String> started = [];

  @override
  Future<SweepStaged> stage(String renderedPath) => real.stage(renderedPath);
  @override
  Future<void> start({
    required String uploadId,
    required String url,
    required String mimeType,
    required String localIdentifier,
    required String assetKey,
  }) {
    started.add(uploadId);
    return real.start(
      uploadId: uploadId,
      url: url,
      mimeType: mimeType,
      localIdentifier: localIdentifier,
      assetKey: assetKey,
    );
  }

  @override
  Future<void> discard(String uploadId) => real.discard(uploadId);
  @override
  Future<List<SweepUploadInFlight>> inFlight() => real.inFlight();
  @override
  Future<List<SweepUploadResult>> finished() => real.finished();
  @override
  Future<void> acknowledge(Iterable<String> uploadIds) => real.acknowledge(uploadIds);
  @override
  Stream<void> get resultsWaiting => real.resultsWaiting;
}

Future<CameraSweepHost> _host({SweepEndpoints? endpoints, SweepUploader? uploader}) async {
  final host = CameraSweepHost(
    session: ValueNotifier<int>(0),
    isSignedIn: () => FirebaseAuth.instance.currentUser != null,
    bridge: CameraSweepBridge(),
    store: AppGroupLedgerStore(),
    endpoints: endpoints ?? const LiveSweepEndpoints(),
    uploader: uploader ?? NativeSweepUploader(),
    background: NativeSweepBackground(),
    words: SweepWords.forPlatform(defaultTargetPlatform),
  );
  await host.ready;
  return host;
}

Future<void> _clearLedger() async {
  final store = AppGroupLedgerStore();
  for (final k in SweepLedger.keys) {
    await store.write(k, null);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    // Umbrella law 1. A filing here OPENS A SESSION, which writes a document.
    if (!ApiService.useEmulator) {
      fail('Refusing to run: pass --dart-define=USE_EMULATOR=true (umbrella law 1).');
    }
    FirebaseFirestore.instance.useFirestoreEmulator(
      ApiService.emulatorHost,
      ApiService.firestorePort,
    );
    await FirebaseAuth.instance.useAuthEmulator(ApiService.emulatorHost, ApiService.authPort);
    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: seedEmail,
        password: seedPassword,
      );
    }
  });

  Future<void> until(
    WidgetTester tester,
    String what,
    Future<bool> Function() done, {
    int seconds = 120,
  }) async {
    for (var i = 0; i < seconds * 2; i++) {
      if (await done()) return;
      await tester.pump(const Duration(milliseconds: 500));
    }
    fail('timed out waiting for $what');
  }

  testWidgets('the sweep with the app dead', (tester) async {
    expect(Platform.isAndroid, isTrue, reason: 'iOS has tool/sweep_background_test.sh');
    expect(
      await CameraSweepBridge().access(),
      SweepAccess.granted,
      reason: 'tool/sweep_android_test.sh installs with every permission',
    );
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final phase = await _phase();
    debugPrint('sweep away: phase $phase');

    switch (phase) {
      case 'kill':
        expect(holdProxy, isNotEmpty, reason: 'run through tool/sweep_android_test.sh away');
        await _clearLedger();
        await _clearCaptures(uid);
        final standIn = EmulatorPutStandIn(const LiveSweepEndpoints());
        final uploader = _Started(NativeSweepUploader());
        final host = await _host(endpoints: standIn, uploader: uploader);
        final ledger = host.ledger!, svc = host.service!;
        await ledger.setBackfillStart(_since);
        await ledger.setMode(SweepMode.review);
        await ledger.setEnabled(true);
        // The first catch-up is not done, so its candidates wait in the tray.
        final pass = await svc.sweep();
        debugPrint('sweep away: tray pass $pass; ${svc.candidates.length} candidate(s)');
        expect(svc.candidates, isNotEmpty);
        final card = svc.candidates.first;
        standIn
          ..via = holdProxy
          ..holdMs = holdMs;
        // Not awaited: it settles only when the upload's result is heard,
        // and this process will not live to hear it.
        svc.approve(card).ignore();
        await until(tester, 'the hand-off', () async => uploader.started.isNotEmpty, seconds: 60);
        final upload = standIn.uploads.single;
        await until(tester, 'the bytes at the proxy', () async {
          final r = await Dio().get<String>('$holdProxy/arrivals');
          return (jsonDecode(r.data!) as List).isNotEmpty;
        });
        expect(
          ledger.verdict(card.localIdentifier),
          isNot(LedgerVerdict.ingested),
          reason: 'nothing is recorded before its bytes land',
        );
        await (await _note('sweep-away-kill.json')).writeAsString(
          jsonEncode({
            'localIdentifier': card.localIdentifier,
            'assetKey': card.assetKey,
            'name': card.originalFilename,
            'readBack': upload.downloadUrl,
            'size': upload.size,
          }),
        );
        debugPrint(
          'sweep away: ${card.originalFilename} handed off '
          '(${uploader.started.single}); its bytes are held at the proxy',
        );
        debugPrint('SWEEP:KILL');
        // The script ends this process now.
        for (var i = 0; i < 240; i++) {
          await tester.pump(const Duration(milliseconds: 500));
        }
        fail('the process was not killed (run through tool/sweep_android_test.sh away)');

      case 'after':
        final note = jsonDecode(await (await _note('sweep-away-kill.json')).readAsString()) as Map;
        final id = note['localIdentifier'] as String, key = note['assetKey'] as String;
        final host = await _host();
        final ledger = host.ledger!, svc = host.service!;
        await until(
          tester,
          'the result written down while the app was dead',
          () async => ledger.verdict(id) == LedgerVerdict.ingested,
        );
        expect(
          svc.candidates.any((c) => c.localIdentifier == id),
          isFalse,
          reason: 'its card left the tray',
        );
        final docs = (await _captures(uid)).where((d) => _keyOf(d) == key).toList();
        expect(docs, hasLength(1), reason: 'one document for ${note['name']}');
        expect(
          await EmulatorPutStandIn.storedSize(note['readBack'] as String),
          note['size'],
          reason: 'its bytes are stored',
        );
        debugPrint(
          'DEVICE-RUN F-125 killed mid-upload: ${note['name']} reached '
          '${ledger.verdict(id)!.kind.name} at the next launch, one document '
          '(${docs.single.id}), ${note['size']} bytes stored',
        );
        await _clearLedger();
        host.dispose();

      case 'background':
        await _clearLedger();
        await _clearCaptures(uid);
        final bridge = CameraSweepBridge();
        final host = await _host();
        final ledger = host.ledger!;
        final version = (await bridge.constants()).prefilterVersion;
        // On, automatic, the first catch-up done, the test photos' window:
        // set directly, as the iOS test does, so no pass runs here.
        await ledger.setBackfillStart(_since);
        await ledger.setMode(SweepMode.automatic);
        await ledger.setBackfillComplete(true);
        await ledger.setEnabled(true);
        // The real work under its real conditions, due now: the script has
        // unplugged the emulator, so it waits for a charger until the job is
        // forced with the app dead.
        final schedule = await _scheduleDue();
        expect(schedule['scheduled'], isTrue, reason: '${schedule['error']}');
        // What a pass over the window should find.
        final page = await bridge.fetchImages(since: _since, limit: 200);
        final candidates = <Map<String, Object?>>[];
        final noText = <String>[];
        for (final l in page.assets.where((a) => a.isRepresentative)) {
          final e = await bridge.examine(l.localIdentifier);
          if (e.verdict == SweepVerdict.candidate) {
            final a = await bridge.identify(l.localIdentifier);
            candidates.add({
              'localIdentifier': a.localIdentifier,
              'assetKey': a.assetKey,
              'name': a.originalFilename,
            });
          } else if (e.verdict == SweepVerdict.noText) {
            noText.add(l.localIdentifier);
          }
        }
        debugPrint(
          'sweep away: ${page.total} photos in the window, '
          '${candidates.length} candidate(s) (${candidates.map((c) => c['name']).join(', ')}), '
          '${noText.length} with no text',
        );
        expect(candidates, isNotEmpty);
        expect(await _captures(uid), isEmpty);
        await (await _note('sweep-away-background.json')).writeAsString(
          jsonEncode({'candidates': candidates, 'noText': noText, 'prefilterVersion': version}),
        );
        debugPrint('SWEEP:AWAY-READY');
        // The script sends the app home and ends this process now.
        for (var i = 0; i < 240; i++) {
          await tester.pump(const Duration(milliseconds: 500));
        }
        fail('the process was not killed (run through tool/sweep_android_test.sh away)');

      case 'check':
        final note =
            jsonDecode(await (await _note('sweep-away-background.json')).readAsString()) as Map;
        final candidates = (note['candidates'] as List).cast<Map>();
        final noText = (note['noText'] as List).cast<String>();
        final version = note['prefilterVersion'] as int;
        final host = await _host();
        final ledger = host.ledger!;
        await until(
          tester,
          'every candidate recorded',
          () async => candidates.every(
            (c) => ledger.verdict(c['localIdentifier'] as String) == LedgerVerdict.ingested,
          ),
        );
        for (final id in noText) {
          expect(ledger.verdict(id), LedgerVerdict.noText(version), reason: id);
        }
        final docs = await _captures(uid);
        for (final c in candidates) {
          final mine = docs.where((d) => _keyOf(d) == c['assetKey']).toList();
          expect(mine, hasLength(1), reason: 'one document for ${c['name']}');
          final size = await EmulatorPutStandIn.storedSize(_readBack(mine.single.data()));
          expect(size, isNotNull, reason: '${c['name']}: its bytes are stored');
          debugPrint(
            'DEVICE-RUN F-125 background pass filed ${c['name']}: '
            'document ${mine.single.id}, $size bytes stored',
          );
        }
        expect(ledger.enabled, isTrue);
        debugPrint(
          'DEVICE-RUN F-125 background pass: ${candidates.length} filed, '
          '${noText.length} recorded noText, with the app dead',
        );
        // OFF and empty, so no later run starts a pass.
        await NativeSweepBackground().setScheduled(false);
        await _clearLedger();
        host.dispose();

      default:
        fail('files/sweep-away-phase says kill, after, background or check, not "$phase"');
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
