import 'dart:convert';

import 'contracts.dart';
import 'events.dart';

/// An identify() call kept for a server that can't take it yet, as stored for
/// a later launch: who it identifies, its traits, and the anonymous id and
/// device id it was made under.
class StoredIdentify {
  const StoredIdentify({
    required this.externalId,
    required this.traits,
    required this.anonymousId,
    required this.deviceId,
  });

  final String externalId;
  final Map<String, PropertyValue> traits;
  final String anonymousId;
  final String deviceId;

  @override
  bool operator ==(Object other) =>
      other is StoredIdentify &&
      other.externalId == externalId &&
      other.anonymousId == anonymousId &&
      other.deviceId == deviceId &&
      _sameTraits(other.traits, traits);

  @override
  int get hashCode => Object.hash(
    externalId,
    anonymousId,
    deviceId,
    Object.hashAllUnordered(
      traits.entries.map(
        (entry) => Object.hash(entry.key, entry.value.kind, entry.value.value),
      ),
    ),
  );

  // PropertyValue has no == of its own: a trait is its kind and its value.
  static bool _sameTraits(
    Map<String, PropertyValue> a,
    Map<String, PropertyValue> b,
  ) =>
      a.length == b.length &&
      a.entries.every((entry) {
        final other = b[entry.key];
        return other != null &&
            other.kind == entry.value.kind &&
            other.value == entry.value.value;
      });
}

/// The identify() calls kept while the server can't take them yet, under one
/// key, so they outlive destroy() and a killed process: at most two, in the
/// order they go out, as `{"format":1,"calls":[...]}`, each trait in
/// [PropertyValue.toJson] form.
///
/// The reader is strict rather than [PropertyValue.fromJson], which turns an
/// unknown kind into a string: a value outside the format is removed, and
/// logged once.
class KeptIdentifyStore {
  KeptIdentifyStore({
    required PugStorage storage,
    required String key,
    required PugLogger logger,
  }) : _storage = storage,
       _key = key,
       _logger = logger;

  static const int _format = 1;
  static const int _maxCalls = 2;

  final PugStorage _storage;
  final String _key;
  final PugLogger _logger;

  /// The stored calls, empty when there are none. A value that can't be read is
  /// removed.
  List<StoredIdentify> load() {
    final text = _storage.getString(_key);
    if (text == null) {
      return const [];
    }
    final calls = _read(text);
    if (calls == null) {
      _storage.remove(_key);
      _logger.debug('Pug stored identify() could not be read; it was dropped.');
      return const [];
    }
    return calls;
  }

  /// Writes [calls], or removes the key when there are none.
  void save(List<StoredIdentify> calls) {
    if (calls.isEmpty) {
      _storage.remove(_key);
      return;
    }
    _storage.setString(
      _key,
      jsonEncode({
        'format': _format,
        'calls': [
          for (final call in calls)
            {
              'externalId': call.externalId,
              'traits': {
                for (final MapEntry(:key, :value) in call.traits.entries)
                  key: value.toJson(),
              },
              'anonymousId': call.anonymousId,
              'deviceId': call.deviceId,
            },
        ],
      }),
    );
  }

  static List<StoredIdentify>? _read(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, Object?> || decoded['format'] != _format) {
      return null;
    }
    final calls = decoded['calls'];
    if (calls is! List<Object?> || calls.length > _maxCalls) {
      return null;
    }
    final read = <StoredIdentify>[];
    for (final call in calls) {
      final stored = _readCall(call);
      if (stored == null) {
        return null;
      }
      read.add(stored);
    }
    return read;
  }

  static StoredIdentify? _readCall(Object? call) {
    if (call is! Map<String, Object?>) {
      return null;
    }
    final externalId = call['externalId'];
    final traits = call['traits'];
    final anonymousId = call['anonymousId'];
    final deviceId = call['deviceId'];
    if (externalId is! String ||
        traits is! Map<String, Object?> ||
        anonymousId is! String ||
        deviceId is! String) {
      return null;
    }
    final read = <String, PropertyValue>{};
    for (final MapEntry(:key, :value) in traits.entries) {
      final trait = _readTrait(value);
      if (trait == null) {
        return null;
      }
      read[key] = trait;
    }
    return StoredIdentify(
      externalId: externalId,
      traits: read,
      anonymousId: anonymousId,
      deviceId: deviceId,
    );
  }

  // Exactly one known kind, with a value of that kind's type. On the web a
  // whole double is written as an int, so doubleValue takes any number.
  static PropertyValue? _readTrait(Object? trait) {
    if (trait is! Map<String, Object?> || trait.length != 1) {
      return null;
    }
    final MapEntry(:key, :value) = trait.entries.single;
    return switch ((key, value)) {
      ('stringValue', final String text) => PropertyValue.string(text),
      ('boolValue', final bool flag) => PropertyValue.bool(flag),
      ('intValue', final int number) => PropertyValue.int(number),
      ('doubleValue', final num number) => PropertyValue.double(
        number.toDouble(),
      ),
      ('timestampValue', final int millis) => PropertyValue.timestamp(millis),
      ('durationValue', final int micros) => PropertyValue.duration(
        Duration(microseconds: micros),
      ),
      _ => null,
    };
  }
}
