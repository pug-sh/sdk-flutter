import 'dart:async';
import 'dart:math';

import 'clock_ids.dart';
import 'contracts.dart';
import 'errors.dart';
import 'hello_models.dart';
import 'packages.dart';
import 'protocol_versions.dart';
import 'version.dart';

const String _sdkName = 'sdk-flutter';
const String _sdk = '$_sdkName $pugSdkVersion';
const String _compat = 'https://compat.pugs.dev/#';
const int _firstRetryMs = 5000;
const int _fiveMinutesMs = 300000;
const int _hourMs = 3600000;

/// What a send path asks before it sends.
abstract interface class Gate {
  /// Whether the latest answer lets [package] run.
  bool allows(String package);

  /// Asks now, or joins the ask in flight; completes once it settles, with
  /// whether it brought a fresh answer. Completes at once, with false, while
  /// paused or destroyed.
  Future<bool> recheck();
}

/// The server's answer to Hello: which packages it serves, at which minor. A
/// package the answer doesn't let run is held: kept, not sent, and logged
/// once. The answer lives in memory, per launch.
class Hello implements Gate {
  Hello({
    required PugTransport transport,
    required PugLogger logger,
    required PugClock clock,
    required int queueCap,
    Map<String, int> requires = protocolRequires,
    Random? random,
    void Function(String line)? echoHold,
  }) : _transport = transport,
       _logger = logger,
       _clock = clock,
       _queueCap = queueCap,
       _requires = requires,
       _random = random ?? Random(),
       _echoHold = echoHold,
       _request = HelloRequest(
         sdk: _sdkName,
         sdkVersion: pugSdkVersion,
         requires: requires,
       );

  final PugTransport _transport;
  final PugLogger _logger;
  final PugClock _clock;
  final int _queueCap;
  final Map<String, int> _requires;
  final Random _random;

  /// Also gets each hold's error line: the client passes debugPrint's when
  /// its logger is the default, which prints nothing.
  final void Function(String line)? _echoHold;
  final HelloRequest _request;

  _Answer? _answer;
  int _answeredAt = 0;
  int _failures = 0;
  _Ask? _inFlight;
  Timer? _timer;

  // Paused until start(), so with consent denied at launch, or in dryRun,
  // nothing asks.
  bool _paused = true;
  bool _destroyed = false;
  final List<void Function()> _listeners = <void Function()>[];

  // Packages an operation has consulted the gate for: only those get a hold
  // line.
  final Set<String> _asked = <String>{};
  final Map<String, String> _logged = <String, String>{};
  final Set<String> _warned = <String>{};

  /// Asks at once: the first ask, or again after [pause]. Idempotent while an
  /// ask is in flight.
  void start() {
    if (_destroyed || !_paused) {
      return;
    }
    _paused = false;
    if (_inFlight == null) {
      _ask();
    }
  }

  /// Stops asking: cancels the timer. An ask in flight still lands, and
  /// schedules nothing.
  void pause() {
    _paused = true;
    _cancelTimer();
  }

  /// For destroy: pauses, and abandons the ask in flight, so a recheck waiting
  /// on it completes at once with false; its answer, whenever it comes,
  /// records, schedules, logs and notifies nothing. The last answer still
  /// decides [allows], for the final flush.
  void close() {
    pause();
    _abandon();
  }

  /// Also logs a hold once, its end at debug and a deprecation once; past an
  /// hour, refreshes in the background.
  @override
  bool allows(String package) {
    if (_destroyed) {
      return false;
    }
    _asked.add(package);
    if (_stale()) {
      _ask();
    }
    return _report(package);
  }

  @override
  Future<bool> recheck() {
    if (_destroyed || _paused) {
      return Future<bool>.value(false);
    }
    return (_inFlight ?? _ask()).settled;
  }

  /// Asks at once while any package holds or no answer is known, unless paused
  /// or an ask is in flight.
  void foreground() {
    if (_destroyed || _paused || _inFlight != null) {
      return;
    }
    if (_holdsAny()) {
      _ask();
    }
  }

  /// Runs [listener] after every settled ask, failures included.
  void onChange(void Function() listener) {
    _listeners.add(listener);
  }

  /// Stops for good; an answer in flight is ignored.
  void destroy() {
    _destroyed = true;
    _cancelTimer();
    _abandon();
    _listeners.clear();
  }

