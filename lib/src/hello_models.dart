/// What the SDK asks the server's Hello: its name, its release, and the minor
/// each package needs.
class HelloRequest {
  const HelloRequest({
    required this.sdk,
    required this.sdkVersion,
    required this.requires,
  });

  /// The SDK, named as its repository: `sdk-flutter`.
  final String sdk;

  /// Its release, such as `0.3.0`.
  final String sdkVersion;

  /// Each package the SDK's operations call, with the minor it was built
  /// against, such as `{'sdk.events.v1': 1}`.
  final Map<String, int> requires;
}

/// The server's answer to Hello: each package it knows, in its order.
class HelloResponse {
  const HelloResponse({required this.packages});

  final List<HelloPackage> packages;
}

/// One package in the server's answer to Hello.
class HelloPackage {
  const HelloPackage({
    required this.name,
    this.minor = 0,
    this.status = HelloStatus.unknown,
    this.sunset = '',
  });

  /// The package, such as `sdk.events.v1`.
  final String name;

  /// The package's minor on this server.
  final int minor;

  final HelloStatus status;

  /// For a deprecated package whose removal is decided, the first day a server
  /// release may stop serving it, as YYYY-MM-DD; empty when the server gives
  /// none.
  final String sunset;
}

/// Whether the server serves a package. [unknown] is a status this release
/// doesn't know, or none.
enum HelloStatus { served, deprecated, disabled, removed, unknown }
