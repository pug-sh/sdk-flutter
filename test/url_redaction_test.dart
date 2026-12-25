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
        '/cb?code=s3cr3t#/home': '/cb?code=redacted#/home',
        // On Android a cold start names the first route after the whole link,
        // undecoded.
        'https://app.example.com/reset?token=s3cr3t':
            'https://app.example.com/reset?token=redacted',
      },
      'redacts params of a URL inside the path': {
        '/go/https%3A%2F%2Fa.example%2Fcb%3Fcode%3Ds3cr3t%26plan%3Dpro':
            '/go/https%3A%2F%2Fa.example%2Fcb%3Fcode%3Dredacted%26plan%3Dpro',
        '/go/%2Fcb%23code%3Ds3cr3t': '/go/%2Fcb%23code%3Dredacted',
        '/go/%252fcb%253fcode%253ds3cr3t': '/go/%252fcb%253fcode%253dredacted',
        '/go/%2Fcb%3Fcode%3Ds3cr3t?lang=en&code=s3cr3t#top':
            '/go/%2Fcb%3Fcode%3Dredacted?lang=en&code=redacted#top',
        '/go/https://a.example/cb?code=s3cr3t':
            '/go/https://a.example/cb?code=redacted',
      },
      // `code` matches only as a whole name, so these fail if the delimiter
      // before it is missed.
      "redacts params inside another param's value": {
        // As Flutter hands a deep link to a running app: percent-decoded.
        '/login?next=/invite?token=s3cr3t&lang=en':
            '/login?next=/invite?token=redacted&lang=en',
        '/login?next=%2Finvite%3Ftoken%3Ds3cr3t%26plan%3Dpro&lang=en':
            '/login?next=%2Finvite%3Ftoken%3Dredacted%26plan%3Dpro&lang=en',
        '/login?next=%2Fcb%3Fcode%3Ds3cr3t&lang=en':
            '/login?next=%2Fcb%3Fcode%3Dredacted&lang=en',
        '/login?next=%2Fcb%23code%3Ds3cr3t':
            '/login?next=%2Fcb%23code%3Dredacted',
        '/login?next=%2Fa%3Fb%3D%252Fc%253Fcode%253Ds3cr3t%2526d%253D1%26e%3D2':
            '/login?next=%2Fa%3Fb%3D%252Fc%253Fcode%253Dredacted%2526d%253D1%26e%3D2',
        '/login?next=%2Fa%3Fuser%255Bemail%255D%3Ds3cr3t':
            '/login?next=%2Fa%3Fuser%255Bemail%255D%3Dredacted',
        '/login?next=%2fa%3fuser%255bemail%255d%3ds3cr3t%26plan%3dpro':
            '/login?next=%2fa%3fuser%255bemail%255d%3dredacted%26plan%3dpro',
      },
      'redacts params of a badly joined link': {
        '/reset?lang=en?code=s3cr3t': '/reset?lang=en?code=redacted',
        '/reset?id=7&amp;code=s3cr3t&amp;page=2':
            '/reset?id=7&amp;code=redacted&amp;page=2',
        '/reset?lang=en;code=s3cr3t': '/reset?lang=en;code=redacted',
        '/#/welcome?lang=en#code=s3cr3t&expires_in=3600':
            '/#/welcome?lang=en#code=redacted&expires_in=3600',
      },
      'leaves no part of a redacted value behind': {
        '/?token=a/b+c==;d?e&page=2': '/?token=redacted&page=2',
        '/?password=a%26b&page=2': '/?password=redacted&page=2',
        '/?password=a%3Fcode%3Db%26c&page=2': '/?password=redacted&page=2',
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
        '/search?%E0%A4=x': '/search?%E0%A4=x',
        '/files/50%25%3Fdraft%3D1': '/files/50%25%3Fdraft%3D1',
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
        'id_token_hint',
        'token2',
        'oobCode',
        'client_secret',
        'secret_key',
        'user[password]',
        'user%5Bpassword%5D',
        'password_confirmation',
        'passwd',
        'pwd',
        'e-mail',
        'emailAddress',
        'phone',
        'telephone',
        'phoneNumber',
        'ssn',
        'user[ssn]',
        'api_ssn',
        'apiSsn',
        'otp',
        'otpCode',
        'jwt',
        'x-api-key',
        'sig',
        'signature',
        'auth',
        'authorization',
        'passwordless_token',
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
        'passwordless',
        'secretary_id',
        'secretariat',
        'microphone',
        'issn',
        'e-issn',
        'journalIssn',
        'printISSN',
        'issn_code',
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
        '&myOrderId=5&order_id=6&token=7',
        redaction,
      ),
      '/?ORDERID=redacted&Order+ID=redacted&next=/a?orderId=redacted'
      '&gr%C3%B6%C3%9Fe=redacted&myOrderId=5&order_id=6&token=7',
    );
  });

  test('none sends the route as it was', () {
    expect(
      redact('/reset?token=s3cr3t', const UrlRedaction.none()),
      '/reset?token=s3cr3t',
    );
  });

  group('PugOptions.redactUrlParams', () {
    test('is the built-in list unless set', () {
      expect(
        const PugOptions(apiKey: 'key').redactUrlParams,
        same(const UrlRedaction.defaults()),
      );
    });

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

    for (final (description, params, warning) in [
      ('an empty list', <String>[], 'UrlRedaction.none()'),
      ('a list of blanks', ''.split(','), 'UrlRedaction.none()'),
      (
        'a list that holds a non-string',
        <Object>['orderId', 7].cast<String>(),
        'anything but strings',
      ),
    ]) {
      test('$description warns and redacts the built-in one', () {
        final logger = CapturingLogger();

        expect(
          capturedUrl(UrlRedaction.only(params), logger: logger),
          '/reset?token=redacted&orderId=7',
        );
        expect(logger.warnings, [contains(warning)]);
      });
    }

    test('trims the names in a list', () {
      expect(
        capturedUrl(UrlRedaction.only('token, orderId'.split(','))),
        '/reset?token=redacted&orderId=redacted',
      );
    });

    test('ignores a change to the list after init', () {
      final params = ['orderId'];
      final client = testClient(redactUrlParams: UrlRedaction.only(params));
      params.clear();

      client.notifyRouteChanged('/orders?orderId=7', null);
      client.track('custom');

      expect(
        client.queue.peekUnlocked().single.autoProperties[r'$url']?.value,
        '/orders?orderId=redacted',
      );
    });

    test('copyWith carries it through Pug.init', () {
      const options = PugOptions(
        apiKey: 'key',
        redactUrlParams: UrlRedaction.none(),
      );

      expect(
        options.copyWith(storage: MemoryPugStorage()).redactUrlParams,
        same(const UrlRedaction.none()),
      );
    });
  });
}
