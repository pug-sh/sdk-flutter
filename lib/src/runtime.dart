import 'dart:async';
import 'dart:math' show Random;

import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

import 'auto_properties.dart';
import 'campaign_tracker.dart';
import 'clock_ids.dart';
import 'configuration.dart';
import 'connect_transport.dart';
import 'contracts.dart';
import 'dispatcher.dart';
import 'errors.dart';
import 'event_queue_storage.dart';
import 'events.dart';
import 'hello.dart';
import 'identity.dart';
import 'install_tracker.dart';
import 'kept_identify_store.dart';
import 'lifecycle.dart';
import 'navigation.dart';
import 'options_normalizer.dart';
import 'packages.dart';
import 'push_manager.dart';
import 'push_models.dart';
import 'route_observer.dart';
import 'state_storage.dart';
import 'tracking_consent.dart';
import 'version.dart';

// Event.kind's rule in proto/sdk/events/v1/events.proto.
final RegExp _eventKindPattern = RegExp(r'^[a-zA-Z0-9_.-]+$');

// A crawler collector's kind: the server requires the crawler's request on it
// and no identity, so it drops every SDK event of this kind.
const String _crawlerRequestKind = 'crawler_request';

class PugClient with WidgetsBindingObserver {
  PugClient({
    required this.projectId,
    required PugOptions options,
    PugClock? clock,
    PugIdGenerator? idGenerator,
    WidgetsBinding? lifecycleBinding,
    // For tests: fixes the jitter of Hello's retries and re-checks.
    @visibleForTesting Random? random,
  }) : _options = normalizePugOptions(options),
       _clock = clock ?? SystemPugClock(),
       _ids = idGenerator ?? UuidV7Generator(),
       _lifecycleBinding = lifecycleBinding,
       _autoPropertyProvider =
           options.autoPropertyProvider ?? SystemPugAutoPropertyProvider(),
       _keys = PugStorageKeys(projectId),
       _storage = SafePugStorage(
         primary: options.storage,
         fallback: MemoryPugStorage(),
         logger: SafePugLogger(options.logger),
       ) {
    if (_options.transport != null && _options.httpClient != null) {
      _options.logger.warn(
        'Pug ignores PugOptions.httpClient when a custom transport is set.',
      );
    }
    _transport =
        _options.transport ??
        ConnectPugTransport(
          endpoint: _options.endpoint,
          apiKey: _options.apiKey,
          httpClient: _options.httpClient,
          logger: _options.logger,
        );
    _hello = Hello(
      transport: _transport,
      logger: _options.logger,
      clock: _clock,
      queueCap: _options.batch.maxQueueSize,
      random: random,
      // The default logger prints nothing, so each hold's error also goes to
      // debugPrint once (spec 10). A logger of the host's own gets it alone.
      echoHold:
          options.logger is NoopPugLogger
              ? (line) => debugPrint('[Pug][error] $line')
              : null,
    )..onChange(_helloChanged);
    _dispatcher = EventDispatcher(
      queue: PugEventQueue(
        key: _keys.queue,
        storage: _storage,
        logger: _options.logger,
        maxQueueSize: _options.batch.maxQueueSize,
      ),
      transport: _transport,
      logger: _options.logger,
      batch: _options.batch,
      dryRun: _options.dryRun,
      ownsTransport: _options.transport == null,
      gate: _hello,
    );
    _consent = TrackingConsentController(
      keys: _keys,
      storage: _storage,
      logger: _options.logger,
      config: _options.trackingConsent,
    );
    _identity = PugIdentity(
      keys: _keys,
      storage: _storage,
      logger: _options.logger,
      clock: _clock,
      ids: _ids,
      config: _options.session,
    );
    _keptStore = KeptIdentifyStore(
      storage: _storage,
      key: _keys.keptIdentify,
      logger: _options.logger,
    );
    _campaign = CampaignTracker(
      keys: _keys,
      storage: _storage,
      logger: _options.logger,
    );
    _push = PushManager(
      identity: _identity,
      transport: _transport,
      logger: _options.logger,
    );
    _navigation = NavigationTracker(
      autoPageViews: _options.autoPageViews,
      logger: _options.logger,
      capture: (kind, props) => track(kind, props: props),
    );
    _install = InstallTracker(
      enabled: _options.autoInstallEvents,
      keys: _keys,
      storage: _storage,
      logger: _options.logger,
      autoProperties: _autoPropertyProvider.properties,
      installSource:
          _autoPropertyProvider is SystemPugAutoPropertyProvider
              ? _autoPropertyProvider.installSource
              : null,
      capture: (kind, props) {
        if (_disposed || !_consent.isGranted) {
          return false;
        }
        track(kind, props: props);
        return true;
      },
    );
    _lifecycle = AppLifecycleTracker(
      autoTrack: _options.autoTrack,
      capture: (kind, {required immediate}) {
        // Reported back so the tracker's foreground flag only advances when the
        // event was really captured: a consent-denied app_open would otherwise
        // leave an unpaired app_close behind once consent is granted.
        if (_disposed || !_consent.isGranted) {
          return false;
        }
        track(kind, options: TrackOptions(immediate: immediate));
        return true;
      },
      onBackground: () => unawaited(_dispatcher.flush(unpark: true)),
    );
  }