  _Ask _ask() {
    _cancelTimer();
    final ask = _Ask();
    _inFlight = ask;
    unawaited(_run(ask));
    return ask;
  }

  Future<void> _run(_Ask ask) async {
    _Answer? answer;
    Object? failure;
    try {
      // Future.sync turns a transport that throws before it returns a future
      // into a failed one, so an ask always lands after the call that made it.
      final response = await Future.sync(() => _transport.hello(_request));
      answer = _Answer(response.packages);
    } on PugTransportException catch (error) {
      // Only unimplemented means the server is older than Hello; anything else
      // is a failure to retry.
      if (error.code == 'unimplemented') {
        answer = const _Answer.noHello();
      } else {
        failure = error;
      }
    } catch (error) {
      // A custom transport's stub fails too, and is retried: never a crash,
      // and never read as a server older than Hello.
      failure = error;
    }
    if (!identical(_inFlight, ask)) {
      // close() or destroy() abandoned it.
      return;
    }
    _inFlight = null;
    if (answer != null) {
      _answered(answer);
    } else {
      _retryLater(failure!);
    }
    for (final package in _asked) {
      _report(package);
    }
    for (final listener in List.of(_listeners)) {
      try {
        listener();
      } catch (error, stackTrace) {
        _logger.error(
          'Pug CheckCompatibility change listener failed.',
          error,
          stackTrace,
        );
      }
    }
    ask.settle(fresh: answer != null);
  }

  void _abandon() {
    _inFlight?.settle(fresh: false);
    _inFlight = null;
  }

  void _answered(_Answer answer) {
    _failures = 0;
    _answer = answer;
    _answeredAt = _clock.nowMillis();
    if (_holdsAny()) {
      _schedule(_jitter(_fiveMinutesMs));
    }
  }

  // A failed refresh keeps the last answer.
  void _retryLater(Object failure) {
    _failures += 1;
    final delayMs = _retryDelayMs();
    final detail = _detail(failure);
    if (_answer == null && _failures == 1) {
      _logger.warn(
        'CheckCompatibility failed ($detail); nothing is sent until the '
        'server answers. Retrying in $delayMs ms; until it answers, failures '
        'are logged at debug level',
      );
    } else {
      _logger.debug(
        'CheckCompatibility failed ($detail); retrying in $delayMs ms',
      );
    }
    _schedule(delayMs);
  }

  // An hour-old answer is asked again by the next operation that consults it,
  // in the background: no timer runs only to refresh, and a pending timer
  // asks anyway.
  bool _stale() =>
      _answer != null &&
      !_paused &&
      _inFlight == null &&
      _timer == null &&
      _clock.nowMillis() - _answeredAt >= _hourMs;

  // With no answer yet, nothing runs either.
  bool _holdsAny() => _requires.keys.any((package) => !_runs(package));

  bool _runs(String package) => _verdict(package) is _Runs;

  // Logs a hold once per line, its end at debug and a deprecation once per
  // package; returns whether the package may run.
  bool _report(String package) {
    final verdict = _verdict(package);
    final held = _logged[package];
    switch (verdict) {
      case _Holds(:final line):
        if (line != held) {
          _logger.error(line);
          _echoHold?.call(line);
          _logged[package] = line;
        }
      case _Runs(:final entry):
        if (held != null) {
          _logged.remove(package);
          _logger.debug(
            'the server now serves $package minor ${entry.minor}; sending held '
            '${_operation(package)}.',
          );
        }
        if (entry.status == HelloStatus.deprecated && _warned.add(package)) {
          _logger.warn(_deprecation(entry));
        }
      case _Waiting():
        break;
    }
    return verdict is _Runs;
  }

