import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pug_flutter/pug_flutter.dart';
import 'package:pug_flutter/src/hello.dart';
import 'package:pug_flutter/src/packages.dart';
import 'package:pug_flutter/src/protocol_versions.dart';

import 'test_doubles.dart';

const int hour = 3600000;
const String sdk = 'sdk-flutter $pugSdkVersion';
final String events = eventsPackage;
final String profiles = profilesPackage;

void main() {
  gateTest("asks with the SDK's name, release and requirements", (rig) {
    rig.hello().start();
    rig.runCurrent();

    final request = rig.transport.hellos.single;
    expect(request.sdk, 'sdk-flutter');
    expect(request.sdkVersion, pugSdkVersion);
    expect(request.requires, protocolRequires);
  });

  gateTest('runs a package served at the minor it needs', (rig) {
    final hello = rig.hello(requires: {events: 2, profiles: 1});
    rig.answerNext(
      answer([entry(events, minor: 2), entry(profiles, minor: 3)]),
    );

    hello.start();
    rig.runCurrent();

    expect(hello.allows(events), isTrue);
    expect(hello.allows(profiles), isTrue);
    expect(everything(rig.logger), isEmpty);
  });

  gateTest('holds a package served at a lower minor and says both minors', (
    rig,
  ) {
    final hello = rig.hello(requires: {events: 2, profiles: 2});
    rig.answerNext(
      answer([entry(events), entry(profiles, status: HelloStatus.deprecated)]),
    );

    hello.start();
    rig.runCurrent();

    expect(hello.allows(events), isFalse);
    expect(hello.allows(profiles), isFalse);
    expect(rig.logger.errors, [
      'holding events: this server serves sdk.events.v1 minor 1, and $sdk '
          'needs minor 2 or later. They are kept (up to 1000) and sent once '
          'the server is upgraded. https://compat.pugs.dev/#sdk-flutter',
      'holding identify: this server serves sdk.profiles.v1 minor 1, and '
          '$sdk needs minor 2 or later. The latest identify is kept and sent '
          'once the server is upgraded. https://compat.pugs.dev/#sdk-flutter',
    ]);
    // A deprecation is worth a warning only for a package that runs.
    expect(rig.logger.warnings, isEmpty);
  });

  gateTest("holds a package the answer doesn't list", (rig) {
    final hello = rig.hello();
    rig.answerNext(answer([entry(profiles)]));

    hello.start();
    rig.runCurrent();

    expect(hello.allows(events), isFalse);
    expect(hello.allows(profiles), isTrue);
    expect(rig.logger.errors, [
      "holding events: this server doesn't serve sdk.events.v1 yet, and $sdk "
          'needs minor 1 or later. They are kept (up to 1000) and sent once '
          'the server is upgraded. https://compat.pugs.dev/#sdk-flutter',
    ]);
  });

  gateTest('holds a disabled package', (rig) {
    final hello = rig.hello();
    rig.answerNext(
      answer([entry(events, status: HelloStatus.disabled), entry(profiles)]),
    );

    hello.start();
    rig.runCurrent();

    expect(hello.allows(events), isFalse);
    expect(rig.logger.errors, [
      'holding events: this server has sdk.events.v1 turned off. '
          'https://compat.pugs.dev/#sdk.events.v1',
    ]);
  });

  gateTest('holds a removed package and asks for an upgrade', (rig) {
    final hello = rig.hello();
    rig.answerNext(
      answer([entry(events, status: HelloStatus.removed), entry(profiles)]),
    );

    hello.start();
    rig.runCurrent();

    expect(hello.allows(events), isFalse);
    expect(rig.logger.errors, [
      'holding events: this server no longer serves sdk.events.v1; upgrade '
          'sdk-flutter past $pugSdkVersion. '
          'https://compat.pugs.dev/#sdk.events.v1',
    ]);
  });

  gateTest('holds an unspecified or unknown status and asks for an upgrade', (
    rig,
  ) {
    final hello = rig.hello();
    rig.answerNext(
      answer([
        entry(events, status: HelloStatus.unknown),
        entry(profiles, status: HelloStatus.unknown),
      ]),
    );

    hello.start();
    rig.runCurrent();

    expect(hello.allows(events), isFalse);
    expect(hello.allows(profiles), isFalse);
    expect(rig.logger.errors, [
      'holding events: this server marks sdk.events.v1 with a status $sdk '
          "doesn't know; upgrade sdk-flutter. "
          'https://compat.pugs.dev/#sdk.events.v1',
      'holding identify: this server marks sdk.profiles.v1 with a status '
          "$sdk doesn't know; upgrade sdk-flutter. "
          'https://compat.pugs.dev/#sdk.profiles.v1',
    ]);
  });

  gateTest('the first of two entries for a package counts', (rig) {
    final hello = rig.hello();
    rig.answerNext(
      answer([
        entry(events, status: HelloStatus.disabled),
        entry(events),
        entry(profiles),
      ]),
    );
    hello.start();
    rig.runCurrent();

    expect(hello.allows(events), isFalse);

    rig.answerNext(
      answer([
        entry(events),
        entry(events, status: HelloStatus.disabled),
        entry(profiles),
      ]),
    );
    rig.recheck(hello);

    expect(hello.allows(events), isTrue);
  });

  gateTest(
    'warns once about a deprecated package, with its sunset or without',
    (rig) {
      final hello = rig.hello();
      final deprecated = answer([
        entry(events, status: HelloStatus.deprecated, sunset: '2027-06-01'),
        entry(profiles, status: HelloStatus.deprecated),
      ]);
      rig.answerNext(deprecated);
      hello.start();
      rig.runCurrent();

      expect(hello.allows(events), isTrue);
      expect(hello.allows(profiles), isTrue);
      rig.answerNext(deprecated);
      rig.recheck(hello);
      expect(hello.allows(events), isTrue);

      expect(rig.logger.warnings, [
        'this server will stop serving sdk.events.v1 after 2027-06-01; '
            'upgrade sdk-flutter. https://compat.pugs.dev/#sdk.events.v1',
        'this server has deprecated sdk.profiles.v1; upgrade sdk-flutter. '
            'https://compat.pugs.dev/#sdk.profiles.v1',
      ]);
    },
  );

  gateTest('holds everything when Hello answers unimplemented', (rig) {
    final hello = rig.hello();
    rig.failNext('unimplemented');

    hello.start();
    rig.runCurrent();

    expect(hello.allows(events), isFalse);
    expect(hello.allows(profiles), isFalse);
    expect(rig.logger.errors, [
      "holding events: this server doesn't answer Hello, so it is older than "
          '$sdk supports. They are kept (up to 1000) and sent once the server '
          'is upgraded. https://compat.pugs.dev/#sdk-flutter',
      "holding identify: this server doesn't answer Hello, so it is older "
          'than $sdk supports. The latest identify is kept and sent once the '
          'server is upgraded. https://compat.pugs.dev/#sdk-flutter',
    ]);
    // An answer, not a failure: nothing says Hello failed.
    expect(rig.logger.warnings, isEmpty);
  });

  gateTest('re-asks a hold every 5 minutes, an unimplemented answer included', (
    rig,
  ) {
    final hello = rig.hello(requires: {events: 2, profiles: 1});
    rig.failNext('unimplemented');
    rig.answerNext(answer([entry(events), entry(profiles)]));
    hello.start();
    rig.runCurrent();

    rig.advance(299999);
    expect(rig.transport.helloTimes, [0]);

    rig.advance(1);
    expect(rig.transport.helloTimes, [0, 300000]);

    // The second answer holds too; the third serves both, which leaves no
    // timer.
    rig.advance(hour);
    expect(rig.transport.helloTimes, [0, 300000, 600000]);
  });

  gateTest('sends nothing before the first answer and retries a failed Hello '
      'at 5 s, doubling to 5 minutes', (rig) {
    final hello = rig.hello();
    for (var i = 0; i < 8; i += 1) {
      rig.failNext('unavailable');
    }

    hello.start();
    rig.runCurrent();
    expect(hello.allows(events), isFalse);
    rig.advance(615000);

    expect(rig.transport.helloTimes, [
      0,
      5000,
      15000,
      35000,
      75000,
      155000,
      315000,
      615000,
    ]);
    expect(hello.allows(events), isFalse);
    expect(hello.allows(profiles), isFalse);
    expect(rig.logger.errors, isEmpty);
  });

  gateTest('warns on the first failed Hello in a row, then logs at debug', (
    rig,
  ) {
    final hello = rig.hello();
    rig.failNext('unavailable');
    rig.failNext('deadline_exceeded');

    hello.start();
    rig.runCurrent();
    rig.advance(5000);

    expect(rig.logger.warnings, [
      'Hello failed (unavailable: scripted); nothing is sent until the server '
          'answers. Retrying in 5000 ms; until it answers, failures are logged '
          'at debug level',
    ]);
    expect(rig.logger.debugs, [
      'Hello failed (deadline_exceeded: scripted); retrying in 10000 ms',
    ]);
  });

  gateTest('an answer resets the failure backoff', (rig) {
    final hello = rig.hello();
    rig
      ..failNext('unavailable')
      ..failNext('unimplemented')
      ..failNext('unavailable');

    hello.start();
    rig.runCurrent();
    rig.advance(5000);
    rig.advance(300000);

    // The third ask fails as a first failure would: 5 s again, not 10.
    expect(rig.transport.helloTimes, [0, 5000, 305000]);
    expect(rig.logger.debugs, [
      'Hello failed (unavailable: scripted); retrying in 5000 ms',
    ]);
  });

  gateTest('a failed refresh keeps the last answer', (rig) {
    final hello = rig.hello()..start();
    rig.runCurrent();
    rig.advance(hour);
    rig.failNext('unavailable');

    expect(hello.allows(events), isTrue);
    rig.runCurrent();

    expect(hello.allows(events), isTrue);
    expect(rig.logger.debugs, [
      'Hello failed (unavailable: scripted); retrying in 5000 ms',
    ]);
    expect(rig.logger.warnings, isEmpty);
    // It retries on the failure backoff.
    rig.advance(5000);
    expect(rig.transport.helloTimes, [0, hour, hour + 5000]);
  });

  gateTest(
    'refreshes an hour-old answer at the next allows, without waiting for it',
    (rig) {
      final hello = rig.hello()..start();
      rig.runCurrent();

      rig.advance(hour - 1);
      expect(hello.allows(events), isTrue);
      // No timer idles waiting for the hour: only an operation asks.
      rig.advance(2 * hour);
      expect(rig.transport.helloTimes, [0]);

      final held = rig.holdNext();
      expect(hello.allows(events), isTrue);
      rig.runCurrent();
      expect(hello.allows(profiles), isTrue);
      rig.runCurrent();

      expect(rig.transport.helloTimes, [0, 3 * hour - 1]);
      held.complete(servingAll());
      rig.runCurrent();
    },
  );

  gateTest('concurrent rechecks share one ask', (rig) {
    final hello = rig.hello()..start();
    rig.runCurrent();
    final held = rig.holdNext();

    final first = track(hello.recheck());
    final second = track(hello.recheck());
    rig.runCurrent();
    expect(rig.transport.hellos, hasLength(2));
    expect(first.done || second.done, isFalse);

    held.complete(servingAll());
    rig.runCurrent();
    // Each caller learns that the shared ask brought a fresh answer.
    expect([first.value, second.value], [true, true]);
    expect(rig.transport.hellos, hasLength(2));
  });

  gateTest('recheck reports whether it brought a fresh answer', (rig) {
    final hello = rig.hello()..start();
    rig.runCurrent();

    expect(rig.recheck(hello), isTrue);
    // A failed re-ask keeps the last answer, which it does not make fresh.
    rig.failNext('unavailable');
    expect(rig.recheck(hello), isFalse);
    expect(hello.allows(events), isTrue);
    // No Hello at all is an answer.
    rig.failNext('unimplemented');
    expect(rig.recheck(hello), isTrue);
    expect(hello.allows(events), isFalse);
  });

  gateTest(
    'foreground asks at once while holding or failing, never while running',
    (rig) {
      final hello = rig.hello(requires: {events: 2, profiles: 1});
      rig.failNext('unavailable');
      hello.start();
      rig.runCurrent();

      // Failing: asks at once rather than at the 5 s retry, whose timer goes.
      rig.advance(1000);
      hello.foreground();
      rig.advance(10000);
      expect(rig.transport.helloTimes, [0, 1000]);

      // Running: no ask.
      hello.foreground();
      rig.runCurrent();
      expect(rig.transport.hellos, hasLength(2));

      // Holding: asks at once, and a second foreground joins the ask in
      // flight.
      rig.answerNext(answer([entry(events), entry(profiles)]));
      rig.recheck(hello);
      final held = rig.holdNext();
      hello
        ..foreground()
        ..foreground();
      rig.runCurrent();
      expect(rig.transport.hellos, hasLength(4));
      held.complete(servingAll());
      rig.runCurrent();
    },
  );

  gateTest('pause stops every timer, and start asks again at once', (rig) {
    final hello = rig.hello();
    rig.failNext('unimplemented');
    hello.start();
    rig.runCurrent();

    // The hold's re-check.
    hello.pause();
    rig.advance(hour);
    expect(rig.transport.helloTimes, [0]);

    // The failure backoff.
    rig.failNext('unavailable');
    hello.start();
    rig.runCurrent();
    hello.pause();
    rig.advance(hour);
    expect(rig.transport.helloTimes, [0, hour]);

    hello.start();
    rig.runCurrent();
    expect(rig.transport.helloTimes, [0, hour, 2 * hour]);
  });

  gateTest('start during an ask in flight joins it', (rig) {
    final hello = rig.hello();
    final held = rig.holdNext();
    hello.start();
    rig.runCurrent();

    hello
      ..pause()
      ..start();
    rig.runCurrent();
    expect(rig.transport.hellos, hasLength(1));

    // Started again, the ask lands as any other and schedules its re-check.
    held.completeError(unimplemented);
    rig.advance(300000);
    expect(rig.transport.helloTimes, [0, 300000]);
  });

  gateTest('destroy stops every timer', (rig) {
    // The hold's re-check.
    final holding = rig.hello();
    rig.failNext('unimplemented');
    holding.start();
    rig.runCurrent();
    holding.destroy();
    rig.advance(hour);
    expect(rig.transport.hellos, hasLength(1));

    // The failure backoff.
    final failing = rig.hello();
    rig.failNext('unavailable');
    failing.start();
    rig.runCurrent();
    failing.destroy();
    rig.advance(hour);
    expect(rig.transport.hellos, hasLength(2));
  });

  gateTest('an ask in flight at pause lands and schedules nothing', (rig) {
    final hello = rig.hello();
    final held = rig.holdNext();
    hello.start();
    rig.runCurrent();

    hello.pause();
    held.completeError(unimplemented);
    rig.runCurrent();
    expect(hello.allows(events), isFalse);
    rig.advance(hour);

    expect(rig.transport.hellos, hasLength(1));
  });

  gateTest('recheck and foreground ask nothing while paused', (rig) {
    final hello = rig.hello();
    // Paused until the first start.
    hello.foreground();
    expect(rig.recheck(hello), isFalse);
    expect(rig.transport.hellos, isEmpty);

    rig.failNext('unimplemented');
    hello.start();
    rig.runCurrent();
    hello
      ..pause()
      ..foreground();

    expect(rig.recheck(hello), isFalse);
    expect(rig.transport.hellos, hasLength(1));
  });

  gateTest('destroy ignores the answer in flight and schedules nothing', (rig) {
    final hello = rig.hello();
    var changes = 0;
    hello.onChange(() => changes += 1);
    final held = rig.holdNext();
    hello.start();
    rig.runCurrent();

    hello.destroy();
    held.completeError(unimplemented);
    rig.advance(hour);
    hello
      ..start()
      ..foreground();
    rig.recheck(hello);

    expect(rig.transport.hellos, hasLength(1));
    expect(changes, 0);
    expect(hello.allows(events), isFalse);
    expect(everything(rig.logger), isEmpty);
  });

  gateTest('close releases a recheck waiting on the ask in flight and keeps '
      'the last answer', (rig) {
    final hello = rig.hello()..start();
    rig.runCurrent();
    rig.holdNext();
    final recheck = track(hello.recheck());
    rig.runCurrent();
    expect(recheck.done, isFalse);

    hello.close();
    rig.runCurrent();

    // Released with no fresh answer; the final flush still goes on the last
    // answer, and nothing asks again.
    expect(recheck.done, isTrue);
    expect(recheck.value, isFalse);
    expect(hello.allows(events), isTrue);
    rig.advance(hour);
    expect(hello.allows(events), isTrue);
    rig.runCurrent();
    expect(rig.transport.hellos, hasLength(2));
  });

  gateTest('close ignores the answer in flight, whenever it arrives', (rig) {
    final hello = rig.hello();
    var changes = 0;
    hello.onChange(() => changes += 1);
    hello.start();
    rig.runCurrent();
    final held = rig.holdNext();
    track(hello.recheck());

    hello.close();
    held.completeError(unimplemented);
    rig.advance(hour);

    // Landed, the answer would hold events, log the hold and notify;
    // abandoned, it does none of that.
    expect(hello.allows(events), isTrue);
    expect(changes, 1);
    expect(everything(rig.logger), isEmpty);
    expect(rig.transport.hellos, hasLength(2));
  });

  gateTest('destroy releases a recheck waiting on the ask in flight', (rig) {
    final hello = rig.hello()..start();
    rig.runCurrent();
    rig.holdNext();
    final recheck = track(hello.recheck());
    rig.runCurrent();
    expect(recheck.done, isFalse);

    hello.destroy();
    rig.runCurrent();

    // Released with no fresh answer, and a destroyed gate lets nothing run.
    expect(recheck.done, isTrue);
    expect(recheck.value, isFalse);
    expect(hello.allows(events), isFalse);
  });

  gateTest(
    'logs a hold once, again when its facts change, and at debug when it ends',
    (rig) {
      final behind =
          'holding events: this server serves sdk.events.v1 minor 1, and $sdk '
          'needs minor 2 or later. They are kept (up to 1000) and sent once '
          'the server is upgraded. https://compat.pugs.dev/#sdk-flutter';
      final missing =
          "holding events: this server doesn't serve sdk.events.v1 yet, and "
          '$sdk needs minor 2 or later. They are kept (up to 1000) and sent '
          'once the server is upgraded. https://compat.pugs.dev/#sdk-flutter';
      final identifyMissing =
          "holding identify: this server doesn't serve sdk.profiles.v1 yet, "
          'and $sdk needs minor 1 or later. The latest identify is kept and '
          'sent once the server is upgraded. '
          'https://compat.pugs.dev/#sdk-flutter';
      final hello = rig.hello(requires: {events: 2, profiles: 1});
      rig.answerNext(answer([entry(events)]));
      hello.start();
      rig.runCurrent();

      expect(hello.allows(events), isFalse);
      expect(hello.allows(profiles), isFalse);
      expect(hello.allows(events), isFalse);
      expect(rig.logger.errors, [behind, identifyMissing]);

      rig.answerNext(answer());
      rig.advance(300000);
      expect(rig.logger.errors, [behind, identifyMissing, missing]);

      rig.answerNext(answer([entry(events, minor: 2), entry(profiles)]));
      rig.advance(300000);
      expect(rig.logger.debugs, [
        'the server now serves sdk.events.v1 minor 2; sending held events.',
        'the server now serves sdk.profiles.v1 minor 1; sending held identify.',
      ]);
      expect(hello.allows(events), isTrue);

      // Once a hold has ended, the same facts make a new hold.
      rig.answerNext(answer([entry(events), entry(profiles)]));
      rig.recheck(hello);
      expect(rig.logger.errors, [behind, identifyMissing, missing, behind]);
    },
  );

  gateTest('reports only packages an operation asked for', (rig) {
    final hello = rig.hello();
    rig.failNext('unimplemented');
    hello.start();
    rig.runCurrent();
    expect(rig.logger.errors, isEmpty);

    expect(hello.allows(events), isFalse);
    rig.answerNext(answer());
    rig.advance(300000);

    expect(
      [for (final line in rig.logger.errors) line.substring(0, 15)],
      ['holding events:', 'holding events:'],
    );
    expect(hello.allows(profiles), isFalse);
    expect(rig.logger.errors.last.substring(0, 17), 'holding identify:');
  });

  gateTest(
    'runs the change listeners after every settled ask, failures included',
    (rig) {
      final hello = rig.hello();
      final seen = <String>[];
      hello
        ..onChange(() => seen.add('first, events run: ${hello.allows(events)}'))
        ..onChange(() => seen.add('second'));
      rig.failNext('unavailable');

      hello.start();
      rig.runCurrent();
      expect(seen, ['first, events run: false', 'second']);

      rig.advance(5000);
      expect(seen, [
        'first, events run: false',
        'second',
        'first, events run: true',
        'second',
      ]);
    },
  );

  gateTest('a recheck a change listener starts waits for an ask of its own', (
    rig,
  ) {
    final hello = rig.hello();
    Tracked<bool>? fresh;
    Completer<HelloResponse>? held;
    hello.onChange(() {
      if (rig.transport.hellos.length != 1) {
        return;
      }
      held = rig.holdNext();
      fresh = track(hello.recheck());
    });

    hello.start();
    rig.runCurrent();
    expect(rig.transport.hellos, hasLength(2));
    expect(fresh!.done, isFalse);

    held!.complete(servingAll());
    rig.runCurrent();
    expect(fresh!.value, isTrue);
  });

  gateTest('a change listener that throws stops neither the others nor the '
      'ask', (rig) {
    final hello = rig.hello();
    var others = 0;
    hello
      ..onChange(() => throw StateError('listener'))
      ..onChange(() => others += 1);

    hello.start();
    rig.runCurrent();
    final fresh = track(hello.recheck());
    rig.runCurrent();

    expect(others, 2);
    expect(fresh.value, isTrue);
    expect(rig.logger.errors, [
      'Pug Hello change listener failed.',
      'Pug Hello change listener failed.',
    ]);
  });

  gateTest('jitters the retry and the re-check by up to 20 percent', (rig) {
    final hello = rig.hello(random: FixedRandom(0));
    rig.failNext('unavailable');
    rig.failNext('unimplemented');

    hello.start();
    rig.advance(hour);

    expect(rig.transport.helloTimes, [0, 4000, 244000]);
  });

  gateTest('echoes each hold once when the client asks it to', (rig) {
    final echoed = <String>[];
    final hello = rig.hello(
      requires: {events: 2, profiles: 1},
      echoHold: echoed.add,
    );
    rig.answerNext(answer([entry(events), entry(profiles)]));
    hello.start();
    rig.runCurrent();

    expect(hello.allows(events), isFalse);
    expect(hello.allows(events), isFalse);
    expect(echoed, hasLength(1));
    expect(echoed, rig.logger.errors);

    // New facts make a new hold, echoed again.
    rig.answerNext(answer([entry(profiles)]));
    rig.advance(300000);
    expect(echoed, hasLength(2));
    expect(echoed, rig.logger.errors);
  });

  gateTest('a hello that throws an unexpected error is a failure to retry', (
    rig,
  ) {
    // A custom transport whose hello is still the stub an IDE writes.
    final transport = StubHelloTransport(rig.clock);
    final hello = Hello(
      transport: transport,
      logger: rig.logger,
      clock: rig.clock,
      queueCap: 1000,
      random: FixedRandom(),
    )..start();
    // It lands after the call that made the ask, never inside it.
    expect(rig.logger.warnings, isEmpty);
    rig.runCurrent();
    rig.advance(15000);

    expect(transport.helloTimes, [0, 5000, 15000]);
    expect(hello.allows(events), isFalse);
    expect(rig.logger.warnings, [
      'Hello failed (UnimplementedError); nothing is sent until the server '
          'answers. Retrying in 5000 ms; until it answers, failures are logged '
          'at debug level',
    ]);
    expect(rig.logger.debugs, [
      'Hello failed (UnimplementedError); retrying in 10000 ms',
      'Hello failed (UnimplementedError); retrying in 20000 ms',
    ]);
    // Never "older than Hello": that would log a hold.
    expect(rig.logger.errors, isEmpty);
  });
}

