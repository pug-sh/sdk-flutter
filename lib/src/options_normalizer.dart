import 'dart:math';

import 'configuration.dart';
import 'contracts.dart';
import 'url_redaction.dart';

/// Clamps caller-supplied options to values the runtime can work with and wraps
/// the logger so a throwing host logger cannot break the SDK.
PugOptions normalizePugOptions(PugOptions options) {
  final logger = SafePugLogger(options.logger);
  return PugOptions(
    apiKey: options.apiKey,
    endpoint: options.endpoint,
    batch: BatchConfig(
      maxSize: max(options.batch.maxSize, 1),
      maxWaitMs: max(options.batch.maxWaitMs, 0),
      maxQueueSize: max(options.batch.maxQueueSize, 1),
    ),
    session: options.session,
    autoTrack: options.autoTrack,
    autoPageViews: options.autoPageViews,
    autoInstallEvents: options.autoInstallEvents,
    redactUrlParams: _normalizeRedaction(options.redactUrlParams, logger),
    dryRun: options.dryRun,
    trackingConsent: options.trackingConsent,
    logger: logger,
    storage: options.storage,
    transport: options.transport,
    httpClient: options.httpClient,
    autoPropertyProvider: options.autoPropertyProvider,
  );
}

// An empty list matches nothing, so it would turn redaction off without saying
// so, and a filter that came up empty is enough to pass one.
UrlRedaction _normalizeRedaction(UrlRedaction redaction, PugLogger logger) {
  if (redaction.params?.isEmpty ?? false) {
    logger.warn(
      'Pug ignores an empty UrlRedaction.only() and redacts the built-in list. '
      'Use UrlRedaction.none() to turn redaction off.',
    );
    return const UrlRedaction.defaults();
  }
  return redaction;
}
