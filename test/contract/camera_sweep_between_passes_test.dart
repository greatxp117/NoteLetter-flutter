// *Look further back* and *Start over* pressed while a pass is walking.
//
// Both rewrite what the ledger says about the walk, and a pass that began
// before the press wrote its own ending over them: the walk of ONE day marked
// a whole month as looked through, so Automatic sent a month of old photos
// without asking (feature §7, ADR-198: a look back's finds wait for review
// whatever the mode); and a start over was finished by the pass it should have
// restarted, so nothing it had settled was ever looked at again.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/services/camera_sweep_bridge.dart';
import 'package:flutter_app/services/sweep_ledger.dart';
import 'package:flutter_app/state/camera_sweep_host.dart';

import 'sweep_fakes.dart';

double _ago(Duration d) =>
    DateTime.now().subtract(d).millisecondsSinceEpoch / 1000;

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 60 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// Everything queued has run and no pass is going.
Future<void> _quiet(CameraSweepHost host) async {
  await Future<void>.delayed(const Duration(milliseconds: 60));
  await _until(() => !host.service!.isSweeping);
  await Future<void>.delayed(const Duration(milliseconds: 20));
}

Future<CameraSweepHost> _host(
    FakeBridge bridge, FakeEndpoints endpoints, SweepLedgerStore store) async {
  final host = CameraSweepHost(
    session: ValueNotifier(true),
    isSignedIn: () => true,
    bridge: bridge,
    store: store,
    endpoints: endpoints,
    uploader: endpoints.uploader,
    background: FakeBackground(),
    debounce: const Duration(milliseconds: 20),
    observeLifecycle: false,
  );
  await host.ready;
  return host;
}

void main() {
  test('a photo deleted while the pass walks costs one photo, not the pass',
      () async {
    final bridge = FakeBridge([
      asset('a', seconds: _ago(const Duration(minutes: 5))),
      asset('b', seconds: _ago(const Duration(minutes: 6))),
      asset('c', seconds: _ago(const Duration(minutes: 7))),
    ])
      ..gone.add('b');
    final host = await _host(
        bridge,
        FakeEndpoints(),
        MemoryLedgerStore({
          SweepLedger.kEnabled: true,
          SweepLedger.kReach: SweepReach.month.name,
          SweepLedger.kBackfillStart: DateTime.now()
              .subtract(const Duration(days: 30))
              .millisecondsSinceEpoch,
        }));
    await _quiet(host);
    expect(host.service!.candidates.map((c) => c.localIdentifier), ['a', 'c']);
    expect(host.ledger!.verdict('b'), isNull);
    expect(host.ledger!.backfillComplete, isTrue);
  });

  test('look further back during a pass: the older photos wait for review, '
      'in Automatic too', () async {
    final bridge = FakeBridge([
      asset('today', seconds: _ago(const Duration(minutes: 5))),
      asset('older', seconds: _ago(const Duration(days: 20))),
    ], verdicts: {'today': SweepVerdict.noText});
    final gate = Completer<void>();
    bridge.examineGate = gate.future;
    final endpoints = FakeEndpoints();
    final host = await _host(
        bridge,
        endpoints,
        MemoryLedgerStore({
          SweepLedger.kEnabled: true,
          SweepLedger.kMode: SweepMode.automatic.name,
          SweepLedger.kReach: SweepReach.fromNow.name,
          SweepLedger.kBackfillStart: DateTime.now()
              .subtract(const Duration(days: 1))
              .millisecondsSinceEpoch,
        }));
    await _until(() => host.service!.walkPosition == 1);
    expect(host.service!.isSweeping, isTrue, reason: 'held on today\'s photo');

    final looked = host.lookFurtherBack();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    gate.complete();
    await looked;
    await _quiet(host);

    expect(host.ledger!.reach, SweepReach.month);
    expect(endpoints.sessionsOpened, isEmpty,
        reason: 'a photo from three weeks ago was sent without asking');
    expect(host.service!.candidates.map((c) => c.localIdentifier), ['older']);
    expect(host.service!.foundByLookBack('older'), isTrue);
  });

  MemoryLedgerStore settled([MemoryLedgerStore? into]) {
    final store = into ?? MemoryLedgerStore();
    store.values.addAll({
      SweepLedger.kEnabled: true,
      SweepLedger.kVerdicts: SweepLedger.encodeVerdicts(
          {'dismissed': LedgerVerdict.dismissed}),
    });
    return store;
  }

  FakeBridge two() => FakeBridge([
        asset('dismissed', seconds: _ago(const Duration(minutes: 5))),
        asset('next', seconds: _ago(const Duration(minutes: 9))),
      ])
        ..keepsHistory = true;

  test('start over during a pass: every photo is looked at again', () async {
    final bridge = two();
    final gate = Completer<void>();
    bridge.examineGate = gate.future;
    final host = await _host(bridge, FakeEndpoints(), settled());
    await _until(() => host.service!.walkPosition == 2);

    final over = host.startOver();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    gate.complete();
    expect(await over, isNull);
    await _quiet(host);
    // The next pass, on the next change to the library or the next launch.
    host.kick();
    await _quiet(host);

    expect(bridge.examinedIds, contains('dismissed'),
        reason: 'the pass that was running finished the walk it should have '
            'restarted, so nothing it had passed is read again');
  });

  test('a start over the store refuses says so, and the pass goes on',
      () async {
    final bridge = two();
    final gate = Completer<void>();
    bridge.examineGate = gate.future;
    final store = FlakyStore();
    settled(store);
    final host = await _host(bridge, FakeEndpoints(), store);
    await _until(() => host.service!.walkPosition == 2);

    store.failWrites = true;
    final over = host.startOver();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    gate.complete();
    expect(await over, CameraSweepHost.notSaved);
    store.failWrites = false;
    await _quiet(host);
    host.kick();
    await _quiet(host);
    expect(host.service!.candidates.map((c) => c.localIdentifier),
        contains('next'));
    expect(host.ledger!.verdicts.keys, contains('dismissed'));
  });
}
