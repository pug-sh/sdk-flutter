import 'dart:convert';
import 'dart:math';

import 'contracts.dart';

/// Which query and fragment params of a route name have their values replaced
/// with `redacted` in `$url`, `$referrer` and `screenName`.
///
/// The counterpart of the web SDK's `redactUrlParams` option.
final class UrlRedaction {
  /// The built-in list: credentials and direct identifiers, such as `token`,
  /// `code`, `email` and `password`, in any case and with any separators. Some
  /// match only as a whole name; the README has the whole list.
  const UrlRedaction.defaults() : _params = null, _enabled = true;

  /// [params] instead of the whole built-in list, matched by exact name in any
  /// case: `only(['token'])` sends `access_token` and `email` as they are.
  ///
  /// A name that holds an `=` or a `#` can be missed, because Flutter decodes a
  /// deep link before naming a route after it. A list with no names in it is
  /// ignored, and the built-in one is used.
  const UrlRedaction.only(List<String> params)
    : _params = params,
      _enabled = true;

  /// No params: route names are sent as they are.
  const UrlRedaction.none() : _params = null, _enabled = false;

  final List<String>? _params;
  final bool _enabled;
}

/// Copies the list, so that changing it later has no effect, and falls back to
/// the built-in one if it names nothing: matching nothing would turn redaction
/// off without saying so, and a filter that came up empty is enough to do that.
UrlRedaction normalizeUrlRedaction(UrlRedaction redaction, PugLogger logger) {
  final params = redaction._params;
  if (params == null) {
    return redaction;
  }
  try {
    final names = [
      for (final param in params)
        if (param.trim() case final name when name.isNotEmpty) name,
    ];
    if (names.isNotEmpty) {
      return UrlRedaction.only(names);
    }
    logger.warn(
      'Pug ignores an empty UrlRedaction.only() and redacts the built-in list. '
      'Use UrlRedaction.none() to turn redaction off.',
    );
  } catch (_) {
    // A list from List.cast throws when an element of another type is read.
    logger.warn(
      'Pug ignores a UrlRedaction.only() that holds anything but strings and '
      'redacts the built-in list.',
    );
  }
  return const UrlRedaction.defaults();
}

const String _redacted = 'redacted';

// Tested on a name's letters alone, so resetToken and reset-token are one
// spelling. passwordless, secretary and microphone are passed over, without
// lookbehind, which Safari before 16.4 can't compile.
final RegExp _sensitiveName = RegExp(
  r'passw(?:or)?d(?!less)|secret(?!ar[iy])|'
  r'(?:token(?:hash|hint)?|pwd|otp(?:code)?|jwt|apikey|sig(?:nature)?|'
  r'email(?:address)?)$|'
  r'^(?!.*microphone$).*phone(?:number)?$',
);

// Only as the whole name: promo_code and require_auth hold no credential.
final RegExp _sensitiveWholeName = RegExp(
  r'^(?:auth(?:orization)?|(?:oob)?code)$',
);

// The first alternative is the query of a URL encoded into the path. It stops at
// the route's own query, so that a value redacted in it doesn't take that along.
final RegExp _queryOrFragment = RegExp(
  r'%(?:25)*(?:3f|23)[^?#]*|\?[^#]*|#[\s\S]*',
  caseSensitive: false,
);

// What a param's name comes after. A `/` counts only in what can be a route,
// after a `#`, `;`, `=` or `?/`. Elsewhere it is part of the name, so
// promo%2Fcode is not a `code`.
const String _beforeName = r'(?:[?&]|(?:[?&]/|[#;=])(?:[^?&#;=]*/)?)';

// The end of the text before a param's `=`. Both are tried, because `#api/key`
// can be a param named api/key or a route with a param named key.
final RegExp _fullName = RegExp(r'[?&#](?!/)([^?&#;=]*)$');
final RegExp _lastPart = RegExp('$_beforeName([^?&#;/=]*)\$');

// Everything a param can start after. Group 1 is an `&` and group 2 an `=`. A
// URL inside the path or another param's value can still have them
// percent-encoded, once for each URL it is inside: %3D, then %253D.
final RegExp _delimiter = RegExp(
  '(&|%(?:25)*26)|(=|%(?:25)*3d)|[?#;/]|%(?:25)*(?:3f|23|3b|2f)',
  caseSensitive: false,
);

