import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pug_flutter/pug_flutter.dart';
import 'package:pug_flutter/src/connect_transport.dart';
import 'package:pug_flutter/src/kept_identify_store.dart';

import 'test_support.dart';

const int hour = 3600000;
const int holdRecheckMs = 300000;
const String keptIdentifyKey = '__pug_project_kept_identify__';
const String profileKey = '__pug_project_profile__';
const String deviceIdKey = '__pug_project_device_id__';
const String externalIdKey = '__pug_project_external_id__';
const String keptForNextInit =
    'Pug.destroy kept identify() for the next init().';
const String restoredWaits =
    'Pug identify() from an earlier launch waits for the server.';
const String storedUnreadable =
    'Pug stored identify() could not be read; it was dropped.';
const String parked =
    'Pug batch send failed; it will be retried once CheckCompatibility is '
    'asked again.';

void main() {
  clientTest('asks Hello once state is restored, without blocking calls', (
    rig,
  ) {
    rig.holdNextHello();
    final client = rig.client(maxSize: 1);

    client.track('a');
    rig.runCurrent();

    expect(rig.transport.hellos, hasLength(1));
    // The call returned while Hello was in flight, and its event waits in the
    // queue.
    expect(rig.transport.sends, isEmpty);
    expect(rig.stored(), ['a']);
  });

  clientTest("events wait for Hello's first answer, then go", (rig) {
    final held = rig.holdNextHello();
    final client = rig.client();

    client
      ..track('a')
      ..track('b', options: const TrackOptions(immediate: true));
    rig.advance(hour);
    expect(rig.transport.sends, isEmpty);
    held.complete(servingAll());
    rig.runCurrent();

    expect(rig.transport.sends, [
      ['a', 'b'],
    ]);
  });

  clientTest(
    'consent denied at launch sends no Hello, and opting in asks at once',
    (rig) {
      final client = rig.client(consent: TrackingConsent.denied);

      client.didChangeAppLifecycleState(AppLifecycleState.resumed);
      rig.advance(hour);
      expect(rig.transport.hellos, isEmpty);
      client.optInTracking();
      rig.runCurrent();

      expect(rig.transport.hellos, hasLength(1));
    },
  );

  clientTest('dryRun sends no Hello', (rig) {
    final client = rig.client(dryRun: true);

    client.track('a');
    unawaited(client.identify('user-1'));
    client
      ..optOutTracking()
      ..optInTracking()
      ..didChangeAppLifecycleState(AppLifecycleState.resumed);
    rig.advance(hour);

    expect(rig.transport.hellos, isEmpty);
    // Nor identify: dryRun sends nothing.
    expect(rig.transport.identifyAttempts, isEmpty);
    expect(
      rig.logger.debugs,
      contains('Pug dry run: identify() was not sent.'),
    );
  });

  clientTest(
    'opting out pauses Hello, with no re-check and no foreground ask',
    (rig) {
      rig.answerNextHello(eventsHold());
      final client = rig.client();
      rig.runCurrent();

      client.optOutTracking();
      rig
        ..runCurrent()
        ..advance(hour);
      client.didChangeAppLifecycleState(AppLifecycleState.resumed);
      rig.runCurrent();

      expect(rig.transport.hellos, hasLength(1));
    },
  );

  clientTest('keeps the latest identify while identify holds, and sends it '
      'when the hold ends', (rig) {
    rig.answerNextHello(identifyHolds());
    final client = rig.client();

    final first = track(client.identify('user-1'));
    final second = track(
      client.identify('user-2', traits: const {'plan': 'pro'}),
    );
    rig.runCurrent();
    expect(rig.transport.identifyAttempts, isEmpty);
    // Kept, each call completed at once.
    expect([first.done, second.done], [true, true]);
    // The hold's re-check finds identify served.
    rig.advance(holdRecheckMs);

    final sent = rig.transport.identifyAttempts.single;
    expect(sent.externalId, 'user-2');
    expect(sent.traits['plan']?.value, 'pro');
    expect(sent.anonymousId, isNotNull);
    expect(rig.externalId(), 'user-2');
  });

  clientTest('reset drops a kept identify', (rig) {
    rig.answerNextHello(identifyHolds());
    final client = rig.client();

    unawaited(client.identify('user-1'));
    rig.runCurrent();
    client.reset();
    rig.advance(holdRecheckMs);

    expect(rig.transport.identifyAttempts, isEmpty);
    expect(
      rig.logger.debugs,
      contains(
        'Pug identify() was dropped: reset() ran while it waited for the '
        'server.',
      ),
    );
  });

  clientTest('opting out drops a kept identify', (rig) {
    rig.answerNextHello(identifyHolds());
    final client = rig.client();

    unawaited(client.identify('user-1'));
    rig.runCurrent();
    client
      ..optOutTracking()
      ..optInTracking();
    rig.advance(holdRecheckMs);

    expect(rig.transport.identifyAttempts, isEmpty);
    expect(
      rig.logger.debugs,
      contains(
        'Pug identify() was dropped: tracking consent was denied while it '
        'waited for the server.',
      ),
    );
  });

  clientTest('a kept identify survives destroy', (rig) {
    rig.answerNextHello(identifyHolds());
    final client = rig.client();
    unawaited(client.identify('user-1'));
    rig.runCurrent();
    final anonymousId = readProfile(rig.storage)['anonymousId']! as String;
    final deviceId = rig.storage.getString(deviceIdKey)!;

    final destroyed = track(client.destroy());
    rig.runCurrent();

    expect(destroyed.done, isTrue);
    expect(rig.transport.identifyAttempts, isEmpty);
    expect(rig.keptCalls(), [
      StoredIdentify(
        externalId: 'user-1',
        traits: const {},
        anonymousId: anonymousId,
        deviceId: deviceId,
      ),
    ]);
    expect(rig.logger.debugs, contains(keptForNextInit));

    // The next launch, whose Hello lets identify run.
    rig.answerNextHello(servingAll());
    rig.client();
    rig.runCurrent();

    expect(rig.identifiedIds(), ['user-1']);
    expect(rig.logger.debugs, contains(restoredWaits));
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a kept identify survives a killed process', (rig) {
    rig.answerNextHello(identifyHolds());
    fakeAsync((killed) {
      final client = rig.client(clockOn: killed);
      unawaited(client.identify('user-1'));
      killed.flushMicrotasks();
    });
    // That client's zone never runs again, as a killed process doesn't.
    expect(rig.keptCalls().map((call) => call.externalId), ['user-1']);

    rig.answerNextHello(servingAll());
    rig.client();
    rig.runCurrent();

    expect(rig.identifiedIds(), ['user-1']);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('an unreadable stored identify is dropped', (rig) {
    rig.storage.setString(keptIdentifyKey, 'not json');
    rig.answerNextHello(servingAll());
    rig.client();
    rig.runCurrent();

    expect(rig.storage.getString(keptIdentifyKey), isNull);
    expect(rig.logger.debugs, contains(storedUnreadable));
    expect(rig.transport.identifyAttempts, isEmpty);
  });

  clientTest('destroy keeps the stored identify', (rig) {
    rig.answerNextHello(identifyHolds());
    final client = rig.client();
    unawaited(client.identify('user-1'));
    rig.runCurrent();
    final anonymousId = readProfile(rig.storage)['anonymousId']! as String;
    final deviceId = rig.storage.getString(deviceIdKey)!;

    final destroyed = track(client.destroy());
    rig.runCurrent();

    // On storage it owns, destroy clears the identity and keeps the call.
    expect(destroyed.done, isTrue);
    expect(rig.storage.getString(profileKey), isNull);
    expect(rig.storage.getString(deviceIdKey), isNull);
    expect(rig.storage.getString(externalIdKey), isNull);
    expect(rig.keptCalls(), [
      StoredIdentify(
        externalId: 'user-1',
        traits: const {},
        anonymousId: anonymousId,
        deviceId: deviceId,
      ),
    ]);

    rig.answerNextHello(servingAll());
    rig.client();
    rig.runCurrent();

    final launchId = readProfile(rig.storage)['anonymousId'];
    expect(launchId, isNot(anonymousId));
    expect(rig.storage.getString(deviceIdKey), isNot(deviceId));
    // The call goes with the ids it was made under, and, landed under an id
    // the identity no longer has, links nothing: the launch stays anonymous.
    final sent = rig.transport.identifyAttempts.single;
    expect(
      [sent.externalId, sent.anonymousId, sent.deviceId],
      ['user-1', anonymousId, deviceId],
    );
    expect(readProfile(rig.storage), {'anonymousId': launchId});
    expect(rig.storage.getString(externalIdKey), isNull);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('dryRun leaves a stored identify alone', (rig) {
    rig.storeKeptIdentify();
    final stored = rig.storage.getString(keptIdentifyKey);
    final client = rig.client(dryRun: true);
    rig.runCurrent();

    final destroyed = track(client.destroy());
    rig.runCurrent();

    expect(destroyed.done, isTrue);
    expect(rig.storage.getString(keptIdentifyKey), stored);
    expect(rig.logger.debugs, isNot(contains(restoredWaits)));
  });

  clientTest('reset() removes the stored identify', (rig) {
    rig.answerNextHello(identifyHolds());
    final client = rig.client();
    unawaited(client.identify('user-1'));
    rig.runCurrent();

    client.reset();

    expect(rig.storage.getString(keptIdentifyKey), isNull);
    final destroyed = track(client.destroy());
    rig
      ..runCurrent()
      ..answerNextHello(servingAll())
      ..client()
      ..runCurrent();
    expect(destroyed.done, isTrue);
    expect(rig.transport.identifyAttempts, isEmpty);
  });

  clientTest('reset() in a dryRun launch removes the stored identify', (rig) {
    rig.storeKeptIdentify();
    final client = rig.client(dryRun: true);
    rig.runCurrent();

    client.reset();

    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('an opt-out removes the stored identify', (rig) {
    rig.answerNextHello(identifyHolds());
    final client = rig.client();
    unawaited(client.identify('user-1'));
    rig.runCurrent();

    client.optOutTracking();

    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a recorded denial at start drops the stored identify', (rig) {
    rig
      ..storeKeptIdentify()
      ..storage.setString('__pug_project_consent__', 'denied');
    final client = rig.client(persistConsent: true);
    rig.runCurrent();

    expect(rig.storage.getString(keptIdentifyKey), isNull);
    client.optInTracking();
    rig.runCurrent();
    expect(rig.transport.identifyAttempts, isEmpty);
  });

  clientTest('a denial by default at start drops the stored identify', (rig) {
    rig.storeKeptIdentify();
    final client = rig.client(consent: TrackingConsent.denied);
    rig.runCurrent();

    expect(rig.storage.getString(keptIdentifyKey), isNull);
    client.optInTracking();
    rig.runCurrent();
    expect(rig.transport.identifyAttempts, isEmpty);
  });

  clientTest('a newer identify replaces the stored one', (rig) {
    rig.answerNextHello(identifyHolds());
    final client = rig.client();
    unawaited(client.identify('user-1'));
    unawaited(client.identify('user-2'));
    rig.runCurrent();
    expect(rig.keptCalls().map((call) => call.externalId), ['user-2']);

    // The hold's re-check lets identify run, and user-2 goes. Answered
    // unimplemented, its re-ask fails, so it is kept and stored again.
    rig
      ..answerNextHello(servingAll())
      ..failNextHello('unavailable');
    rig.transport.failNextIdentify.add('unimplemented');
    rig.advance(holdRecheckMs);
    expect(rig.keptCalls().map((call) => call.externalId), ['user-2']);

    // The last answer lets identify run, so a newer call goes at once.
    unawaited(client.identify('user-3'));
    rig.runCurrent();

    expect(rig.identifiedIds(), ['user-2', 'user-3']);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a released client writes no stored identify', (rig) {
    rig.answerNextHello(identifyHolds());
    final released = rig.client();
    unawaited(released.identify('user-1'));
    rig.runCurrent();

    // A replacement on the same storage takes the namespace over.
    rig
      ..answerNextHello(identifyHolds())
      ..client()
      ..runCurrent();
    unawaited(released.identify('user-2'));
    rig.runCurrent();

    expect(rig.keptCalls().map((call) => call.externalId), ['user-1']);
  });

  clientTest('a restored identify made under another anonymous id links '
      'nothing', (rig) {
    rig
      ..storeKeptIdentify(anonymousId: 'anon-0')
      ..answerNextHello(servingAll())
      ..client()
      ..runCurrent();

    final sent = rig.transport.identifyAttempts.single;
    expect(
      [sent.externalId, sent.anonymousId, sent.deviceId],
      ['user-1', 'anon-0', 'device-1'],
    );
    expect(rig.externalId(), isNull);
    expect(
      rig.logger.debugs,
      isNot(
        contains(
          'Pug identify() completed after a reset; identity left cleared.',
        ),
      ),
    );
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a restored identify goes before a newer one', (rig) {
    rig
      ..storeKeptIdentify()
      ..answerNextHello(servingAll());
    final held = rig.transport.holdNextIdentify = Completer<void>();
    final client = rig.client();
    // Made before Hello answers, so it waits behind the restored call.
    unawaited(client.identify('user-2'));
    rig.runCurrent();

    final restored = rig.transport.identifyAttempts.single;
    expect(
      [restored.externalId, restored.anonymousId, restored.deviceId],
      ['user-1', 'anon-1', 'device-1'],
    );
    held.complete();
    rig.runCurrent();

    expect(rig.identifiedIds(), ['user-1', 'user-2']);
    final latest = rig.transport.identifyAttempts.last;
    expect([latest.anonymousId, latest.deviceId], [null, null]);
    expect(rig.externalId(), 'user-2');
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a restored identify answered unimplemented stays first', (rig) {
    rig
      ..storeKeptIdentify()
      ..answerNextHello(servingAll())
      ..failNextHello('unavailable');
    rig.transport.failNextIdentify.add('unimplemented');
    final client = rig.client();
    unawaited(client.identify('user-2'));
    rig.runCurrent();

    // Its re-ask failed, so it is kept, still first, with user-2 behind it.
    expect(rig.keptCalls().map((call) => call.externalId), [
      'user-1',
      'user-2',
    ]);
    expect(rig.logger.errors, isEmpty);

    // Hello settles next on its failure backoff.
    rig.advance(5000);

    expect(rig.identifiedIds(), ['user-1', 'user-1', 'user-2']);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a restored identify cut off by destroy goes again next '
      'launch', (rig) {
    rig
      ..storeKeptIdentify()
      ..answerNextHello(servingAll());
    final held = rig.transport.holdNextIdentify = Completer<void>();
    final client = rig.client();
    rig.runCurrent();
    expect(rig.identifiedIds(), ['user-1']);

    // destroy waits for no identify call.
    final destroyed = track(client.destroy());
    rig.runCurrent();
    expect(destroyed.done, isTrue);
    expect(rig.keptCalls().map((call) => call.externalId), ['user-1']);

    // Its late success changes nothing.
    held.complete();
    rig.runCurrent();
    expect(rig.keptCalls().map((call) => call.externalId), ['user-1']);
    expect(rig.storage.getString(externalIdKey), isNull);

    rig
      ..answerNextHello(servingAll())
      ..client()
      ..runCurrent();
    expect(rig.identifiedIds(), ['user-1', 'user-1']);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a restored identify that fails after destroy stays stored', (
    rig,
  ) {
    rig
      ..storeKeptIdentify()
      ..answerNextHello(servingAll());
    final held = rig.transport.holdNextIdentify = Completer<void>();
    final client = rig.client();
    rig.runCurrent();
    unawaited(client.identify('user-2'));
    rig.runCurrent();

    final destroyed = track(client.destroy());
    rig.runCurrent();
    expect(destroyed.done, isTrue);
    held.completeError(
      const PugTransportException('scripted', code: 'unavailable'),
    );
    rig.runCurrent();

    expect(rig.identifyFailures(), isEmpty);
    expect(rig.keptCalls().map((call) => call.externalId), [
      'user-1',
      'user-2',
    ]);
  });

  clientTest('destroy while the restored identify is in flight sends nothing '
      'more', (rig) {
    rig
      ..storeKeptIdentify()
      ..answerNextHello(servingAll());
    final heldIdentify = rig.transport.holdNextIdentify = Completer<void>();
    final client = rig.client();
    rig.runCurrent();
    unawaited(client.identify('user-2'));
    // A batch held in flight keeps destroy's final flush waiting.
    final heldBatch = rig.transport.holdNextBatch = Completer<void>();
    client.track('a');
    rig.runCurrent();

    final destroyed = track(client.destroy());
    rig.runCurrent();
    expect(destroyed.done, isFalse);
    // user-1 lands while the flush waits.
    heldIdentify.complete();
    rig.runCurrent();
    heldBatch.complete();
    rig.runCurrent();

    expect(destroyed.done, isTrue);
    expect(rig.identifiedIds(), ['user-1']);
    expect(rig.keptCalls().map((call) => call.externalId), [
      'user-1',
      'user-2',
    ]);
    expect(rig.logger.debugs, contains(keptForNextInit));

    rig
      ..answerNextHello(servingAll())
      ..client()
      ..runCurrent();
    expect(rig.identifiedIds(), ['user-1', 'user-1', 'user-2']);
    final latest = rig.transport.identifyAttempts.last;
    expect([latest.anonymousId, latest.deviceId], [null, null]);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('opting in during destroy sends no identify', (rig) {
    rig.answerNextHello(identifyHolds());
    final client = rig.client();
    unawaited(client.identify('user-1'));
    final heldBatch = rig.transport.holdNextBatch = Completer<void>();
    client.track('a');
    rig.runCurrent();

    final destroyed = track(client.destroy());
    rig.runCurrent();
    // Opting in asks Hello again, and its answer lets identify run.
    rig.answerNextHello(servingAll());
    client.optInTracking();
    rig.runCurrent();
    heldBatch.complete();
    rig.runCurrent();

    expect(destroyed.done, isTrue);
    expect(rig.transport.identifyAttempts, isEmpty);
    expect(rig.keptCalls().map((call) => call.externalId), ['user-1']);
    expect(rig.logger.debugs, contains(keptForNextInit));
  });

  test(
    'a latest identify answered after destroy writes no stored identify',
    () {
      for (final failure in <String?>[null, 'unimplemented']) {
        final answer = failure ?? 'success';
        fakeAsync((async) {
          final rig = ClientRig(async)..answerNextHello(servingAll());
          final destroyed = rig.client();
          rig.runCurrent();
          final inFlight = rig.transport.holdNextIdentify = Completer<void>();
          unawaited(destroyed.identify('user-1'));
          rig.runCurrent();
          // An hour on, the next event refreshes the answer, which now holds
          // identify, so the next call is kept behind the one in flight.
          rig
            ..advance(hour)
            ..answerNextHello(identifyHolds());
          destroyed.track('a');
          rig.runCurrent();
          unawaited(destroyed.identify('user-2'));
          rig.runCurrent();
          expect(rig.keptCalls().map((call) => call.externalId), [
            'user-2',
          ], reason: answer);
          final teardown = track(destroyed.destroy());
          rig.runCurrent();
          expect(teardown.done, isTrue, reason: answer);

          // A newer client on the same storage keeps a call of its own.
          rig.answerNextHello(identifyHolds());
          final next = rig.client();
          unawaited(next.identify('user-3'));
          rig.runCurrent();
          final written = rig.storage.getString(keptIdentifyKey);
          expect(written, isNotNull, reason: answer);

          if (failure == null) {
            inFlight.complete();
          } else {
            inFlight.completeError(
              PugTransportException('scripted', code: failure),
            );
          }
          rig.runCurrent();

          expect(
            rig.storage.getString(keptIdentifyKey),
            written,
            reason: answer,
          );
          expect(rig.identifyFailures(), isEmpty, reason: answer);
        });
      }
    },
  );

  clientTest('the call behind a restored identify goes without the anonymous '
      'id it landed with', (rig) {
    // Both were made under anon-1, which destroy() then cleared.
    rig
      ..storeKeptIdentify(externalIds: ['user-1', 'user-2'])
      ..storage.remove(profileKey)
      ..answerNextHello(servingAll())
      ..client()
      ..runCurrent();

    expect(rig.identifiedIds(), ['user-1', 'user-2']);
    final restored = rig.transport.identifyAttempts.first;
    expect([restored.anonymousId, restored.deviceId], ['anon-1', 'device-1']);
    final latest = rig.transport.identifyAttempts.last;
    expect([latest.anonymousId, latest.deviceId], [null, null]);
    // Neither links, and no reset ran.
    expect(rig.externalId(), isNull);
    expect(
      rig.logger.debugs,
      isNot(
        contains(
          'Pug identify() completed after a reset; identity left cleared.',
        ),
      ),
    );
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a call kept after an identify landed goes without its anonymous '
      'id after destroy', (rig) {
    final client = landThenKeep(rig, rig.async);
    expect(rig.keptCalls().single.anonymousId, isNotEmpty);

    final destroyed = track(client.destroy());
    rig.runCurrent();

    // Clearing the identity loses the record that user-1 landed under its id.
    expect(destroyed.done, isTrue);
    expect(rig.keptCalls(), [
      const StoredIdentify(
        externalId: 'user-2',
        traits: {},
        anonymousId: '',
        deviceId: '',
      ),
    ]);
    rig
      ..answerNextHello(servingAll())
      ..client()
      ..runCurrent();
    final sent = rig.transport.identifyAttempts.last;
    expect(
      [sent.externalId, sent.anonymousId, sent.deviceId],
      ['user-2', null, null],
    );
    expect(rig.externalId(), isNull);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a call kept after an identify landed goes without its anonymous '
      'id after a killed process', (rig) {
    fakeAsync((killed) => landThenKeep(rig, killed));
    // The identity still tells that user-1 landed, so the call keeps its id.
    final anonymousId = readProfile(rig.storage)['anonymousId'];
    expect(rig.keptCalls().single.anonymousId, anonymousId);

    rig
      ..answerNextHello(servingAll())
      ..client()
      ..runCurrent();
    final sent = rig.transport.identifyAttempts.last;
    expect(
      [sent.externalId, sent.anonymousId, sent.deviceId],
      ['user-2', null, null],
    );
    expect(rig.externalId(), 'user-2');
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a second stored identify answered unimplemented after destroy '
      'is kept', (rig) {
    // Both were made under anon-1, which destroy() then cleared.
    rig
      ..storeKeptIdentify(externalIds: ['user-1', 'user-2'])
      ..storage.remove(profileKey)
      ..answerNextHello(servingAll());
    final held = rig.transport.holdNextIdentify = Completer<void>();
    rig
      ..client()
      ..runCurrent();
    // user-1 lands; user-2 is then answered unimplemented, and its re-ask
    // fails.
    rig.transport.failNextIdentify.add('unimplemented');
    rig.failNextHello('unavailable');
    held.complete();
    rig.runCurrent();

    expect(rig.identifiedIds(), ['user-1', 'user-2']);
    expect(rig.keptCalls().map((call) => call.externalId), ['user-2']);
    expect(
      rig.logger.debugs,
      isNot(
        contains(
          'Pug identify() finished after the identity was reset; it was not '
          'applied.',
        ),
      ),
    );

    // Hello settles next on its failure backoff, and user-2 goes again.
    rig.advance(5000);

    expect(rig.identifiedIds(), ['user-1', 'user-2', 'user-2']);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a restored identify in flight during reset() is not applied', (
    rig,
  ) {
    rig
      ..storeKeptIdentify()
      ..answerNextHello(servingAll());
    final held = rig.transport.holdNextIdentify = Completer<void>();
    final client = rig.client();
    rig.runCurrent();

    client.reset();
    held.complete();
    rig.runCurrent();

    expect(rig.identifiedIds(), ['user-1']);
    expect(rig.storage.getString(externalIdKey), isNull);
    expect(
      rig.logger.debugs,
      containsAll([
        'Pug identify() was dropped: reset() ran while it waited for the '
            'server.',
        'Pug identify() completed after a reset; identity left cleared.',
      ]),
    );
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('stored identifies link after a killed process', (rig) {
    // Both were made under anon-1, which the identity still has.
    rig
      ..storeKeptIdentify(externalIds: ['user-1', 'user-2'])
      ..answerNextHello(servingAll());
    final first = rig.transport.holdNextIdentify = Completer<void>();
    rig
      ..client()
      ..runCurrent();
    final second = rig.transport.holdNextIdentify = Completer<void>();
    first.complete();
    rig.runCurrent();

    // The restored call linked, so the next goes without the anonymous id.
    expect(rig.externalId(), 'user-1');
    expect(rig.transport.identifyAttempts.last.anonymousId, isNull);
    second.complete();
    rig.runCurrent();

    expect(rig.identifiedIds(), ['user-1', 'user-2']);
    expect(rig.externalId(), 'user-2');
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a second stored identify in flight during reset() is not '
      'applied', (rig) {
    rig
      ..storeKeptIdentify(externalIds: ['user-1', 'user-2'])
      ..answerNextHello(servingAll());
    final first = rig.transport.holdNextIdentify = Completer<void>();
    final client = rig.client();
    rig.runCurrent();
    final second = rig.transport.holdNextIdentify = Completer<void>();
    first.complete();
    rig.runCurrent();

    client.reset();
    second.complete();
    rig.runCurrent();

    expect(rig.identifiedIds(), ['user-1', 'user-2']);
    expect(rig.storage.getString(externalIdKey), isNull);
    expect(
      rig.logger.debugs,
      contains(
        'Pug identify() completed after a reset; identity left cleared.',
      ),
    );
  });

  clientTest('an identify made before start() waits behind a restored one', (
    rig,
  ) {
    rig
      ..storeKeptIdentify(externalIds: ['user-1', 'user-k'])
      ..answerNextHello(servingAll());
    final client = rig.client(start: false);
    unawaited(client.identify('user-2'));
    rig.runCurrent();
    expect(rig.keptCalls().map((call) => call.externalId), [
      'user-1',
      'user-k',
    ]);

    unawaited(client.start());
    rig.runCurrent();

    expect(rig.identifiedIds(), ['user-1', 'user-2']);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a second start() leaves a restored identify in flight alone', (
    rig,
  ) {
    rig
      ..storeKeptIdentify()
      ..answerNextHello(servingAll());
    final held = rig.transport.holdNextIdentify = Completer<void>();
    final client = rig.client();
    rig.runCurrent();
    unawaited(client.identify('user-2'));
    rig.runCurrent();

    unawaited(client.start());
    rig.runCurrent();
    held.complete();
    rig.runCurrent();

    expect(rig.identifiedIds(), ['user-1', 'user-2']);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('reset() drops a restored identify', (rig) {
    rig
      ..storeKeptIdentify()
      ..answerNextHello(identifyHolds());
    final client = rig.client();
    rig.runCurrent();

    client.reset();
    rig.advance(holdRecheckMs);

    expect(rig.transport.identifyAttempts, isEmpty);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
    expect(
      rig.logger.debugs,
      contains(
        'Pug identify() was dropped: reset() ran while it waited for the '
        'server.',
      ),
    );
  });

  clientTest('an opt-out drops a restored identify', (rig) {
    rig
      ..storeKeptIdentify()
      ..answerNextHello(identifyHolds());
    final client = rig.client();
    rig.runCurrent();

    // Opting back in asks Hello again, on a server that now takes identify.
    client
      ..optOutTracking()
      ..optInTracking();
    rig.advance(holdRecheckMs);

    expect(rig.transport.identifyAttempts, isEmpty);
    expect(rig.storage.getString(keptIdentifyKey), isNull);
    expect(
      rig.logger.debugs,
      contains(
        'Pug identify() was dropped: tracking consent was denied while it '
        'waited for the server.',
      ),
    );
  });

  clientTest('a restored identify whose send fails is dropped, and the newer '
      'call goes', (rig) {
    rig.storeKeptIdentify();
    final hello = rig.holdNextHello();
    final client = rig.client();
    unawaited(client.identify('user-2'));
    rig.runCurrent();
    rig.transport.failNextIdentify.add('unavailable');

    // Hello lets identify run: user-1 goes and fails, which settles it.
    hello.complete(servingAll());
    rig.runCurrent();

    expect(rig.identifyFailures(), hasLength(1));
    expect(rig.identifiedIds(), ['user-1', 'user-2']);
    // Nothing linked anon-1, so user-2 carries it.
    expect(rig.transport.identifyAttempts.last.anonymousId, 'anon-1');
    expect(rig.externalId(), 'user-2');
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a restored identify answered unimplemented whose re-ask lets it '
      'run is dropped, and the newer call goes', (rig) {
    rig.storeKeptIdentify();
    final hello = rig.holdNextHello();
    final client = rig.client();
    unawaited(client.identify('user-2'));
    rig.runCurrent();
    rig.transport.failNextIdentify.add('unimplemented');

    // Hello lets identify run: user-1 goes, is answered unimplemented, and the
    // re-ask's fresh answer still lets identify run.
    hello.complete(servingAll());
    rig.runCurrent();

    expect(rig.transport.hellos, hasLength(2));
    expect(rig.identifyFailures(), hasLength(1));
    expect(rig.identifiedIds(), ['user-1', 'user-2']);
    expect(rig.externalId(), 'user-2');
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest('a newer identify replaces the second call an earlier launch '
      'kept', (rig) {
    rig.storeKeptIdentify(externalIds: ['user-1', 'user-k']);
    final hello = rig.holdNextHello();
    final client = rig.client();
    unawaited(client.identify('user-2'));
    rig.runCurrent();
    // The newest call takes the second place; the first stays first.
    expect(rig.keptCalls().map((call) => call.externalId), [
      'user-1',
      'user-2',
    ]);

    hello.complete(servingAll());
    rig.runCurrent();

    expect(rig.identifiedIds(), ['user-1', 'user-2']);
    expect(rig.externalId(), 'user-2');
    expect(rig.storage.getString(keptIdentifyKey), isNull);
  });

  clientTest(
    'an identify answered unimplemented is kept when the re-ask holds',
    (rig) {
      final client = rig.client();
      rig.runCurrent();
      rig.transport.failNextIdentify.add('unimplemented');
      rig.answerNextHello(identifyHolds());

      final call = track(client.identify('user-1'));
      rig.runCurrent();
      expect(rig.transport.identifyAttempts, hasLength(1));
      // Kept, the call completed without failing; the hold is the gate's to
      // log.
      expect(call.done, isTrue);
      expect(rig.identifyFailures(), isEmpty);
      rig.advance(holdRecheckMs);

      expect(rig.transport.identifyAttempts, hasLength(2));
      expect(rig.externalId(), 'user-1');
    },
  );

  clientTest('an identify answered unimplemented whose re-ask fails is kept', (
    rig,
  ) {
    final client = rig.client();
    rig.runCurrent();
    rig.transport.failNextIdentify.add('unimplemented');
    rig.failNextHello('unavailable');

    final call = track(client.identify('user-1'));
    rig.runCurrent();
    expect(rig.transport.identifyAttempts, hasLength(1));
    expect(call.done, isTrue);
    expect(rig.logger.errors, isEmpty);
    // No fresh answer decides nothing: it goes again once Hello next
    // settles, on its failure backoff.
    rig.advance(5000);

    expect(rig.transport.identifyAttempts, hasLength(2));
    expect(rig.externalId(), 'user-1');
  });

  clientTest(
    'an identify answered unimplemented gives way to a newer identify',
    (rig) {
      final client = rig.client();
      rig.runCurrent();
      rig.transport.failNextIdentify.add('unimplemented');
      final held = rig.holdNextHello();

      final first = track(client.identify('user-1'));
      rig.runCurrent();
      // The re-ask is in flight, on an answer that still lets identify run:
      // the newer call goes out.
      final second = track(client.identify('user-2'));
      rig.runCurrent();
      held.complete(identifyHolds());
      rig.advance(holdRecheckMs);

      // The older call is never sent after the newer one, and giving way is
      // no failure.
      expect(rig.identifiedIds(), ['user-1', 'user-2']);
      expect(rig.externalId(), 'user-2');
      expect([first.done, second.done], [true, true]);
      expect(rig.identifyFailures(), isEmpty);
    },
  );

  clientTest('a reset during the re-ask of an identify answered unimplemented '
      'drops it', (rig) {
    final client = rig.client();
    rig.runCurrent();
    rig.transport.failNextIdentify.add('unimplemented');
    final held = rig.holdNextHello();

    unawaited(client.identify('user-1'));
    rig.runCurrent();
    client.reset();
    rig.runCurrent();
    held.complete(identifyHolds());
    rig.advance(holdRecheckMs);

    expect(rig.transport.identifyAttempts, hasLength(1));
    expect(
      rig.logger.debugs,
      contains(
        'Pug identify() finished after the identity was reset; it was not '
        'applied.',
      ),
    );
  });

  clientTest('an opt-out during the re-ask of an identify answered '
      'unimplemented drops it', (rig) {
    final client = rig.client();
    rig.runCurrent();
    rig.transport.failNextIdentify.add('unimplemented');
    final held = rig.holdNextHello();

    unawaited(client.identify('user-1'));
    rig.runCurrent();
    // Consent leaves, and comes back, while the server is asked again.
    client
      ..optOutTracking()
      ..optInTracking();
    held.complete(identifyHolds());
    rig
      ..runCurrent()
      ..advance(holdRecheckMs);

    expect(rig.transport.identifyAttempts, hasLength(1));
    expect(
      rig.logger.debugs,
      contains(
        'Pug identify() finished after tracking consent was denied; it was '
        'not applied.',
      ),
    );
  });

  clientTest('a kept identify gives way to a newer one that goes out', (rig) {
    final client = rig.client();
    rig.runCurrent();
    rig.transport.failNextIdentify.add('unimplemented');
    rig.failNextHello('unavailable');

    unawaited(client.identify('user-1'));
    rig.runCurrent();
    // Kept with no fresh answer; the last answer still lets identify run, so
    // the next call goes out.
    unawaited(client.identify('user-2'));
    rig
      ..runCurrent()
      ..advance(5000);

    expect(rig.identifiedIds(), ['user-1', 'user-2']);
    expect(rig.externalId(), 'user-2');
    expect(rig.logger.errors, isEmpty);
  });

  clientTest('a kept identify goes once, however often Hello settles after', (
    rig,
  ) {
    rig.answerNextHello(identifyHolds());
    final client = rig.client();
    unawaited(client.identify('user-1'));
    rig
      ..runCurrent()
      ..advance(holdRecheckMs);
    expect(rig.transport.identifyAttempts, hasLength(1));

    // An hour on, the next event refreshes the answer, and Hello settles
    // again.
    rig.advance(hour);
    client.track('a');
    rig.runCurrent();

    expect(rig.transport.hellos, hasLength(3));
    expect(rig.transport.identifyAttempts, hasLength(1));
  });

  clientTest('an identify answered unimplemented while identify still runs '
      'fails, as before', (rig) {
    final client = rig.client();
    rig.runCurrent();
    rig.transport.failNextIdentify.add('unimplemented');

    Object? failure;
    unawaited(
      client.identify('user-1').catchError((Object error) {
        failure = error;
      }),
    );
    rig.runCurrent();

    // The re-ask finds identify still served: the server refused this call.
    expect(rig.transport.hellos, hasLength(2));
    expect(
      failure,
      isA<PugTransportException>().having(
        (error) => error.code,
        'code',
        'unimplemented',
      ),
    );
    expect(rig.externalId(), isNull);
  });

  clientTest('a batch answered unimplemented whose re-ask fails is kept', (
    rig,
  ) {
    final client = rig.client(maxSize: 1);
    rig.runCurrent();
    rig.transport.failEveryBatch = 'unimplemented';
    for (var i = 0; i < 7; i += 1) {
      rig.failNextHello('unavailable');
    }

    client.track('a');
    rig.advance(105000);

    // The batch goes again each time Hello settles, never at once. Each round
    // counts two failed asks, the scheduled one and the immediate re-ask, so
    // the gaps grow fourfold: 5 s, 20 s, 80 s.
    expect(rig.transport.batchTimes, [0, 5000, 25000, 105000]);
    expect(rig.stored(), ['a']);
    expect(rig.logger.errors, isEmpty);
    expect(rig.logger.warnings, [parked, parked, parked, parked]);
  });

  clientTest('a batch answered unimplemented while destroy drains is kept for '
      'the next launch', (rig) {
    final client = rig.client();
    rig.runCurrent();
    rig.transport.failNextBatch.add('unimplemented');
    client.track('a');
    rig.runCurrent();

    final destroyed = track(client.destroy());
    rig.runCurrent();

    // Destroy asks Hello nothing more, so the re-ask brings no answer and the
    // batch stays.
    expect(destroyed.done, isTrue);
    expect(rig.transport.hellos, hasLength(1));
    expect(rig.stored(), ['a']);
  });

  clientTest('destroy before the first answer keeps events on disk', (rig) {
    final client = rig.client();
    client.track('a');

    final destroyed = track(client.destroy());
    rig.runCurrent();

    // destroy ignores the answer in flight, so nothing decides the final
    // flush: the events wait.
    expect(destroyed.done, isTrue);
    expect(rig.transport.sends, isEmpty);
    expect(rig.stored(), ['a']);
  });

  clientTest('destroy during a re-ask whose Hello hangs does not wait for it', (
    rig,
  ) {
    final client = rig.client();
    rig.runCurrent();
    rig.transport.failNextBatch.add('unimplemented');
    rig.holdNextHello();
    client.track('a');
    unawaited(client.flush());
    rig.runCurrent();
    expect(rig.transport.hellos, hasLength(2));

    final destroyed = track(client.destroy());
    rig.runCurrent();

    // Destroy ends the hanging ask: the re-ask brings no answer, and the
    // batch stays for the next launch.
    expect(destroyed.done, isTrue);
    expect(rig.stored(), ['a']);
  });

  clientTest('destroy while events hold keeps them stored and does not wait '
      'for Hello', (rig) {
    final held = rig.holdNextHello();
    final client = rig.client();
    client.track('a');
    rig.runCurrent();

    final destroyed = track(client.destroy());
    rig.runCurrent();
    expect(destroyed.done, isTrue);
    expect(rig.stored(), ['a']);
    expect(rig.transport.sends, isEmpty);
    held.complete(servingAll());

    // The next launch sends them.
    rig
      ..client()
      ..runCurrent();
    expect(rig.transport.sends, [
      ['a'],
    ]);
  });

  clientTest('destroy keeps a held queue and purges a running one', (rig) {
    // Held: the events wait on the device, and nothing says they were
    // discarded.
    rig.answerNextHello(eventsHold());
    final held = rig.client();
    rig.runCurrent();
    held.track('a');
    final first = track(held.destroy());
    rig.runCurrent();
    expect(first.done, isTrue);
    expect(rig.stored(), ['a']);
    expect(rig.logger.warnings, isEmpty);
    expect(
      rig.logger.debugs,
      contains(
        'Pug.destroy kept 1 queued event(s) the server cannot take yet; they '
        'wait for the next init().',
      ),
    );

    // Running: the final flush sends what it can, and the rest is purged as
    // before.
    final running = rig.client();
    rig.runCurrent();
    expect(rig.transport.sends, [
      ['a'],
    ]);
    rig.transport.failEveryBatch = 'unavailable';
    running.track('b');
    final second = track(running.destroy());
    rig.runCurrent();

    expect(second.done, isTrue);
    expect(rig.stored(), isEmpty);
    expect(
      rig.logger.warnings,
      contains(
        'Pug.destroy discarded 1 undelivered event(s) that could not be '
        'flushed.',
      ),
    );
  });

  clientTest('after destroy, nothing is asked or sent, however long time '
      'runs', (rig) {
    final client = rig.client();
    // Hello answers first, so events run: one batch goes, and stays in
    // flight.
    rig.runCurrent();
    final inFlight = rig.transport.holdNextBatch = Completer<void>();
    client.track('a');
    unawaited(client.flush());
    rig.runCurrent();
    // An hour on, the next event refreshes the answer, which now holds
    // events: the re-check falls due 5 minutes on.
    rig
      ..advance(hour)
      ..answerNextHello(eventsHold());
    client.track('b');
    rig.runCurrent();
    expect(rig.transport.hellos, hasLength(2));
    expect(rig.transport.sends, hasLength(1));

    // Destroyed 5 s before the re-check, so it falls due while destroy waits
    // for the batch in flight.
    rig.advance(holdRecheckMs - 5000);
    final destroyed = track(client.destroy());
    rig.advance(10000);
    expect(destroyed.done, isFalse);
    // The call finishes, failing as a dropped connection does.
    inFlight.completeError(
      const PugTransportException('scripted', code: 'unavailable'),
    );
    rig.runCurrent();
    expect(destroyed.done, isTrue);
    // Past the hourly refresh and the longest backoff.
    rig.advance(2 * hour);

    expect(rig.transport.hellos, hasLength(2));
    expect(rig.transport.sends, hasLength(1));
    expect(rig.transport.identifyAttempts, isEmpty);
  });

  clientTest('destroy with nothing queued logs no hold', (rig) {
    rig.answerNextHello(eventsHold());
    final client = rig.client();
    rig.runCurrent();

    final destroyed = track(client.destroy());
    rig.runCurrent();

    // The gate is consulted only with events to send or keep.
    expect(destroyed.done, isTrue);
    expect(rig.logger.errors, isEmpty);
  });

  clientTest('opting in after destroy asks Hello nothing', (rig) {
    final client = rig.client();
    rig.runCurrent();
    final destroyed = track(client.destroy());
    rig.runCurrent();
    expect(destroyed.done, isTrue);

    client
      ..optOutTracking()
      ..optInTracking();
    rig.advance(hour);

    expect(rig.transport.hellos, hasLength(1));
  });

  clientTest('a kept identify that fails when it goes out is logged', (rig) {
    rig.answerNextHello(identifyHolds());
    final client = rig.client();
    unawaited(client.identify('user-1'));
    rig.runCurrent();
    rig.transport.failNextIdentify.add('unavailable');

    // The hold's re-check finds identify served, and the kept call goes.
    rig.advance(holdRecheckMs);

    expect(rig.transport.identifyAttempts, hasLength(1));
    expect(rig.identifyFailures(), ['Pug identify failed.']);
    expect(rig.externalId(), isNull);
  });

  clientTest(
    'prints each hold once with the default logger, never with a custom one',
    (rig) {
      final printed = <String>[];
      final original = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        printed.add(message ?? '');
      };
      try {
        rig.answerNextHello(eventsHold());
        final quiet = rig.client(logger: const NoopPugLogger());
        rig.runCurrent();
        quiet
          ..track('a')
          ..track('b');
        rig.runCurrent();
        expect(printed, [
          '[Pug][error] holding events: this server has sdk.events.v1 turned '
              'off. https://compat.pugs.dev/#sdk.events.v1',
        ]);

        rig.answerNextHello(eventsHold());
        final custom = rig.client(storage: MemoryPugStorage());
        rig.runCurrent();
        custom.track('a');
        rig.runCurrent();
        expect(printed, hasLength(1));
        expect(rig.logger.errors, hasLength(1));
      } finally {
        debugPrint = original;
      }
    },
  );

  clientTest('coming to the foreground re-asks a hold', (rig) {
    rig.answerNextHello(eventsHold());
    final client = rig.client();
    rig.runCurrent();
    expect(rig.transport.hellos, hasLength(1));

    client.didChangeAppLifecycleState(AppLifecycleState.resumed);
    rig.runCurrent();

    expect(rig.transport.hellos, hasLength(2));
  });

  clientTest(
    'going to the background while events hold still stores the queue',
    (rig) {
      rig.holdNextHello();
      final client = rig.client();

      client.track('a');
      rig.runCurrent();
      client.didChangeAppLifecycleState(AppLifecycleState.paused);
      rig.runCurrent();

      // The background flush settles at once without sending, and the queue
      // stays stored.
      expect(rig.transport.sends, isEmpty);
      expect(rig.stored(), ['a']);
    },
  );

  // Pug.flush() runs PugClient.flushAll().
  clientTest('flush() leaves a parked batch parked', (rig) {
    final client = rig.client();
    rig.runCurrent();
    rig.transport.failNextBatch.add('unimplemented');
    rig.failNextHello('unavailable');
    client.track('a');
    unawaited(client.flush());
    rig.runCurrent();
    // Sent, answered unimplemented, and re-asked with no answer: parked.
    expect(rig.transport.sends, [
      ['a'],
    ]);

    // What Pug.flush() calls, however often: the batch waits for the gate.
    unawaited(client.flushAll());
    unawaited(client.flushAll());
    rig.runCurrent();
    expect(rig.transport.sends, [
      ['a'],
    ]);
    // The gate's next settle, its 5 s retry, sends it.
    rig.advance(5000);

    expect(rig.transport.sends, [
      ['a'],
      ['a'],
    ]);
  });

  clientTest('going to the background sends a parked batch', (rig) {
    final client = rig.client();
    rig.runCurrent();
    rig.transport.failNextBatch.add('unimplemented');
    rig.failNextHello('unavailable');
    client.track('a');
    unawaited(client.flush());
    rig.runCurrent();
    expect(rig.transport.sends, [
      ['a'],
    ]);

    client.didChangeAppLifecycleState(AppLifecycleState.paused);
    rig.runCurrent();

    expect(rig.transport.sends, [
      ['a'],
      ['a'],
    ]);
    expect(rig.stored(), isEmpty);
  });
}

/// A client test, run under fakeAsync on a [ClientRig] of its own.
void clientTest(String name, void Function(ClientRig rig) body) {
  test(name, () => fakeAsync((async) => body(ClientRig(async))));
}

/// user-1 lands under a new client's anonymous id. An hour on, the next event
/// refreshes Hello's answer, which now holds identify, so identify('user-2')
/// is kept. The client runs on [async]'s clock.
PugClient landThenKeep(ClientRig rig, FakeAsync async) {
  rig.answerNextHello(servingAll());
  final client = rig.client(clockOn: async);
  async.flushMicrotasks();
  unawaited(client.identify('user-1'));
  async.flushMicrotasks();
  rig.answerNextHello(identifyHolds());
  async.elapse(const Duration(milliseconds: hour));
  client.track('a');
  async.flushMicrotasks();
  unawaited(client.identify('user-2'));
  async.flushMicrotasks();
  return client;
}

/// One client test's transport, storage and logger, on fakeAsync's clock.
class ClientRig {
  ClientRig(this.async) : transport = ClientTransport(AsyncClock(async));

  final FakeAsync async;
  final ClientTransport transport;
  final MemoryPugStorage storage = MemoryPugStorage();
  final CapturingLogger logger = CapturingLogger();

  /// One id sequence for every client the rig builds, so two clients on one
  /// storage never mint the same id, as two launches don't.
  final SequenceIds ids = SequenceIds();

  /// A client, started unless [start] is false, its random fixed so Hello's
  /// delays have no jitter.
  ///
  /// With [clockOn], it runs on that clock: a test that then leaves that
  /// fakeAsync zone never runs the client again, as a killed process.
  PugClient client({
    int maxSize = 10,
    bool dryRun = false,
    TrackingConsent consent = TrackingConsent.granted,
    PugLogger? logger,
    MemoryPugStorage? storage,
    Random? random,
    FakeAsync? clockOn,
    bool persistConsent = false,
    bool start = true,
  }) {
    final client = PugClient(
      projectId: 'project',
      options: PugOptions(
        apiKey: 'key',
        transport: transport,
        storage: storage ?? this.storage,
        logger: logger ?? this.logger,
        autoPropertyProvider: const PugStaticAutoPropertyProvider({}),
        autoTrack: false,
        autoPageViews: false,
        autoInstallEvents: false,
        dryRun: dryRun,
        trackingConsent: TrackingConsentConfig(
          defaultConsent: consent,
          persist: persistConsent,
        ),
        batch: BatchConfig(maxSize: maxSize),
      ),
      clock: AsyncClock(clockOn ?? async, 1760000000000),
      idGenerator: ids,
      random: random ?? FixedRandom(),
    );
    if (start) {
      unawaited(client.start());
    }
    return client;
  }

  /// The identify() calls stored for a later launch.
  List<StoredIdentify> keptCalls() => _keptStore.load();

  /// Stores one call an earlier launch kept per id in [externalIds], each with
  /// no traits, made under [anonymousId] with device id `device-1`, and puts
  /// the profile on `anon-1`.
  void storeKeptIdentify({
    String anonymousId = 'anon-1',
    List<String> externalIds = const ['user-1'],
  }) {
    storage.setString(profileKey, '{"anonymousId":"anon-1"}');
    _keptStore.save([
      for (final externalId in externalIds)
        StoredIdentify(
          externalId: externalId,
          traits: const {},
          anonymousId: anonymousId,
          deviceId: 'device-1',
        ),
    ]);
  }

  KeptIdentifyStore get _keptStore => KeptIdentifyStore(
    storage: storage,
    key: keptIdentifyKey,
    logger: const NoopPugLogger(),
  );

  void answerNextHello(HelloResponse response) =>
      transport.helloAnswers.add(() => response);

  void failNextHello(String code) => transport.helloAnswers.add(
    () => throw PugTransportException('scripted', code: code),
  );

  /// Holds the next ask until the test completes what this returns.
  Completer<HelloResponse> holdNextHello() {
    final held = Completer<HelloResponse>();
    transport.helloAnswers.add(() => held.future);
    return held;
  }

  /// The kinds stored in the queue.
  List<String> stored() => readQueueKinds(storage);

  String? externalId() => readProfile(storage)['externalId'] as String?;

  /// What a kept identify that failed later logs.
  List<String> identifyFailures() => [
    for (final line in logger.errors)
      if (line.startsWith('Pug identify failed')) line,
  ];

  List<String> identifiedIds() => [
    for (final request in transport.identifyAttempts) request.externalId,
  ];

  void runCurrent() => async.flushMicrotasks();

  void advance(int ms) => async.elapse(Duration(milliseconds: ms));
}

/// A [FakeTransport] that records every attempt, failed ones included, and
/// when each came, and fails the ones a test scripts.
class ClientTransport extends FakeTransport {
  ClientTransport(this._clock);

  final PugClock _clock;
  final List<int> batchTimes = <int>[];

  /// The kinds of every batch sent.
  final List<List<String>> sends = <List<String>>[];

  /// Every identify sent.
  final List<IdentifyRequest> identifyAttempts = <IdentifyRequest>[];

  final List<String> failNextBatch = <String>[];

  /// Once [failNextBatch] is spent, every batch fails with this, when set.
  String? failEveryBatch;

  final List<String> failNextIdentify = <String>[];

  /// Holds the next identify until the test completes it. A held call fails
  /// as [failNextIdentify] scripted when it was sent.
  Completer<void>? holdNextIdentify;

  /// Holds the next batch until the test completes it.
  Completer<void>? holdNextBatch;

  @override
  Future<void> sendBatch(List<Event> events) async {
    sends.add([for (final event in events) event.kind]);
    batchTimes.add(_clock.nowMillis());
    final hold = holdNextBatch;
    if (hold != null) {
      holdNextBatch = null;
      await hold.future;
    }
    _fail(
      failNextBatch.isNotEmpty ? failNextBatch.removeAt(0) : failEveryBatch,
    );
    await super.sendBatch(events);
  }

  @override
  Future<void> identify(IdentifyRequest request) async {
    identifyAttempts.add(request);
    final failure =
        failNextIdentify.isNotEmpty ? failNextIdentify.removeAt(0) : null;
    final hold = holdNextIdentify;
    if (hold != null) {
      holdNextIdentify = null;
      await hold.future;
    }
    _fail(failure);
    await super.identify(request);
  }

  void _fail(String? code) {
    if (code != null) {
      throw PugTransportException(
        'scripted',
        code: code,
        permanent: isPermanentConnectCode(code),
      );
    }
  }
}

HelloResponse answer(List<HelloPackage> packages) =>
    HelloResponse(packages: packages);

HelloPackage served(String name) =>
    HelloPackage(name: name, minor: 1, status: HelloStatus.served);

/// Serves both packages.
HelloResponse servingAll() =>
    answer([served('sdk.events.v1'), served('sdk.profiles.v1')]);

/// Doesn't list profiles, so identify holds.
HelloResponse identifyHolds() => answer([served('sdk.events.v1')]);

/// Turns events off, so they hold.
HelloResponse eventsHold() => answer([
  const HelloPackage(
    name: 'sdk.events.v1',
    minor: 1,
    status: HelloStatus.disabled,
  ),
  served('sdk.profiles.v1'),
]);
