import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

import 'contracts.dart';
import 'url_redaction.dart';

/// Holds the current/previous route and emits the navigation event kind the
/// proto allows on the running platform.
///
/// Route state feeds the `$url`/`$referrer` auto-properties attached to every
/// event (matching the web SDK), so it is tracked even when [autoPageViews] is
/// disabled. Only the navigation event itself is gated; it carries no explicit
/// url/referrer props and relies on the auto-properties instead.
///
/// Routes are redacted as they are stored, so `$url`, `$referrer` and
/// `screenName` can't disagree.
class NavigationTracker {
  NavigationTracker({
    required bool autoPageViews,
    required UrlRedaction redaction,
    required PugLogger logger,
    required void Function(String kind, Map<String, Object?> props) capture,
  }) : _autoPageViews = autoPageViews,
       _redaction = redaction,
       _logger = logger,
       _capture = capture;

  final bool _autoPageViews;
  final UrlRedaction _redaction;
  final PugLogger _logger;
  final void Function(String kind, Map<String, Object?> props) _capture;
  String? _reportedRoute;
  String? _currentRoute;
  String? _previousRoute;
  bool _warnedNoNavPlatform = false;

  String? get url => _currentRoute;

  String? get referrer => _previousRoute;

  void didChangeRoute(String? route) {
    // Compared as reported: two routes that differ only in a redacted value are
    // still a change.
    if (route == _reportedRoute) {
      return;
    }
    _reportedRoute = route;
    final url = route == null ? null : redactUrl(route, _redaction);
    _previousRoute = _currentRoute;
    _currentRoute = url;
    if (!_autoPageViews) {
      return;
    }
    // A null or empty route (the last route being removed) advances route
    // state but names no destination, so no navigation event is emitted on any
    // platform — screen_view requires a non-empty screenName and a page_view
    // with no $url says nothing.
    if (url == null || url.isEmpty) {
      return;
    }
    if (kIsWeb) {
      _capture('page_view', const {});
      return;
    }
    // Navigation events are platform-limited in the proto: page_view is
    // web-only and screen_view covers iOS/Android only. Desktop (macOS,
    // Windows, Linux) and other native targets have no matching kind, so they
    // emit no navigation event — the route state updated above still feeds the
    // $url/$referrer auto-properties on later events.
    final platform = defaultTargetPlatform;
    final emitsScreenView =
        platform == TargetPlatform.iOS || platform == TargetPlatform.android;
    if (!emitsScreenView) {
      _warnUnsupportedNavPlatformOnce(platform, url);
      return;
    }
    _capture('screen_view', {'screenName': url});
  }

  void clear() {
    _reportedRoute = null;
    _currentRoute = null;
    _previousRoute = null;
  }

  /// Logs once, at debug level, when a real route change lands on a native
  /// platform with no navigation event kind (desktop and other non-iOS/Android
  /// targets), so a developer who wired `PugRouteObserver` isn't left wondering
  /// why no navigation events ever appear. Route context still rides on the
  /// `$url`/`$referrer` auto-properties. Stays silent on null/empty routes,
  /// since nothing was navigated to.
  void _warnUnsupportedNavPlatformOnce(TargetPlatform platform, String? url) {
    if (_warnedNoNavPlatform || url == null || url.isEmpty) {
      return;
    }
    _warnedNoNavPlatform = true;
    _logger.debug(
      'Pug: auto navigation events are emitted only on iOS/Android '
      '(screen_view) and web (page_view); ${platform.name} emits none. Route '
      'context still rides on the \$url/\$referrer auto-properties.',
    );
  }
}
