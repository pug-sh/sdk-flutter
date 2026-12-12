// The logic of tool/generate_protocol.dart, which `make protocol` runs.
//
// protocol.json names the packages the SDK calls, by hand; compat.pugs.dev
// reads it. This reads each one's minor from the vendored version table,
// proto/public/protocol/v1/table.proto, so the SDK asks CheckCompatibility for
// exactly what its vendored protos define, then rewrites protocol.json and
// lib/src/protocol_versions.dart. It is sdk-browser's
// scripts/protocol.lib.mjs, ported, and like tool/generate_track_namespace.dart
// it reads the proto source by hand, so it needs neither buf nor protoc.

import 'dart:convert';

const String _tableFile = 'public/protocol/v1/table.proto';
const String _tableOption = '[public.protocol.v1.packages]';
const String _removed = 'PACKAGE_STATUS_REMOVED';

/// Why the table or protocol.json can't be used; the build fails with it.
class ProtocolTableException implements Exception {
  ProtocolTableException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// One `option (public.protocol.v1.packages) = {...};` of table.proto.
class TableEntry {
  const TableEntry({required this.name, this.minor, required this.status});

  final String name;

  /// Null when the option gives none.
  final int? minor;

  /// The status's enum name, such as `PACKAGE_STATUS_SERVED`.
  final String status;
}

/// protocol.json's packages, each at the minor the table gives it, both maps
/// sorted by package name.
class ResolvedProtocol {
  const ResolvedProtocol(this.requires, this.optional);