/// A gate test, run under fakeAsync on a [Rig] of its own.
void gateTest(String name, void Function(Rig rig) body) {
  test(name, () => fakeAsync((async) => body(Rig(async))));
}

/// One test's fakes, on fakeAsync's clock.
class Rig {
  Rig(FakeAsync async) : this._(async, AsyncClock(async));

  Rig._(this.async, this.clock) : transport = TimedTransport(clock);

  final FakeAsync async;
  final PugClock clock;
  final TimedTransport transport;
  final CapturingLogger logger = CapturingLogger();

  Hello hello({
    Map<String, int>? requires,
    Random? random,
    void Function(String line)? echoHold,
  }) => Hello(
    transport: transport,
    logger: logger,
    clock: clock,
    queueCap: 1000,
    requires: requires ?? protocolRequires,
    random: random ?? FixedRandom(),
    echoHold: echoHold,
  );

  void answerNext(HelloResponse response) =>
      transport.helloAnswers.add(() => response);

  void failNext(String code) => transport.helloAnswers.add(
    () => throw PugTransportException('scripted', code: code),
  );

  /// Holds the next ask until the test completes what this returns.
  Completer<HelloResponse> holdNext() {
    final held = Completer<HelloResponse>();
    transport.helloAnswers.add(() => held.future);
    return held;
  }