  /// [referrer] is reported by [PugRouteObserver] but not used: the tracker
  /// derives the previous route from its own last-known route, which is what
  /// the `$referrer` auto-property reflects.
  void notifyRouteChanged(String? url, String? referrer) {
    if (_disposed) {
      return;
    }
    _navigation.didChangeRoute(url);
  }

  final String projectId;
  final PugOptions _options;
  final PugClock _clock;
  final PugIdGenerator _ids;
  final WidgetsBinding? _lifecycleBinding;
  final PugAutoPropertyProvider _autoPropertyProvider;
  final PugStorageKeys _keys;
  final SafePugStorage _storage;
  late final PugTransport _transport;
  late final Hello _hello;
  late final EventDispatcher _dispatcher;
  late final TrackingConsentController _consent;
  late final PugIdentity _identity;
  late final KeptIdentifyStore _keptStore;
  late final CampaignTracker _campaign;
  late final PushManager _push;
  late final NavigationTracker _navigation;
  late final InstallTracker _install;
  late final AppLifecycleTracker _lifecycle;
  bool _disposed = false;
  bool _started = false;
  bool _ownsStorage = false;

  // Set as destroy() begins: from then on no kept or restored identify goes
  // out, and the restored call's answer changes nothing.
  bool _closing = false;

  // The latest identify() while the server can't take it yet, sent once it
  // can (spec 9.3), behind a call an earlier launch left, which goes first.
  // Both are stored too, so destroy() and a killed process don't lose them:
  // the next launch restores them.
  _PendingIdentify? _restoredIdentify;
  _PendingIdentify? _keptIdentify;
  // The restored call is out: nothing else goes until it settles.
  bool _restoredSending = false;
  int _identifyCalls = 0;

  // The anonymous ids an identify has landed under this launch.
  final Set<String> _landedAnonymousIds = <String>{};

  // Counts opt-outs: an identify made before one is no longer the app's to
  // send, even once consent is granted again. Opting out keeps the identity,
  // so the anonymous id can't tell.
  int _optOuts = 0;

  /// The client that currently owns each storage namespace.
  ///
  /// `Pug.destroy()` detaches the singleton synchronously but tears down
  /// asynchronously, so a follow-up `init()` can start a replacement client on
  /// the same keys while the outgoing one is still awaiting its final flush.
  /// The purge in [destroy] consults this so it cannot delete the
  /// replacement's identity, consent, or queue state.
  static final Map<(String, Object), PugClient> _storageOwners =
      <(String, Object), PugClient>{};

