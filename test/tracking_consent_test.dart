import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pug_flutter/pug_flutter.dart';

import 'test_doubles.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('tracking consent gating', () {
    test('granted by default lets events through', () {
      final client = buildClient();
      addTearDown(client.destroy);

      expect(client.isTrackingEnabled, isTrue);
      expect(client.trackingConsent, TrackingConsent.granted);

      client.track('signup');
      expect(client.queue.size, 1);
    });

    test('denied by default drops events', () {
      final client = buildClient(
        consent: const TrackingConsentConfig(
          defaultConsent: TrackingConsent.denied,
        ),
      );
      addTearDown(client.destroy);

      expect(client.isTrackingEnabled, isFalse);
      expect(client.trackingConsent, TrackingConsent.denied);

      client.track('signup');
      expect(client.queue.size, 0);
    });

    test('denied drops a track call with a debug log', () {
      final logger = CapturingLogger();
      final client = buildClient(
        logger: logger,
        consent: const TrackingConsentConfig(
          defaultConsent: TrackingConsent.denied,
        ),
      );
      addTearDown(client.destroy);

      client.track('purchase');

      expect(client.queue.size, 0);
      expect(logger.debugs.any((m) => m.contains('consent is denied')), isTrue);
    });

    test(
      'denied drops identify without throwing or hitting transport',
      () async {
        final transport = FakeTransport();
        final client = buildClient(
          transport: transport,
          consent: const TrackingConsentConfig(
            defaultConsent: TrackingConsent.denied,
          ),
        );
        addTearDown(client.destroy);

        await expectLater(client.identify('user-1'), completes);
        expect(transport.identifies, isEmpty);
      },
    );

    test('denied still rejects a reserved external id', () async {
      final transport = FakeTransport();
      final client = buildClient(
        transport: transport,
        consent: const TrackingConsentConfig(
          defaultConsent: TrackingConsent.denied,
        ),
      );
      addTearDown(client.destroy);

      await expectLater(
        client.identify('cookieless-abc'),
        throwsA(isA<ArgumentError>()),
      );
      expect(transport.identifies, isEmpty);
    });

    test('granted lets identify reach transport', () async {
      final transport = FakeTransport();
      final client = buildClient(transport: transport);
      addTearDown(client.destroy);

      await client.identify('user-1');
      expect(transport.identifies, hasLength(1));
    });

    test(
      'denied identify persists no identity (stays a first identify)',
      () async {
        final transport = FakeTransport();
        final client = buildClient(
          transport: transport,
          consent: const TrackingConsentConfig(
            defaultConsent: TrackingConsent.denied,
          ),
        );
        addTearDown(client.destroy);

        await client.identify(
          'user-1',
        ); // dropped — must not persist externalId
        client.optInTracking();
        await client.identify('user-2');

        // The denied call stored nothing, so user-2 is still the first effective
        // identify and carries the anonymous id for backend merge. A regression
        // that persisted identity under denial would null the anonymousId here.
        expect(transport.identifies, hasLength(1));
        expect(transport.identifies.single.externalId, 'user-2');
        expect(transport.identifies.single.anonymousId, isNotNull);
      },
    );
  });

  group('opt in / opt out at runtime', () {
    test('optOut after granted drops subsequent events', () {
      final client = buildClient();
      addTearDown(client.destroy);

      client.optOutTracking();
      expect(client.isTrackingEnabled, isFalse);

      client.track('signup');
      expect(client.queue.size, 0);
    });

    test('optIn after denied lets subsequent events through', () {
      final client = buildClient(
        consent: const TrackingConsentConfig(
          defaultConsent: TrackingConsent.denied,
        ),
      );
      addTearDown(client.destroy);

      client.track('signup');
      expect(client.queue.size, 0);

      client.optInTracking();
      expect(client.isTrackingEnabled, isTrue);

      client.track('signup');
      expect(client.queue.size, 1);
    });
  });

  group('denied consent drops the queue', () {
    const queueKey = '__pug_project_queue__';
    const consentKey = '__pug_project_consent__';
    const droppedOne =
        'Pug dropped 1 unsent event because tracking consent is denied.';

    String storedQueue(List<String> kinds) =>
        jsonEncode([for (final kind in kinds) fakeEvent(kind).toJson()]);

    // Started, a client owns its storage namespace, as Pug.init() leaves it.
    // Install events are off, so the queue holds only what a test puts there.
    Future<PugClient> startClient({
      FakeTransport? transport,
      MemoryPugStorage? storage,
      PugLogger? logger,
      TrackingConsentConfig consent = const TrackingConsentConfig(),
      bool dryRun = false,
    }) async {
      final client = buildClient(
        transport: transport,
        storage: storage,
        logger: logger,
        consent: consent,
        autoInstallEvents: false,
        dryRun: dryRun,
      );
      addTearDown(client.destroy);
      await client.start();
      return client;
    }

    test('opting out drops queued events unsent', () async {
      final transport = FakeTransport();
      final storage = MemoryPugStorage();
      final logger = CapturingLogger();
      final client = await startClient(
        transport: transport,
        storage: storage,
        logger: logger,
      );
      client.track('signup');
      expect(storage.getString(queueKey), isNotNull);

      client.optOutTracking();
      await client.flush();

      expect(transport.batches, isEmpty);
      expect(client.queue.totalSize, 0);
      expect(storage.getString(queueKey), isNull);
      expect(logger.debugs, contains(droppedOne));
    });

    test('opting in purges nothing', () async {
      final transport = FakeTransport();
      final logger = CapturingLogger();
      final client = await startClient(transport: transport, logger: logger);
      client.track('signup');

      client.optInTracking();
      await client.flush();

      expect(transport.batches.single.map((event) => event.kind), ['signup']);
      expect(logger.debugs, isNot(contains(contains('unsent'))));
    });

    test('denying again purges again', () async {
      final transport = FakeTransport();
      final logger = CapturingLogger();
      final client = await startClient(transport: transport, logger: logger);
      client.optOutTracking();
      client.optInTracking();
      client.track('signup');

      client.optOutTracking();
      await client.flush();

      expect(transport.batches, isEmpty);
      expect(client.queue.totalSize, 0);
      // The first opt-out found nothing to drop, so only the second logs.
      expect(logger.debugs.where((m) => m.contains('unsent')), [droppedOne]);
    });

    test('a stored opt-out purges the stored queue at start', () async {
      final transport = FakeTransport();
      final logger = CapturingLogger();
      final storage =
          MemoryPugStorage()
            ..setString(consentKey, 'denied')
            ..setString(queueKey, storedQueue(['first', 'second']));
      final client = await startClient(
        transport: transport,
        storage: storage,
        logger: logger,
        consent: const TrackingConsentConfig(persist: true),
      );

      expect(storage.getString(queueKey), isNull);
      expect(client.queue.totalSize, 0);
      expect(
        logger.debugs,
        contains(
          'Pug dropped 2 unsent events because tracking consent is denied.',
        ),
      );

      // What an earlier launch queued stays unsent after a later opt-in.
      client.optInTracking();
      await client.flush();
      expect(transport.batches, isEmpty);
    });

    test('a default denial drops the stored queue at start', () async {
      final transport = FakeTransport();
      final storage =
          MemoryPugStorage()..setString(queueKey, storedQueue(['stored']));
      final client = await startClient(
        transport: transport,
        storage: storage,
        consent: const TrackingConsentConfig(
          defaultConsent: TrackingConsent.denied,
        ),
      );

      expect(storage.getString(queueKey), isNull);
      expect(client.queue.totalSize, 0);

      client.optInTracking();
      await client.flush();
      expect(transport.batches, isEmpty);
    });

    test('granted consent changes nothing at start', () async {
      final transport = FakeTransport();
      final storage =
          MemoryPugStorage()..setString(queueKey, storedQueue(['stored']));
      final client = await startClient(transport: transport, storage: storage);

      expect(client.queue.totalSize, 1);
      await client.flush();
      expect(transport.batches.single.map((event) => event.kind), ['stored']);
    });

    test(
      'a stored opt-out purges the stored queue at start under dryRun',
      () async {
        final storage =
            MemoryPugStorage()
              ..setString(consentKey, 'denied')
              ..setString(queueKey, storedQueue(['stored']));
        final client = await startClient(
          storage: storage,
          consent: const TrackingConsentConfig(persist: true),
          dryRun: true,
        );

        expect(storage.getString(queueKey), isNull);
        expect(client.queue.totalSize, 0);
      },
    );

    test('opting out under dryRun drops the stored queue too', () async {
      final storage =
          MemoryPugStorage()..setString(queueKey, storedQueue(['stored']));
      final client = await startClient(storage: storage, dryRun: true);
      expect(client.queue.totalSize, 1);

      client.optOutTracking();

      expect(storage.getString(queueKey), isNull);
      expect(client.queue.totalSize, 0);
    });

    test(
      'an opt-out queued behind the call that filled a batch drops that batch '
      'unsent',
      () async {
        final transport = FakeTransport();
        final client = buildClient(
          transport: transport,
          batch: const BatchConfig(maxSize: 2, maxWaitMs: 60000),
        );
        addTearDown(client.destroy);

        client.track('first');
        // Fills the batch, whose send starts on a later microtask.
        client.track('second');
        client.optOutTracking();
        await Future<void>.delayed(Duration.zero);

        expect(transport.batches, isEmpty);
        expect(client.queue.totalSize, 0);
      },
    );

    test(
      'a batch in flight when the queue is cleared is not put back',
      () async {
        final transport =
            GatedTransport()
              ..batchError = const PugTransportException('offline');
        final storage = MemoryPugStorage();
        final client = await startClient(
          transport: transport,
          storage: storage,
        );
        client.track('signup');
        final flushing = client.flush();
        await Future<void>.delayed(Duration.zero);
        expect(client.queue.size, 0, reason: 'the batch is in flight');

        client.optOutTracking();
        transport.gate.complete();
        await flushing;

        expect(client.queue.totalSize, 0);
        expect(storage.getString(queueKey), isNull);
      },
    );

    test(
      'a batch in flight when the queue is cleared does not back off',
      () async {
        final transport =
            GatedTransport()
              ..batchError = const PugTransportException('offline');
        final logger = CapturingLogger();
        final client = await startClient(transport: transport, logger: logger);
        final timers = <Duration>[];

        await runZoned(
          () async {
            client.track('signup');
            final flushing = client.flush();
            await Future<void>.delayed(Duration.zero);
            client.optOutTracking();
            transport.gate.complete();
            await flushing;
          },
          zoneSpecification: ZoneSpecification(
            createTimer: (self, parent, zone, duration, callback) {
              timers.add(duration);
              return parent.createTimer(zone, duration, callback);
            },
          ),
        );

        // A retry waits twice the 60 s flush window.
        expect(timers, isNot(contains(const Duration(seconds: 120))));
        expect(logger.warnings, isNot(contains(contains('will be retried'))));
      },
    );

    // Committing the batch would write the queue back into the key the purge
    // removed.
    for (final (outcome, answer) in <(String, void Function(GatedTransport))>[
      ('delivered', (transport) {}),
      (
        'rejected',
        (transport) {
          transport.batchError = const PugTransportException(
            'invalid',
            permanent: true,
          );
        },
      ),
      (
        'failed unexpectedly',
        (transport) {
          transport.batchFailure = StateError('encoder bug');
        },
      ),
    ]) {
      test('a batch from before a clear cannot touch the queue after it '
          '($outcome)', () async {
        final transport = GatedTransport();
        answer(transport);
        final storage = MemoryPugStorage();
        final client = await startClient(
          transport: transport,
          storage: storage,
        );
        client.track('signup');
        final flushing = client.flush();
        await Future<void>.delayed(Duration.zero);

        client.optOutTracking();
        transport.gate.complete();
        await flushing;

        expect(storage.getString(queueKey), isNull);
        expect(client.queue.totalSize, 0);
      });
    }

    test('an immediate event that fails after the queue was cleared is not '
        'queued again', () async {
      final transport =
          _GatedSendTransport()
            ..sendFailure = const PugTransportException('offline');
      final storage = MemoryPugStorage();
      final client = await startClient(transport: transport, storage: storage);
      client.track('signup', options: const TrackOptions(immediate: true));
      await Future<void>.delayed(Duration.zero);

      client.optOutTracking();
      transport.gate.complete();
      await Future<void>.delayed(Duration.zero);

      expect(client.queue.totalSize, 0);
      expect(storage.getString(queueKey), isNull);
    });

    test('an opt-out before start leaves the stored queue of the client that '
        'owns it alone', () async {
      final transport = FakeTransport();
      final storage = MemoryPugStorage();
      final owner = await startClient(transport: transport, storage: storage);
      owner.track('signup');
      final stored = storage.getString(queueKey);

      final unstarted = buildClient(storage: storage);
      addTearDown(unstarted.destroy);
      unstarted.optOutTracking();

      expect(storage.getString(queueKey), stored);
      await owner.flush();
      expect(transport.batches.single.map((event) => event.kind), ['signup']);
    });

    test(
      'an opt-out before start purges the stored queue once the client starts',
      () async {
        final transport = FakeTransport();
        final storage = MemoryPugStorage();
        final client = buildClient(
          transport: transport,
          storage: storage,
          autoInstallEvents: false,
        );
        addTearDown(client.destroy);
        client.track('signup');
        expect(storage.getString(queueKey), isNotNull);

        client.optOutTracking();
        await client.start();

        expect(storage.getString(queueKey), isNull);
        client.optInTracking();
        await client.flush();
        expect(transport.batches, isEmpty);
      },
    );

    test('an opt-out after destroy leaves the stored queue of the client that '
        'now owns it alone', () async {
      final transport = FakeTransport();
      final storage = MemoryPugStorage();
      final destroyed = await startClient(storage: storage);
      await destroyed.destroy();
      final owner = await startClient(transport: transport, storage: storage);
      owner.track('signup');
      final stored = storage.getString(queueKey);

      destroyed.optOutTracking();

      expect(storage.getString(queueKey), stored);
      await owner.flush();
      expect(transport.batches.single.map((event) => event.kind), ['signup']);
    });
  });

  // Push device registration is intentionally NOT gated by consent (it mirrors
  // the web SDK). This pins that carve-out so a future "gate everything" change
  // can't silently break device registration for opted-out users.
  group('consent carve-outs', () {
    test('push subscribe still reaches transport when denied', () async {
      final transport = FakeTransport();
      final client = buildClient(
        transport: transport,
        consent: const TrackingConsentConfig(
          defaultConsent: TrackingConsent.denied,
        ),
      );
      addTearDown(client.destroy);

      await client.subscribePush(FakePushProvider());
      expect(transport.subscriptions, hasLength(1));
    });
  });

  group('persistence', () {
    const consentKey = '__pug_project_consent__';

    test('persist:true writes opt-out and restores it on the next init', () {
      final storage = MemoryPugStorage();

      final first = buildClient(
        storage: storage,
        consent: const TrackingConsentConfig(persist: true),
      );
      first.optOutTracking();
      expect(storage.getString(consentKey), 'denied');
      first.destroy();

      // A fresh client over the same storage restores the denial, even though
      // its default seed is granted.
      final second = buildClient(
        storage: storage,
        consent: const TrackingConsentConfig(persist: true),
      );
      addTearDown(second.destroy);

      expect(second.isTrackingEnabled, isFalse);
      second.track('signup');
      expect(second.queue.size, 0);
    });

    test(
      'persist:true writes opt-in and restores granted on the next init',
      () {
        final storage = MemoryPugStorage();

        final first = buildClient(
          storage: storage,
          consent: const TrackingConsentConfig(
            defaultConsent: TrackingConsent.denied,
            persist: true,
          ),
        );
        first.optInTracking();
        expect(storage.getString(consentKey), 'granted');
        first.destroy();

        // The persisted grant overrides the denied seed on the next launch.
        final second = buildClient(
          storage: storage,
          consent: const TrackingConsentConfig(
            defaultConsent: TrackingConsent.denied,
            persist: true,
          ),
        );
        addTearDown(second.destroy);

        expect(second.isTrackingEnabled, isTrue);
      },
    );

    test('persist:false does not write consent to storage', () {
      final storage = MemoryPugStorage();
      final client = buildClient(storage: storage);
      addTearDown(client.destroy);

      client.optOutTracking();
      expect(storage.getString(consentKey), isNull);
    });

    test('an invalid stored consent value is ignored and warns', () {
      final storage = MemoryPugStorage();
      storage.setString(consentKey, 'maybe');
      final logger = CapturingLogger();

      final client = buildClient(
        storage: storage,
        logger: logger,
        consent: const TrackingConsentConfig(persist: true),
      );
      addTearDown(client.destroy);

      // Falls back to the default seed (granted).
      expect(client.isTrackingEnabled, isTrue);
      expect(logger.warnings.any((m) => m.contains('invalid')), isTrue);
    });
  });

  // The gate lives only inside PugClient.track(); these tests pin the privacy
  // guarantee that every automatic-capture path actually funnels through it.
  group('automatic capture is gated by consent', () {
    const denied = TrackingConsentConfig(
      defaultConsent: TrackingConsent.denied,
    );

    test('queued screen_view is dropped when denied, flows once granted', () {
      final client = buildClient(autoPageViews: true, consent: denied);
      addTearDown(client.destroy);

      client.notifyRouteChanged('/home', null);
      expect(client.queue.size, 0);

      client.optInTracking();
      client.notifyRouteChanged('/about', '/home');
      expect(client.queue.peekUnlocked().map((e) => e.kind), ['screen_view']);
    });

    test('queued notification_received is dropped when denied', () {
      final client = buildClient(consent: denied);
      addTearDown(client.destroy);

      client.trackNotificationReceived({'ok': 'yes'});
      expect(client.queue.size, 0);
    });

    test('immediate notification_clicked is dropped when denied', () async {
      final transport = FakeTransport();
      final client = buildClient(transport: transport, consent: denied);
      addTearDown(client.destroy);

      client.trackNotificationOpened({'campaignId': 'c1'});
      await Future<void>.delayed(Duration.zero);

      // notification_clicked is immediate, so it bypasses the queue — asserting
      // only queue.size would pass even if the event reached transport.
      expect(client.queue.size, 0);
      expect(transport.sent, isEmpty);
      expect(transport.batches, isEmpty);

      client.optInTracking();
      client.trackNotificationOpened({'campaignId': 'c1'});
      await Future<void>.delayed(Duration.zero);
      expect(transport.sent.map((e) => e.kind), ['notification_clicked']);
    });

    test('lifecycle app_open/app_close are dropped when denied', () async {
      final transport = FakeTransport();
      final client = buildClient(
        transport: transport,
        autoTrack: true,
        consent: denied,
      );
      addTearDown(client.destroy);

      // resumed sets _isForeground and emits app_open (queued); paused emits
      // app_close (immediate) and flushes — all dropped while denied.
      client.didChangeAppLifecycleState(AppLifecycleState.resumed);
      client.didChangeAppLifecycleState(AppLifecycleState.paused);
      await Future<void>.delayed(Duration.zero);

      expect(client.queue.size, 0);
      expect(transport.sent, isEmpty);
      expect(transport.batches, isEmpty);

      client.optInTracking();
      client.didChangeAppLifecycleState(AppLifecycleState.resumed);
      client.didChangeAppLifecycleState(AppLifecycleState.paused);
      await Future<void>.delayed(Duration.zero);

      expect(transport.sent.map((e) => e.kind), contains('app_close'));
    });

    test(
      'consent granted mid-foreground emits no unpaired app_close',
      () async {
        final transport = FakeTransport();
        final client = buildClient(
          transport: transport,
          autoTrack: true,
          consent: denied,
        );
        addTearDown(client.destroy);

        // The app_open is dropped, so the tracker must not record a foreground
        // transition it never emitted — else this background emits a close with
        // no matching open.
        client.didChangeAppLifecycleState(AppLifecycleState.resumed);
        client.optInTracking();
        client.didChangeAppLifecycleState(AppLifecycleState.paused);
        await Future<void>.delayed(Duration.zero);

        expect(transport.sent, isEmpty);
        expect(transport.batches, isEmpty);
      },
    );
  });

  group('Pug facade before init', () {
    test('consent calls are safe and report a denied/disabled state', () {
      expect(Pug.isTrackingEnabled(), isFalse);
      expect(Pug.getTrackingConsent(), TrackingConsent.denied);
      // Must not throw.
      Pug.optInTracking();
      Pug.optOutTracking();
    });
  });
}

