import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pug_flutter/pug_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('create preloads the IANA timezone identifier', () async {
    final provider = await SystemPugAutoPropertyProvider.create(
      packageInfo:
          () async => PackageInfo(
            appName: 'app',
            packageName: 'dev.pugs.app',
            version: '1.2.3',
            buildNumber: '42',
          ),
      localTimezone: () async => 'Asia/Kolkata',
    );

    final props = provider.properties();
    expect(props[r'$timezone'], 'Asia/Kolkata');
    expect(props[r'$appVersion'], '1.2.3');
  });

  test('create keeps the installer store off the auto-properties', () async {
    final provider = await SystemPugAutoPropertyProvider.create(
      packageInfo:
          () async => PackageInfo(
            appName: 'app',
            packageName: 'dev.pugs.app',
            version: '1.2.3',
            buildNumber: '42',
            installerStore: 'com.android.vending',
          ),
      localTimezone: () async => 'Asia/Kolkata',
    );

    expect(provider.installSource, 'com.android.vending');
    expect(
      provider.properties().values,
      isNot(contains('com.android.vending')),
    );
  });

  test('create drops the com.android.shell an adb install reports', () async {
    final provider = await SystemPugAutoPropertyProvider.create(
      packageInfo:
          () async => PackageInfo(
            appName: 'app',
            packageName: 'dev.pugs.app',
            version: '1.2.3',
            buildNumber: '42',
            installerStore: 'com.android.shell',
          ),
      localTimezone: () async => 'Asia/Kolkata',
    );

    expect(provider.installSource, isNull);
  });

  test(
    'timezone preload failure falls back to the platform abbreviation',
    () async {
      final provider = await SystemPugAutoPropertyProvider.create(
        packageInfo: () async => throw StateError('no package info'),
        localTimezone: () async => throw StateError('no timezone'),
      );

      final props = provider.properties();
      expect(props[r'$timezone'], DateTime.now().timeZoneName);
    },
  );

  test('native platform is the operating system, lowercased', () {
    const expected = {
      'android': 'android',
      'fuchsia': 'fuchsia',
      'ios': 'ios',
      'linux': 'linux',
      'macos': 'macos',
      'windows': 'windows',
      'iOS': 'ios',
      'macOS': 'macos',
    };
    for (final MapEntry(key: os, value: name) in expected.entries) {
      expect(
        SystemPugAutoPropertyProvider.platformName(
          isWeb: false,
          operatingSystem: os,
        ),
        name,
      );
    }
  });

  test('web wins over the reported operating system', () {
    for (final os in const ['macos', 'windows', 'linux', 'android', 'ios']) {
      expect(
        SystemPugAutoPropertyProvider.platformName(
          isWeb: true,
          operatingSystem: os,
        ),
        'web',
      );
    }
  });

  test('platform agrees with os and is not a function of the theming enum', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final provider = SystemPugAutoPropertyProvider();

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final props = provider.properties();
    expect(props[r'$platform'], Platform.operatingSystem);
    expect(props[r'$platform'], props[r'$os']);
  });

  test('each os reaches its own device-info channel', () async {
    expect(await _channelFor('ios'), 'ios');
    expect(await _channelFor('android'), 'android');
    expect(await _channelFor('macos'), 'macos');
    expect(await _channelFor('fuchsia'), isNull);
  });

  test('ios and macos payloads reach their own mappers', () async {
    final ios = await SystemPugAutoPropertyProvider.deviceProperties(
      _PayloadSpy(const {
        'modelName': 'iPhone 15 Pro',
        'isiOSAppOnMac': false,
        'utsname': {'machine': 'iPhone16,1'},
      }),
      isWeb: false,
      operatingSystem: 'ios',
    );
    final macos = await SystemPugAutoPropertyProvider.deviceProperties(
      _PayloadSpy(const {
        'modelName': 'MacBook Pro (14-inch, 2021)',
        'model': 'MacBookPro18,3',
      }),
      isWeb: false,
      operatingSystem: 'macos',
    );

    expect(ios[r'$deviceModel'], 'iPhone16,1');
    expect(macos[r'$deviceModel'], 'MacBook Pro (14-inch, 2021)');
  });

  test(
    'linux sends no device fields, since os-release names the distro',
    () async {
      final props = await SystemPugAutoPropertyProvider.deviceProperties(
        _ChannelSpy(),
        isWeb: false,
        operatingSystem: 'linux',
      );

      expect(props, isEmpty);
    },
  );

  test("linux sends the kernel release, not uname's whole line", () async {
    // What Dart's Platform.operatingSystemVersion reads on Linux, and what
    // properties() sent as $osVersion before.
    const uname =
        'Linux 6.8.0-45-generic #45-Ubuntu SMP PREEMPT_DYNAMIC '
        'Fri Aug 30 12:02:04 UTC 2024';
    final props = await SystemPugAutoPropertyProvider.deviceProperties(
      _ChannelSpy(),
      isWeb: false,
      operatingSystem: 'linux',
      operatingSystemVersion: uname,
    );

    expect(props, {r'$osVersion': '6.8.0-45-generic'});
  });

  test(
    'android auto-properties expose device fields but never the PII name',
    () {
      // Drives the Android mapping directly: the host runs on Linux, so the
      // provider's device branch never populates on this platform. The raw
      // payload includes a `name`, proving the mapping drops it rather than the
      // assertion passing vacuously.
      final props = SystemPugAutoPropertyProvider.androidProperties(const {
        'version': {'release': '14'},
        'manufacturer': 'Google',
        'model': 'Pixel 8',
        'name': "Praveen's Pixel",
      });

      expect(props[r'$osVersion'], '14');
      expect(props[r'$deviceManufacturer'], 'Google');
      expect(props[r'$deviceModel'], 'Pixel 8');
      // $deviceName is deliberately never sent (user-assigned names are PII).
      expect(props.containsKey(r'$deviceName'), isFalse);
    },
  );

  test('apple auto-properties send the hardware identifier, not a name', () {
    final props = SystemPugAutoPropertyProvider.appleProperties(const {
      'systemVersion': '18.5',
      'modelName': 'iPhone 15 Pro',
      'model': 'iPhone',
      'name': "Praveen's iPhone",
      'isiOSAppOnMac': false,
      'utsname': <Object?, Object?>{'machine': 'iPhone16,1'},
    });

    expect(props[r'$osVersion'], '18.5');
    expect(props[r'$deviceManufacturer'], 'Apple');
    expect(props[r'$deviceModel'], 'iPhone16,1');
    expect(props.containsKey(r'$device'), isFalse);
    expect(props.containsKey(r'$deviceName'), isFalse);
    expect(props.values, isNot(contains("Praveen's iPhone")));
    expect(props.containsKey(r'$deviceType'), isFalse);
  });

  test('an apple payload without an identifier sends no model', () {
    for (final data in const <Map<String, dynamic>>[
      {'modelName': 'iPhone 15 Pro', 'model': 'iPhone'},
      {
        'modelName': 'iPhone 15 Pro',
        'model': 'iPhone',
        'utsname': {'machine': ''},
      },
    ]) {
      final props = SystemPugAutoPropertyProvider.appleProperties(data);

      expect(props.containsKey(r'$deviceModel'), isFalse, reason: '$data');
      expect(props[r'$deviceManufacturer'], 'Apple');
    }
  });

  test(
    'a payload from before isiOSAppOnMac existed still sends the identifier',
    () {
      final props = SystemPugAutoPropertyProvider.appleProperties(const {
        'systemVersion': '18.5',
        'model': 'iPhone',
        'utsname': <Object?, Object?>{'machine': 'iPhone16,1'},
      });

      expect(props[r'$deviceModel'], 'iPhone16,1');
      expect(props.containsKey(r'$deviceType'), isFalse);
    },
  );

  test('an ios app on a mac sends no model, with or without isiOSAppOnMac', () {
    for (final data in const <Map<String, dynamic>>[
      {
        'modelName': 'Unknown device',
        'model': 'iPad',
        'isiOSAppOnMac': true,
        'utsname': {'machine': 'arm64'},
      },
      {
        'model': 'iPad',
        'utsname': {'machine': 'arm64'},
      },
    ]) {
      final props = SystemPugAutoPropertyProvider.appleProperties(data);

      expect(props.containsKey(r'$deviceModel'), isFalse, reason: '$data');
      expect(props[r'$deviceManufacturer'], 'Apple');
    }
  });

  test('an ios app on a mac is a desktop, as the ios sdk reports it', () {
    final props = SystemPugAutoPropertyProvider.appleProperties(const {
      'modelName': 'Unknown device',
      'model': 'iPad',
      'isiOSAppOnMac': true,
      'utsname': {'machine': 'arm64'},
    });

    expect(props[r'$deviceType'], 'desktop');
  });

  test('device type is the form factor behind the platform', () {
    const expected = {
      'ios': 'mobile',
      'android': 'mobile',
      'macos': 'desktop',
      'windows': 'desktop',
      'linux': 'desktop',
      'fuchsia': null,
    };
    for (final MapEntry(key: os, value: type) in expected.entries) {
      expect(
        SystemPugAutoPropertyProvider.deviceType(
          isWeb: false,
          operatingSystem: os,
        ),
        type,
      );
    }
    expect(
      SystemPugAutoPropertyProvider.deviceType(
        isWeb: true,
        operatingSystem: 'linux',
      ),
      isNull,
    );
  });

  test('android tv is a tv, and a plain android device is not', () {
    for (final feature in const [
      'android.software.leanback',
      'android.hardware.type.television',
    ]) {
      final props = SystemPugAutoPropertyProvider.androidProperties({
        'model': 'Chromecast',
        'systemFeatures': ['android.hardware.wifi', feature],
      });
      expect(props[r'$deviceType'], 'tv');
    }

    final phone = SystemPugAutoPropertyProvider.androidProperties(const {
      'model': 'Pixel 8',
      'systemFeatures': ['android.hardware.wifi', 'android.hardware.camera'],
    });
    // Left absent so properties()' `mobile` default survives the spread.
    expect(phone.containsKey(r'$deviceType'), isFalse);
  });

  test('a preloaded device type overrides the one derived from the os', () {
    final provider = SystemPugAutoPropertyProvider(
      staticProperties: const {r'$deviceType': 'tv'},
    );

    expect(provider.properties()[r'$deviceType'], 'tv');
  });

  test('windows sends no manufacturer, since every candidate is PII', () {
    final props = SystemPugAutoPropertyProvider.windowsProperties(const {
      'productName': 'Windows 11 Pro',
      'computerName': 'PRAVEEN-DESKTOP',
      'userName': 'praveen',
      'registeredOwner': 'Praveen Kumar',
    });

    expect(props[r'$deviceModel'], 'Windows 11 Pro');
    expect(props.containsKey(r'$deviceManufacturer'), isFalse);
    expect(props.values, isNot(contains('PRAVEEN-DESKTOP')));
  });

  test('macos auto-properties prefer the marketing name', () {
    final props = SystemPugAutoPropertyProvider.macosProperties(const {
      'modelName': 'MacBook Pro (14-inch, 2021)',
      'model': 'MacBookPro18,3',
    });

    expect(props[r'$deviceModel'], 'MacBook Pro (14-inch, 2021)');
  });

  test('an unresolved macos model falls back to the identifier', () {
    for (final placeholder in const ['Unknown Model', '', null]) {
      final props = SystemPugAutoPropertyProvider.macosProperties({
        'modelName': placeholder,
        'model': 'MacBookPro18,3',
      });

      expect(props[r'$deviceModel'], 'MacBookPro18,3');
      expect(props[r'$deviceManufacturer'], 'Apple');
    }
  });

  // Without these, properties() sends Dart's Platform.operatingSystemVersion,
  // which reads `Version 14.5 (Build 23F79)` on macOS and
  // `"Windows 10 Pro" 10.0 (Build 22631)` on Windows.
  test('macos sends its version the way Apple writes it', () {
    Object? osVersion(int patch) =>
        SystemPugAutoPropertyProvider.macosProperties({
          'modelName': 'MacBook Pro (14-inch, 2021)',
          'majorVersion': 14,
          'minorVersion': 5,
          'patchVersion': patch,
        })[r'$osVersion'];

    expect(osVersion(0), '14.5');
    expect(osVersion(1), '14.5.1');
  });

  test('windows sends major, minor and build as its version', () {
    final props = SystemPugAutoPropertyProvider.windowsProperties(const {
      'productName': 'Windows 11 Pro',
      'majorVersion': 10,
      'minorVersion': 0,
      'buildNumber': 22631,
    });

    expect(props[r'$osVersion'], '10.0.22631');
  });

  // The two tests above hand the mappers maps written here, so they would
  // still pass if the plugin renamed a key. These take the payload from the
  // plugin's own types, at whatever version pub resolved.
  test('windows reads its version from the keys the plugin sends', () {
    final info = WindowsDeviceInfo(
      computerName: '',
      numberOfCores: 0,
      systemMemoryInMegabytes: 0,
      userName: '',
      majorVersion: 10,
      minorVersion: 0,
      buildNumber: 22631,
      platformId: 0,
      csdVersion: '',
      servicePackMajor: 0,
      servicePackMinor: 0,
      suitMask: 0,
      productType: 0,
      reserved: 0,
      buildLab: '',
      buildLabEx: '',
      digitalProductId: Uint8List(0),
      displayVersion: '',
      editionId: '',
      installDate: DateTime(2024),
      productId: '',
      productName: 'Windows 11 Pro',
      registeredOwner: '',
      releaseId: '',
      deviceId: '',
    );

    expect(
      SystemPugAutoPropertyProvider.windowsProperties(info.data)[r'$osVersion'],
      '10.0.22631',
    );
  });

  // setMockInitialValues arrived in device_info_plus 11.4.0, so this file
  // needs that or later to compile, above the package's 11.0.0 floor.
  test('macos reads its version from the keys the plugin sends', () {
    final info = MacOsDeviceInfo.setMockInitialValues(
      computerName: '',
      hostName: '',
      arch: '',
      model: 'MacBookPro18,3',
      modelName: 'MacBook Pro (14-inch, 2021)',
      kernelVersion: '',
      osRelease: '',
      majorVersion: 14,
      minorVersion: 5,
      patchVersion: 0,
      activeCPUs: 0,
      memorySize: 0,
      cpuFrequency: 0,
      systemGUID: '',
    );

    expect(
      SystemPugAutoPropertyProvider.macosProperties(info.data)[r'$osVersion'],
      '14.5',
    );
  });

  test('a missing os version is omitted, not sent empty', () {
    expect(
      SystemPugAutoPropertyProvider.appleProperties(const {'model': 'iPhone'}),
      isNot(contains(r'$osVersion')),
    );
    expect(
      SystemPugAutoPropertyProvider.androidProperties(const {'model': 'Pixel'}),
      isNot(contains(r'$osVersion')),
    );
    expect(
      SystemPugAutoPropertyProvider.macosProperties(const {
        'model': 'MacBookPro18,3',
        'majorVersion': 14,
      }),
      isNot(contains(r'$osVersion')),
    );
    expect(
      SystemPugAutoPropertyProvider.windowsProperties(const {
        'productName': 'Windows 11 Pro',
        'buildNumber': 22631,
      }),
      isNot(contains(r'$osVersion')),
    );
  });
}