  /// Keyed by store as well as project: two clients on the same project but
  /// different [PugStorage] instances share no namespace, and a null primary
  /// means this client's own memory fallback, which nothing else holds.
  (String, Object) get _storageOwnerKey => (
    projectId,
    _options.storage ?? _storage,
  );

  /// Exposed so `Pug.logger` can surface the configured logger to callers
  /// (notably `TrackNamespace`) post-init. Safe to call before `start()`.
  PugLogger get logger => _options.logger;

  @visibleForTesting
  PugEventQueue get queue => _dispatcher.queue;

  bool get isStarted => _started;

  Future<void> start() async {
    try {
      if (projectId.trim().isEmpty) {
        _options.logger.error('Pug start skipped: projectId is required.');
        return;
      }
      if (_options.apiKey.trim().isEmpty) {
        _options.logger.error('Pug start skipped: apiKey is required.');
        return;
      }
      _lifecycleBinding?.addObserver(this);
      final key = _storageOwnerKey;
      final previousOwner = _storageOwners[key];
      if (previousOwner != null && !identical(previousOwner, this)) {
        previousOwner._releaseStorage();
      }
      _storageOwners[key] = this;
      _ownsStorage = true;
      final restarted = _started;
      _started = true;
      // Campaign capture is built but not started: the backend does not accept
      // campaign data yet, so the tracker only purges stale state on destroy.
      // Re-enabling is `await _campaign.start()` here, the campaign properties
      // in _createEvent, and the barrel export of campaign.dart.
      // Before syncInitialState so a launch app_install/app_update precedes the
      // launch app_open, and before anything else here writes a project key:
      // the install branch's prior-state probe would otherwise see this
      // launch's own state and read a fresh install as an upgrade-in-place.
      _install.check();
      // After the install probe, which must not see the profile this resolves,
      // and once per client: a second start() must not bring back calls this
      // client already holds or has sent.
      if (!restarted) {
        _restoreKeptIdentify();
      }
      _lifecycle.syncInitialState(_lifecycleBinding?.lifecycleState);
      _dispatcher.scheduleFlush();
      // Asked once state is restored, in the background: no call waits for the
      // answer, and what may not run yet waits.
      if (_consent.isGranted && !_options.dryRun) {
        _hello.start();
      }
    } catch (error, stackTrace) {
      _options.logger.error('Pug start failed.', error, stackTrace);
    }
  }

  /// Called on the outgoing client when a replacement takes over the same
  /// namespace, which `Pug.destroy()`/`init()` can do while this client is
  /// still awaiting its final flush.
  void _releaseStorage() {
    _ownsStorage = false;
    _dispatcher.release();
  }

  // The calls an earlier launch kept come back and wait for the server as they
  // did then: the first goes before any other, and a second waits behind it
  // as the latest. A call made before start() is newer than both, so it
  // stands as the latest.
  void _restoreKeptIdentify() {
    // Consent denied at start, recorded or by default, drops it, dryRun
    // included: the traits can hold personal data, and an identify never goes
    // out without the consent its events didn't get. identify() is
    // consent-gated, so memory holds nothing and this removes the stored copy.
    if (!_consent.isGranted) {
      _saveKept();
      return;
    }
    // A dryRun launch sends nothing, so it leaves the call stored for a real
    // one.
    if (_options.dryRun) {
      return;
    }
    final stored = _keptStore.load();
    if (stored.isEmpty) {
      return;
    }
    // A reset is judged against the identity the calls entered this launch
    // under, which destroy() may have changed since they were made.
    final launchAnonymousId = _identity.resolveProfile().anonymousId;
    _restoredIdentify = _storedCall(
      stored.first,
      launchAnonymousId: launchAnonymousId,
      // Below every call of this launch, which count from 1.
      number: 0,
      restored: true,
    );
    if (stored.length > 1 && _keptIdentify == null) {
      _keptIdentify = _storedCall(
        stored[1],
        launchAnonymousId: launchAnonymousId,
        number: ++_identifyCalls,
      );
    }
    _saveKept();
    _options.logger.debug(
      'Pug identify() from an earlier launch waits for the server.',
    );
  }

