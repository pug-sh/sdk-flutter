import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pug_flutter/pug_flutter.dart';
// Campaign, push, and device registration are built but not on the public
// surface: the backend does not accept them yet. Reach them through src/.
import 'package:pug_flutter/src/campaign.dart';
import 'package:pug_flutter/src/hello.dart';
import 'package:pug_flutter/src/push_models.dart';

class CapturingLogger implements PugLogger {
  final List<String> warnings = <String>[];
  final List<String> errors = <String>[];
  final List<String> debugs = <String>[];

  @override
  void debug(String message) {
    debugs.add(message);
  }

  @override
  void error(String message, [Object? error, StackTrace? stackTrace]) {
    errors.add(message);
  }

  @override
  void warn(String message) {
    warnings.add(message);
  }
}

class FakeTransport implements PugTransport, PugDeviceTransport {
  final List<Event> sent = <Event>[];
  final List<List<Event>> batches = <List<Event>>[];
  final List<IdentifyRequest> identifies = <IdentifyRequest>[];
  final List<PushSubscription> subscriptions = <PushSubscription>[];
  Object? sendFailure;
  Object? batchFailure;
  PugTransportException? batchError;
  PugTransportException? identifyError;

  /// The requests [hello] received, in order.
  final List<HelloRequest> hellos = <HelloRequest>[];

  /// How the next calls to [hello] answer, first in first out: each returns
  /// the server's answer or throws. With none left, [hello] serves every
  /// package the request names at its minor.
  final List<FutureOr<HelloResponse> Function()> helloAnswers =
      <FutureOr<HelloResponse> Function()>[];

  @override
  Future<void> send(Event event) async {
    if (sendFailure != null) {
      throw sendFailure!;
    }
    sent.add(event);
  }

  @override
  Future<void> sendBatch(List<Event> events) async {
    if (batchFailure != null) {
      throw batchFailure!;
    }
    if (batchError != null) {
      throw batchError!;
    }
    batches.add(events);
  }

  @override
  Future<void> identify(IdentifyRequest request) async {
    if (identifyError != null) {
      throw identifyError!;
    }
    identifies.add(request);
  }

  @override
  Future<HelloResponse> hello(HelloRequest request) async {
    hellos.add(request);
    if (helloAnswers.isNotEmpty) {
      return helloAnswers.removeAt(0)();
    }
    return HelloResponse(
      packages: [
        for (final MapEntry(key: name, value: minor)
            in request.requires.entries)
          HelloPackage(name: name, minor: minor, status: HelloStatus.served),
      ],
    );
  }

  @override
  Future<void> subscribeDevice(PushSubscription subscription) async {
    subscriptions.add(subscription);
  }
}

/// A [FakeTransport] whose sends hang until [gate] completes, so a test can
/// hold a flush or an identify in flight across a `reset()` or `destroy()`.
/// Hello is not gated.
class GatedTransport extends FakeTransport {
  final Completer<void> gate = Completer<void>();

  @override
  Future<void> sendBatch(List<Event> events) async {
    await gate.future;
    return super.sendBatch(events);
  }

  @override
  Future<void> identify(IdentifyRequest request) async {
    await gate.future;
    return super.identify(request);
  }
}

/// A [Gate] a test opens and closes by hand.
class FakeGate implements Gate {
  FakeGate({this.open = true});

  bool open;

  /// The package of every allows() call, in order.
  final List<String> asked = <String>[];

  int rechecks = 0;

  /// When set, every recheck that brings a fresh answer sets [open] to it.
  bool? openAfterRecheck;

  /// While set, a recheck brings no fresh answer, as when the re-ask fails,
  /// and leaves [open] as it is.
  bool recheckFails = false;

  Completer<void>? _held;
  bool _destroyed = false;

  @override
  bool allows(String package) {
    asked.add(package);
    return open;
  }

  @override
  Future<bool> recheck() async {
    rechecks += 1;
    final held = _held;
    if (held != null) {
      await held.future;
    }
    if (_destroyed || recheckFails) {
      return false;
    }
    final after = openAfterRecheck;
    if (after != null) {
      open = after;
    }
    return true;
  }

  void holdRechecks() {
    _held = Completer<void>();
  }

  void releaseRechecks() {
    _held?.complete();
    _held = null;
  }

  /// As Hello.destroy(): a recheck waiting returns with no fresh answer, and
  /// from here on nothing runs.
  void destroy() {
    _destroyed = true;
    open = false;
    releaseRechecks();
  }
}

/// fakeAsync's elapsed time, after [start], so a timer that fires mid-elapse
/// reads its own time.
class AsyncClock implements PugClock {
  AsyncClock(this._async, [this._start = 0]);

