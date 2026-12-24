import 'package:flutter_test/flutter_test.dart';
import 'package:pug_flutter/pug_flutter.dart';
import 'package:pug_flutter/src/url_redaction.dart';

import 'test_support.dart';

void main() {
  String redact(
    String url, [
    UrlRedaction redaction = const UrlRedaction.defaults(),
  ]) => redactUrl(url, redaction);

  group('the built-in list', () {
    const cases = {
      'redacts query and fragment params': {
        '/reset?token=s3cr3t&plan=pro': '/reset?token=redacted&plan=pro',
        '/reset?Token=s3cr3t': '/reset?Token=redacted',
        '/?token=a&token=b&email=c&keep=1':
            '/?token=redacted&token=redacted&email=redacted&keep=1',
        '/cb#access_token=s3cr3t&state=/dashboard':
            '/cb#access_token=redacted&state=/dashboard',
        '/cb?code=a&page=2#access_token=b&state=ok':
            '/cb?code=redacted&page=2#access_token=redacted&state=ok',
        '/#/reset?token=s3cr3t': '/#/reset?token=redacted',
        // A cold start names the first route after the whole link.
        'https://app.example.com/reset?token=s3cr3t':
            'https://app.example.com/reset?token=redacted',
      },
      "redacts params inside another param's value": {
        // As Flutter hands over a deep link: percent-decoded.
        '/login?next=/invite?token=s3cr3t&lang=en':
            '/login?next=/invite?token=redacted&lang=en',
        '/login?next=%2Finvite%3Ftoken%3Ds3cr3t%26plan%3Dpro&lang=en':
            '/login?next=%2Finvite%3Ftoken%3Dredacted%26plan%3Dpro&lang=en',
        '/login?next=%2Fa%3Fb%3D%252Fc%253Ftoken%253Ds3cr3t%2526d%253D1%26e%3D2':
            '/login?next=%2Fa%3Fb%3D%252Fc%253Ftoken%253Dredacted%2526d%253D1%26e%3D2',
        '/login?next=%2Fa%3Fuser%255Bemail%255D%3Ds3cr3t':
            '/login?next=%2Fa%3Fuser%255Bemail%255D%3Dredacted',
      },
      'redacts params of a badly joined link': {
        '/reset?lang=en?token=s3cr3t': '/reset?lang=en?token=redacted',
        '/reset?id=7&amp;token=s3cr3t&amp;page=2':
            '/reset?id=7&amp;token=redacted&amp;page=2',
        '/reset?id=7;token=s3cr3t': '/reset?id=7;token=redacted',
        '/#/welcome?x=1#access_token=s3cr3t&expires_in=3600':
            '/#/welcome?x=1#access_token=redacted&expires_in=3600',
      },
      'leaves no part of a redacted value behind': {
        '/?token=a/b+c==;d?e&page=2': '/?token=redacted&page=2',
        '/?password=a%26b&page=2': '/?password=redacted&page=2',
        // `code` starts inside the token's value and ends after it.
        '/?next=%2Fa%3Ftoken%3Da?code=b%26c&page=2':
            '/?next=%2Fa%3Ftoken%3Dredacted&page=2',
      },
      'returns a route with nothing to redact as it was': {
        '': '',
        '/orders/42': '/orders/42',
        'HomeRoute': 'HomeRoute',
        'MaterialPageRoute<String?>': 'MaterialPageRoute<String?>',
        '/search?q=a%20b+c&flag&bad=%E0%A4%A&empty=#top':
            '/search?q=a%20b+c&flag&bad=%E0%A4%A&empty=#top',
      },
    };
    for (final MapEntry(key: name, value: urls) in cases.entries) {
      test(name, () {
        expect({for (final url in urls.keys) url: redact(url)}, urls);
      });
    }

    test('matches a name however it is spelled', () {
      const names = [
        'access_token',
        'resetToken',
        'reset-token',
        'token_hash',
        'oobCode',
        'client_secret',
        'user[password]',
        'user%5Bpassword%5D',
        'password_confirmation',
        'e-mail',
        'emailAddress',
        'phoneNumber',
        'user[ssn]',
        'otpCode',
        'jwt',
        'x-api-key',
        'sig',
        'authorization',
        // Uri.decodeQueryComponent throws on this one.
        '%zz%74oken',
      ];
      expect(names.map((name) => redact('/?$name=s3cr3t')), [
        for (final name in names) '/?$name=redacted',
      ]);
    });

    test('keeps a param that only resembles a sensitive one', () {
      const names = [
        'token_type',
        'max_tokens',
        'promo_code',
        'zipCode',
        'code_challenge',
        'require_auth',
        'email_campaign',
        'issn',
      ];
      expect(names.map((name) => redact('/?$name=7')), [
        for (final name in names) '/?$name=7',
      ]);
    });
  });

  test('a replacement list matches by exact name, in any case', () {
    const redaction = UrlRedaction.only(['orderId', 'Order ID', 'größe']);

    expect(
      redact(
        '/?ORDERID=1&Order+ID=2&next=/a?orderId=3&gr%C3%B6%C3%9Fe=4'
        '&myOrderId=5&token=6',
        redaction,
      ),
      '/?ORDERID=redacted&Order+ID=redacted&next=/a?orderId=redacted'
      '&gr%C3%B6%C3%9Fe=redacted&myOrderId=5&token=6',
    );
  });

  test('none sends the route as it was', () {
    expect(
      redact('/reset?token=s3cr3t', const UrlRedaction.none()),
      '/reset?token=s3cr3t',
    );
  });

  group('PugOptions.redactUrlParams', () {
    Object? capturedUrl(UrlRedaction redaction, {PugLogger? logger}) {
      final client = testClient(redactUrlParams: redaction, logger: logger);
      client.notifyRouteChanged('/reset?token=s3cr3t&orderId=7', null);
      client.track('custom');
      return client.queue.peekUnlocked().single.autoProperties[r'$url']?.value;
    }

    test('reaches the captured route', () {
      expect(
        capturedUrl(const UrlRedaction.only(['orderId'])),
        '/reset?token=s3cr3t&orderId=redacted',
      );
      expect(
        capturedUrl(const UrlRedaction.none()),
        '/reset?token=s3cr3t&orderId=7',
      );
    });

    test('an empty list warns and redacts the built-in one', () {
      final logger = CapturingLogger();

      expect(
        capturedUrl(const UrlRedaction.only([]), logger: logger),
        '/reset?token=redacted&orderId=7',
      );
      expect(logger.warnings, [contains('UrlRedaction.none()')]);
    });

    test('copyWith carries it through Pug.init', () {
      const options = PugOptions(
        apiKey: 'key',
        redactUrlParams: UrlRedaction.none(),
      );

      expect(
        options.copyWith(storage: MemoryPugStorage()).redactUrlParams.enabled,
        isFalse,
      );
    });
  });
}