  _PendingIdentify _storedCall(
    StoredIdentify stored, {
    required String launchAnonymousId,
    required int number,
    bool restored = false,
  }) => _PendingIdentify(
    externalId: stored.externalId,
    traits: stored.traits,
    anonymousId: stored.anonymousId,
    deviceId: stored.deviceId,
    launchAnonymousId: launchAnonymousId,
    number: number,
    optOuts: _optOuts,
    restored: restored,
  );

  void track(
    String kind, {
    Map<String, Object?> props = const {},
    TrackOptions options = const TrackOptions(),
  }) {
    try {
      if (_disposed || !_acceptsKind(kind)) {
        return;
      }
      if (!_consent.isGranted) {
        _options.logger.debug(
          'Pug track("$kind") dropped because tracking consent is denied.',
        );
        return;
      }
      final event = _createEvent(kind, props, options.timestampMillis);
      if (event == null) {
        return;
      }
      if (_options.dryRun) {
        _options.logger.debug('Pug dry run: event ${event.kind} accepted.');
        return;
      }
      _dispatcher.dispatch(event, immediate: options.immediate);
    } catch (error, stackTrace) {
      _options.logger.error('Pug track failed.', error, stackTrace);
    }
  }

  bool _acceptsKind(String kind) {
    if (kind == _crawlerRequestKind) {
      _options.logger.warn(
        'Pug dropped event "$kind": the kind is reserved for server-side '
        'crawler collectors.',
      );
      return false;
    }
    if (_eventKindPattern.hasMatch(kind)) {
      return true;
    }
    _options.logger.warn(
      kind.trim().isEmpty
          ? 'Pug dropped an event with a blank kind.'
          : 'Pug dropped event "$kind": a kind may only contain letters, '
              'digits, "_", "." and "-".',
    );
    return false;
  }

  Future<void> identify(
    String externalId, {
    Map<String, Object?> traits = const {},
  }) async {
    if (_disposed) {
      throw StateError('Pug client is destroyed');
    }
    if (externalId.trim().isEmpty) {
      throw ArgumentError('externalId is required');
    }
    final reserved = reservedPrefixOf(externalId);
    if (reserved != null) {
      throw ArgumentError(
        'externalId must not start with the reserved "$reserved" prefix, '
        'which the server uses for ids it derives itself',
      );
    }
    if (!_consent.isGranted) {
      _options.logger.debug(
        'Pug identify() dropped because tracking consent is denied.',
      );
      return;
    }
    if (_options.dryRun) {
      _options.logger.debug('Pug dry run: identify() was not sent.');
      return;
    }
    final profile = _identity.resolveProfile();
    final deviceId = _identity.resolveDeviceId();
    final sanitizedTraits = PropertyMapper(
      logger: _options.logger,
    ).mapProperties(traits);
    final call = _PendingIdentify(
      externalId: externalId,
      traits: sanitizedTraits,
      anonymousId: profile.anonymousId,
      deviceId: deviceId,
      launchAnonymousId: profile.anonymousId,
      number: ++_identifyCalls,
      optOuts: _optOuts,
    );
    // The latest call stands: it replaces a kept one, and is kept itself while
    // identify holds or a restored call goes first, completing at once.
    if (!_hello.allows(profilesPackage) || _restoredIdentify != null) {
      _keep(call);
      return;
    }
    if (_keptIdentify != null) {
      _keep(null);
    }
    await _sendIdentify(call);
  }

  // Only the first identify() links the anonymous history to the user, so a
  // call leaves out its anonymous id and device id once an identify has landed
  // under that id. Decided as the call is sent, since a kept or restored call
  // can wait behind the call that links it.
  IdentifyRequest _requestFor(_PendingIdentify call) {
    final landed = _landedUnder(call);
    return IdentifyRequest(
      projectId: projectId,
      externalId: call.externalId,
      anonymousId: landed ? null : call.anonymousId,
      deviceId: landed ? null : call.deviceId,
      traits: call.traits,
    );
  }