  final FakeAsync _async;
  final int _start;

  @override
  int nowMillis() => _start + _async.elapsed.inMilliseconds;
}

class FixedRandom implements Random {
  FixedRandom([this.value = 0.5]);

  final double value;

  @override
  double nextDouble() => value;

  @override
  int nextInt(int max) => 0;

  @override
  bool nextBool() => false;
}

/// Lets a client's first Hello answer land before the test acts: until it
/// does, events hold and an identify is kept. [FakeTransport] answers at once,
/// so one turn of the event loop is enough.
Future<void> helloAnswered() => Future<void>.delayed(Duration.zero);

/// What a future completed with, once it has.
class Tracked<T> {
  T? value;
  bool done = false;
}

Tracked<T> track<T>(Future<T> future) {
  final tracked = Tracked<T>();
  unawaited(
    future.then((value) {
      tracked
        ..value = value
        ..done = true;
    }),
  );
  return tracked;
}

class FakePushProvider implements PushProvider {
  FakePushProvider({this.token = 'token-1', this.deleteError});

  final String token;
  final Object? deleteError;

  @override
  String get platform => 'android';

  @override
  String get provider => 'fake';

  @override
  Future<void> deleteToken() async {
    final error = deleteError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<String> getToken() async => token;

  @override
  Map<Object?, Object?> notificationData(Object source) => const {};
}

/// Builds a started [PugClient] wired to in-memory doubles, with auto-capture
/// off by default and a long flush window so events stay queued for assertions.
/// The client is torn down automatically at the end of the test.
PugClient testClient({
  FakeTransport? transport,
  FakeClock? clock,
  SequenceIds? ids,
  MemoryPugStorage? storage,
  PugLogger? logger,
  PugAutoPropertyProvider? autoPropertyProvider,
  bool autoTrack = false,
  bool autoPageViews = false,
  WidgetsBinding? lifecycleBinding,
}) {
  final client = PugClient(
    projectId: 'project',
    options: PugOptions(
      apiKey: 'key',
      transport: transport ?? FakeTransport(),
      storage: storage ?? MemoryPugStorage(),
      logger: logger ?? const NoopPugLogger(),
      autoPropertyProvider:
          autoPropertyProvider ?? const PugStaticAutoPropertyProvider({}),
      autoTrack: autoTrack,
      autoPageViews: autoPageViews,
      batch: const BatchConfig(maxWaitMs: 60000),
    ),
    clock: clock ?? FakeClock(1000),
    idGenerator: ids ?? SequenceIds(),
    lifecycleBinding: lifecycleBinding,
  );
  unawaited(client.start());
  addTearDown(client.destroy);
  return client;
}

Map<String, Object?> readSession(MemoryPugStorage storage) {
  final raw = storage.getString('__pug_project_session__')!;
  final decoded = jsonDecode(raw);
  if (decoded is! Map<Object?, Object?>) {
    return const {};
  }
  final typed = <String, Object?>{};
  for (final entry in decoded.entries) {
    final key = entry.key;
    if (key is String) {
      typed[key] = entry.value;
    }
  }
  return typed;
}

String? readDeviceId(MemoryPugStorage storage) =>
    storage.getString('__pug_project_device_id__');

Event fakeEvent(String kind) {
  return Event(
    eventId: 'event-$kind',
    projectId: 'project',
    kind: kind,
    sessionId: 'session',
    distinctId: 'anon',
    occurTime: 1,
    customProperties: const {},
    autoProperties: const {},
  );
}

class FakeClock implements PugClock {
  FakeClock(this.value);

  int value;

  @override
  int nowMillis() => value;
}

class SequenceIds implements PugIdGenerator {
  int value = 0;

  @override
  String nextId() {
    value += 1;
    return 'id-$value';
  }
}

class ThrowingLogger implements PugLogger {
  const ThrowingLogger();

  @override
  void debug(String message) {
    throw StateError('debug failed');
  }

  @override
  void error(String message, [Object? error, StackTrace? stackTrace]) {
    throw StateError('error failed');
  }

  @override
  void warn(String message) {
    throw StateError('warn failed');
  }
}

class FakeLinkProvider implements PugLinkProvider {
  FakeLinkProvider({this.initial});

  final Uri? initial;
  final StreamController<Uri> _controller = StreamController<Uri>.broadcast();

  void add(Uri uri) {
    _controller.add(uri);
  }

  @override
  Future<Uri?> initialUri() async => initial;

  @override
  Stream<Uri> get uriStream => _controller.stream;

  @override
  void dispose() {
    unawaited(_controller.close());
  }
}
