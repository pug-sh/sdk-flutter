// Runs only in a browser: `flutter test --platform chrome test/web`. There
// every number is a JS number, so 1.0 is written as 1; the stored identify
// must still read a doubleValue back as a double.
@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:pug_flutter/pug_flutter.dart';
import 'package:pug_flutter/src/kept_identify_store.dart';

void main() {
  test('kept calls round trip through storage in the browser', () {
    final storage = MemoryPugStorage();
    final store = KeptIdentifyStore(
      storage: storage,
      key: '__pug_project_kept_identify__',
      logger: const NoopPugLogger(),
    );
    final traits = {
      'name': PropertyValue.string('Ren${String.fromCharCode(0xE9)}e'),
      'yes': PropertyValue.bool(true),
      'no': PropertyValue.bool(false),
      'zero': PropertyValue.int(0),
      'negative': PropertyValue.int(-3),
      'half': PropertyValue.double(1.5),
      'tenth': PropertyValue.double(0.1),
      'whole': PropertyValue.double(1.0),
      'at': PropertyValue.timestamp(1760000000000),
      'took': PropertyValue.duration(const Duration(microseconds: 1500)),
    };
    final calls = [
      StoredIdentify(
        externalId: 'user-1',
        traits: traits,
        anonymousId: 'anon-1',
        deviceId: 'device-1',
      ),
    ];

    store.save(calls);
    final loaded = store.load();

    expect(loaded, calls);
    final read = loaded.single.traits;
    for (final MapEntry(:key, :value) in traits.entries) {
      expect(read[key]!.kind, value.kind, reason: key);
    }
    for (final key in ['half', 'tenth', 'whole']) {
      expect(read[key]!.value, isA<double>(), reason: key);
    }
    expect(read['whole']!.value, 1.0);
    expect(read['name']!.value, 'Ren${String.fromCharCode(0xE9)}e');
  });
}