  // Whether an identify has landed under the call's anonymous id: the identity
  // still has it, now with an external id, or one landed this launch, which
  // the identity can't tell once destroy() in an earlier launch moved it on.
  // An empty id is one destroy() stored as landed, before it cleared the
  // identity that recorded it.
  bool _landedUnder(_PendingIdentify call) {
    if (call.anonymousId.isEmpty ||
        _landedAnonymousIds.contains(call.anonymousId)) {
      return true;
    }
    final profile = _identity.resolveProfile();
    return profile.anonymousId == call.anonymousId &&
        profile.externalId != null;
  }

  // destroy() is about to clear the identity, the one record that an identify
  // landed under a held call's anonymous id, so such a call is stored without
  // its ids: the next launch sends it as a direct identify after a landed one
  // goes. Only a rewrite is saved: otherwise the store already matches memory,
  // or, in a dryRun launch, which restores nothing, isn't this launch's.
  void _dropLandedIds() {
    _PendingIdentify? withoutLanded(_PendingIdentify? call) =>
        call != null && _landedUnder(call) ? call.withoutIds() : call;
    final restored = withoutLanded(_restoredIdentify);
    final kept = withoutLanded(_keptIdentify);
    if (identical(restored, _restoredIdentify) &&
        identical(kept, _keptIdentify)) {
      return;
    }
    _restoredIdentify = restored;
    _keptIdentify = kept;
    _saveKept();
  }

  /// Sends [call] and applies it once it lands. Answered unimplemented, it may
  /// be kept instead. Landed or failed, it settles.
  Future<void> _sendIdentify(_PendingIdentify call) async {
    final request = _requestFor(call);
    try {
      await _transport.identify(request);
    } catch (error) {
      if (_answerIgnored(call)) {
        return;
      }
      if (error is PugTransportException &&
          error.code == 'unimplemented' &&
          await _keptAfterUnimplemented(call)) {
        return;
      }
      _settled(call);
      rethrow;
    }
    if (_answerIgnored(call)) {
      return;
    }
    final landedUnder = request.anonymousId;
    if (landedUnder != null) {
      _landedAnonymousIds.add(landedUnder);
    }
    _applyLanded(call);
    _settled(call);
  }

  // Once destroy() has begun, the restored call's answer, landed or failed,
  // changes nothing: it stays stored and first, and the next launch sends it
  // again, so the latest behind it can't go out under its anonymous id.
  bool _answerIgnored(_PendingIdentify call) => call.restored && _closing;

  // Links the call's external id, unless a reset() or destroy() landed
  // meanwhile, or the call was made under an identity an earlier launch's
  // destroy() ended.
  void _applyLanded(_PendingIdentify call) {
    if (_disposed) {
      return;
    }
    final anonymousId = _identity.resolveProfile().anonymousId;
    // reset() during the await replaced the profile, and destroy() purged it;
    // writing the captured one back would resurrect the identity the caller
    // just cleared, old anonymous id and all. The reset wins.
    if (anonymousId != call.launchAnonymousId) {
      _options.logger.debug(
        'Pug identify() completed after a reset; identity left cleared.',
      );
      return;
    }
    // Made under an identity that destroy() ended in an earlier launch: the
    // server linked that history, and this launch stays anonymous.
    if (anonymousId != call.anonymousId) {
      return;
    }
    _identity.linkExternalId(call.profile, call.externalId);
  }

