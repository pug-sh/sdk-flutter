import 'dart:async';
import 'dart:math';

import 'configuration.dart';
import 'connect_transport.dart';
import 'contracts.dart';
import 'errors.dart';
import 'event_queue_storage.dart';
import 'events.dart';
import 'hello.dart';
import 'packages.dart';

/// Owns delivery: the queue, the transport, the flush timer, and the policy
/// for what a failed send means.
///
/// Permanent transport failures drop the batch or event; transient ones roll
/// back and retry with backoff. See `## Design Invariants` in the repository
/// guide: the queue's lock/commit/rollback protocol is what keeps in-flight
/// events from being dropped, so it is interpreted here and nowhere else.
///
/// While the gate holds events, nothing is sent and no timer starts: they stay
/// queued until a flush finds them allowed. A batch answered unimplemented
/// whose re-ask brings no fresh answer parks the same way, at the head of the
/// queue, until [gateChanged], destroy's final flush or the background flush.
class EventDispatcher {
  EventDispatcher({
    required PugEventQueue queue,
    required PugTransport transport,
    required PugLogger logger,
    required BatchConfig batch,
    required bool dryRun,
    required bool ownsTransport,
    required Gate gate,
  }) : _queue = queue,
       _transport = transport,
       _logger = logger,
       _batch = batch,
       _dryRun = dryRun,
       _ownsTransport = ownsTransport,
       _gate = gate;

  final PugEventQueue _queue;
  final PugTransport _transport;
  final PugLogger _logger;
  final BatchConfig _batch;
  final bool _dryRun;

  /// False when the host injected the transport: it may be shared with another
  /// client, and closing its http.Client would wedge that one's sends behind a
  /// "Client is already closed" error the retry policy treats as transient.
  final bool _ownsTransport;
  final Gate _gate;
  Timer? _flushTimer;

  // Whether the pending flush timer is a failed send's retry, which
  // gateChanged() leaves to send.
  bool _retryPending = false;

  // Set when a re-ask brings no fresh answer: nothing is sent and no timer
  // starts until the gate settles again, a drain or the background flush.
  bool _parked = false;
  Future<void> _inFlight = Future<void>.value();
  bool _disposed = false;
  bool _released = false;

  PugEventQueue get queue => _queue;

  /// Whether a batch waits for the gate to settle again.
  bool get parked => _parked;

  /// Counts locked events too: a batch that is in flight when `destroy()` runs
  /// is still undelivered, and reporting only [PugEventQueue.size] would make
  /// the discarded-events warning miss exactly that case.
  int get pending => _queue.totalSize;

  void dispatch(Event event, {required bool immediate}) {
    if (immediate) {
      // Held or parked, an immediate event only joins the queue.
      if (_parked || !_gate.allows(eventsPackage)) {
        _queue.push(event);
        return;
      }
      unawaited(_sendImmediateOrQueue(event));
      return;
    }
    _queue.push(event);
    if (_queue.size >= _batch.maxSize) {
      unawaited(flush());
    } else {
      scheduleFlush();
    }
  }

  /// Flushes serially: a call made while a batch is in flight queues behind it
  /// rather than returning a no-op, so [flushAll] can wait for work it did not
  /// start. [unpark] sends a parked batch too, as going to the background
  /// does; otherwise a parked batch waits for [gateChanged].
  Future<void> flush({bool unpark = false}) {
    if (unpark) {
      _parked = false;
    }
    if (_disposed || _released || _dryRun) {
      return _inFlight;
    }
    final next = _inFlight.then((_) => _flushOnce());
    _inFlight = next;
    return next;
  }

  /// Sends every queued event. [unpark] sends a parked batch too, as
  /// destroy's final flush does; Pug.flush() leaves it to [gateChanged], so
  /// an app that flushes often can't resend a batch the server refused.
  Future<void> flushAll({bool unpark = false}) async {
    if (unpark) {
      _parked = false;
    }
    await _inFlight;
    while (!_disposed && !_released && !_dryRun && _queue.size > 0) {
      final before = _queue.size;
      await flush();
      if (_queue.size >= before) {
        break;
      }
    }
  }

  void scheduleFlush({bool withBackoff = false}) {
    if (_disposed) {
      return;
    }
    // Held or parked, no timer waits: the gate's change listener sends once
    // events may run. The gate is consulted only with events to send, so an
    // app that sends nothing never logs a hold.
    if (_queue.size > 0 && (_parked || !_gate.allows(eventsPackage))) {
      return;
    }
    _flushTimer?.cancel();
    final wait =
        withBackoff
            ? Duration(milliseconds: max(_batch.maxWaitMs, 1000) * 2)
            : Duration(milliseconds: _batch.maxWaitMs);
    _retryPending = withBackoff;
    _flushTimer = Timer(wait, () {
      _retryPending = false;
      unawaited(flush());
    });
  }

