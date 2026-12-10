// The on-screen channel's rules (F-213; spec/screens/activity.md §Toasts and
// unread, ADR-014), read off the reference's ToastHost (src/shell/
// notify.jsx): the first answer primes and toasts nothing; an unseen item
// toasts once, only at a level an ENABLED onscreen channel subscribes to; its
// sentence is the feed row's (detailFor).
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_app/models/activity_item.dart';
import 'package:flutter_app/models/notification_channel.dart';
import 'package:flutter_app/state/activity_notifier.dart';

ActivityItem _event(String id, String level,
        {Map<String, dynamic>? meta, String kind = 'event', String? error}) =>
    ActivityItem(
      kind: kind,
      id: id,
      type: 'doc_processing_failed',
      status: level == 'error' ? 'error' : 'complete',
      level: level,
      title: 'Title $id',
      errorMessage: error,
      metadata: meta,
    );

NotificationChannel _channel(String type, List<String> levels,
        {bool enabled = true}) =>
    NotificationChannel(
        id: '$type-${levels.join()}', type: type, levels: levels, enabled: enabled);

void main() {
  group('onscreenLevels', () {
    test('the union of ENABLED onscreen channels only', () {
      expect(
        onscreenLevels([
          _channel('onscreen', ['error']),
          _channel('onscreen', ['warning', 'error']),
          _channel('onscreen', ['info'], enabled: false),
          _channel('email', ['success']),
          _channel('push', ['success']),
        ]),
        {'error', 'warning'},
      );
    });
    test('no onscreen channel routes nothing', () {
      expect(onscreenLevels([_channel('email', ['error'])]), isEmpty);
      expect(onscreenLevels(const []), isEmpty);
    });
  });

  group('ToastFeed', () {
    test('the first answer is backlog: nothing toasts, everything is seen', () {
      final feed = ToastFeed();
      expect(feed.arrive([_event('a', 'error'), _event('b', 'warning')],
          {'error', 'warning'}), isEmpty);
      expect(feed.primed, isTrue);
      // Still there in the next answer: seen, so still nothing.
      expect(feed.arrive([_event('a', 'error'), _event('b', 'warning')],
          {'error', 'warning'}), isEmpty);
    });

    test('an unseen item toasts once, at a subscribed level only', () {
      final feed = ToastFeed()..arrive([_event('a', 'error')], {'error'});
      final fresh = feed.arrive(
          [_event('c', 'error'), _event('d', 'info'), _event('a', 'error')],
          {'error'});
      expect(fresh.map((i) => i.id), ['c']);
      // d was seen at a level nobody subscribes to: turning info on later
      // routes the NEXT info event, never d.
      expect(feed.arrive([_event('c', 'error'), _event('d', 'info')],
          {'error', 'info'}), isEmpty);
      expect(feed.arrive([_event('e', 'info'), _event('d', 'info')],
          {'error', 'info'}).map((i) => i.id), ['e']);
    });

    test('an empty first answer still primes', () {
      final feed = ToastFeed()..arrive(const [], {'error'});
      expect(feed.arrive([_event('a', 'error')], {'error'}).map((i) => i.id),
          ['a']);
    });

    test('reset: a different reader primes again', () {
      final feed = ToastFeed()..arrive(const [], {'error'});
      feed.reset();
      expect(feed.primed, isFalse);
      expect(feed.arrive([_event('a', 'error')], {'error'}), isEmpty);
    });
  });

  group('activityDetail (the feed row\'s sentence)', () {
    test('an event: metadata.note, else metadata.error', () {
      expect(activityDetail(_event('a', 'info', meta: {'note': 'N', 'error': 'E'})), 'N');
      expect(activityDetail(_event('a', 'error', meta: {'error': 'E'})), 'E');
      expect(activityDetail(_event('a', 'error', meta: {'note': '', 'error': 'E'})), 'E',
          reason: "an empty note is no sentence (the reference's ||)");
      expect(activityDetail(_event('a', 'info')), isNull);
    });
    test('a document row: its error_message', () {
      expect(activityDetail(_event('a', 'error', kind: 'document', error: 'Bad PDF.')),
          'Bad PDF.');
      expect(activityDetail(_event('a', 'info', kind: 'document', meta: {'note': 'N'})),
          isNull, reason: 'a document row has no metadata sentence');
    });
  });
}