  // Answered unimplemented, the server may have changed under the app: Hello
  // is asked again before anything is dropped (spec 9.4). Returns false when a
  // fresh answer lets identify run, so the call failed. Otherwise it is kept:
  // identify now holds, or the re-ask brought no answer, which leaves only the
  // one the unimplemented contradicted. A reset(), an opt-out or, for a call
  // other than the restored one, a later identify() meanwhile settles it
  // instead.
  Future<bool> _keptAfterUnimplemented(_PendingIdentify call) async {
    final fresh = await _hello.recheck();
    if (fresh && _hello.allows(profilesPackage)) {
      return false;
    }
    if (identical(call, _restoredIdentify)) {
      // Still first and stored, it goes again from the change listener: a
      // newer call doesn't settle it, and a reset() or an opt-out would have
      // dropped it.
      _restoredSending = false;
    } else if (_identity.resolveProfile().anonymousId !=
        call.launchAnonymousId) {
      _options.logger.debug(
        'Pug identify() finished after the identity was reset; it was not '
        'applied.',
      );
    } else if (call.optOuts != _optOuts) {
      _options.logger.debug(
        'Pug identify() finished after tracking consent was denied; it was not '
        'applied.',
      );
    } else if (call.number != _identifyCalls) {
      _options.logger.debug(
        'Pug identify() finished after a later identify(); the later one '
        'stands.',
      );
    } else {
      // The ask that settled the re-ask already ran the change listener, so
      // the call waits for the next one.
      _keep(call);
    }
    return true;
  }

  // Hello settled, answered or not: queued events go if they may, a parked
  // batch with them, and so does a kept identify, a restored one first.
  void _helloChanged() {
    _dispatcher.gateChanged();
    _sendWaiting();
  }

  // Sends the identify() that waits once identify may run: the restored call,
  // then the latest once the restored one settles. Nothing goes once destroy()
  // has begun.
  void _sendWaiting() {
    if (_closing || _restoredSending) {
      return;
    }
    final restored = _restoredIdentify;
    final next = restored ?? _keptIdentify;
    if (next == null || !_hello.allows(profilesPackage)) {
      return;
    }
    if (restored != null) {
      _restoredSending = true;
    } else {
      _keep(null);
    }
    unawaited(_sendKeptIdentify(next));
  }

  // The restored call, landed or failed, leaves memory and the store, and the
  // latest, which waits only behind it, may follow.
  void _settled(_PendingIdentify call) {
    if (!identical(call, _restoredIdentify)) {
      return;
    }
    _restoredIdentify = null;
    _restoredSending = false;
    _saveKept();
    _sendWaiting();
  }

  void _keep(_PendingIdentify? call) {
    _keptIdentify = call;
    _saveKept();
  }

  // Every write of the stored identify goes through here, and only while this
  // client owns the namespace: before start(), and once a replacement owns it,
  // the key isn't this client's to write.
  void _saveKept() {
    if (!_ownsStorage) {
      return;
    }
    _keptStore.save([
      for (final call in [_restoredIdentify, _keptIdentify])
        if (call != null) call.stored,
    ]);
  }

  Future<void> _sendKeptIdentify(_PendingIdentify call) async {
    try {
      await _sendIdentify(call);
    } catch (error, stackTrace) {
      // No caller awaits a kept identify, so its failure is logged here, as
      // Pug.identify() logs a direct one.
      _options.logger.error('Pug identify failed.', error, stackTrace);
    }
  }

  // Storage may hold a call memory doesn't, in a dryRun launch, so the stored
  // copy goes either way.
  void _dropKeptIdentify(String reason) {
    final held = _restoredIdentify != null || _keptIdentify != null;
    _restoredIdentify = null;
    _restoredSending = false;
    _keptIdentify = null;
    _saveKept();
    if (!held) {
      return;
    }
    _options.logger.debug(
      'Pug identify() was dropped: $reason while it waited for the server.',
    );
  }

  void reset() {
    _identity.reset();
    _dropKeptIdentify('reset() ran');
  }

  void rotate() => _identity.rotateSession();

  TrackingConsent get trackingConsent => _consent.status;

  bool get isTrackingEnabled => _consent.isGranted;