  void cancelScheduledFlush() {
    _flushTimer?.cancel();
    _retryPending = false;
  }

  /// The gate settled, answered or not. A parked batch goes again now;
  /// otherwise queued events go unless a failed send's retry is pending, which
  /// is left to send them. A retry that came due while events held armed
  /// nothing, so this sends it.
  void gateChanged() {
    if (_parked) {
      _parked = false;
    } else if (_retryPending) {
      return;
    }
    unawaited(flush());
  }

  /// Another client has taken over this queue's storage namespace and has
  /// already adopted its persisted events: stop sending, so they are not
  /// delivered twice, and stop persisting, so the new owner's writes stand.
  void release() {
    _released = true;
    _queue.detachStorage();
  }

  /// [persistQueue] is false when the caller no longer owns the storage
  /// namespace: writing the queue back would clobber a replacement client's.
  void dispose({bool persistQueue = true}) {
    _disposed = true;
    cancelScheduledFlush();
    if (persistQueue) {
      _queue.dispose();
    }
    if (_ownsTransport && _transport is ConnectPugTransport) {
      _transport.close();
    }
  }

  Future<void> _flushOnce() async {
    if (_disposed || _released || _dryRun || _queue.size == 0) {
      return;
    }
    // Held or parked, nothing is sent and no timer starts.
    if (_parked || !_gate.allows(eventsPackage)) {
      return;
    }
    try {
      final events = _queue.lock(_batch.maxSize);
      if (events.isEmpty) {
        return;
      }
      await _transport.sendBatch(events);
      // destroy() can land across the await; committing or rolling back then
      // re-persists this batch into a queue key it has already purged.
      if (_disposed) {
        return;
      }
      _queue.commit();
    } on PugTransportException catch (error, stackTrace) {
      if (!_disposed) {
        await _batchFailed(error);
      }
      if (error.stackTrace != null) {
        _logger.debug(error.stackTrace.toString());
      }
      _logger.debug(stackTrace.toString());
    } catch (error, stackTrace) {
      _logger.error(
        'Pug dropped a batch after an unexpected transport failure.',
        error,
        stackTrace,
      );
      if (!_disposed) {
        _queue.commit();
      }
      _logger.debug(stackTrace.toString());
    }
  }

  /// A permanent failure drops the batch, but unimplemented asks the gate
  /// again first: a server that stopped serving events holds them instead.
  Future<void> _batchFailed(PugTransportException error) async {
    if (!error.isPermanent) {
      _logger.warn('Pug batch send failed; it will be retried.');
      _queue.rollback();
      scheduleFlush(withBackoff: true);
      return;
    }
    if (error.code == 'unimplemented') {
      final fresh = await _gate.recheck();
      // Destroyed during the re-ask: the batch is already stored, locked, and
      // nothing may touch the key destroy() owns now.
      if (_disposed) {
        return;
      }
      if (!fresh) {
        // The last answer is the one this send just contradicted, so it
        // decides nothing: the batch waits at the head of the queue for the
        // gate to settle again.
        _logger.warn(
          'Pug batch send failed; it will be retried once CheckCompatibility '
          'is asked again.',
        );
        _queue.rollback();
        _park();
        return;
      }
      if (!_gate.allows(eventsPackage)) {
        _queue.rollback();
        return;
      }
    }
    _logger.error('Pug dropped a permanently rejected batch.', error);
    _queue.commit();
  }

  void _park() {
    _parked = true;
    cancelScheduledFlush();
  }

  Future<void> _sendImmediateOrQueue(Event event) async {
    try {
      await _transport.send(event);
    } on PugTransportException catch (error) {
      if (!error.isPermanent) {
        if (!_disposed && !_released) {
          _queue.push(event);
          scheduleFlush(withBackoff: true);
        }
        return;
      }
      if (error.code == 'unimplemented') {
        final fresh = await _gate.recheck();
        if (_disposed || _released) {
          return;
        }
        if (!fresh) {
          _logger.warn(
            'Pug event send failed; it will be retried once CheckCompatibility '
            'is asked again.',
          );
          _queue.push(event);
          _park();
          return;
        }
        if (!_gate.allows(eventsPackage)) {
          _queue.push(event);
          return;
        }
      }
      _logger.error('Pug dropped a permanently rejected event.', error);
    } catch (error, stackTrace) {
      _logger.error(
        'Pug dropped an event after an unexpected transport failure.',
        error,
        stackTrace,
      );
    }
  }
}
