import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
// flutter_test's EventDispatcher dispatches pointer events.
import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:protobuf/well_known_types/google/protobuf/struct.pb.dart'
    as structpb;
import 'package:pug_flutter/pug_flutter.dart';
import 'package:pug_flutter/src/connect_transport.dart';
import 'package:pug_flutter/src/dispatcher.dart';
import 'package:pug_flutter/src/event_queue_storage.dart';
import 'package:pug_flutter/src/gen/common/v1/property_value.pb.dart'
    as commonpb;
import 'package:pug_flutter/src/gen/sdk/events/v1/events.pb.dart' as eventspb;
import 'package:pug_flutter/src/gen/sdk/profiles/v1/profiles.pb.dart'
    as profilespb;
import 'package:pug_flutter/src/packages.dart';
import 'package:pug_flutter/src/push_models.dart';

import 'test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('device id is stable across session rotation and changes on reset', () {
    final clock = FakeClock(1000);
    final ids = SequenceIds();
    final storage = MemoryPugStorage();
    final client = testClient(clock: clock, ids: ids, storage: storage);

    client.track('first');
    final first = client.queue.peekUnlocked().last;
    final firstDevice = readDeviceId(storage);
    expect(readSession(storage)['deviceId'], firstDevice);

    clock.value = const Duration(minutes: 31).inMilliseconds + 1000;
    client.track('second');
    final second = client.queue.peekUnlocked().last;
    expect(second.sessionId, isNot(first.sessionId));
    expect(readDeviceId(storage), firstDevice);
    expect(readSession(storage)['deviceId'], firstDevice);

    client.rotate();
    final afterRotate = readSession(storage);
    expect(afterRotate['deviceId'], firstDevice);
    expect(readDeviceId(storage), firstDevice);

    client.identify('user-1');
    client.reset();
    final afterReset = readSession(storage);
    final resetDevice = readDeviceId(storage);
    expect(resetDevice, isNot(firstDevice));
    expect(afterReset['deviceId'], resetDevice);
    expect(storage.getString('__pug_project_external_id__'), isNull);
  });

  test(
    'reset clears profile identity and re-anonymizes later events',
    () async {
      final ids = SequenceIds();
      final storage = MemoryPugStorage();
      final client = testClient(ids: ids, storage: storage);
      await helloAnswered();

      client.track('before');
      final anonBefore = client.queue.peekUnlocked().last.distinctId;
      expect(anonBefore, startsWith('anon-'));

      await client.identify('user-1');
      client.track('identified');
      expect(client.queue.peekUnlocked().last.distinctId, 'user-1');
      expect(storage.getString('__pug_project_external_id__'), 'user-1');

      // reset() draws device, anonymous, then session, in that order.
      final base = ids.value;
      client.reset();

      expect(readDeviceId(storage), 'id-${base + 1}');
      expect(readSession(storage)['sessionId'], 'id-${base + 3}');
      expect(storage.getString('__pug_project_external_id__'), isNull);

      final profile = readProfile(storage);
      expect(profile['externalId'], isNull);
      expect(profile['anonymousId'], 'anon-id-${base + 2}');

      client.track('after');
      final after = client.queue.peekUnlocked().last;
      expect(after.distinctId, 'anon-id-${base + 2}');
      expect(after.distinctId, isNot(anonBefore));
    },
  );

  test(
    'identify first call includes anonymous id and device id and later calls omit both',
    () async {
      final transport = FakeTransport();
      final client = testClient(transport: transport);
      await helloAnswered();

      await client.identify('user-1', traits: {'plan': 'pro'});
      await client.identify('user-2');

      expect(transport.identifies.first.anonymousId, startsWith('anon-'));
      expect(transport.identifies.first.deviceId, isNotNull);
      expect(transport.identifies.first.deviceId, isNotEmpty);
      expect(transport.identifies.first.traits['plan']?.value, 'pro');
      expect(transport.identifies.last.anonymousId, isNull);
      expect(transport.identifies.last.deviceId, isNull);
    },
  );

  test('queue lock commit and rollback preserve in-flight batches', () {
    final queue = PugEventQueue(
      key: 'queue',
      storage: MemoryPugStorage(),
      logger: const NoopPugLogger(),
      maxQueueSize: 10,
    );
    queue.push(fakeEvent('one'));
    queue.push(fakeEvent('two'));

    final locked = queue.lock(1);
    expect(locked.single.kind, 'one');
    expect(queue.size, 1);
    expect(queue.peekUnlocked().single.kind, 'two');
    expect(queue.lock(1), isEmpty);

    queue.rollback();
    expect(queue.size, 2);
    expect(queue.peekUnlocked().map((event) => event.kind), ['one', 'two']);

    queue.lock(1);
    queue.commit();
    expect(queue.peekUnlocked().single.kind, 'two');
  });

  test('queue drops new events when full and all events are locked', () {
    final logger = CapturingLogger();
    final queue = PugEventQueue(
      key: 'queue',
      storage: MemoryPugStorage(),
      logger: logger,
      maxQueueSize: 1,
    );
    queue.push(fakeEvent('one'));
    expect(queue.lock(1).single.kind, 'one');

    queue.push(fakeEvent('two'));
    expect(queue.peekUnlocked(), isEmpty);
    expect(logger.warnings, contains(contains('full during flush')));
  });

  test(
    'identify does not resurrect an identity reset during its await',
    () async {
      final storage = MemoryPugStorage();
      final transport = GatedTransport();
      final client = testClient(storage: storage, transport: transport);

      final identifying = client.identify('user-1');
      await Future<void>.delayed(Duration.zero);
      client.reset();
      final afterReset = readProfile(storage);

      transport.gate.complete();
      await identifying;

      // The reset wins: a late write-back would restore the cleared external id
      // and the pre-reset anonymous id.
      expect(readProfile(storage), afterReset);
      expect(readProfile(storage)['externalId'], isNull);
      expect(storage.getString('__pug_project_external_id__'), isNull);
    },
  );

  for (final prefix in ['cookieless-', 'crawler-']) {
    test(
      'identify rejects the reserved $prefix prefix without sending',
      () async {
        final transport = FakeTransport();
        final storage = MemoryPugStorage();
        final client = testClient(transport: transport, storage: storage);

        await expectLater(
          client.identify('${prefix}abc'),
          throwsA(
            isA<ArgumentError>().having(
              (error) => error.message,
              'message',
              contains('reserved "$prefix"'),
            ),
          ),
        );

        expect(transport.identifies, isEmpty);
        expect(storage.getString('__pug_project_external_id__'), isNull);
      },
    );

    test(
      'a stored external id with the reserved $prefix prefix is discarded on '
      'restore',
      () async {
        final storage =
            MemoryPugStorage()
              ..setString(
                '__pug_project_profile__',
                jsonEncode({
                  'anonymousId': 'anon-stored',
                  'externalId': '${prefix}abc',
                }),
              )
              ..setString('__pug_project_external_id__', '${prefix}abc');
        final logger = CapturingLogger();
        final transport = FakeTransport();
        final client = testClient(
          storage: storage,
          logger: logger,
          transport: transport,
        );

        client.track('after_restore');

        expect(client.queue.peekUnlocked().last.distinctId, 'anon-stored');
        expect(readProfile(storage), {'anonymousId': 'anon-stored'});
        expect(storage.getString('__pug_project_external_id__'), isNull);
        expect(logger.warnings, contains(contains('reserved "$prefix"')));

        // The discarded id no longer counts, so the next identify is a first
        // identify and carries the anonymous id for the backend merge.
        await client.identify('user-1');
        expect(transport.identifies.single.anonymousId, 'anon-stored');
      },
    );

    test(
      'a reserved $prefix external id seeding a missing profile is discarded',
      () {
        final storage =
            MemoryPugStorage()
              ..setString('__pug_project_external_id__', '${prefix}abc');
        final client = testClient(storage: storage);

        client.track('after_restore');

        expect(
          client.queue.peekUnlocked().last.distinctId,
          startsWith('anon-'),
        );
        expect(readProfile(storage)['externalId'], isNull);
        expect(storage.getString('__pug_project_external_id__'), isNull);
      },
    );
  }

  test('a legitimate external id seeding a missing profile is restored', () {
    final storage =
        MemoryPugStorage()..setString('__pug_project_external_id__', 'user-1');
    final logger = CapturingLogger();
    final client = testClient(storage: storage, logger: logger);

    client.track('after_restore');

    expect(client.queue.peekUnlocked().last.distinctId, 'user-1');
    expect(readProfile(storage)['externalId'], 'user-1');
    expect(storage.getString('__pug_project_external_id__'), 'user-1');
    expect(logger.warnings, isNot(contains(contains('reserved'))));
  });

  for (final id in ['user-crawler-1', 'crawlerbot-7']) {
    test('identify accepts $id, which has no reserved prefix', () async {
      final transport = FakeTransport();
      final client = testClient(transport: transport);
      await helloAnswered();

      await client.identify(id);
      client.track('identified');

      expect(transport.identifies.single.externalId, id);
      expect(client.queue.peekUnlocked().last.distinctId, id);
    });
  }

  test('queued events with a reserved distinct id are discarded on load', () {
    final storage =
        MemoryPugStorage()..setString(
          'queue',
          jsonEncode([
            {...fakeEvent('stale').toJson(), 'distinctId': 'cookieless-abc'},
            fakeEvent('kept').toJson(),
            {...fakeEvent('crawled').toJson(), 'distinctId': 'crawler-abc'},
          ]),
        );
    final logger = CapturingLogger();
    final queue = PugEventQueue(
      key: 'queue',
      storage: storage,
      logger: logger,
      maxQueueSize: 10,
    );

    expect(queue.peekUnlocked().single.kind, 'kept');
    expect(logger.warnings, contains(contains('discarded 2 queued events')));
  });

  test('a queued duration survives a restart', () {
    final storage = MemoryPugStorage();
    PugEventQueue openQueue() => PugEventQueue(
      key: 'queue',
      storage: storage,
      logger: CapturingLogger(),
      maxQueueSize: 10,
    );
    final event = fakeEvent('video_seeked');
    openQueue().push(
      Event(
        eventId: event.eventId,
        projectId: event.projectId,
        kind: event.kind,
        sessionId: event.sessionId,
        distinctId: event.distinctId,
        occurTime: event.occurTime,
        customProperties: {
          'fromPosition': PropertyValue.duration(
            const Duration(seconds: -90, microseconds: -1),
          ),
        },
        autoProperties: const {},
      ),
    );

    final restored =
        openQueue().peekUnlocked().single.customProperties['fromPosition']!;
    expect(restored.kind, 'durationValue');
    expect(restored.value, -90000001);
  });

  test('a corrupt stored profile is not echoed into the debug log', () {
    final storage =
        MemoryPugStorage()
          ..setString('__pug_project_profile__', '{"externalId":"user-1"');
    final logger = CapturingLogger();
    testClient(storage: storage, logger: logger).track('after_corrupt');

    expect(logger.warnings, contains('Pug stored JSON could not be decoded.'));
    expect(logger.debugs, isNot(contains(contains('user-1'))));
  });

  test(
    'transient transport errors rollback and permanent errors drop',
    () async {
      final transient =
          FakeTransport()
            ..batchError = const PugTransportException(
              'retry',
              permanent: false,
            );
      final transientClient = testClient(transport: transient);
      await helloAnswered();
      transientClient.track('one');
      await transientClient.flush();
      expect(transientClient.queue.peekUnlocked().single.kind, 'one');

      final permanent =
          FakeTransport()
            ..batchError = const PugTransportException('drop', permanent: true);
      final permanentClient = testClient(transport: permanent);
      await helloAnswered();
      permanentClient.track('one');
      await permanentClient.flush();
      expect(permanentClient.queue.peekUnlocked(), isEmpty);
    },
  );

  test(
    'unexpected transport errors drop queued and immediate events without retry',
    () async {
      final queuedTransport =
          FakeTransport()..batchFailure = StateError('poison batch');
      final queuedClient = testClient(transport: queuedTransport);
      await helloAnswered();
      queuedClient.track('one');
      await queuedClient.flush();
      expect(queuedClient.queue.peekUnlocked(), isEmpty);

      final immediateTransport =
          FakeTransport()..sendFailure = StateError('poison immediate');
      final immediateClient = testClient(transport: immediateTransport);
      await helloAnswered();
      immediateClient.track(
        'one',
        options: const TrackOptions(immediate: true),
      );
      await Future<void>.delayed(Duration.zero);
      expect(immediateClient.queue.peekUnlocked(), isEmpty);
    },
  );

  test(
    'connect transport posts proto with api key and maps permanent errors',
    () async {
      http.Request? captured;
      final httpClient = MockClient((request) async {
        captured = request;
        return http.Response(
          '{"code":"invalid_argument","message":"bad request payload"}',
          400,
          headers: const {'content-type': 'application/json'},
        );
      });
      final transport = ConnectPugTransport(
        endpoint: 'http://example.com',
        apiKey: 'key',
        httpClient: httpClient,
      );

      await expectLater(
        transport.send(fakeEvent('one')),
        throwsA(
          isA<PugTransportException>()
              .having((error) => error.code, 'code', 'invalid_argument')
              .having((error) => error.isPermanent, 'isPermanent', isTrue),
        ),
      );
      expect(captured?.method, 'POST');
      expect(captured?.headers['x-api-key'], 'key');
      expect(captured?.headers['connect-protocol-version'], '1');
      expect(captured?.headers['content-type'], contains('application/proto'));
      expect(
        captured?.url.toString(),
        'http://example.com/sdk.events.v1.EventsService/BatchCreate',
      );
      expect(captured?.bodyBytes, isNotEmpty);
    },
  );

  test('connect transport completes normally on a 200 response', () async {
    final httpClient = MockClient((request) async => http.Response('', 200));
    final transport = ConnectPugTransport(
      endpoint: 'https://api.pugs.dev',
      apiKey: 'key',
      httpClient: httpClient,
    );

    await expectLater(transport.send(fakeEvent('one')), completes);
  });

  group('connect transport sends durations', () {
    late List<List<int>> bodies;
    late ConnectPugTransport transport;

    setUp(() {
      bodies = [];
      transport = ConnectPugTransport(
        endpoint: 'https://api.pugs.dev',
        apiKey: 'key',
        httpClient: MockClient((request) async {
          bodies.add(request.bodyBytes);
          return http.Response('', 200);
        }),
      );
    });

    test('as google.protobuf.Duration', () async {
      final event = fakeEvent('video_seeked');
      await transport.send(
        Event(
          eventId: event.eventId,
          projectId: event.projectId,
          kind: event.kind,
          sessionId: event.sessionId,
          distinctId: event.distinctId,
          occurTime: event.occurTime,
          customProperties: const PropertyMapper().mapProperties({
            'position': const Duration(seconds: 90, microseconds: 500001),
            'rewind': const Duration(seconds: -1, milliseconds: -500),
            'nudgeBack': const Duration(microseconds: -1),
            'still': Duration.zero,
          }),
          autoProperties: const {},
        ),
      );

      final sent =
          eventspb.BatchCreateRequest.fromBuffer(
            bodies.single,
          ).events.single.customProperties;
      expect(
        sent.map(
          (key, value) => MapEntry(key, (
            value.whichValue(),
            value.durationValue.seconds.toInt(),
            value.durationValue.nanos,
          )),
        ),
        {
          'position': (
            commonpb.PropertyValue_Value.durationValue,
            90,
            500001000,
          ),
          'rewind': (
            commonpb.PropertyValue_Value.durationValue,
            -1,
            -500000000,
          ),
          'nudgeBack': (commonpb.PropertyValue_Value.durationValue, 0, -1000),
          'still': (commonpb.PropertyValue_Value.durationValue, 0, 0),
        },
      );
    });

    test('as seconds in identify traits', () async {
      await transport.identify(
        IdentifyRequest(
          projectId: 'project',
          externalId: 'user-1',
          traits: const PropertyMapper().mapProperties({
            'watched': const Duration(minutes: 1, milliseconds: 500),
          }),
        ),
      );

      final traits =
          profilespb.IdentifyRequest.fromBuffer(bodies.single).traits.fields;
      expect(traits['watched']?.whichKind(), structpb.Value_Kind.numberValue);
      expect(traits['watched']?.numberValue, 60.5);
    });
  });

  group('connect transport reads the BatchCreate response', () {
    ConnectPugTransport transportAnswering(
      http.Response response,
      PugLogger logger,
    ) => ConnectPugTransport(
      endpoint: 'https://api.pugs.dev',
      apiKey: 'key',
      logger: logger,
      httpClient: MockClient((_) async => response),
    );

    http.Response report(eventspb.BatchCreateResponse response) =>
        http.Response.bytes(
          response.writeToBuffer(),
          200,
          headers: const {'content-type': 'application/proto'},
        );

    test('and warns, naming each invalid event, when it drops some', () async {
      final logger = CapturingLogger();
      final transport = transportAnswering(
        report(
          eventspb.BatchCreateResponse(
            accepted: 1,
            dropped: 2,
            droppedByReason:
                {'invalid_event': 1, 'day_out_of_range': 1}.entries,
            invalidEvents: [
              eventspb.InvalidEvent(
                index: 1,
                violations: [
                  r'event.kind: does not match regex pattern `^[a-zA-Z0-9_.-]+$`',
                ],
              ),
            ],
          ),
        ),
        logger,
      );

      await transport.sendBatch([
        fakeEvent('signup'),
        fakeEvent('Order Completed'),
        fakeEvent('purchase'),
      ]);

      expect(logger.warnings, [
        'Pug sent 3 events and the server accepted 1 (dropped: '
            'day_out_of_range: 1, invalid_event: 1). Invalid event #1 '
            '("Order Completed"): event.kind: does not match regex pattern '
            r'`^[a-zA-Z0-9_.-]+$`.',
      ]);
    });

    test('and names at most 10 invalid events', () async {
      final logger = CapturingLogger();
      final events = [for (var i = 0; i < 12; i++) fakeEvent('bad $i')];
      final transport = transportAnswering(
        report(
          eventspb.BatchCreateResponse(
            dropped: 12,
            droppedByReason: {'invalid_event': 12}.entries,
            invalidEvents: [
              for (var i = 0; i < 12; i++)
                eventspb.InvalidEvent(index: i, violations: ['rule $i']),
            ],
          ),
        ),
        logger,
      );

      await transport.sendBatch(events);

      final warning = logger.warnings.single;
      expect(
        warning,
        startsWith('Pug sent 12 events and the server accepted 0'),
      );
      expect(warning, contains('Invalid event #9 ("bad 9"): rule 9.'));
      expect(warning, isNot(contains('#10')));
      expect(warning, endsWith(' And 2 more invalid events.'));
    });

    test('and stays quiet when it accepts the whole batch', () async {
      final logger = CapturingLogger();
      final transport = transportAnswering(
        report(eventspb.BatchCreateResponse(accepted: 2)),
        logger,
      );

      await transport.sendBatch([fakeEvent('one'), fakeEvent('two')]);

      expect(logger.warnings, isEmpty);
    });

    test('and counts an empty body as nothing accepted', () async {
      final logger = CapturingLogger();
      final transport = transportAnswering(http.Response('', 200), logger);

      await transport.send(fakeEvent('one'));

      expect(logger.warnings, ['Pug sent 1 event and the server accepted 0.']);
    });

    test(
      'and warns, without failing the send, when it does not decode',
      () async {
        final logger = CapturingLogger();
        final transport = transportAnswering(
          http.Response.bytes(
            const [0x08],
            200,
            headers: const {'content-type': 'application/proto'},
          ),
          logger,
        );

        await expectLater(transport.send(fakeEvent('one')), completes);

        expect(logger.warnings, [
          contains('could not decode the BatchCreate response'),
        ]);
      },
    );

    test(
      'and warns through PugOptions.logger when PugClient builds it',
      () async {
        final logger = CapturingLogger();
        var requests = 0;
        final client = PugClient(
          projectId: 'project',
          options: PugOptions(
            apiKey: 'key',
            httpClient: MockClient((request) async {
              final hello = answerHello(request);
              if (hello != null) {
                return hello;
              }
              requests += 1;
              return report(
                eventspb.BatchCreateResponse(
                  dropped: 1,
                  droppedByReason: {'invalid_event': 1}.entries,
                ),
              );
            }),
            storage: MemoryPugStorage(),
            logger: logger,
            autoPropertyProvider: const PugStaticAutoPropertyProvider({}),
            autoTrack: false,
            autoInstallEvents: false,
            batch: const BatchConfig(maxWaitMs: 60000),
          ),
        );
        await client.start();
        addTearDown(client.destroy);
        await helloAnswered();

        client.track('signup');
        await client.flush();
        await client.flush();

        expect(requests, 1);
        expect(client.queue.peekUnlocked(), isEmpty);
        expect(logger.warnings, [
          contains('the server accepted 0 (dropped: invalid_event: 1)'),
        ]);
      },
    );
  });

  test(
    'connect transport maps a 200 that is not protobuf as transient',
    () async {
      final transport = ConnectPugTransport(
        endpoint: 'http://example.com',
        apiKey: 'key',
        httpClient: MockClient(
          (request) async => http.Response(
            '<html>Sign in to the Wi-Fi</html>',
            200,
            headers: const {'content-type': 'text/html; charset=utf-8'},
          ),
        ),
      );
      final transient = isA<PugTransportException>()
          .having((error) => error.code, 'code', 'unavailable')
          .having((error) => error.isPermanent, 'isPermanent', isFalse);

      await expectLater(transport.send(fakeEvent('one')), throwsA(transient));
      await expectLater(
        transport.identify(
          const IdentifyRequest(
            projectId: 'project',
            externalId: 'user-1',
            traits: {},
          ),
        ),
        throwsA(transient),
      );
    },
  );

  test('connect transport fails identify and subscribe on a body that is not '
      'their empty response', () async {
    ConnectPugTransport answering(http.Response response) =>
        ConnectPugTransport(
          endpoint: 'http://example.com',
          apiKey: 'key',
          httpClient: MockClient((_) async => response),
        );
    final page = http.Response('<html>Sign in to the Wi-Fi</html>', 200);
    const request = IdentifyRequest(
      projectId: 'project',
      externalId: 'user-1',
      traits: {},
    );
    final transient = isA<PugTransportException>()
        .having((error) => error.code, 'code', 'unavailable')
        .having((error) => error.isPermanent, 'isPermanent', isFalse);

    await expectLater(answering(page).identify(request), throwsA(transient));
    await expectLater(
      answering(page).subscribeDevice(
        const PushSubscription(
          provider: 'fake',
          platform: 'android',
          token: 'token-1',
          deviceId: 'device-1',
        ),
      ),
      throwsA(transient),
    );
    await expectLater(
      answering(http.Response('', 200)).identify(request),
      completes,
    );
  });

  test('connect transport maps a transient error response for retry', () async {
    final httpClient = MockClient(
      (request) async => http.Response(
        '{"code":"unavailable","message":"retry later"}',
        503,
        headers: const {'content-type': 'application/json'},
      ),
    );
    final transport = ConnectPugTransport(
      endpoint: 'http://example.com',
      apiKey: 'key',
      httpClient: httpClient,
    );

    await expectLater(
      transport.send(fakeEvent('one')),
      throwsA(
        isA<PugTransportException>()
            .having((error) => error.code, 'code', 'unavailable')
            .having((error) => error.isPermanent, 'isPermanent', isFalse),
      ),
    );
  });

  test(
    'connect transport falls back to HTTP status for non-JSON error bodies',
    () async {
      final httpClient = MockClient(
        (request) async => http.Response('gateway timeout', 504),
      );
      final transport = ConnectPugTransport(
        endpoint: 'http://example.com',
        apiKey: 'key',
        httpClient: httpClient,
      );

      await expectLater(
        transport.send(fakeEvent('one')),
        throwsA(
          isA<PugTransportException>()
              .having((error) => error.code, 'code', 'unavailable')
              .having((error) => error.isPermanent, 'isPermanent', isFalse),
        ),
      );
    },
  );

  test('connect transport maps a network failure as transient', () async {
    final httpClient = MockClient(
      (request) async => throw http.ClientException('offline'),
    );
    final transport = ConnectPugTransport(
      endpoint: 'http://example.com',
      apiKey: 'key',
      httpClient: httpClient,
    );

    await expectLater(
      transport.send(fakeEvent('one')),
      throwsA(
        isA<PugTransportException>().having(
          (error) => error.isPermanent,
          'isPermanent',
          isFalse,
        ),
      ),
    );
  });

  test('mapConnectError maps a Connect error by code', () {
    final mapped = mapConnectError(
      const ConnectException('unavailable', 'retry later'),
      StackTrace.empty,
    );
    expect(mapped.code, 'unavailable');
    expect(mapped.isPermanent, isFalse);
  });

  test('mapConnectError maps unknown (non-Connect) errors as transient', () {
    final mapped = mapConnectError(Exception('offline'), StackTrace.empty);
    expect(mapped.isPermanent, isFalse);
  });

  test('mapConnectError maps Dart Errors (encode bugs) as permanent', () {
    final mapped = mapConnectError(StateError('bad encode'), StackTrace.empty);
    expect(mapped.isPermanent, isTrue);
  });

  test('mapConnectError maps undecodable responses as permanent', () {
    final mapped = mapConnectError(
      const FormatException('bad response body'),
      StackTrace.empty,
    );
    expect(mapped.isPermanent, isTrue);
  });

  test('isPermanentConnectCode classifies terminal codes', () {
    expect(isPermanentConnectCode('invalid_argument'), isTrue);
    expect(isPermanentConnectCode('unauthenticated'), isTrue);
    expect(isPermanentConnectCode('unavailable'), isFalse);
    expect(isPermanentConnectCode('internal'), isFalse);
  });

  test(
    'connect transport maps bodyless HTTP statuses to Connect codes',
    () async {
      const cases = <int, (String, bool)>{
        400: ('internal', false),
        401: ('unauthenticated', true),
        403: ('permission_denied', true),
        404: ('unimplemented', true),
        429: ('unavailable', false),
        500: ('unknown', false),
        502: ('unavailable', false),
        503: ('unavailable', false),
        504: ('unavailable', false),
      };
      for (final entry in cases.entries) {
        final (expectedCode, expectedPermanent) = entry.value;
        final transport = ConnectPugTransport(
          endpoint: 'http://example.com',
          apiKey: 'key',
          httpClient: MockClient((_) async => http.Response('', entry.key)),
        );
        await expectLater(
          transport.send(fakeEvent('one')),
          throwsA(
            isA<PugTransportException>()
                .having((e) => e.code, 'code', expectedCode)
                .having((e) => e.isPermanent, 'isPermanent', expectedPermanent),
          ),
          reason: 'HTTP ${entry.key}',
        );
      }
    },
  );

  test(
    'connect transport keeps a non-JSON error body as the message',
    () async {
      final transport = ConnectPugTransport(
        endpoint: 'http://example.com',
        apiKey: 'key',
        httpClient: MockClient(
          (_) async => http.Response('Request Entity Too Large', 413),
        ),
      );
      await expectLater(
        transport.send(fakeEvent('one')),
        throwsA(
          isA<PugTransportException>()
              .having((e) => e.code, 'code', 'unknown')
              .having((e) => e.isPermanent, 'isPermanent', isFalse)
              .having(
                (e) => e.message,
                'message',
                contains('Request Entity Too Large'),
              ),
        ),
      );
    },
  );

  test(
    'connect transport posts identify and subscribe to their procedures',
    () async {
      final captured = <String>[];
      http.Client capturing() => MockClient((request) async {
        captured.add(request.url.path);
        return http.Response('', 200);
      });

      await ConnectPugTransport(
        endpoint: 'http://example.com',
        apiKey: 'key',
        httpClient: capturing(),
      ).identify(
        const IdentifyRequest(
          projectId: 'project',
          externalId: 'user-1',
          traits: {},
        ),
      );
      await ConnectPugTransport(
        endpoint: 'http://example.com',
        apiKey: 'key',
        httpClient: capturing(),
      ).subscribeDevice(
        const PushSubscription(
          provider: 'fake',
          platform: 'android',
          token: 'token-1',
          deviceId: 'device-1',
        ),
      );

      expect(captured, [
        '/sdk.profiles.v1.ProfilesSDKService/Identify',
        '/sdk.devices.v1.DevicesService/Subscribe',
      ]);
    },
  );

  test('connect transport normalizes a trailing-slash endpoint', () async {
    String? capturedUrl;
    final transport = ConnectPugTransport(
      endpoint: 'http://example.com/',
      apiKey: 'key',
      httpClient: MockClient((request) async {
        capturedUrl = request.url.toString();
        return http.Response('', 200);
      }),
    );
    await transport.send(fakeEvent('one'));
    expect(
      capturedUrl,
      'http://example.com/sdk.events.v1.EventsService/BatchCreate',
    );
  });

  test('connect transport times out a hung request as transient', () async {
    final gate = Completer<http.Response>();
    final transport = ConnectPugTransport(
      endpoint: 'http://example.com',
      apiKey: 'key',
      timeout: const Duration(milliseconds: 20),
      httpClient: MockClient((_) => gate.future),
    );
    await expectLater(
      transport.send(fakeEvent('one')),
      throwsA(
        isA<PugTransportException>().having(
          (e) => e.isPermanent,
          'isPermanent',
          isFalse,
        ),
      ),
    );
    gate.complete(http.Response('', 200));
  });

  group('the dispatcher consults the gate', () {
    const parked =
        'Pug batch send failed; it will be retried once CheckCompatibility is '
        'asked again.';
    const parkedEvent =
        'Pug event send failed; it will be retried once CheckCompatibility is '
        'asked again.';

    dispatcherTest('held events are kept and nothing is sent', (rig) {
      final dispatcher = rig.dispatcher(gate: FakeGate(open: false));

      rig.enqueue(dispatcher, 0, 3);
      rig.advance(hour);

      expect(rig.transport.calls, isEmpty);
      expect(rig.stored(), kinds(0, 3));
    });

    dispatcherTest('a held immediate event joins the queue', (rig) {
      final dispatcher = rig.dispatcher(gate: FakeGate(open: false));

      dispatcher.dispatch(fakeEvent('event_0'), immediate: true);
      rig.advance(hour);

      expect(rig.transport.calls, isEmpty);
      expect(rig.stored(), kinds(0, 1));
    });

    dispatcherTest(
      'flush and drain while held send nothing and keep the queue',
      (rig) {
        final dispatcher = rig.dispatcher(gate: FakeGate(open: false));

        rig.enqueue(dispatcher, 0, 2);
        unawaited(dispatcher.flush());
        final drain = track(dispatcher.flushAll());
        rig.runCurrent();

        expect(drain.done, isTrue);
        expect(rig.transport.calls, isEmpty);
        expect(rig.stored(), kinds(0, 2));
      },
    );

    dispatcherTest('once the gate lets events run, flush sends the queue', (
      rig,
    ) {
      final gate = FakeGate(open: false);
      final dispatcher = rig.dispatcher(gate: gate);

      rig.enqueue(dispatcher, 0, 2);
      gate.open = true;
      // No timer started while events held: the flush that follows the gate's
      // change sends them.
      rig.advance(hour);
      expect(rig.transport.calls, isEmpty);
      unawaited(dispatcher.flush());
      rig.runCurrent();

      expect(rig.transport.calls, [kinds(0, 2)]);
      expect(rig.stored(), isEmpty);
    });

    dispatcherTest('restored events start no timer while held', (rig) {
      rig.queue().push(fakeEvent('event_0'));
      final gate = FakeGate(open: false);
      final dispatcher = rig.dispatcher(gate: gate);

      // What PugClient.start() does with the events it restored.
      dispatcher.scheduleFlush();
      gate.open = true;
      rig.advance(hour);

      expect(rig.transport.calls, isEmpty);
      expect(rig.stored(), kinds(0, 1));
    });

    dispatcherTest(
      'the batch timer finds events held and starts no timer of its own',
      (rig) {
        final gate = FakeGate();
        final dispatcher = rig.dispatcher(gate: gate);

        dispatcher.dispatch(fakeEvent('event_0'), immediate: false);
        gate.open = false;
        rig.advance(5000);
        final consulted = gate.asked.length;
        rig.advance(hour);

        expect(rig.transport.calls, isEmpty);
        expect(gate.asked, hasLength(consulted));
        expect(rig.stored(), kinds(0, 1));
      },
    );

    dispatcherTest('the gate is not consulted while the queue is empty', (rig) {
      final gate = FakeGate();
      final dispatcher = rig.dispatcher(gate: gate);

      dispatcher.scheduleFlush();
      unawaited(dispatcher.flush());
      unawaited(dispatcher.flushAll());
      rig.advance(hour);
      expect(gate.asked, isEmpty);

      // The first two events start the batch timer, the third fills the batch
      // and its send checks; the empty queue after it asks nothing.
      rig
        ..enqueue(dispatcher, 0, 3)
        ..advance(hour);
      expect(gate.asked, [eventsPackage, eventsPackage, eventsPackage]);
    });

    dispatcherTest(
      'a batch answered unimplemented is kept when the re-ask holds events',
      (rig) {
        final gate = FakeGate()..openAfterRecheck = false;
        rig.transport.failNext.add('unimplemented');
        final dispatcher = rig.dispatcher(gate: gate);

        rig.enqueue(dispatcher, 0, 3);
        rig.advance(hour);

        expect(rig.transport.calls, hasLength(1));
        expect(gate.rechecks, 1);
        expect(rig.stored(), kinds(0, 3));
        expect(dispatcher.pending, 3);
        // The gate logs the hold; the dispatcher adds nothing.
        expect([...rig.logger.errors, ...rig.logger.warnings], isEmpty);
      },
    );

    dispatcherTest('a batch answered unimplemented while events still run is '
        'dropped, as before', (rig) {
      final gate = FakeGate();
      rig.transport.failNext.add('unimplemented');
      final dispatcher = rig.dispatcher(gate: gate);

      rig.enqueue(dispatcher, 0, 3);
      rig.advance(hour);

      expect(rig.transport.calls, hasLength(1));
      expect(gate.rechecks, 1);
      expect(rig.stored(), isEmpty);
      expect(rig.logger.errors, ['Pug dropped a permanently rejected batch.']);
    });

    dispatcherTest('a batch held after a failed send goes out at the next '
        'flush once events run', (rig) {
      final gate = FakeGate()..openAfterRecheck = false;
      rig.transport.failNext.addAll(['unavailable', 'unimplemented']);
      final dispatcher = rig.dispatcher(gate: gate);

      rig.enqueue(dispatcher, 0, 3);
      // The retry, 10 s on, is answered unimplemented, and the re-ask holds
      // events.
      rig.advance(10000);
      expect(rig.transport.calls, hasLength(2));
      gate.open = true;
      unawaited(dispatcher.flush());
      rig.runCurrent();

      expect(rig.transport.calls, hasLength(3));
      expect(rig.stored(), isEmpty);
    });

    dispatcherTest('a batch whose re-ask brings no fresh answer waits for the '
        'gate to settle', (rig) {
      final gate = FakeGate()..recheckFails = true;
      rig.transport.failAll = 'unimplemented';
      final dispatcher = rig.dispatcher(gate: gate);

      rig.enqueue(dispatcher, 0, 3);
      rig.runCurrent();
      // No fresh answer: the last one is what the unimplemented contradicted,
      // so it drops nothing. The batch starts no timer, and neither newer
      // events, their size nor a flush wakes it.
      rig.enqueue(dispatcher, 3, 6);
      unawaited(dispatcher.flush());
      rig.advance(hour);
      expect(rig.transport.callTimes, [0]);
      dispatcher.gateChanged();
      rig.runCurrent();

      // Only the gate wakes it, and it goes first, ahead of the newer events.
      expect(rig.transport.callTimes, [0, hour]);
      expect(rig.transport.calls[1], kinds(0, 3));
      expect(gate.rechecks, 2);
      expect(rig.stored(), kinds(0, 6));
      expect(rig.logger.errors, isEmpty);
      expect(rig.logger.warnings, [parked, parked]);
    });

    dispatcherTest('a batch its re-ask parks starts no timer, and newer events '
        'only join the queue', (rig) {
      final gate = FakeGate()..recheckFails = true;
      rig.transport.failNext.add('unimplemented');
      final dispatcher = rig.dispatcher(gate: gate, maxSize: 10);

      // The events start the batch timer, and a flush sends them before it
      // fires: the send is answered unimplemented and parks.
      rig.enqueue(dispatcher, 0, 3);
      unawaited(dispatcher.flush());
      rig.runCurrent();
      expect(rig.transport.calls, [kinds(0, 3)]);
      expect(rig.async.nonPeriodicTimerCount, 0);
      dispatcher.dispatch(fakeEvent('event_3'), immediate: false);

      expect(rig.async.nonPeriodicTimerCount, 0);
      expect(rig.stored(), kinds(0, 4));
    });

    dispatcherTest("a dispose during a batch's re-ask leaves the stored queue "
        'as destroy left it', (rig) {
      final gate = FakeGate()..holdRechecks();
      rig.transport.failNext.add('unimplemented');
      final dispatcher = rig.dispatcher(gate: gate);

      rig.enqueue(dispatcher, 0, 3);
      rig.runCurrent();
      // What destroy does once events may run: dispose, then purge the key.
      dispatcher.dispose();
      rig.storage.remove(DispatcherRig.key);
      gate.releaseRechecks();
      rig.advance(hour);

      expect(rig.storage.getString(DispatcherRig.key), isNull);
      expect([...rig.logger.errors, ...rig.logger.warnings], isEmpty);
    });

    dispatcherTest("a dispose during an immediate event's re-ask leaves the "
        'stored queue as destroy left it', (rig) {
      final gate =
          FakeGate()
            ..holdRechecks()
            ..recheckFails = true;
      rig.transport.failNext.add('unimplemented');
      final dispatcher = rig.dispatcher(gate: gate);

      dispatcher.dispatch(fakeEvent('event_0'), immediate: true);
      rig.runCurrent();
      dispatcher.dispose();
      rig.storage.remove(DispatcherRig.key);
      gate.releaseRechecks();
      rig.advance(hour);

      expect(rig.storage.getString(DispatcherRig.key), isNull);
      expect([...rig.logger.errors, ...rig.logger.warnings], isEmpty);
    });

    dispatcherTest('a drain sends a parked batch', (rig) {
      final gate = FakeGate()..recheckFails = true;
      rig.transport.failNext.add('unimplemented');
      final dispatcher = rig.dispatcher(gate: gate);

      rig.enqueue(dispatcher, 0, 3);
      rig.runCurrent();
      // What destroy's final flush does.
      unawaited(dispatcher.flushAll(unpark: true));
      rig.runCurrent();

      expect(rig.transport.calls, [kinds(0, 3), kinds(0, 3)]);
      expect(dispatcher.pending, 0);
    });

    dispatcherTest('going to the background sends a parked batch', (rig) {
      final gate = FakeGate()..recheckFails = true;
      rig.transport.failNext.add('unimplemented');
      final dispatcher = rig.dispatcher(gate: gate);

      rig.enqueue(dispatcher, 0, 3);
      rig.runCurrent();
      // What PugClient does when the app goes to the background.
      unawaited(dispatcher.flush(unpark: true));
      rig.runCurrent();

      expect(rig.transport.calls, [kinds(0, 3), kinds(0, 3)]);
      expect(dispatcher.pending, 0);
    });

    dispatcherTest("a parked batch goes at the gate's next settle even after a "
        'failed send', (rig) {
      final gate = FakeGate()..recheckFails = true;
      rig.transport.failNext.addAll(['unavailable', 'unimplemented']);
      final dispatcher = rig.dispatcher(gate: gate);

      rig.enqueue(dispatcher, 0, 3);
      rig.advance(10000);
      // The retry at 10 s was answered unimplemented, and its re-ask brought
      // nothing, so it parked.
      dispatcher.gateChanged();
      rig.runCurrent();

      expect(rig.transport.callTimes, [0, 10000, 10000]);
      expect(dispatcher.pending, 0);
    });

    dispatcherTest('an immediate event answered unimplemented joins the queue '
        'when the re-ask holds events', (rig) {
      final gate = FakeGate()..openAfterRecheck = false;
      rig.transport.failNext.add('unimplemented');
      final dispatcher = rig.dispatcher(gate: gate);

      dispatcher.dispatch(fakeEvent('event_0'), immediate: true);
      rig.advance(hour);

      expect(rig.transport.calls, hasLength(1));
      expect(rig.stored(), kinds(0, 1));
      expect([...rig.logger.errors, ...rig.logger.warnings], isEmpty);
    });

    dispatcherTest('an immediate event whose re-ask brings no fresh answer '
        'waits with the queue', (rig) {
      final gate = FakeGate()..recheckFails = true;
      rig.transport.failNext.add('unimplemented');
      final dispatcher = rig.dispatcher(gate: gate);

      dispatcher.dispatch(fakeEvent('event_0'), immediate: true);
      rig.runCurrent();
      dispatcher.dispatch(fakeEvent('event_1'), immediate: true);
      rig.advance(hour);
      expect(rig.transport.calls, [kinds(0, 1)]);
      dispatcher.gateChanged();
      rig.runCurrent();

      expect(rig.transport.calls, [kinds(0, 1), kinds(0, 2)]);
      expect(rig.logger.warnings, [parkedEvent]);
    });

    dispatcherTest('destroy during the re-ask of a batch answered '
        'unimplemented keeps the batch', (rig) {
      final gate = FakeGate()..holdRechecks();
      rig.transport.failNext.add('unimplemented');
      final dispatcher = rig.dispatcher(gate: gate);

      rig.enqueue(dispatcher, 0, 3);
      rig.runCurrent();
      expect(gate.rechecks, 1);
      // Destroyed, the re-ask brings no fresh answer: the batch is kept, never
      // dropped, and the destroyed gate holds its retry.
      gate.destroy();
      rig.advance(hour);

      expect(rig.transport.calls, hasLength(1));
      expect(rig.stored(), kinds(0, 3));
      expect(dispatcher.pending, 3);
      expect(rig.logger.errors, isEmpty);
    });

    dispatcherTest('events whose retry came due while they held go when the '
        'gate settles open', (rig) {
      final gate = FakeGate();
      rig.transport.failNext.add('unavailable');
      final dispatcher = rig.dispatcher(gate: gate);

      rig.enqueue(dispatcher, 0, 3);
      rig.runCurrent();
      expect(rig.transport.calls, hasLength(1));
      // Hello holds events before the retry comes due, so the retry sends
      // nothing and starts no timer.
      gate.open = false;
      rig.advance(hour);
      expect(rig.transport.calls, hasLength(1));
      gate.open = true;
      dispatcher.gateChanged();
      rig.runCurrent();

      expect(rig.transport.calls, hasLength(2));
      expect(rig.stored(), isEmpty);
    });

    dispatcherTest('the gate settling while a retry is waited out leaves the '
        'send to the retry', (rig) {
      rig.transport.failNext.add('unavailable');
      final dispatcher = rig.dispatcher();

      rig.enqueue(dispatcher, 0, 3);
      rig.runCurrent();
      dispatcher.gateChanged();
      rig.runCurrent();
      expect(rig.transport.calls, hasLength(1));
      rig.advance(10000);

      expect(rig.transport.calls, hasLength(2));
    });
  });
}