  void optInTracking() {
    _consent.optIn();
    // Granted again, Hello asks at once.
    if (_started && !_options.dryRun) {
      _hello.start();
    }
  }

  void optOutTracking() {
    _consent.optOut();
    _optOuts += 1;
    // Denied, Hello asks nothing: no timer, no foreground ask, no call.
    _hello.pause();
    _dropKeptIdentify('tracking consent was denied');
  }

  Future<void> flush() => _dispatcher.flush();

  Future<void> flushAll() => _dispatcher.flushAll();

  @internal
  Future<void> subscribePush(
    PushProvider provider, {
    PushSubscribeOptions options = const PushSubscribeOptions(),
  }) async {
    if (_disposed) {
      _options.logger.warn('Pug push subscribe skipped: client is destroyed.');
      return;
    }
    await _push.subscribe(provider, options: options);
  }

  @internal
  Future<void> unsubscribePush(PushProvider provider) =>
      _push.unsubscribe(provider);

  @internal
  void trackNotificationOpened(Map<Object?, Object?> data) =>
      _trackNotification('notification_clicked', data);

  @internal
  void trackNotificationReceived(Map<Object?, Object?> data) =>
      _trackNotification('notification_received', data);

  @internal
  void trackNotificationDismissed(Map<Object?, Object?> data) =>
      _trackNotification('notification_dismissed', data);