final RegExp _encodedPercent = RegExp('%(?:25)+');
final RegExp _escapes = RegExp('(?:%[0-9a-f]{2})+', caseSensitive: false);
final RegExp _notLetter = RegExp('[^a-z]');

// A journal's number ends in ssn too. Only as a word of its own, because an
// apissn is an api_ssn.
final RegExp _issn = RegExp(
  r'(?:^|[^a-zA-Z]|[a-z](?=[A-Z]))[eEpP]?(?:[iI]ssn|ISSN)[^a-zA-Z]*$',
);

/// Redacts the params in the query and fragment of [url] and leaves every other
/// character as it was. Never throws.
///
/// It scans the string instead of parsing a [Uri] because Flutter
/// percent-decodes a deep link that reaches a running app before naming a route
/// after it. By then a URL inside another param's value may no longer be
/// escaped, and to a parser `/login?next=/invite?token=x` has one param, `next`.
String redactUrl(String url, UrlRedaction redaction) {
  if (!redaction._enabled) {
    return url;
  }
  // As written too: a listed name can hold a literal `%74`.
  final names = redaction._params
      ?.expand((param) => [param, _decode(param)])
      .map((name) => RegExp.escape(name.toLowerCase()));
  final listed =
      names == null ? null : RegExp('$_beforeName(?:${names.join('|')})\$');
  return url.replaceAllMapped(
    _queryOrFragment,
    (match) => _redactParams(match[0]!, listed),
  );
}

/// Within [part], a redacted value ends only at an `&`, because a token can hold
/// any other delimiter. An `&` encoded more often than the param's own `=` is
/// part of the value.
String _redactParams(String part, RegExp? listed) {
  final out = StringBuffer();
  // How often the `=` before the value being dropped is encoded, or null
  // between values.
  int? dropping;
  var start = 0;
  var lastEquals = 0;
  for (final match in _delimiter.allMatches(part)) {
    final text = part.substring(start, match.start);
    final delimiter = match[0]!;
    start = match.end;
    // `=` is 0, `%3D` is 1, `%253D` is 2.
    final depth = delimiter.length ~/ 2;
    if (dropping == null) {
      out
        ..write(text)
        ..write(delimiter);
    } else if (match[1] != null && depth <= dropping) {
      out.write(delimiter);
      dropping = null;
    }
    // Looked for inside a dropped value too: one that is encoded less often
    // ends later.
    if (match[2] != null) {
      // Back past an encoded `=`, because a listed name can hold one. Not for
      // the params of a nested link, or a long one would take seconds to read.
      final from =
          depth == 0
              ? max(0, part.lastIndexOf('=', match.start - 1))
              : lastEquals;
      if ((dropping == null || depth < dropping) &&
          _isSensitive(part.substring(from, match.start), listed)) {
        if (dropping == null) {
          out.write(_redacted);
        }
        dropping = depth;
      }
      lastEquals = match.start;
    }
  }
  if (dropping == null) {
    out.write(part.substring(start));
  }
  return out.toString();
}

/// Whether [text], everything since the last `=`, ends in a name to redact.
bool _isSensitive(String text, RegExp? listed) {
  final decoded = _decode(text);
  if (listed != null) {
    return listed.hasMatch(decoded.toLowerCase());
  }
  return [_fullName, _lastPart].any((pattern) {
    final name = pattern.firstMatch(decoded)?[1] ?? '';
    final letters = name.toLowerCase().replaceAll(_notLetter, '');
    return _sensitiveName.hasMatch(letters) ||
        _sensitiveWholeName.hasMatch(letters) ||
        letters.endsWith('ssn') && !_issn.hasMatch(name);
  });
}

// Not Uri.decodeQueryComponent, which throws on a malformed escape. A `+` and a
// space are one character here: Flutter leaves a `+` for both in a deep link.
String _decode(String name) => name
    .replaceAll(_encodedPercent, '%')
    .replaceAllMapped(
      _escapes,
      (match) => utf8.decode([
        for (final byte in match[0]!.split('%').skip(1))
          int.parse(byte, radix: 16),
      ], allowMalformed: true),
    )
    .replaceAll('+', ' ');