/// Throws rather than returning a payload: the plugin's info types require ~14
/// typed fields, none of which this assertion needs.
Future<String?> _channelFor(String operatingSystem) async {
  try {
    await SystemPugAutoPropertyProvider.deviceProperties(
      _ChannelSpy(),
      isWeb: false,
      operatingSystem: operatingSystem,
    );
    return null;
  } on _Reached catch (reached) {
    return reached.channel;
  }
}

class _Reached implements Exception {
  const _Reached(this.channel);
  final String channel;
}

class _ChannelSpy extends DeviceInfoPlugin {
  @override
  Future<IosDeviceInfo> get iosInfo async => throw const _Reached('ios');

  @override
  Future<AndroidDeviceInfo> get androidInfo async =>
      throw const _Reached('android');

  @override
  Future<MacOsDeviceInfo> get macOsInfo async => throw const _Reached('macos');

  @override
  Future<LinuxDeviceInfo> get linuxInfo async => throw const _Reached('linux');
}

class _PayloadSpy extends DeviceInfoPlugin {
  _PayloadSpy(this.data);

  final Map<String, dynamic> data;

  @override
  Future<IosDeviceInfo> get iosInfo async => _Payload(data);

  @override
  Future<MacOsDeviceInfo> get macOsInfo async => _Payload(data);
}

class _Payload implements IosDeviceInfo, MacOsDeviceInfo {
  _Payload(this.data);

  @override
  final Map<String, dynamic> data;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
