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
        '/login?next=%2Fcb%3Fstate%3Dcode%3Ds3cr3t':
            '/login?next=%2Fcb%3Fstate%3Dcode%3Dredacted',
        '/login?next=%2Fcb%3Fstate%3Dcode=s3cr3t':
            '/login?next=%2Fcb%3Fstate%3Dcode=redacted',
        '/login?next=%2Fa%3Fb%3D%252Fc%253Fcode%253Ds3cr3t%2526d%253D1%26e%3D2':
            '/login?next=%2Fa%3Fb%3D%252Fc%253Fcode%253Dredacted%2526d%253D1%26e%3D2',
        '/login?next=%2Fa%3Fuser%255Bemail%255D%3Ds3cr3t':
            '/login?next=%2Fa%3Fuser%255Bemail%255D%3Dredacted',
        '/login?next=%2fa%3fuser%255bemail%255d%3ds3cr3t%26plan%3dpro':
            '/login?next=%2fa%3fuser%255bemail%255d%3dredacted%26plan%3dpro',
      },
      'reads a name that holds a delimiter': {
        '/cb?api%2Fkey=s3cr3t&page=2': '/cb?api%2Fkey=redacted&page=2',
        // As Flutter hands that link to a running app.
        '/cb?api/key=s3cr3t&page=2': '/cb?api/key=redacted&page=2',
        '/cb?page=2&api/key=s3cr3t': '/cb?page=2&api/key=redacted',
        '/cb#api/key=s3cr3t': '/cb#api/key=redacted',
        '/login?next=%2Fcb%3Fapi%252Fkey%3Ds3cr3t&lang=en':
            '/login?next=%2Fcb%3Fapi%252Fkey%3Dredacted&lang=en',
      },
      'redacts params of a badly joined link': {
        '/reset?lang=en?code=s3cr3t': '/reset?lang=en?code=redacted',
        '/reset?id=7&amp;code=s3cr3t&amp;page=2':
            '/reset?id=7&amp;code=redacted&amp;page=2',
        '/reset?lang=en;code=s3cr3t': '/reset?lang=en;code=redacted',
        '/cb?state=code=s3cr3t': '/cb?state=code=redacted',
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
        // The sensitive word is in a route or a value, not in the name.
        '/#/reset-password;step=2': '/#/reset-password;step=2',
        '/#/reset-password/step=2': '/#/reset-password/step=2',
        '/?password;step=2': '/?password;step=2',
        '/#password;step=2': '/#password;step=2',
        '/?next=%2Fa%3Fpassword%3Bstep%3D2':
            '/?next=%2Fa%3Fpassword%3Bstep%3D2',
        '/login?next=/reset-password/step=2':
            '/login?next=/reset-password/step=2',
        '/?grant=password;lang=en': '/?grant=password;lang=en',
        '/?next=%2Fa%3Fgrant%3Dpassword;lang=en':
            '/?next=%2Fa%3Fgrant%3Dpassword;lang=en',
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
        'apissn',
        'APISSN',
        'secretIssn',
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
        'promo%2Fcode',
        'promo/code',
        'zipCode',
        'code_challenge',
        'require_auth',
        'require%2Fauth',
        'email_campaign',
        'passwordless',
        'secretary_id',
        'secretariat',
        'microphone',
        'issn',
        'issn[0]',
        'eissn',
        'PISSN',
        'e-issn',
        'journalIssn',
        'printISSN',
        'issn_code',
      ];
      expect(names.map((name) => redact('/?$name=7')), [
        for (final name in names) '/?$name=7',
      ]);
    });

    test('keeps a param that comes after a sensitive word', () {
      final urls = [
        for (final delimiter in ['?', '&', '%23']) ...[
          '/?password${delimiter}step=2',
          '/?grant=password${delimiter}step=2',
        ],
      ];
      expect(urls.map(redact), urls);
    });
  });

  test('a replacement list matches by exact name, in any case', () {
    const redaction = UrlRedaction.only(['orderId', 'user%5Bid%5D', 'größe']);

    expect(
      redact(
        '/?ORDERID=1&user[id]=2&next=/a?orderId=3&gr%C3%B6%C3%9Fe=4'
        '&myOrderId=5&order_id=6&token=7',
        redaction,
      ),
      '/?ORDERID=redacted&user[id]=redacted&next=/a?orderId=redacted'
      '&gr%C3%B6%C3%9Fe=redacted&myOrderId=5&order_id=6&token=7',
    );
  });

  test('a listed name with a space or a plus matches either', () {
    for (final name in ['Order ID', 'Order+ID']) {
      expect(
        redact(
          '/?Order+ID=1&Order%20ID=2&Order%2BID=3'
          '&next=%2Fcb%3FOrder%2BID%3D4%26Order%252BID%3D5',
          UrlRedaction.only([name]),
        ),
        '/?Order+ID=redacted&Order%20ID=redacted&Order%2BID=redacted'
        '&next=%2Fcb%3FOrder%2BID%3Dredacted%26Order%252BID%3Dredacted',
      );
    }
  });

  test('a listed name can hold a delimiter', () {
    const redaction = UrlRedaction.only([
      'user/id',
      'Order #',
      'R&D',
      'Over 18?',
      'a=b',
      '%74oken',
    ]);
    const urls = {
      '/?user%2Fid=7&page=2': '/?user%2Fid=redacted&page=2',
      '/?user/id=7&page=2': '/?user/id=redacted&page=2',
      '/#user/id=7': '/#user/id=redacted',
      '/#a=1?user/id=7': '/#a=1?user/id=redacted',
      '/#/user/id=7': '/#/user/id=redacted',
      '/?a=1;user/id=7': '/?a=1;user/id=redacted',
      '/?state=user/id=7': '/?state=user/id=redacted',
      '/login?next=/cb?user/id=7&lang=en':
          '/login?next=/cb?user/id=redacted&lang=en',
      '/login?next=%2Fcb%3Fuser%252Fid%3D7&lang=en':
          '/login?next=%2Fcb%3Fuser%252Fid%3Dredacted&lang=en',
      '/?Order+%23=7': '/?Order+%23=redacted',
      '/?R%26D=7': '/?R%26D=redacted',
      '/?R&D=7': '/?R&D=redacted',
      '/?Over+18?=7': '/?Over+18?=redacted',
      '/?a%3Db=7': '/?a%3Db=redacted',
      '/?%2574oken=7': '/?%2574oken=redacted',
      '/?%25%37%34oken=7': '/?%25%37%34oken=redacted',
      '/?myuser/id=7&user_id=8': '/?myuser/id=7&user_id=8',
    };

    expect({for (final url in urls.keys) url: redact(url, redaction)}, urls);
  });

  test('a slash is part of a name in a query, but not in a route', () {
    for (final (name, redaction) in [
      ('code', const UrlRedaction.defaults()),
      ('id', const UrlRedaction.only(['id'])),
    ]) {
      final urls = {
        '/?my%2F$name=7': '/?my%2F$name=7',
        '/?page=2&my/$name=7': '/?page=2&my/$name=7',
        '/login?next=/cb?my/$name=7': '/login?next=/cb?my/$name=7',
        '/login?next=%2Fcb%3Fmy%252F$name%3D7':
            '/login?next=%2Fcb%3Fmy%252F$name%3D7',
        '/#/my/$name=7': '/#/my/$name=redacted',
        '/#/my;tab/$name=7': '/#/my;tab/$name=redacted',
        // This can be a param too, but a route's must not be missed.
        '/#my/$name=7': '/#my/$name=redacted',
        '/?/my/$name=7': '/?/my/$name=redacted',
        '/?page=2&/my/$name=7': '/?page=2&/my/$name=redacted',
        '/?next=/my/$name=7': '/?next=/my/$name=redacted',
      };
      expect({for (final url in urls.keys) url: redact(url, redaction)}, urls);
    }
  });

  test('reads a long link without stalling', () {
    final watch = Stopwatch()..start();
    redact('/login?next=%2Fa%3F${'x%3D1%26' * 4000}');
    for (final delimiter in ['#', ';', '%3D']) {
      redact('/#${'a$delimiter' * 16000}=1');
    }
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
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
