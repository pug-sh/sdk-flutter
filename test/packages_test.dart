import 'package:flutter_test/flutter_test.dart';
import 'package:pug_flutter/src/packages.dart';
import 'package:pug_flutter/src/protocol_versions.dart';

void main() {
  test('packageOf reads the package from a procedure', () {
    expect(
      packageOf('/sdk.events.v1.EventsService/BatchCreate'),
      'sdk.events.v1',
    );
    expect(
      packageOf('/public.protocol.v1.ProtocolService/CheckCompatibility'),
      'public.protocol.v1',
    );
  });

  test('protocolRequires names exactly the packages the transport calls', () {
    expect(protocolRequires.keys.toSet(), {eventsPackage, profilesPackage});
  });
}