  void _trackNotification(String kind, Map<Object?, Object?> data) {
    // Notification callbacks often fire while backgrounded; send immediately so
    // the event is not stranded in the queue if the OS suspends the process.
    track(
      kind,
      props: notificationEventProperties(data),
      options: const TrackOptions(immediate: true),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle.handleStateChange(state);
    // Coming to the foreground asks at once while anything holds or no answer
    // is known.
    if (state == AppLifecycleState.resumed) {
      _hello.foreground();
    }
  }

  Future<void> destroy() async {
    if (_disposed) {
      return;
    }
    _closing = true;
    // Nothing is asked from here on, and an ask in flight ends, so a send or
    // identify waiting on its re-ask settles with no fresh answer and is kept:
    // destroy never waits for Hello. The last answer still decides the final
    // flush.
    _hello.close();
    _dispatcher.cancelScheduledFlush();
    try {
      // Best-effort final flush so queued events get a real send attempt before
      // the storage purge below, rather than racing it.
      await _dispatcher.flushAll(unpark: true);
    } catch (error, stackTrace) {
      _options.logger.error(
        'Pug final flush during destroy failed.',
        error,
        stackTrace,
      );
    } finally {
      // Teardown must run even if the flush above throws, or the client would
      // leak its lifecycle observer, link subscription, and timers. It is
      // guarded in turn so a throwing host logger or storage cannot leave the
      // client half-destroyed.
      try {
        // Surface undelivered events so the loss is loud, not silent: the final
        // flush above already logged a misleading "will be retried" on a
        // transient failure, but the queue is about to be purged below.
        final ownsStorage = _ownsStorage;
        final undelivered = _dispatcher.pending;
        // Held, parked, or before the first answer, the events wait on the
        // device for the next init(); otherwise the queue is purged as before.
        // The gate is consulted only with events to keep.
        final keepQueue =
            undelivered > 0 &&
            (_dispatcher.parked || !_hello.allows(eventsPackage));
        if (ownsStorage && undelivered > 0 && !keepQueue) {
          _options.logger.warn(
            'Pug.destroy discarded $undelivered undelivered event(s) that '
            'could not be flushed.',
          );
        }
        // Cancels a timer the final flush may have rescheduled on a transient
        // failure, then closes the queue and transport.
        _dispatcher.dispose(persistQueue: ownsStorage);
        _campaign.dispose();
        _lifecycleBinding?.removeObserver(this);
        // Only clear the shared route hook if it still points at this client; a
        // follow-up init() may have already rebound it to a new client, since
        // destroy() detaches the singleton synchronously and need not be
        // awaited.
        if (PugRouteObserver.onRouteChanged == notifyRouteChanged) {
          PugRouteObserver.onRouteChanged = null;
        }
        if (ownsStorage) {
          _storageOwners.remove(_storageOwnerKey);
          _dropLandedIds();
          _identity.clear();
          _campaign.clear();
          if (keepQueue) {
            _options.logger.debug(
              'Pug.destroy kept $undelivered queued event(s) the server cannot '
              'take yet; they wait for the next init().',
            );
          } else {
            _storage.remove(_keys.queue);
          }
          if (_restoredIdentify != null || _keptIdentify != null) {
            _options.logger.debug(
              'Pug.destroy kept identify() for the next init().',
            );
          }
          _storage.remove(_keys.lastVersion);
        } else {
          _options.logger.debug(
            'Pug.destroy left the stored state for "$projectId" alone: this '
            'client does not own that storage namespace.',
          );
        }
        _navigation.clear();
      } catch (error, stackTrace) {
        _options.logger.error(
          'Pug destroy teardown failed.',
          error,
          stackTrace,
        );
      }
      _hello.destroy();
      _disposed = true;
    }
  }

  Event? _createEvent(
    String kind,
    Map<String, Object?> props,
    int? timestampMillis,
  ) {
    final session = _identity.resolveSession();
    final profile = _identity.resolveProfile();
    final mapper = PropertyMapper(logger: _options.logger);
    final customProperties = mapper.mapEventProperties(kind, props);
    if (customProperties == null) {
      return null;
    }
    final currentRoute = _navigation.url;
    final previousRoute = _navigation.referrer;
    final autoProperties = mapper.mapAutoProperties({
      r'$projectId': projectId,
      r'$sdkVersion': pugSdkVersion,
      if (currentRoute != null) r'$url': currentRoute,
      if (previousRoute != null) r'$referrer': previousRoute,
      ..._autoPropertyProvider.properties(),
    });
    final now = _clock.nowMillis();
    final updatedSession = _identity.touchSession(session, now);
    return Event(
      eventId: _ids.nextId(),
      projectId: projectId,
      kind: kind,
      sessionId: updatedSession.sessionId,
      distinctId: profile.externalId ?? profile.anonymousId,
      occurTime: timestampMillis ?? now,
      customProperties: customProperties,
      autoProperties: autoProperties,
    );
  }
}

/// One identify() call: who it identifies, its traits, the anonymous id and
/// device id it was made under, the identity it entered this launch under,
/// its place among the calls, and the opt-outs before it.
class _PendingIdentify {
  const _PendingIdentify({
    required this.externalId,
    required this.traits,
    required this.anonymousId,
    required this.deviceId,
    required this.launchAnonymousId,
    required this.number,
    required this.optOuts,
    this.restored = false,
  });

  final String externalId;
  final Map<String, PropertyValue> traits;
  final String anonymousId;
  final String deviceId;

  /// The identity's anonymous id when the call entered this launch: its own
  /// for a call made now, and the identity's at start for a stored one, which
  /// destroy() may have changed since. A reset is judged against it.
  final String launchAnonymousId;
  final int number;
  final int optOuts;

  /// The call an earlier launch left first.
  final bool restored;

  /// The profile it was made under, as the link needs it.
  ProfileState get profile => ProfileState(anonymousId: anonymousId);

  /// The call with no anonymous id or device id, as destroy() stores it once
  /// an identify has landed under its id. An empty id links nothing.
  _PendingIdentify withoutIds() => _PendingIdentify(
    externalId: externalId,
    traits: traits,
    anonymousId: '',
    deviceId: '',
    launchAnonymousId: launchAnonymousId,
    number: number,
    optOuts: optOuts,
    restored: restored,
  );

  /// The call as a later launch reads it back.
  StoredIdentify get stored => StoredIdentify(
    externalId: externalId,
    traits: traits,
    anonymousId: anonymousId,
    deviceId: deviceId,
  );
}
