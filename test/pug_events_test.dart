import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pug_flutter/pug_flutter.dart';

import 'test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('track never throws and maps properties', () {
    final transport = FakeTransport();
    final client = testClient(transport: transport);

    expect(
      () => client.track('purchase', props: {'bad': double.nan}),
      returnsNormally,
    );
    client.track(
      'purchase',
      props: {
        'string': 'hello',
        'bool': true,
        'int': 7,
        'double': 1.5,
        'date': DateTime.fromMillisecondsSinceEpoch(10, isUtc: true),
        'json': {'a': 1},
        'none': null,
      },
    );

    final event = client.queue.peekUnlocked().last;
    expect(event.customProperties['string']?.kind, 'stringValue');
    expect(event.customProperties['bool']?.kind, 'boolValue');
    expect(event.customProperties['int']?.kind, 'intValue');
    expect(event.customProperties['double']?.kind, 'doubleValue');
    expect(event.customProperties['date']?.kind, 'timestampValue');
    expect(event.customProperties['json']?.kind, 'stringValue');
    expect(event.customProperties.containsKey('none'), isFalse);
  });

  test('auto property provider contributes mobile metadata', () {
    final client = testClient(
      autoPropertyProvider: const PugStaticAutoPropertyProvider({
        r'$appVersion': '1.2.3',
        r'$appBuild': '45',
        r'$deviceManufacturer': 'Acme',
        r'$deviceModel': 'Phone',
        r'$screenWidth': 390,
        r'$screenHeight': 844,
        r'$networkType': 'wifi',
      }),
    );
    client.track('signup');

    final autoProperties = client.queue.peekUnlocked().single.autoProperties;
    expect(autoProperties[r'$projectId']?.value, 'project');
    expect(autoProperties[r'$appVersion']?.value, '1.2.3');
    expect(autoProperties[r'$appBuild']?.value, '45');
    expect(autoProperties[r'$deviceManufacturer']?.value, 'Acme');
    expect(autoProperties[r'$deviceModel']?.value, 'Phone');
    expect(autoProperties[r'$screenWidth']?.value, 390);
    expect(autoProperties[r'$screenHeight']?.value, 844);
    expect(autoProperties[r'$networkType']?.value, 'wifi');
  });

  group(r'$lib and $sdkVersion', () {
    void expectSdkProperties(Event event) {
      final lib = event.autoProperties[r'$lib'];
      final version = event.autoProperties[r'$sdkVersion'];
      expect(lib?.kind, 'stringValue', reason: event.kind);
      expect(lib?.value, 'sdk-flutter', reason: event.kind);
      expect(version?.kind, 'stringValue', reason: event.kind);
      expect(version?.value, pugSdkVersion, reason: event.kind);
    }

    test('ride on tracked and automatic events', () {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final client = testClient(
        autoPropertyProvider: const PugStaticAutoPropertyProvider({
          r'$appVersion': '1.0.0',
        }),
        autoTrack: true,
        autoPageViews: true,
        autoInstallEvents: true,
        lifecycleBinding: binding,
      );
      client.notifyRouteChanged('/home', null);
      client.track('custom_event');

      final events = client.queue.peekUnlocked();
      expect(events.map((event) => event.kind), [
        'app_install',
        'app_open',
        'screen_view',
        'custom_event',
      ]);
      events.forEach(expectSdkProperties);
    });

    test('ride on typed events', () async {
      final transport = FakeTransport();
      await Pug.init(
        'project',
        PugOptions(
          apiKey: 'key',
          transport: transport,
          storage: MemoryPugStorage(),
          logger: const NoopPugLogger(),
          autoPropertyProvider: const PugStaticAutoPropertyProvider({}),
          autoTrack: false,
        ),
      );
      addTearDown(Pug.destroy);

      Pug.track.signup(method: 'email');
      await Pug.flush();

      final event = transport.batches.single.single;
      expect(event.kind, 'signup');
      expectSdkProperties(event);
    });

    test("an app's provider and props can't replace or remove them", () {
      for (final value in ['my-wrapper', null]) {
        final client = testClient(
          autoPropertyProvider: PugStaticAutoPropertyProvider({
            r'$lib': value,
            r'$sdkVersion': value,
          }),
        );
        client.track(
          'custom_event',
          props: {r'$lib': value, r'$sdkVersion': value},
        );

        final event = client.queue.peekUnlocked().single;
        expectSdkProperties(event);
        expect(event.customProperties, isEmpty);
      }
    });

    test('pugSdkVersion is the pubspec version', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final version = RegExp(
        r'^version:\s*(\S+)',
        multiLine: true,
      ).firstMatch(pubspec)?.group(1);
      expect(pugSdkVersion, version);
    });
  });

  test(
    'system osVersion prefers preloaded device info over Platform string',
    () {
      final provider = SystemPugAutoPropertyProvider(
        staticProperties: const {r'$osVersion': '17.2'},
      );
      expect(provider.properties()[r'$osVersion'], '17.2');
    },
  );

  test('system osVersion falls back to Platform when not preloaded', () {
    final provider = SystemPugAutoPropertyProvider();
    final osVersion = provider.properties()[r'$osVersion'];
    expect(osVersion, isA<String>());
    expect(osVersion as String, isNotEmpty);
  });

  test('well-known events accept any props without validation', () {
    final logger = CapturingLogger();
    final client = testClient(logger: logger);

    client.track(
      'purchase',
      props: {
        'productId': 'sku-1',
        'amount': 3,
        'currency': 'USD',
        'extra': true,
      },
    );
    final purchase = client.queue.peekUnlocked().single;
    expect(purchase.customProperties['productId']?.kind, 'stringValue');
    expect(purchase.customProperties['amount']?.kind, 'intValue');
    expect(purchase.customProperties['amount']?.value, 3);
    expect(purchase.customProperties['extra']?.kind, 'boolValue');

    client.track('purchase', props: {'amount': '3.00'});
    expect(client.queue.peekUnlocked().length, 2);

    client.track('scroll', props: {'percent': 0, 'scrollY': 0});
    final scroll = client.queue.peekUnlocked().last;
    expect(scroll.customProperties['percent']?.value, 0);
    expect(scroll.customProperties['scrollY']?.value, 0);
  });

  test('public well-known event names match runtime schemas', () {
    expect(PugEventNames.all.length, wellKnownEventSchemas.length);
    expect(PugEventNames.all.toSet(), wellKnownEventSchemas.keys.toSet());
    expect(PugEventNames.isWellKnown(PugEventNames.purchase), isTrue);
    expect(PugEventNames.isWellKnown('custom_event'), isFalse);
  });

  test('string properties are truncated to 1024 UTF-8 bytes', () {
    final mapped = const PropertyMapper().mapProperties({'long': 'a' * 2000});
    final value = mapped['long']!.value as String;
    expect(value.length, 1024);
  });

  test('an event with an invalid kind is dropped and logged; the batch is '
      'sent', () async {
    final logger = CapturingLogger();
    final transport = FakeTransport();
    final client = testClient(transport: transport, logger: logger);

    client.track('signup');
    client.track('Order Completed');
    client.track('signup:started');
    client.track('purchase.v2-final_1');
    await client.flush();

    expect(transport.batches.single.map((event) => event.kind), [
      'signup',
      'purchase.v2-final_1',
    ]);
    expect(logger.warnings, [
      'Pug dropped event "Order Completed": a kind may only contain letters, '
          'digits, "_", "." and "-".',
      'Pug dropped event "signup:started": a kind may only contain letters, '
          'digits, "_", "." and "-".',
    ]);
  });

  test('a kind over 255 characters is dropped and logged', () {
    final logger = CapturingLogger();
    final client = testClient(logger: logger);

    client.track('a' * 255);
    client.track('b' * 256);

    expect(client.queue.peekUnlocked().single.kind, 'a' * 255);
    expect(logger.warnings, [
      'Pug dropped event "${'b' * 32}...": a kind may be at most 255 '
          'characters, and this one is 256.',
    ]);
  });

  test('a crawler_request event is dropped and logged', () {
    final logger = CapturingLogger();
    final client = testClient(logger: logger);

    client.track('crawler_request', props: {'path': '/'});

    expect(client.queue.peekUnlocked(), isEmpty);
    expect(logger.warnings, [
      'Pug dropped event "crawler_request": the kind is reserved for '
          'server-side crawler collectors.',
    ]);
  });

  test('a kind that only starts with crawler_request is kept', () {
    final client = testClient();

    client.track('crawler_request_blocked');

    expect(client.queue.peekUnlocked().single.kind, 'crawler_request_blocked');
  });

  test('a blank kind is dropped and logged', () {
    final logger = CapturingLogger();
    final client = testClient(logger: logger);

    client.track('');
    client.track('  ');

    expect(client.queue.peekUnlocked(), isEmpty);
    expect(logger.warnings, [
      'Pug dropped an event with a blank kind.',
      'Pug dropped an event with a blank kind.',
    ]);
  });

  test(r'a $-prefixed property is dropped and logged; its event is kept', () {
    final logger = CapturingLogger();
    final client = testClient(logger: logger);

    client.track(
      'purchase',
      props: {r'$plan': 'pro', 'plan': 'pro', r'$unset': null},
    );

    final event = client.queue.peekUnlocked().single;
    expect(event.customProperties.keys, ['plan']);
    expect(logger.warnings, [
      r'Pug dropped property "$plan" on event "purchase": keys starting with '
          r'"$" are reserved for auto-properties.',
    ]);
  });

  test(r'an auto-property without the $ prefix is dropped and logged', () {
    final logger = CapturingLogger();
    final client = testClient(
      logger: logger,
      autoPropertyProvider: const PugStaticAutoPropertyProvider({
        r'$appVersion': '1.2.3',
        'appVersion': '1.2.3',
      }),
    );

    client.track('signup');

    final auto = client.queue.peekUnlocked().single.autoProperties;
    expect(auto[r'$appVersion']?.value, '1.2.3');
    expect(auto.containsKey('appVersion'), isFalse);
    expect(logger.warnings, [
      r'Pug dropped auto-property "appVersion": auto-property keys must start '
          r'with "$".',
    ]);
  });

  test('durations keep every microsecond', () {
    final mapped = const PropertyMapper().mapProperties({
      'zero': Duration.zero,
      'whole': const Duration(hours: 1),
      'micros': const Duration(seconds: 90, microseconds: 1),
      'negative': const Duration(milliseconds: -1500),
    });

    expect(mapped.map((key, value) => MapEntry(key, value.toJson())), {
      'zero': {'durationValue': 0},
      'whole': {'durationValue': 3600000000},
      'micros': {'durationValue': 90000001},
      'negative': {'durationValue': -1500000},
    });
  });

  test('a duration beyond google.protobuf.Duration\'s range is dropped', () {
    final logger = CapturingLogger();
    const limit = Duration(seconds: 315576000000, microseconds: 999999);

    final mapped = PropertyMapper(logger: logger).mapProperties({
      'longest': limit,
      'longestBack': -limit,
      'tooLong': limit + const Duration(microseconds: 1),
      'tooLongBack': -limit - const Duration(microseconds: 1),
    });

    expect(mapped.keys, ['longest', 'longestBack']);
    expect(logger.warnings, [
      'Pug dropped a duration beyond ±10,000 years.',
      'Pug dropped a duration beyond ±10,000 years.',
    ]);
  });
}
