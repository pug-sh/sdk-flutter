import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pug_flutter/pug_flutter.dart';
// Campaign, push, and device registration are built but not on the public
// surface: the backend does not accept them yet. Reach them through src/.
import 'package:pug_flutter/src/campaign.dart';
import 'package:pug_flutter/src/gen/public/protocol/v1/protocol.pb.dart'
    as protocolpb;
import 'package:pug_flutter/src/push_models.dart';

import 'test_doubles.dart';

export 'test_doubles.dart';

class NamedRoute extends Route<void> {
  NamedRoute(String name) : super(settings: RouteSettings(name: name));
}

PugClient testClient({
  FakeTransport? transport,
  FakeClock? clock,
  SequenceIds? ids,
  MemoryPugStorage? storage,
  PugLogger? logger,
  PugAutoPropertyProvider? autoPropertyProvider,
  bool autoTrack = false,
  bool autoPageViews = false,
  bool autoInstallEvents = false,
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
      autoInstallEvents: autoInstallEvents,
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

/// A served answer to Hello, for a MockClient server to give before anything
/// else, or null when [request] is not CheckCompatibility.
http.Response? answerHello(http.BaseRequest request) {
  if (!request.url.path.endsWith(
    '/public.protocol.v1.ProtocolService/CheckCompatibility',
  )) {
    return null;
  }
  final answer = protocolpb.CheckCompatibilityResponse(
    packages: [
      for (final name in ['sdk.events.v1', 'sdk.profiles.v1'])
        protocolpb.Package(
          name: name,
          minor: 1,
          status: protocolpb.PackageStatus.PACKAGE_STATUS_SERVED,
        ),
    ],
  );
  return http.Response.bytes(
    answer.writeToBuffer(),
    200,
    headers: const {'content-type': 'application/proto'},
  );
}

Map<String, Object?> readSession(MemoryPugStorage storage) =>
    _readJsonMap(storage, '__pug_project_session__');

Map<String, Object?> readProfile(MemoryPugStorage storage) =>
    _readJsonMap(storage, '__pug_project_profile__');

Map<String, Object?> _readJsonMap(MemoryPugStorage storage, String key) {
  final decoded = jsonDecode(storage.getString(key)!);
  if (decoded is! Map<Object?, Object?>) {
    return const {};
  }
  final typed = <String, Object?>{};
  for (final entry in decoded.entries) {
    final entryKey = entry.key;
    if (entryKey is String) {
      typed[entryKey] = entry.value;
    }
  }
  return typed;
}

String? readDeviceId(MemoryPugStorage storage) =>
    storage.getString('__pug_project_device_id__');

List<String> readQueueKinds(MemoryPugStorage storage) {
  final raw = storage.getString('__pug_project_queue__');
  if (raw == null) {
    return const [];
  }
  final decoded = jsonDecode(raw) as List<Object?>;
  return decoded
      .map((event) => (event as Map<Object?, Object?>)['kind'] as String)
      .toList();
}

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