PugClient buildClient({
  FakeTransport? transport,
  MemoryPugStorage? storage,
  PugLogger? logger,
  TrackingConsentConfig consent = const TrackingConsentConfig(),
  bool autoTrack = false,
  bool autoPageViews = false,
  bool autoInstallEvents = true,
  bool dryRun = false,
  BatchConfig batch = const BatchConfig(maxWaitMs: 60000),
}) {
  return PugClient(
    projectId: 'project',
    options: PugOptions(
      apiKey: 'key',
      transport: transport ?? FakeTransport(),
      storage: storage ?? MemoryPugStorage(),
      logger: logger ?? const NoopPugLogger(),
      autoPropertyProvider: const PugStaticAutoPropertyProvider({}),
      trackingConsent: consent,
      autoTrack: autoTrack,
      autoPageViews: autoPageViews,
      autoInstallEvents: autoInstallEvents,
      dryRun: dryRun,
      batch: batch,
    ),
  );
}

/// A [FakeTransport] whose immediate sends hang until [gate] completes, so a
/// test can hold one in flight across an opt-out.
class _GatedSendTransport extends FakeTransport {
  final Completer<void> gate = Completer<void>();

  @override
  Future<void> send(Event event) async {
    await gate.future;
    return super.send(event);
  }
}
