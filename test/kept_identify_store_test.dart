import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pug_flutter/pug_flutter.dart';
import 'package:pug_flutter/src/kept_identify_store.dart';

import 'test_doubles.dart';

const _key = '__pug_project_kept_identify__';
const _unreadable = 'Pug stored identify() could not be read; it was dropped.';
const _call =
    '{"externalId":"user-1","traits":{},"anonymousId":"anon-1",'
    '"deviceId":"device-1"}';

StoredIdentify _stored(String externalId, Map<String, PropertyValue> traits) =>
    StoredIdentify(
      externalId: externalId,
      traits: traits,
      anonymousId: 'anon-1',
      deviceId: 'device-1',
    );

void main() {
  test('kept calls round trip through storage', () {
    final storage = MemoryPugStorage();
    final logger = CapturingLogger();
    final store = KeptIdentifyStore(
      storage: storage,
      key: _key,
      logger: logger,
    );
    final traits = {
      'name': PropertyValue.string('Ren${String.fromCharCode(0xE9)}e'),
      'yes': PropertyValue.bool(true),
      'no': PropertyValue.bool(false),
      'zero': PropertyValue.int(0),
      'negative': PropertyValue.int(-3),
      // Past 2^53, which a double can't hold exactly.
      'big': PropertyValue.int(9007199254740993),
      'half': PropertyValue.double(1.5),
      'tenth': PropertyValue.double(0.1),
      'whole': PropertyValue.double(1.0),
      'at': PropertyValue.timestamp(1760000000000),
      'took': PropertyValue.duration(const Duration(microseconds: 1500)),
    };
    final calls = [
      _stored('user-1', traits),
      _stored('user-2', {'plan': PropertyValue.string('pro')}),
    ];

    store.save(calls);
    final loaded = store.load();

    expect(loaded, calls);
    final read = loaded.first.traits;
    for (final MapEntry(:key, :value) in traits.entries) {
      expect(read[key]!.kind, value.kind, reason: key);
    }
    for (final key in ['zero', 'negative', 'big', 'at', 'took']) {
      expect(read[key]!.value, isA<int>(), reason: key);
    }
    for (final key in ['half', 'tenth', 'whole']) {
      expect(read[key]!.value, isA<double>(), reason: key);
    }
    expect(read['big']!.value, 9007199254740993);
    expect(read['name']!.value, 'Ren${String.fromCharCode(0xE9)}e');
    final stored = jsonDecode(storage.getString(_key)!) as Map<String, Object?>;
    expect(stored['format'], 1);
    expect(logger.debugs, isEmpty);
  });

  test('no kept call removes the key', () {
    final storage = MemoryPugStorage();
    final store = KeptIdentifyStore(
      storage: storage,
      key: _key,
      logger: CapturingLogger(),
    );

    store.save([_stored('user-1', const {})]);
    expect(storage.getString(_key), isNotNull);
    store.save(const []);

    expect(storage.getString(_key), isNull);
    expect(store.load(), isEmpty);
  });

  test('a stored value outside the format is unreadable', () {
    String calls(String body) => '{"format":1,"calls":[$body]}';
    String withTraits(String traits) => calls(
      '{"externalId":"user-1","traits":$traits,"anonymousId":"anon-1",'
      '"deviceId":"device-1"}',
    );
    final unreadable = {
      'not json': 'not json',
      'another format': '{"format":2,"calls":[]}',
      'three calls': calls('$_call,$_call,$_call'),
      'no anonymousId': calls(
        '{"externalId":"user-1","traits":{},"deviceId":"device-1"}',
      ),
      'no deviceId': calls(
        '{"externalId":"user-1","traits":{},"anonymousId":"anon-1"}',
      ),
      'a number for the external id': calls(
        '{"externalId":7,"traits":{},"anonymousId":"anon-1",'
        '"deviceId":"device-1"}',
      ),
      'traits that are text': withTraits('"x"'),
      'an unknown kind': withTraits('{"color":{"colorValue":"red"}}'),
      'a value of another type': withTraits('{"count":{"intValue":"3"}}'),
      'two kinds in one trait': withTraits(
        '{"count":{"intValue":1,"boolValue":true}}',
      ),
    };

    for (final MapEntry(key: reason, value: text) in unreadable.entries) {
      final storage = MemoryPugStorage()..setString(_key, text);
      final logger = CapturingLogger();
      final store = KeptIdentifyStore(
        storage: storage,
        key: _key,
        logger: logger,
      );

      expect(store.load(), isEmpty, reason: reason);
      expect(storage.getString(_key), isNull, reason: reason);
      expect(logger.debugs, [_unreadable], reason: reason);
    }
  });
}
