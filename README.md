# Pug Flutter SDK

Open-source product analytics SDK for Flutter, from [Pug](https://pug.sh), with profile identity, sessions, a consent gate, and batched delivery. It tracks app opens and installs on its own, and once `PugRouteObserver` is on your navigator, screen views on Android and iOS and page views on the web.

The SDK sends binary protobuf payloads to the Pug backend and keeps transport and storage injectable for tests and custom integrations.

Requires Dart `>=3.7.0 <4.0.0` and Flutter `>=3.29.0`. The generated protobuf code targets the `protobuf` 6.x runtime (`>=6.0.0 <7.0.0`).

## Features

- Event tracking with typed property mapping.
- Persistent anonymous identity, profile identity, and session state.
- Local event queue with lock, commit, and rollback semantics.
- Batched protobuf transport with `x-api-key` authentication.
- `identify()` profile merge semantics with first-call anonymous ID linking.
- Tracking consent gate with opt in/out and optional persistence.
- Injectable storage, transport, clock, ID generator, and logger for tests.
- Any `package:http` client, such as `cupertino_http` or `cronet_http`, in place of `dart:io`'s `HttpClient`.
- Well-known event constants for the shared event catalog.
- Shared-preferences-backed initialization with richer mobile auto-properties.

## Install

Add the package to your app:

```bash
flutter pub add pug_flutter
```

Or add it to `pubspec.yaml` directly:

```yaml
dependencies:
  pug_flutter: ^0.2.0
```

### Upgrading to 0.3.0

- Every send now waits for the server's `CheckCompatibility` answer to say it
  may go out (see [Server Compatibility](#server-compatibility)). The hosted
  service serves `CheckCompatibility`, so nothing changes there.
- A self-hosted server, and its workers, must first be upgraded to a release
  that serves `CheckCompatibility`, with `/public.protocol.v1.ProtocolService/`
  routed to it. Against an older server this release holds every event and
  identify, and logs why.
- A custom `PugTransport` must implement `hello`, as
  [Custom Transport Or Storage](#custom-transport-or-storage) shows.
- `Pug.destroy()` keeps queued events on the device while the server can't take
  them yet, or before its first answer, and the next `Pug.init()` sends them,
  where it used to discard them. With events running, it discards what it
  could not send, as before. It keeps an `identify` the server can't take yet
  the same way, and the next `Pug.init()` sends it first; the identity is
  still cleared.
- In dry run, `Pug.identify()` is no longer sent, as nothing else is.

## Initialize

```dart
import 'package:pug_flutter/pug_flutter.dart';

Future<void> configurePug() async {
  await Pug.init(
    'project-id',
    const PugOptions(
      apiKey: 'pug_api_key',
    ),
  );
}
```

Useful options:

```dart
await Pug.init(
  'project-id',
  PugOptions(
    apiKey: 'pug_api_key',
    autoTrack: true,
    batch: const BatchConfig(
      maxSize: 10,
      maxWaitMs: 5000,
      maxQueueSize: 1000,
    ),
    session: const SessionConfig(
      idleTimeout: Duration(minutes: 30),
      maxDuration: Duration(minutes: 1440),
    ),
    logger: const DebugPrintPugLogger(),
  ),
);
```

`endpoint` is optional and defaults to `https://api.pugs.dev`; set it only to point at a different backend.

`Pug.init(...)` uses shared-preferences-backed storage and fuller auto-properties such as app version/build, device model, screen size, and network type by default. To opt out of persistence, provide `storage: MemoryPugStorage()` or another custom `PugStorage`.

Public SDK calls are best-effort and do not throw. `Pug.track()`, `Pug.identify()`, `Pug.reset()`, `Pug.rotate()`, `Pug.flush()`, and `Pug.destroy()` catch and log runtime failures. `Pug.init()` is the one exception: it throws synchronously on invalid input (empty `projectId`/`apiKey`) so a misconfiguration surfaces at the call site, but setup failures during startup are logged and swallowed. `Pug.identify()` never throws: invalid input and transport failures are logged and the future completes normally. Repeated init calls and `identify()` calls before init are ignored with a warning.

When `autoTrack` is enabled, the SDK tracks `app_open` when the app is already
resumed at init or later enters foreground. It tracks `app_close` when the app is
backgrounded (`hidden`, `paused`, or `detached`). A transient `inactive` state is
not a close: the app is still visible during an incoming call, a control-centre
swipe, or the app switcher.

When `autoInstallEvents` is enabled (default), the SDK emits `app_install` on the
first launch it ever sees on a device, and `app_update` (carrying
`previousVersion`) on the first launch after the app version changes. This is a
one-shot check at init rather than a lifecycle subscription, so it has its own
option instead of riding on `autoTrack`. Detection needs the `$appVersion`
auto-property, so it is inactive when a custom `PugAutoPropertyProvider` does not
supply one. The
install event is suppressed when other Pug state is already on the device, so
adding this SDK to an app that already used Pug does not report its existing
users as new installs; `Pug.destroy()` clears that state, so a destroy/re-init
cycle does look like a fresh install.

`app_install` carries `installSource`, as `package_info_plus` reports it: on
Android the package name of the app that started the install, such as
`com.android.vending` for Google Play, and on iOS `com.apple`,
`com.apple.testflight` or `com.apple.simulator`, inferred from the App Store
receipt path. It is left out when there is none, as with an `adb install`, on
web and desktop, and with a custom `PugAutoPropertyProvider`.

When `autoPageViews` is enabled (default), the SDK tracks a navigation event when
the user navigates between routes: `screen_view` (with a `screenName` property) on
iOS/Android, and `page_view` on web. Desktop (macOS/Windows/Linux) emits no
navigation event, since the schema limits `screen_view` to iOS/Android and
`page_view` to web; the route still updates the `$url`/`$referrer` auto-properties
carried by other events. To enable this feature, host apps must register the route
observer with their Navigator:

```dart
// In your MaterialApp/Navigator setup
MaterialApp(
  navigatorObservers: [
    PugRouteObserver(),
  ],
  // ...
)
```

After a route change, every event carries `$url` (the current route) and `$referrer` (the previous route) as auto-properties (matching the web SDK), so route context is not limited to navigation events. Route state updates whenever the observer reports a change, even if `autoPageViews` is disabled.

Campaign capture from app links and deep links is implemented in the SDK but is
not available yet: the backend does not accept campaign data, so nothing is
captured and no `$utm*`/click-id auto-properties are attached. The code stays in
the package and will be turned on in a later release.

## Auto Properties

Every event carries auto-properties alongside its own props. Names are prefixed
with `$` to keep them distinct from your properties:

| Property | Value |
| --- | --- |
| `$projectId` | The project ID passed to `Pug.init(...)`. |
| `$sdkVersion` | This package's version. |
| `$platform` | `web` on Flutter web, otherwise the lowercase operating system reported by the target: `android`, `ios`, `macos`, `linux`, `windows`, and `fuchsia` today, with any other value passed through as-is. |
| `$deviceType` | `tv`, `mobile`, or `desktop`. Omitted on web, where the host device is not detectable. Android TV reports `$platform: android` with `$deviceType: tv`, and an iOS app running on a Mac `$platform: ios` with `$deviceType: desktop` (device_info_plus 11.2.0 or later). |
| `$os` | The operating system. Equals `$platform` on native targets. On web it is the browser's `navigator.userAgentData.platform`, such as `macOS` or `Windows`, as `@pug-sh/browser` reports it, and is omitted in browsers without user-agent client hints (Safari, Firefox). |
| `$osVersion` | The operating system version, such as `14` on Android, `18.5` on iOS, `14.5` on macOS and `10.0.22631` on Windows. On Linux, the kernel release, such as `6.8.0-45-generic`. Where a native target's version can't be read, Dart's whole `Platform.operatingSystemVersion` line is sent instead. On web, the `platformVersion` client hint where the browser provides it. |
| `$locale` | BCP 47 language tag, such as `en-US`. |
| `$timezone` | IANA identifier, such as `Asia/Kolkata`. Falls back to the platform abbreviation when unavailable. |
| `$screenWidth`, `$screenHeight`, `$screenScale` | Logical screen size and device pixel ratio. |
| `$appName`, `$appPackage`, `$appVersion`, `$appBuild` | Host app identity, where available. |
| `$deviceManufacturer`, `$deviceModel` | Device identity, where available. |
| `$networkType` | `wifi`, `mobile`, `ethernet`, `vpn`, `bluetooth`, `other`, `none`, or `unknown`. |
| `$url`, `$referrer` | Current and previous route, once `PugRouteObserver` reports a change. |

`$platform` is a contract shared across the Pug SDKs rather than a Flutter
detail: the values are lowercase so that a breakdown by platform reconciles
across every SDK sending to the same project. On Flutter web it is always `web`,
never the browser's host OS.

`$deviceName` is deliberately never sent: user-assigned device names are PII.

Auto-properties come from a `PugAutoPropertyProvider`. `Pug.init(...)` installs
`SystemPugAutoPropertyProvider`, which preloads app, device, timezone, and
network metadata from platform plugins. Tests should inject
`PugStaticAutoPropertyProvider` instead, which needs no plugins:

```dart
await Pug.init(
  'project-id',
  PugOptions(
    apiKey: 'test-key',
    autoPropertyProvider: const PugStaticAutoPropertyProvider({
      r'$platform': 'ios',
    }),
  ),
);
```

## Tracking Consent

Tracking consent gates event capture: `Pug.track(...)`, the typed
`Pug.track.*` methods, `Pug.identify(...)`, and automatic
lifecycle/page-view events are dropped while consent is denied,
and resume once it is granted.

Consent is **granted** by default. To start denied (for example, until the user
accepts a consent prompt) and persist their choice across launches:

```dart
await Pug.init(
  'project-id',
  const PugOptions(
    apiKey: 'pug_api_key',
    trackingConsent: TrackingConsentConfig(
      defaultConsent: TrackingConsent.denied,
      persist: true,
    ),
  ),
);
```

Flip consent at runtime:

```dart
Pug.optInTracking(); // grant: events flow
Pug.optOutTracking(); // deny: events are dropped

Pug.isTrackingEnabled(); // a bool (consent only; independent of dryRun)
Pug.getTrackingConsent(); // TrackingConsent.granted or TrackingConsent.denied
```

With `persist: true`, opt in/out is written to `__pug_<projectId>_consent__` and
restored on the next `Pug.init(...)`. With `persist: false` (the default), the
choice lasts only for the current process and resets to `defaultConsent` on
restart. Consent is independent of `dryRun`, which suppresses delivery without
changing consent. Consent activity (denied drops and persistence failures) is
logged only through the configured `PugLogger`; the default `NoopPugLogger` is
silent.

## Track Events

Use the typed methods for well-known events. Required fields, value types,
and method names are all compile-time checked:

```dart
Pug.track.purchase(
  productId: 'sku-1',
  amount: 99.50,
  currency: 'USD',
  extras: {'cohort': 'A'},
);
Pug.track.signup();
Pug.track.search(query: 'shoes');
```

For custom or dynamic event names, the untyped form remains available:

```dart
Pug.track('cart_abandoned_v2', props: {'cartId': 'c-1', 'value': 41.0});
```

Using `Pug.track(...)` with a well-known event name still works, but emits a
debug-level hint suggesting the typed alternative. The hint is sent through the
configured `PugLogger.debug` channel, so the default `DebugPrintPugLogger`
drops it in release builds (via Flutter's `debugPrint`); custom loggers may see
it in any build mode.

### Custom Events

Custom events can use any event name made of letters, digits, `_`, `.` and `-`,
and any supported property values. An event with another name, such as
`Order Completed`, is dropped with a warning, as is `crawler_request`, which the
server reserves for its crawler collectors, and so is a property whose key
starts with `$`, which is reserved for auto-properties:

```dart
Pug.track('checkout_step_viewed');

Pug.track(
  'checkout_step_viewed',
  props: {
    'step': 'shipping',
    'cartValue': 84.50,
    'hasCoupon': true,
  },
);
```

Send immediately when the event is important. If the immediate send fails with a transient error, the event is queued for retry.

```dart
Pug.track(
  'purchase',
  props: {
    'orderId': 'order-123',
    'total': 84.50,
  },
  options: const TrackOptions(immediate: true),
);
```

You can also provide an explicit timestamp:

```dart
Pug.track(
  'video_buffered',
  props: {
    'videoId': 'intro-123',
    'durationMs': 900,
  },
  options: TrackOptions(
    timestampMillis: DateTime.now().millisecondsSinceEpoch,
  ),
);
```

### Well-Known Events

Well-known events have a typed method on `Pug.track.*` with compile-time property
checking. Each method accepts an optional `extras` map for ad-hoc properties:

```dart
Pug.track.purchase(
  productId: 'sku-123',
  amount: 49.0,
  currency: 'USD',
  orderId: 'ord-1001',
);

Pug.track.search(query: 'running shoes');
```

The untyped `Pug.track(PugEventNames.*)` path continues to work but emits a
debug-level hint recommending the typed alternative:

```dart
// Still works, but emits a debug-level hint via PugLogger.debug.
// The default DebugPrintPugLogger drops it in release builds.
Pug.track(
  PugEventNames.purchase,
  props: {
    'productId': 'sku-123',
    'amount': 49.0,
    'currency': 'USD',
  },
);
```

Property values supported by the SDK:

- `String`
- `bool`
- finite `int` and `double`
- `DateTime`
- `Duration`, which the server stores as a number of seconds, so it can be summed and averaged; a self-hosted server and events worker must be at pug v0.0.65 or later to accept one
- maps and lists that can be JSON encoded

Unsupported or non-finite values are dropped.

## Identify Users

```dart
await Pug.identify(
  'user-123',
  traits: {
    'email': 'user@example.com',
    'plan': 'pro',
  },
);
```

The first identify call includes the anonymous ID so the backend can merge anonymous activity into the identified profile. Later identify calls update traits without resending the anonymous ID.

External IDs must not start with `cookieless-` or `crawler-`, which the server reserves for IDs it derives itself. `identify()` logs and ignores such an ID without sending it.

## Reset And Sessions

The SDK stores a project-scoped device ID separately from session state. That
device ID is reused for session records and identify calls.

Rotate only the session and keep the same device ID:

```dart
Pug.rotate();
```

Clear profile identity and create a new device ID:

```dart
Pug.reset();
```

Release lifecycle observers and timers:

```dart
Pug.destroy();
```

Flush explicitly when the app has a known shutdown point:

```dart
await Pug.flush();
```

## Push Registration

Push device registration and the notification tracking helpers are implemented
in the SDK but are not available yet: the devices endpoint is not live, so
`PugPush`, `PushProvider`, and `PushSubscribeOptions` are not exported from
`package:pug_flutter/pug_flutter.dart`. The code stays in the package and will
be turned on in a later release.

The notification event kinds themselves are live and reachable through the typed
API (`Pug.track.notificationClicked(...)`, `notificationReceived`, and
`notificationDismissed`) if your app already receives notifications through its
own push integration. Send them with `immediate: true`: notification callbacks
often fire while the app is backgrounded, and a queued event is lost when the OS
suspends the process before the next flush.

```dart
final campaignId = message.data['campaignId']?.toString() ?? '';

Pug.track.notificationClicked(
  campaignId: campaignId.isEmpty ? '(unknown)' : campaignId,
  options: const TrackOptions(immediate: true),
);
```

## Server Compatibility

Once it has started, the SDK asks the server which API versions it serves: one
small `CheckCompatibility` request, without the API key, to the same endpoint
as events. No call waits for the answer, but nothing is sent until it says it
may be. The answer is kept in memory only, so each launch asks again. Against a
server too old for this release, the SDK holds what it would otherwise lose,
rather than send what the server would drop:

- Events stay queued, up to `BatchConfig.maxQueueSize` (1000 by default; past
  that the oldest are dropped), and are sent once the server is upgraded. Like
  any undelivered event, they are kept on the device and survive restarts and
  `Pug.destroy()`, unless you pass `storage: MemoryPugStorage()`.
- `Pug.identify()` keeps only the latest call, and sends it when the hold ends;
  its future completes at once. Like an undelivered event, the call is kept on
  the device and survives restarts and `Pug.destroy()`, unless you pass
  `storage: MemoryPugStorage()`, and the next launch sends it before any newer
  call. At most two calls are kept: the oldest one an earlier launch left
  waiting, which goes first, and the newest, which any newer call replaces.
  `Pug.destroy()` still clears the identity, so a call goes with the anonymous
  ID it was made under, unless an identify has landed under that ID before it
  goes, and the next launch stays anonymous. `Pug.reset()` removes the calls,
  and so do opting out and tracking consent denied at start.
- An error in the log says why, once, with a link to what to do about it. The
  default logger prints nothing, so it also goes to `debugPrint`:

  ```text
  [Pug][error] holding events: this server doesn't answer CheckCompatibility, so it is older than sdk-flutter 0.3.0 supports. They are kept (up to 1000) and sent once the server is upgraded. https://compat.pugs.dev/#sdk-flutter
  ```

  Once the server catches up, a debug message says so and everything held goes
  out: `the server now serves sdk.events.v1 minor 1; sending held events.` A
  server that deprecates a version this release speaks gets a warning, once,
  saying to upgrade the SDK.

With no answer yet, a server that can't be reached is asked again after 5
seconds, then less often, up to every 5 minutes; the first failure is a
warning, and the rest are debug messages until it answers. While holding, the
SDK asks again every 5 minutes, and at once when the app comes to the
foreground. Otherwise it refreshes the answer on the first send or `identify`
after an hour, and whenever the server answers one with `unimplemented`.
Nothing asks while tracking consent is denied, or in dry run.

**Self-hosted:** upgrade your pug server, and its workers with it, to a release
that serves `CheckCompatibility` before moving to pug_flutter 0.3.0 or later.
Route `/public.protocol.v1.ProtocolService/` to the server like the other API
paths: a proxy that answers 404 there makes a current server look older than
`CheckCompatibility`, and the SDK holds everything. To check, this should
answer with JSON listing the server's packages:

```sh
curl 'https://pug.example.com/public.protocol.v1.ProtocolService/CheckCompatibility?connect=v1&encoding=json&message=%7B%7D'
```

## Custom HTTP Client

By default the SDK sends through `package:http`'s default client, which is `dart:io`'s `HttpClient` on Android, iOS, and desktop, and the browser's on web. To send through the platform's own networking stack instead, or through a client your app already configures, pass any `package:http` `Client` as `httpClient`:

```dart
import 'package:cupertino_http/cupertino_http.dart';

await Pug.init(
  'project-id',
  PugOptions(
    apiKey: 'pug_api_key',
    httpClient: CupertinoClient.defaultSessionConfiguration(),
  ),
);
```

On Android, `CronetClient.defaultCronetEngine()` from `cronet_http` does the same. Your app owns the client: the SDK never closes it, including in `Pug.destroy()`, so you can pass the same client to a later `Pug.init()`. `httpClient` is ignored when you also set a custom `transport`, and the SDK logs a warning.

## Custom Transport Or Storage

Use a custom transport in tests or when embedding the SDK in a constrained
runtime. It also answers for the server's `CheckCompatibility` (see
[Server Compatibility](#server-compatibility)): return the server's answer, or
throw a `PugTransportException` with code `unimplemented` when the server
answers 404, which holds everything. A test transport can serve every package
it is asked about:

```dart
class TestTransport implements PugTransport {
  final events = <Event>[];

  @override
  Future<void> send(Event event) async {
    events.add(event);
  }

  @override
  Future<void> sendBatch(List<Event> batch) async {
    events.addAll(batch);
  }

  @override
  Future<void> identify(IdentifyRequest request) async {}

  @override
  Future<HelloResponse> hello(HelloRequest request) async => HelloResponse(
    packages: [
      for (final MapEntry(key: name, value: minor) in request.requires.entries)
        HelloPackage(name: name, minor: minor, status: HelloStatus.served),
    ],
  );
}

await Pug.init(
  'project-id',
  PugOptions(
    apiKey: 'test-key',
    transport: TestTransport(),
    storage: MemoryPugStorage(),
  ),
);
```

## Development

Install the Dart protobuf plugin:

```sh
dart pub global activate protoc_plugin 25.0.0
```

Generate protobuf classes:

```sh
make protos
```

Run checks:

```sh
make check
```

Individual commands:

```sh
make format
make analyze
make test
```

The SDK keeps source protos in `proto/` and generated Dart protobuf message classes in `lib/src/gen/`.

## License

Licensed under the MIT License. See [LICENSE](LICENSE).
