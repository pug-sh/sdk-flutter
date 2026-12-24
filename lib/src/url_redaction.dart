import 'dart:convert';

/// Which query and fragment params of a route name have their values replaced
/// with `redacted` in `$url`, `$referrer` and `screenName`.
///
/// Mirrors the web SDK's `redactUrlParams` option.
class UrlRedaction {
  /// The built-in list: credentials and direct identifiers, such as `token`,
  /// `code`, `email` and `password`, however they are spelled. The README has
  /// the whole list.
  const UrlRedaction.defaults() : params = null, enabled = true;

  /// [params] instead of the built-in list, matched by exact name in any case.
  const UrlRedaction.only(List<String> this.params) : enabled = true;

  /// No params: route names are sent as they are.
  const UrlRedaction.none() : params = null, enabled = false;

  /// Null for the built-in list.
  final List<String>? params;
  final bool enabled;
}

const String _redacted = 'redacted';

// Tested on a name's letters alone, so resetToken, reset-token and user[token]
// are one spelling. `[^i]ssn` is there to pass over `issn`.
final RegExp _sensitiveName = RegExp(
  r'passw(?:or)?d|secret|'
  r'(?:token(?:hash)?|pwd|otp(?:code)?|jwt|apikey|sig(?:nature)?|'
  r'email(?:address)?|phone(?:number)?|(?:^|[^i])ssn)$',
);

// Only as the whole name: promo_code and require_auth hold no credential.
final RegExp _sensitiveWholeName = RegExp(
  r'^(?:auth(?:orization)?|(?:oob)?code)$',
);

final RegExp _queryOrFragment = RegExp(r'\?[^#]*|#[\s\S]*');

// Everything a param can start after. Group 1 is an `&` and group 2 an `=`. A
// URL inside another param's value has them percent-encoded, once for each URL
// it is inside: %3D, then %253D.
final RegExp _delimiter = RegExp(
  '(&|%(?:25)*26)|(=|%(?:25)*3d)|[?#;/]|%(?:25)*(?:3f|23|3b|2f)',
  caseSensitive: false,
);

final RegExp _encodedPercent = RegExp('%(?:25)+');
final RegExp _escapes = RegExp('(?:%[0-9a-f]{2})+', caseSensitive: false);
final RegExp _notLetter = RegExp('[^a-z]');

/// Redacts the params in the query and fragment of [url] and leaves every other
/// character as it was. Never throws.
///
/// It scans the string instead of parsing a [Uri] because Flutter
/// percent-decodes a deep link before naming a route after it. By then a URL
/// inside another param's value is no longer escaped, and to a parser
/// `/login?next=/invite?token=x` has one param, `next`.
String redactUrl(String url, UrlRedaction redaction) {
  if (!redaction.enabled) {
    return url;
  }
  return url.replaceAllMapped(
    _queryOrFragment,
    (match) => _redactParams(match[0]!, redaction),
  );
}

/// A redacted value ends at the next `&` only, because a token can hold any
/// other delimiter, and an `&` encoded more often than the param's own `=` is
/// part of the value.
String _redactParams(String part, UrlRedaction redaction) {
  final out = StringBuffer();
  // How often the `=` before the value being dropped is encoded, or null
  // between values.
  int? dropping;
  var start = 0;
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
    if (match[2] != null &&
        (dropping == null || depth < dropping) &&
        _isSensitive(text, redaction)) {
      if (dropping == null) {
        out.write(_redacted);
      }
      dropping = depth;
    }
  }
  if (dropping == null) {
    out.write(part.substring(start));
  }
  return out.toString();
}

bool _isSensitive(String encodedName, UrlRedaction redaction) {
  final name = _decode(encodedName).toLowerCase();
  final params = redaction.params;
  if (params != null) {
    return params.any((param) => param.toLowerCase() == name);
  }
  final letters = name.replaceAll(_notLetter, '');
  return _sensitiveName.hasMatch(letters) ||
      _sensitiveWholeName.hasMatch(letters);
}

// Not Uri.decodeQueryComponent, which throws on a malformed escape.
String _decode(String name) => name
    .replaceAll('+', ' ')
    .replaceAll(_encodedPercent, '%')
    .replaceAllMapped(
      _escapes,
      (match) => utf8.decode([
        for (final byte in match[0]!.split('%').skip(1))
          int.parse(byte, radix: 16),
      ], allowMalformed: true),
    );