  _Verdict _verdict(String package) {
    final answer = _answer;
    if (answer == null) {
      return const _Waiting();
    }
    final packages = answer.packages;
    if (packages == null) {
      return _olderServer(
        package,
        "this server doesn't answer CheckCompatibility, so it is older than "
        '$_sdk supports',
      );
    }
    final need = _requires[package] ?? 1;
    final needs = '$_sdk needs minor $need or later';
    // A package listed twice: the first entry counts.
    final entry = _first(packages, package);
    if (entry == null) {
      return _olderServer(
        package,
        "this server doesn't serve $package yet, and $needs",
      );
    }
    return switch (entry.status) {
      HelloStatus.served || HelloStatus.deprecated =>
        entry.minor >= need
            ? _Runs(entry)
            : _olderServer(
              package,
              'this server serves $package minor ${entry.minor}, and $needs',
            ),
      HelloStatus.disabled => _unavailable(
        package,
        'this server has $package turned off',
      ),
      HelloStatus.removed => _unavailable(
        package,
        'this server no longer serves $package; upgrade $_sdkName past '
        '$pugSdkVersion',
      ),
      // A status newer than this release, or none: holding loses nothing,
      // running might.
      HelloStatus.unknown => _unavailable(
        package,
        "this server marks $package with a status $_sdk doesn't know; upgrade "
        '$_sdkName',
      ),
    };
  }

  // Behind, missing or older than Hello: what is held waits for a server
  // upgrade. Links the SDK's anchor.
  _Holds _olderServer(String package, String facts) => _Holds(
    'holding ${_operation(package)}: $facts. ${_kept(package)} '
    '$_compat$_sdkName',
  );

  // Disabled, removed or a status this release doesn't know. Links the
  // package's anchor.
  _Holds _unavailable(String package, String facts) =>
      _Holds('holding ${_operation(package)}: $facts. $_compat$package');

  // protocolRequires names exactly the events and profiles packages
  // (packages_test.dart), so a package other than events is identify's.
  String _operation(String package) =>
      package == eventsPackage ? 'events' : 'identify';

  String _kept(String package) =>
      package == eventsPackage
          ? 'They are kept (up to $_queueCap) and sent once the server is '
              'upgraded.'
          : 'The latest identify is kept and sent once the server is upgraded.';

  String _deprecation(HelloPackage entry) {
    final package = entry.name;
    final notice =
        entry.sunset.isEmpty
            ? 'this server has deprecated $package'
            : 'pug releases from ${entry.sunset} may stop serving $package';
    return '$notice; upgrade $_sdkName. $_compat$package';
  }

  void _schedule(int delayMs) {
    if (_paused) {
      return;
    }
    _timer = Timer(Duration(milliseconds: delayMs), () {
      _timer = null;
      _ask();
    });
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  // 5 s, doubling, capped at 5 minutes.
  int _retryDelayMs() {
    var delayMs = _firstRetryMs;
    for (var i = 1; i < _failures && delayMs < _fiveMinutesMs; i += 1) {
      delayMs = min(delayMs * 2, _fiveMinutesMs);
    }
    return _jitter(delayMs);
  }

  // Plus or minus 20%, so the devices a deploy restarted don't all ask again
  // in step.
  int _jitter(int ms) => (ms * (0.8 + 0.4 * _random.nextDouble())).toInt();
}

/// What a failed ask logs: the transport's code and message, or the error.
String _detail(Object failure) => switch (failure) {
  PugTransportException(code: final String code, :final message) =>
    '$code: $message',
  PugTransportException(:final message) => message,
  _ => '$failure',
};

HelloPackage? _first(List<HelloPackage> packages, String name) {
  for (final package in packages) {
    if (package.name == name) {
      return package;
    }
  }
  return null;
}

/// One ask: settles with whether it brought an answer, false when it failed or
/// close() or destroy() abandoned it.
class _Ask {
  final Completer<bool> _settled = Completer<bool>();

  Future<bool> get settled => _settled.future;

  void settle({required bool fresh}) {
    if (!_settled.isCompleted) {
      _settled.complete(fresh);
    }
  }
}

/// An answer: the packages the server listed, or, when Hello itself answered
/// unimplemented, none, since the server is older than Hello and every
/// package holds.
class _Answer {
  const _Answer(List<HelloPackage> this.packages);

  const _Answer.noHello() : packages = null;

  final List<HelloPackage>? packages;
}

sealed class _Verdict {
  const _Verdict();
}

// No answer yet: nothing runs, and the ask logs its own failures.
class _Waiting extends _Verdict {
  const _Waiting();
}

class _Runs extends _Verdict {
  const _Runs(this.entry);

  final HelloPackage entry;
}

class _Holds extends _Verdict {
  const _Holds(this.line);

  final String line;
}
