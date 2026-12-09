import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pug_flutter/pug_flutter.dart';
import 'package:pug_flutter/src/connect_transport.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('default endpoint points at production, not localhost', () {
    const options = PugOptions(apiKey: 'key');
    expect(options.endpoint, 'https://api.pugs.dev');
  });

  test(
    'init validates required values and repeated init warns and is ignored',
    () async {
      // Validation is synchronous: the closure throws when invoked, before any
      // future is returned.
      expect(
        () => Pug.init('', const PugOptions(apiKey: 'key', autoTrack: false)),
        throwsA(isA<ArgumentError>()),
      );

      final logger = CapturingLogger();
      final transport = FakeTransport();
      await Pug.init(
        'project',
        PugOptions(
          apiKey: 'key',
          logger: logger,
          transport: transport,
          storage: MemoryPugStorage(),
          autoTrack: false,
        ),
      );

      await expectLater(
        Pug.init(
          'project',
          PugOptions(apiKey: 'key', logger: logger, autoTrack: false),
        ),
        completes,
      );
      expect(
        logger.warnings,
        contains('Pug.init() called after initialization; ignoring.'),
      );

      await Pug.destroy();
    },
  );

  test('init uses shared preferences storage by default', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    await Pug.init(
      'project',
      PugOptions(
        apiKey: 'key',
        transport: FakeTransport(),
        autoTrack: false,
        batch: const BatchConfig(maxWaitMs: 60000),
      ),
    );
    Pug.track(PugEventNames.signup);

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('__pug_project_queue__'), contains('signup'));
    await Pug.destroy();
  });

  test(
    'public Pug.identify never throws: before init, invalid input, or transport failure',
    () async {
      await expectLater(Pug.identify('user-before-init'), completes);

      final failedTransport =
          FakeTransport()
            ..identifyError = const PugTransportException('identify failed');
      await Pug.init(
        'project',
        PugOptions(
          apiKey: 'key',
          transport: failedTransport,
          storage: MemoryPugStorage(),
          autoTrack: false,
        ),
      );

      // Invalid input and transport failures are logged and swallowed at the
      // public boundary, matching the web SDK's never-throw identify().
      await expectLater(Pug.identify(''), completes);
      await expectLater(Pug.identify('user-1'), completes);

      await Pug.destroy();
    },
  );

  test(
    'public Pug.identify logs a reserved external id without sending it',
    () async {
      final logger = CapturingLogger();
      final transport = FakeTransport();
      await Pug.init(
        'project',
        PugOptions(
          apiKey: 'key',
          logger: logger,
          transport: transport,
          storage: MemoryPugStorage(),
          autoTrack: false,
        ),
      );

      await Pug.identify('cookieless-abc');

      expect(transport.identifies, isEmpty);
      expect(logger.errors, contains('Pug identify failed.'));

      await Pug.destroy();
    },
  );

  test(
    'internal PugClient.identify still throws on invalid input and transport failure',
    () async {
      final failedTransport =
          FakeTransport()
            ..identifyError = const PugTransportException('identify failed');
      final client = testClient(transport: failedTransport);

      await expectLater(client.identify(''), throwsA(isA<ArgumentError>()));

      await expectLater(
        client.identify('user-1'),
        throwsA(isA<PugTransportException>()),
      );
    },
  );

  test('init and identify remain safe when logger throws', () async {
    expect(
      () => Pug.init(
        '',
        const PugOptions(
          apiKey: 'key',
          logger: ThrowingLogger(),
          autoTrack: false,
        ),
      ),
      throwsA(isA<ArgumentError>()),
    );

    final client = testClient(logger: const ThrowingLogger());
    await expectLater(client.identify(''), throwsA(isA<ArgumentError>()));
    await Pug.destroy();
    await expectLater(Pug.identify('user-before-init'), completes);
    expect(
      () => client.track('purchase', props: {'bad': double.nan}),
      returnsNormally,
    );
  });

  test('destroy starts a best-effort final flush', () async {
    final transport = FakeTransport();
    final client = testClient(transport: transport);
    await helloAnswered();

    client.track('one');
    await client.destroy();

    expect(transport.batches.single.map((event) => event.kind), ['one']);
    expect(client.queue.peekUnlocked(), isEmpty);
  });

  test('destroy removes all storage keys', () async {
    final transport = FakeTransport();
    final storage = MemoryPugStorage();
    final client = testClient(transport: transport, storage: storage);

    // Initialize storage with some data
    client.track('test_event');
    await client.identify('test-user');
    await Future<void>.delayed(Duration.zero);

    // Verify storage keys exist before destroy
    expect(storage.getString('__pug_project_session__'), isNotNull);
    expect(storage.getString('__pug_project_profile__'), isNotNull);
    expect(storage.getString('__pug_project_device_id__'), isNotNull);
    expect(storage.getString('__pug_project_external_id__'), isNotNull);
    expect(storage.getString('__pug_project_queue__'), isNotNull);

    // Destroy the client
    await client.destroy();

    // Verify all storage keys are removed
    expect(storage.getString('__pug_project_session__'), isNull);
    expect(storage.getString('__pug_project_profile__'), isNull);
    expect(storage.getString('__pug_project_device_id__'), isNull);
    expect(storage.getString('__pug_project_external_id__'), isNull);
    expect(storage.getString('__pug_project_queue__'), isNull);
  });

  test('destroy still purges storage when the final flush fails', () async {
    final transport =
        FakeTransport()
          ..batchError = const PugTransportException(
            'offline',
            permanent: false,
          );
    final storage = MemoryPugStorage();
    final logger = CapturingLogger();
    final client = testClient(
      transport: transport,
      storage: storage,
      logger: logger,
    );

    client.track('test_event');
    await client.identify('test-user');
    await Future<void>.delayed(Duration.zero);
    expect(storage.getString('__pug_project_session__'), isNotNull);

    // The destroy-time flush fails transiently; teardown must still complete
    // and the undelivered events must be reported rather than dropped silently.
    await client.destroy();

    expect(storage.getString('__pug_project_session__'), isNull);
    expect(storage.getString('__pug_project_profile__'), isNull);
    expect(storage.getString('__pug_project_queue__'), isNull);
    expect(
      logger.warnings.any((m) => m.contains('discarded')),
      isTrue,
      reason: 'destroy should report events it could not flush',
    );
  });

  test('Pug.init binds the route observer callback', () async {
    PugRouteObserver.onRouteChanged = null;
    await Pug.init(
      'project',
      PugOptions(
        apiKey: 'key',
        transport: FakeTransport(),
        storage: MemoryPugStorage(),
        autoTrack: false,
      ),
    );

    expect(PugRouteObserver.onRouteChanged, isNotNull);
    await Pug.destroy();
  });

  test('destroy clears the route observer callback', () async {
    final client = testClient();
    PugRouteObserver.onRouteChanged = client.notifyRouteChanged;

    await client.destroy();

    expect(PugRouteObserver.onRouteChanged, isNull);
  });

  test('destroy does not clear a route hook rebound to another client', () async {
    final clientA = testClient();
    final clientB = testClient();
    // Simulate a follow-up init() having rebound the shared hook to client B
    // while client A's (un-awaited) destroy is still in flight.
    PugRouteObserver.onRouteChanged = clientB.notifyRouteChanged;
    addTearDown(() => PugRouteObserver.onRouteChanged = null);

    await clientA.destroy();

    // A's teardown must leave B's binding intact, else auto page-views silently
    // die after a destroy()/init() cycle.
    expect(PugRouteObserver.onRouteChanged, equals(clientB.notifyRouteChanged));
  });

  test(
    'destroy neither purges nor re-delivers state owned by a replacement',
    () async {
      final storage = MemoryPugStorage();
      final outgoing = FakeTransport();
      final first = testClient(storage: storage, transport: outgoing);
      first.track('one');

      // destroy() awaits a final flush, so a follow-up init() can start a
      // replacement on the same project keys before this teardown resumes.
      final teardown = first.destroy();
      final second = testClient(storage: storage);
      second.track('two');
      await teardown;

      // The replacement adopted 'one' from storage when it was constructed, so
      // the outgoing client must neither send it again nor write over what the
      // replacement has persisted since.
      expect(outgoing.batches, isEmpty);
      expect(readQueueKinds(storage), ['one', 'two']);
      expect(readDeviceId(storage), isNotNull);
      expect(readSession(storage), isNotEmpty);
      expect(second.queue.peekUnlocked().map((event) => event.kind), [
        'one',
        'two',
      ]);
    },
  );

  test('destroy does not close a transport the host injected', () async {
    final transport = CloseSpyTransport();
    final client = PugClient(
      projectId: 'project',
      options: PugOptions(
        apiKey: 'key',
        transport: transport,
        storage: MemoryPugStorage(),
        autoPropertyProvider: const PugStaticAutoPropertyProvider({}),
        batch: const BatchConfig(maxWaitMs: 60000),
      ),
    );
    await client.start();
    await client.destroy();

    // A host may hand the same transport to a follow-up init(); closing its
    // http.Client would make every later send fail as "Client is already
    // closed", which the retry policy treats as transient and so retries
    // forever.
    expect(transport.closed, isFalse);
  });

  test(
    'Pug.init sends events and identify through the host httpClient',
    () async {
      final requests = <http.Request>[];
      final httpClient = MockClient((request) async {
        requests.add(request);
        return answerHello(request) ?? http.Response('', 200);
      });

      await Pug.init(
        'project',
        PugOptions(
          apiKey: 'key',
          httpClient: httpClient,
          storage: MemoryPugStorage(),
          autoPropertyProvider: const PugStaticAutoPropertyProvider({}),
          autoTrack: false,
        ),
      );
      await helloAnswered();
      Pug.track('one');
      await Pug.flush();
      await Pug.identify('user-1');
      await Pug.destroy();

      expect(requests.map((request) => request.url.toString()), [
        'https://api.pugs.dev/public.protocol.v1.ProtocolService/Hello',
        'https://api.pugs.dev/sdk.events.v1.EventsService/BatchCreate',
        'https://api.pugs.dev/sdk.profiles.v1.ProfilesSDKService/Identify',
      ]);
      // Hello answers every caller alike, so it goes without the key.
      expect(requests.first.headers.containsKey('x-api-key'), isFalse);
      expect(
        requests.skip(1).map((request) => request.headers['x-api-key']),
        everyElement('key'),
      );
    },
  );

  test('destroy leaves the host httpClient open for the next init', () async {
    final paths = <String>[];
    final httpClient = ClosableMockClient((request) async {
      paths.add(request.url.path);
      return answerHello(request) ?? http.Response('', 200);
    });
    PugOptions options() => PugOptions(
      apiKey: 'key',
      httpClient: httpClient,
      storage: MemoryPugStorage(),
      autoPropertyProvider: const PugStaticAutoPropertyProvider({}),
      autoTrack: false,
    );

    await Pug.init('project', options());
    await helloAnswered();
    Pug.track('before');
    await Pug.flush();
    await Pug.destroy();
    await Pug.init('project', options());
    await helloAnswered();
    Pug.track('after');
    await Pug.flush();
    await Pug.destroy();

    // Had the first destroy closed it, the second batch would fail as "Client
    // is already closed", which the retry policy treats as transient, so it
    // would never arrive.
    expect(paths, [
      '/public.protocol.v1.ProtocolService/Hello',
      '/sdk.events.v1.EventsService/BatchCreate',
      '/public.protocol.v1.ProtocolService/Hello',
      '/sdk.events.v1.EventsService/BatchCreate',
    ]);
  });

  test(
    'a custom transport takes precedence over httpClient, with a warning',
    () async {
      final logger = CapturingLogger();
      final transport = FakeTransport();
      final requests = <http.Request>[];
      final client = PugClient(
        projectId: 'project',
        options: PugOptions(
          apiKey: 'key',
          transport: transport,
          httpClient: MockClient((request) async {
            requests.add(request);
            return http.Response('', 200);
          }),
          logger: logger,
          storage: MemoryPugStorage(),
          autoPropertyProvider: const PugStaticAutoPropertyProvider({}),
          autoTrack: false,
        ),
      );
      await client.start();
      client.track('one');
      await client.flush();
      await client.destroy();

      expect(transport.batches.single.map((event) => event.kind), ['one']);
      expect(requests, isEmpty);
      expect(logger.warnings, contains(contains('httpClient')));
    },
  );

  test(
    'a flush in flight when destroy runs cannot resurrect the queue',
    () async {
      final storage = MemoryPugStorage();
      final logger = CapturingLogger();
      final transport =
          GatedTransport()
            ..batchError = const PugTransportException(
              'retry',
              permanent: false,
            );
      final client = testClient(
        transport: transport,
        storage: storage,
        logger: logger,
      );
      await helloAnswered();
      client.track('one');

      final flushing = client.flush();
      final teardown = client.destroy();
      transport.gate.complete();
      await flushing;
      await teardown;

      expect(storage.getString('__pug_project_queue__'), isNull);
      expect(
        logger.warnings,
        contains(contains('discarded 1 undelivered event(s)')),
      );
    },
  );

  test(
    'destroy detaches the singleton synchronously for immediate re-init',
    () async {
      await Pug.init(
        'project',
        PugOptions(
          apiKey: 'key',
          transport: FakeTransport(),
          storage: MemoryPugStorage(),
          autoTrack: false,
        ),
      );

      // Intentionally not awaited: the singleton must detach synchronously so a
      // follow-up init() is not rejected as "already initialized".
      final pendingDestroy = Pug.destroy();

      final logger = CapturingLogger();
      await Pug.init(
        'project',
        PugOptions(
          apiKey: 'key',
          logger: logger,
          transport: FakeTransport(),
          storage: MemoryPugStorage(),
          autoTrack: false,
        ),
      );

      expect(
        logger.warnings,
        isNot(contains('Pug.init() called after initialization; ignoring.')),
      );

      await pendingDestroy;
      await Pug.destroy();
    },
  );

  test('shared preferences storage logs when an async write fails', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await SharedPreferences.getInstance();
    final logger = CapturingLogger();
    final storage = SharedPreferencesPugStorage.withSeams(
      preferences,
      logger: logger,
      writeString: (_, _) => Future<bool>.error(StateError('disk full')),
      removeKey: (_) => Future<bool>.error(StateError('disk full')),
    );

    storage.setString('k', 'v');
    storage.remove('k');
    await Future<void>.delayed(Duration.zero);

    expect(logger.warnings, hasLength(2));
    expect(logger.warnings.any((m) => m.contains('persist')), isTrue);
    expect(logger.warnings.any((m) => m.contains('remove')), isTrue);
    // The underlying error is observed, not swallowed.
    expect(logger.debugs, isNotEmpty);
  });

  test('shared preferences storage logs a write that reports false', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await SharedPreferences.getInstance();
    final logger = CapturingLogger();
    final storage = SharedPreferencesPugStorage.withSeams(
      preferences,
      logger: logger,
      writeString: (_, _) async => false,
      removeKey: (_) async => false,
    );

    storage.setString('k', 'v');
    storage.remove('k');
    await Future<void>.delayed(Duration.zero);

    expect(logger.warnings, hasLength(2));
  });
}

class CloseSpyTransport extends ConnectPugTransport {
  CloseSpyTransport()
    : super(endpoint: 'https://example.invalid', apiKey: 'key');

  bool closed = false;

  @override
  void close() {
    closed = true;
    super.close();
  }
}

/// A [MockClient] that, like the platform clients, rejects every request once
/// it has been closed.
class ClosableMockClient extends http.BaseClient {
  ClosableMockClient(MockClientHandler handler) : _inner = MockClient(handler);

  final MockClient _inner;
  bool _closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (_closed) {
      throw http.ClientException('Client is already closed.', request.url);
    }
    return _inner.send(request);
  }

  @override
  void close() {
    _closed = true;
    _inner.close();
  }
}