  final Map<String, int> requires;
  final Map<String, int> optional;
}

final RegExp _optionStart = RegExp(
  r'\boption\s*\(\s*public\.protocol\.v1\.packages\s*\)',
);
final RegExp _optionOpen = RegExp(r'\s*=\s*\{');
final RegExp _optionClose = RegExp(r'\s*\}\s*;');

/// One `key: value` of an option's braces, and the comma or semicolon after
/// it: the value is a quoted string, an integer or an identifier.
final RegExp _field = RegExp(
  r'\s*([A-Za-z_]\w*)\s*:\s*("(?:[^"\\\n]|\\.)*"|-?\d+|[A-Za-z_]\w*)\s*[,;]?',
);
final RegExp _integer = RegExp(r'^-?\d+$');
final RegExp _identifier = RegExp(r'^[A-Za-z_]\w*$');

/// The `option (public.protocol.v1.packages) = {...};` statements of
/// table.proto's source, comments stripped. Each is read whole or refused:
/// a statement skipped would read as a package the table doesn't list.
List<TableEntry> readTable(String tableProtoSource) {
  final source = _stripComments(tableProtoSource);
  final entries = [
    for (final start in _optionStart.allMatches(source))
      _readOption(source, start),
  ];
  if (entries.isEmpty) {
    throw ProtocolTableException(
      'the source has no $_tableOption option in $_tableFile',
    );
  }
  return entries;
}

TableEntry _readOption(String source, Match start) {
  ProtocolTableException unreadable() {
    final end = source.indexOf(';', start.start);
    final statement = source.substring(
      start.start,
      end == -1 ? source.length : end + 1,
    );
    return ProtocolTableException(
      'cannot read this option in $_tableFile: '
      '${statement.replaceAll(RegExp(r'\s+'), ' ')}',
    );
  }

  final open = _optionOpen.matchAsPrefix(source, start.end);
  if (open == null) {
    throw unreadable();
  }
  final fields = <String, String>{};
  var position = open.end;
  while (_optionClose.matchAsPrefix(source, position) == null) {
    final field = _field.matchAsPrefix(source, position);
    if (field == null) {
      throw unreadable();
    }
    fields[field[1]!] = field[2]!;
    position = field.end;
  }

  final name = fields['name'];
  final minor = fields['minor'];
  final status = fields['status'] ?? 'PACKAGE_STATUS_UNSPECIFIED';
  if (name == null ||
      !name.startsWith('"') ||
      (minor != null && !_integer.hasMatch(minor)) ||
      !_identifier.hasMatch(status)) {
    throw unreadable();
  }
  final minorValue = minor == null ? null : int.tryParse(minor);
  if (minor != null && minorValue == null) {
    throw unreadable();
  }
  return TableEntry(
    name: name.substring(1, name.length - 1),
    minor: minorValue,
    status: status,
  );
}

/// [source] without its `//` and `/* */` comments, string literals kept
/// whole, so that a commented-out option doesn't count and a `//` inside a
/// string isn't taken for a comment.
String _stripComments(String source) {
  final out = StringBuffer();
  var i = 0;
  while (i < source.length) {
    final char = source[i];
    if (char == '"' || char == "'") {
      var end = i + 1;
      while (end < source.length &&
          source[end] != char &&
          source[end] != '\n') {
        end += source[end] == r'\' ? 2 : 1;
      }
      end = end < source.length ? end + 1 : source.length;
      out.write(source.substring(i, end));
      i = end;
    } else if (source.startsWith('//', i)) {
      final newline = source.indexOf('\n', i);
      i = newline == -1 ? source.length : newline;
    } else if (source.startsWith('/*', i)) {
      final close = source.indexOf('*/', i + 2);
      i = close == -1 ? source.length : close + 2;
      out.write(' ');
    } else {
      out.write(char);
      i += 1;
    }
  }
  return out.toString();
}

/// protocol.json with every minor taken from the table and the package names
/// sorted. Refuses what the build must not ship: a format it can't read, and
/// a package the table doesn't list, has removed, or gives no minor of 1 or
/// more.
ResolvedProtocol resolveProtocol(
  List<TableEntry> table,
  Map<String, Object?> protocolJson,
) {
  final format = protocolJson['format'];
  if (format != 1) {
    throw ProtocolTableException(
      'protocol.json has format $format; this script reads format 1',
    );
  }
  final byName = {for (final entry in table) entry.name: entry};

  Map<String, int> resolve(String key) {
    final packages =
        protocolJson[key] as Map<String, Object?>? ?? const <String, Object?>{};
    final minors = <String, int>{};
    for (final name in packages.keys.toList()..sort()) {
      final entry = byName[name];
      if (entry == null) {
        throw ProtocolTableException('$name is not in $_tableFile');
      }
      if (entry.status == _removed) {
        throw ProtocolTableException(
          '$name is removed in $_tableFile: stop using it, then drop it from '
          'protocol.json',
        );
      }
      // Every package starts at minor 1, so anything else is a broken table.
      final minor = entry.minor;
      if (minor == null || minor < 1) {
        final found = minor == null ? 'no minor' : 'minor $minor';
        throw ProtocolTableException(
          '$name has $found in $_tableFile; every package starts at minor 1',
        );
      }
      minors[name] = minor;
    }
    return minors;
  }

  return ResolvedProtocol(resolve('requires'), resolve('optional'));
}

/// protocol.json as sdk-browser writes it: `JSON.stringify(protocol, null, 2)`
/// and a final newline, `optional` always written.
String renderProtocolJson(ResolvedProtocol resolved) {
  final json = const JsonEncoder.withIndent('  ').convert(<String, Object>{
    'format': 1,
    'requires': resolved.requires,
    'optional': resolved.optional,
  });
  return '$json\n';
}

/// lib/src/protocol_versions.dart, before `dart format`.
String renderProtocolVersions(ResolvedProtocol resolved) {
  final out =
      StringBuffer()
        ..writeln(
          '// AUTOGENERATED by tool/generate_protocol.dart from protocol.json, '
          'with each',
        )
        ..writeln('// minor copied from proto/$_tableFile. Do not edit: name')
        ..writeln('// the packages in protocol.json, then run `make protocol`.')
        ..writeln()
        ..writeln(
          '/// The packages every send needs, each at the minor this release was',
        )
        ..writeln('/// built against.')
        ..writeln(
          'const Map<String, int> protocolRequires = '
          '${_dartMap(resolved.requires)};',
        );
  if (resolved.optional.isNotEmpty) {
    out
      ..writeln()
      ..writeln(
        '/// The packages an opt-in feature needs; Hello asks for one only while',
      )
      ..writeln('/// its feature is on.')
      ..writeln(
        'const Map<String, int> protocolOptional = '
        '${_dartMap(resolved.optional)};',
      );
  }
  return out.toString();
}

// Proto package names are dotted identifiers, so they need no escaping in a
// Dart string.
String _dartMap(Map<String, int> packages) {
  final entries = [
    for (final MapEntry(key: name, value: minor) in packages.entries)
      "'$name': $minor",
  ];
  return '{${entries.join(', ')}}';
}