const int hour = 3600000;

/// A dispatcher test, run under fakeAsync on a [DispatcherRig] of its own.
void dispatcherTest(String name, void Function(DispatcherRig rig) body) {
  test(name, () => fakeAsync((async) => body(DispatcherRig(async))));
}

/// One dispatcher test's queue, storage and transport, on fakeAsync's clock.
class DispatcherRig {
  DispatcherRig(FakeAsync async) : this._(async, AsyncClock(async));

  DispatcherRig._(this.async, this.clock)
    : transport = ScriptedTransport(clock);

  static const String key = '__pug_project_queue__';

  final FakeAsync async;
  final PugClock clock;
  final ScriptedTransport transport;
  final MemoryPugStorage storage = MemoryPugStorage();
  final CapturingLogger logger = CapturingLogger();

  /// Batches of three by default, as Android's tests send them.
  EventDispatcher dispatcher({FakeGate? gate, int maxSize = 3}) =>
      EventDispatcher(
        queue: queue(),
        transport: transport,
        logger: logger,
        batch: BatchConfig(maxSize: maxSize),
        dryRun: false,
        ownsTransport: false,
        gate: gate ?? FakeGate(),
      );

  PugEventQueue queue() => PugEventQueue(
    key: key,
    storage: storage,
    logger: logger,
    maxQueueSize: 100,
  );

