import 'package:flutter/foundation.dart';

import 'events.dart';
import 'hello_models.dart';

abstract interface class PugLogger {
  void debug(String message);
  void warn(String message);
  void error(String message, [Object? error, StackTrace? stackTrace]);
}

class NoopPugLogger implements PugLogger {
  const NoopPugLogger();

  @override
  void debug(String message) {}

  @override
  void warn(String message) {}

  @override
  void error(String message, [Object? error, StackTrace? stackTrace]) {}
}

class DebugPrintPugLogger implements PugLogger {
  const DebugPrintPugLogger();

  @override
  void debug(String message) => debugPrint('[Pug] $message');

  @override
  void warn(String message) => debugPrint('[Pug][warn] $message');

  @override
  void error(String message, [Object? error, StackTrace? stackTrace]) {
    debugPrint('[Pug][error] $message${error == null ? '' : ' $error'}');
  }
}

class SafePugLogger implements PugLogger {
  const SafePugLogger(this.delegate);

  final PugLogger delegate;

  @override
  void debug(String message) {
    try {
      delegate.debug(message);
    } catch (error) {
      _logLoggerFailure('debug', error);
    }
  }

  @override
  void warn(String message) {
    try {
      delegate.warn(message);
    } catch (error) {
      _logLoggerFailure('warn', error);
    }
  }

  @override
  void error(String message, [Object? error, StackTrace? stackTrace]) {
    try {
      delegate.error(message, error, stackTrace);
    } catch (loggerError) {
      _logLoggerFailure('error', loggerError);
    }
  }

  void _logLoggerFailure(String level, Object error) {
    try {
      debugPrint('[Pug][logger] $level log handler failed: $error');
    } catch (_) {}
  }
}

abstract interface class PugStorage {
  String? getString(String key);
  void setString(String key, String value);
  void remove(String key);
}

class MemoryPugStorage implements PugStorage {
  final Map<String, String> _values = <String, String>{};

  @override
  String? getString(String key) => _values[key];

  @override
  void setString(String key, String value) {
    _values[key] = value;
  }

  @override
  void remove(String key) {
    _values.remove(key);
  }
}

class SafePugStorage implements PugStorage {
  SafePugStorage({
    required PugStorage? primary,
    required PugStorage fallback,
    required PugLogger logger,
  }) : _primary = primary,
       _fallback = fallback,
       _logger = logger;

  final PugStorage? _primary;
  final PugStorage _fallback;
  final PugLogger _logger;
  bool _useFallback = false;

  @override
  String? getString(String key) =>
      _guard(() => _active.getString(key), () => _fallback.getString(key));

  @override
  void setString(String key, String value) => _guard(
    () => _active.setString(key, value),
    () => _fallback.setString(key, value),
  );

  @override
  void remove(String key) =>
      _guard(() => _active.remove(key), () => _fallback.remove(key));

  PugStorage get _active => _useFallback ? _fallback : (_primary ?? _fallback);

  T _guard<T>(T Function() action, T Function() fallback) {
    try {
      return action();
    } catch (error, stackTrace) {
      _logger.warn('Pug persistent storage failed; using memory fallback.');
      _logger.debug(error.toString());
      _logger.debug(stackTrace.toString());
      _useFallback = true;
      return fallback();
    }
  }
}

abstract interface class PugTransport {
  Future<void> send(Event event);
  Future<void> sendBatch(List<Event> events);
  Future<void> identify(IdentifyRequest request);

  /// Asks the server's Hello which packages it serves, and at which minor,
  /// without the API key. Throw a [PugTransportException] with code
  /// `unimplemented` when the server doesn't know Hello (HTTP 404); any other
  /// failure is retried. Until an answer lets them run, events and identify
  /// are kept.
  Future<HelloResponse> hello(HelloRequest request);
}