  /// Runs what is due now, as kotlinx's runCurrent does.
  void runCurrent() => async.flushMicrotasks();

  void advance(int ms) => async.elapse(Duration(milliseconds: ms));

  /// A recheck, once the work due now has run.
  bool recheck(Hello hello) {
    final result = track(hello.recheck());
    runCurrent();
    return result.value!;
  }
}

/// fakeAsync's elapsed time, so a timer that fires mid-elapse reads its own
/// time.
class AsyncClock implements PugClock {
  AsyncClock(this._async);

  final FakeAsync _async;

  @override
  int nowMillis() => _async.elapsed.inMilliseconds;
}

/// A [FakeTransport] that records when each Hello came.
class TimedTransport extends FakeTransport {
  TimedTransport(this._clock);

  final PugClock _clock;
  final List<int> helloTimes = <int>[];

  @override
  Future<HelloResponse> hello(HelloRequest request) {
    helloTimes.add(_clock.nowMillis());
    return super.hello(request);
  }
}

/// A custom transport whose hello throws as an unimplemented stub does.
class StubHelloTransport extends FakeTransport {
  StubHelloTransport(this._clock);

  final PugClock _clock;
  final List<int> helloTimes = <int>[];

  @override
  Future<HelloResponse> hello(HelloRequest request) {
    helloTimes.add(_clock.nowMillis());
    throw UnimplementedError();
  }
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

const PugTransportException unimplemented = PugTransportException(
  'scripted',
  code: 'unimplemented',
);

HelloResponse answer([List<HelloPackage> packages = const []]) =>
    HelloResponse(packages: packages);

HelloPackage entry(
  String name, {
  int minor = 1,
  HelloStatus status = HelloStatus.served,
  String sunset = '',
}) => HelloPackage(name: name, minor: minor, status: status, sunset: sunset);

/// An answer that serves both packages at minor 1.
HelloResponse servingAll() => answer([entry(events), entry(profiles)]);

List<String> everything(CapturingLogger logger) => [
  ...logger.debugs,
  ...logger.warnings,
  ...logger.errors,
];
