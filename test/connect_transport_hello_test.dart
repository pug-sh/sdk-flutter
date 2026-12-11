import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:protobuf/protobuf.dart';
import 'package:pug_flutter/pug_flutter.dart';
import 'package:pug_flutter/src/connect_transport.dart';
import 'package:pug_flutter/src/gen/public/protocol/v1/protocol.pb.dart'
    as protocolpb;

void main() {
  const request = HelloRequest(
    sdk: 'sdk-flutter',
    sdkVersion: '0.2.0',
    requires: {'sdk.events.v1': 1, 'sdk.profiles.v1': 1},
  );

  ConnectPugTransport answering(http.Response response) => ConnectPugTransport(
    endpoint: 'http://example.com',
    apiKey: 'key',
    httpClient: MockClient((_) async => response),
  );

  http.Response proto(List<int> body) => http.Response.bytes(
    body,
    200,
    headers: const {'content-type': 'application/proto'},
  );

  Matcher failsWith(String code) => throwsA(
    isA<PugTransportException>()
        .having((error) => error.code, 'code', code)
        .having((error) => error.isPermanent, 'isPermanent', isFalse),
  );

  test('hello posts to the protocol service without the API key', () async {
    http.Request? captured;
    final transport = ConnectPugTransport(
      endpoint: 'http://example.com',
      apiKey: 'key',
      httpClient: MockClient((request) async {
        captured = request;
        return proto(protocolpb.CheckCompatibilityResponse().writeToBuffer());
      }),
    );

    final answer = await transport.hello(request);

    expect(answer.packages, isEmpty);
    expect(captured?.method, 'POST');
    expect(
      captured?.url.toString(),
      'http://example.com/public.protocol.v1.ProtocolService/CheckCompatibility',
    );
    expect(captured?.headers['content-type'], contains('application/proto'));
    expect(captured?.headers['connect-protocol-version'], '1');
    expect(captured?.headers.containsKey('x-api-key'), isFalse);
    final sent = protocolpb.CheckCompatibilityRequest.fromBuffer(
      captured!.bodyBytes,
    );
    expect(sent.sdk, 'sdk-flutter');
    expect(sent.sdkVersion, '0.2.0');
    expect(sent.requiredMinors, {'sdk.events.v1': 1, 'sdk.profiles.v1': 1});
  });

  test('hello maps every status, and an unknown number to unknown', () async {
    final answer = await answering(
      proto([
        ...packageEntry('sdk.a.v1', minor: 2, status: 1),
        ...packageEntry('sdk.b.v1', minor: 3, status: 2, sunset: '2027-06-01'),
        ...packageEntry('sdk.c.v1', status: 3),
        ...packageEntry('sdk.d.v1', status: 4),
        ...packageEntry('sdk.e.v1', status: 0),
        ...packageEntry('sdk.f.v1', status: 9),
      ]),
    ).hello(request);

    expect(
      [
        for (final package in answer.packages)
          (package.name, package.minor, package.status, package.sunset),
      ],
      [
        ('sdk.a.v1', 2, HelloStatus.served, ''),
        ('sdk.b.v1', 3, HelloStatus.deprecated, '2027-06-01'),
        ('sdk.c.v1', 1, HelloStatus.disabled, ''),
        ('sdk.d.v1', 1, HelloStatus.removed, ''),
        ('sdk.e.v1', 1, HelloStatus.unknown, ''),
        ('sdk.f.v1', 1, HelloStatus.unknown, ''),
      ],
    );
  });

  test(
    'hello reads a minor as the int32 it is, so a negative one stays negative',
    () async {
      final answer = await answering(
        proto([
          ...packageEntry('sdk.a.v1', minor: 2147483647, status: 1),
          ...packageEntry('sdk.b.v1', minor: -1, status: 1),
        ]),
      ).hello(request);

      expect(
        [for (final package in answer.packages) package.minor],
        [2147483647, -1],
      );
    },
  );

  test('hello answers unimplemented on a 404', () async {
    await expectLater(
      answering(http.Response('404 page not found', 404)).hello(request),
      throwsA(
        isA<PugTransportException>().having(
          (error) => error.code,
          'code',
          'unimplemented',
        ),
      ),
    );
  });

  test(
    'hello treats 429 and 503 as failures, never as unimplemented',
    () async {
      for (final status in [429, 503]) {
        await expectLater(
          answering(http.Response('slow down', status)).hello(request),
          failsWith('unavailable'),
          reason: 'HTTP $status',
        );
      }
    },
  );

  test("hello treats a 2xx that isn't protobuf as unavailable", () async {
    await expectLater(
      answering(
        http.Response(
          '<html>Sign in to the Wi-Fi</html>',
          200,
          headers: const {'content-type': 'text/html; charset=utf-8'},
        ),
      ).hello(request),
      failsWith('unavailable'),
    );
  });

  test('hello treats a protobuf 2xx it cannot decode as unavailable', () async {
    // A packages entry that claims five bytes and carries one.
    await expectLater(
      answering(proto(const [0x0a, 0x05, 0x01])).hello(request),
      failsWith('unavailable'),
    );
  });
}

/// One entry of a CheckCompatibilityResponse's packages, written by hand so
/// that any status number can go on the wire, one the generated enum doesn't
/// know included.
List<int> packageEntry(
  String name, {
  int minor = 1,
  required int status,
  String sunset = '',
}) {
  final package =
      CodedBufferWriter()
        ..writeField(1, PbFieldType.OS, name)
        ..writeField(2, PbFieldType.O3, minor)
        ..writeField(3, PbFieldType.O3, status);
  if (sunset.isNotEmpty) {
    package.writeField(4, PbFieldType.OS, sunset);
  }
  return (CodedBufferWriter()
        ..writeField(1, PbFieldType.OY, package.toBuffer()))
      .toBuffer();
}