  /// The kinds stored under the queue's key, a locked batch included.
  List<String> stored() => [
    for (final event in queue().peekUnlocked()) event.kind,
  ];

  void enqueue(EventDispatcher dispatcher, int from, int to) {
    for (var n = from; n < to; n += 1) {
      dispatcher.dispatch(fakeEvent('event_$n'), immediate: false);
    }
  }

  void runCurrent() => async.flushMicrotasks();

  void advance(int ms) => async.elapse(Duration(milliseconds: ms));
}

List<String> kinds(int from, int to) => [
  for (var n = from; n < to; n += 1) 'event_$n',
];

/// Records every send, a batch or an immediate event, with its time, and fails
/// the ones a test scripts.
class ScriptedTransport extends FakeTransport {
  ScriptedTransport(this._clock);

  final PugClock _clock;

  /// The kinds each send carried.
  final List<List<String>> calls = <List<String>>[];
  final List<int> callTimes = <int>[];

  /// Connect codes the next sends fail with, first in first out.
  final List<String> failNext = <String>[];

  /// Once [failNext] is spent, every send fails with this, when set.
  String? failAll;

  @override
  Future<void> sendBatch(List<Event> events) async => _call(events);

  @override
  Future<void> send(Event event) async => _call([event]);

  void _call(List<Event> events) {
    calls.add([for (final event in events) event.kind]);
    callTimes.add(_clock.nowMillis());
    final code = failNext.isNotEmpty ? failNext.removeAt(0) : failAll;
    if (code != null) {
      throw PugTransportException(
        'scripted',
        code: code,
        permanent: isPermanentConnectCode(code),
      );
    }
  }
}
