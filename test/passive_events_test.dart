import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pug_flutter/pug_flutter.dart';

import 'test_support.dart';

const _sessionKey = '__pug_project_session__';
const _minute = 60 * 1000;
const _day = 24 * 60 * _minute;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the schemas know the passive events', () {
    final passive = [
      for (final MapEntry(:key, :value) in wellKnownEventSchemas.entries)
        if (value.passive) key,
    ];

    expect(passive, [
      'app_update',
      'chat_message_received',
      'invoice_failed',
      'invoice_paid',
      'notification_received',
      'order_refunded',
      'payment_failed',
      'payment_succeeded',
      'refund_failed',
      'subscription_renewed',
      'subscription_trial_will_end',
      'support_ticket_resolved',
      'trial_converted',
    ]);
  });

  test('a mark of true or false is sent as an auto-property', () {
    final logger = CapturingLogger();
    final client = testClient(logger: logger);

    client.track('sync_done', props: {r'$passive': true, 'count': 3});
    client.track('payment_failed', props: {r'$passive': false});
    client.track('payment_failed');

    final [sync, marked, unmarked] = client.queue.peekUnlocked();
    expect(sync.autoProperties[r'$passive']?.value, isTrue);
    expect(sync.customProperties.keys, ['count']);
    expect(marked.autoProperties[r'$passive']?.value, isFalse);
    expect(unmarked.autoProperties, isNot(contains(r'$passive')));
    expect(logger.warnings, isEmpty);
  });

  test('any other mark is dropped with a warning, and null without one', () {
    final logger = CapturingLogger();
    final client = testClient(logger: logger);

    for (final mark in ['true', 1, null]) {
      client.track('sync_done', props: {r'$passive': mark, 'count': 3});
    }
    client.track('next');

    final events = client.queue.peekUnlocked();
    for (final event in events.take(3)) {
      expect(event.autoProperties, isNot(contains(r'$passive')));
      expect(event.customProperties.keys, ['count']);
    }
    expect(
      events.map((event) => event.sessionId).toSet(),
      hasLength(1),
      reason: 'the kind says that they are not passive',
    );
    expect(logger.warnings, [
      r'Property "$passive" on event "sync_done" was dropped: expected true '
          'or false, got String',
      r'Property "$passive" on event "sync_done" was dropped: expected true '
          'or false, got int',
    ]);
  });

  test('a typed call takes the mark in its extras', () async {
    final transport = FakeTransport();
    await Pug.init(
      'project',
      PugOptions(
        apiKey: 'key',
        transport: transport,
        storage: MemoryPugStorage(),
        autoTrack: false,
      ),
    );
    addTearDown(Pug.destroy);

    Pug.track.purchase(amount: 9.99, extras: {r'$passive': true});
    await Pug.flush();

    final event = transport.batches.expand((batch) => batch).single;
    expect(event.autoProperties[r'$passive']?.value, isTrue);
    expect(event.customProperties.keys, ['amount']);
  });

  test('passive events carry the running session without keeping it going', () {
    final clock = FakeClock(1000);
    final client = testClient(clock: clock);

    client.track('a');
    clock.value += 25 * _minute;
    client.track('notification_received', props: {'campaignId': 'c1'});
    clock.value += 25 * _minute;
    client.track('notification_received', props: {'campaignId': 'c2'});
    clock.value += 20 * _minute;
    client.track('b');

    final [first, push, latePush, second] = client.queue.peekUnlocked();
    expect(push.sessionId, first.sessionId);
    expect(latePush.sessionId, latePush.eventId);
    expect({
      first.sessionId,
      latePush.sessionId,
      second.sessionId,
    }, hasLength(3));
  });

  test('a passive event on its own begins no session', () {
    final storage = MemoryPugStorage();
    final client = testClient(storage: storage);

    client.track('sync_done', props: {r'$passive': true});

    final event = client.queue.peekUnlocked().single;
    expect(event.sessionId, event.eventId);
    expect(storage.getString(_sessionKey), isNull);
    expect(readDeviceId(storage), isNull);
  });

  test('a passive event leaves a stored session as it was', () {
    final stored = _session(startTime: 1000, lastActivityTime: 1000);
    final storage = MemoryPugStorage()..setString(_sessionKey, stored);
    final client = testClient(
      storage: storage,
      clock: FakeClock(1000 + 30 * _minute),
    );

    client.track('notification_received', props: {'campaignId': 'c1'});

    expect(client.queue.peekUnlocked().single.sessionId, 'stored');
    expect(storage.getString(_sessionKey), stored);
  });

  test('no session runs past its maximum duration', () {
    final clock = FakeClock(_day);
    final storage =
        MemoryPugStorage()..setString(
          _sessionKey,
          _session(startTime: 0, lastActivityTime: _day - _minute),
        );
    final client = testClient(storage: storage, clock: clock);

    client.track('sync_done', props: {r'$passive': true});
    clock.value += 1;
    client.track('sync_done', props: {r'$passive': true});

    final [atTheEnd, after] = client.queue.peekUnlocked();
    expect(atTheEnd.sessionId, 'stored');
    expect(after.sessionId, after.eventId);
  });

  test('a well-known passive event marked false begins a session', () {
    final client = testClient();

    client.track('payment_failed', props: {r'$passive': false});
    client.track('a');

    final [payment, next] = client.queue.peekUnlocked();
    expect(payment.sessionId, isNot(payment.eventId));
    expect(next.sessionId, payment.sessionId);
  });

  test("a provider's mark counts like the event's own", () {
    final client = testClient(
      autoPropertyProvider: const PugStaticAutoPropertyProvider({
        r'$passive': true,
      }),
    );

    client.track('sync_done');
    client.track('a', props: {r'$passive': false});

    final [sync, active] = client.queue.peekUnlocked();
    expect(sync.sessionId, sync.eventId);
    expect(active.autoProperties[r'$passive']?.value, isFalse);
    expect(active.sessionId, isNot(active.eventId));
  });

  test('app_update stands outside the session that app_open begins', () {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final client = testClient(
      storage:
          MemoryPugStorage()
            ..setString('__pug_project_last_version__', '1.0.0'),
      autoPropertyProvider: const PugStaticAutoPropertyProvider({
        r'$appVersion': '1.1.0',
      }),
      autoTrack: true,
      autoInstallEvents: true,
      lifecycleBinding: binding,
    );

    client.track('a');

    final events = client.queue.peekUnlocked();
    expect(events.map((event) => event.kind), ['app_update', 'app_open', 'a']);
    final [update, open, next] = events;
    expect(update.sessionId, update.eventId);
    expect(open.sessionId, isNot(update.sessionId));
    expect(next.sessionId, open.sessionId);
  });
}

String _session({required int startTime, required int lastActivityTime}) =>
    jsonEncode({
      'sessionId': 'stored',
      'startTime': startTime,
      'lastActivityTime': lastActivityTime,
      'deviceId': 'device',
    });
