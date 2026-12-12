// Rewrites protocol.json and lib/src/protocol_versions.dart, each package at
// the minor the vendored table.proto gives it (see tool/protocol_table.dart).
//
// Run from the repo root, through `make protocol`, which formats the Dart:
//
//   dart run tool/generate_protocol.dart

import 'dart:convert';
import 'dart:io';

import 'protocol_table.dart';

const String _tablePath = 'proto/public/protocol/v1/table.proto';
const String _protocolPath = 'protocol.json';
const String _versionsPath = 'lib/src/protocol_versions.dart';

void main() {
  if (!File(_tablePath).existsSync() || !File(_protocolPath).existsSync()) {
    stderr.writeln(
      'FATAL: run this script from the repo root. Current: '
      '${Directory.current.path}',
    );
    exit(2);
  }
  try {
    final table = readTable(File(_tablePath).readAsStringSync());
    final protocol = jsonDecode(File(_protocolPath).readAsStringSync());
    if (protocol is! Map<String, Object?>) {
      throw ProtocolTableException('$_protocolPath is not a JSON object');
    }
    final resolved = resolveProtocol(table, protocol);
    File(_protocolPath).writeAsStringSync(renderProtocolJson(resolved));
    File(_versionsPath).writeAsStringSync(renderProtocolVersions(resolved));
  } on ProtocolTableException catch (error) {
    stderr.writeln('generate_protocol: ${error.message}');
    exit(1);
  }
}
