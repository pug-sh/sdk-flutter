import 'dart:async';
import 'dart:io' if (dart.library.js_interop) 'platform_web.dart' show Platform;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'contracts.dart';
import 'user_agent_data.dart'
    if (dart.library.js_interop) 'user_agent_data_web.dart';

abstract interface class PugAutoPropertyProvider {
  Map<String, Object?> properties();
}

class PugStaticAutoPropertyProvider implements PugAutoPropertyProvider {
  const PugStaticAutoPropertyProvider(this._properties);

  final Map<String, Object?> _properties;

  @override
  Map<String, Object?> properties() => Map<String, Object?>.of(_properties);
}

/// `device_info_plus`'s macOS `modelName` for a Mac it has no name for, since
/// `modelName` arrived in 11.2.0. Non-empty, so an emptiness check alone would
/// ship it as `$deviceModel`. Recheck on bump.
const _unknownMacModel = 'Unknown Model';

/// `type.television` is the deprecated predecessor of `leanback`, still present
/// on older Android TVs.
const _televisionFeatures = {
  'android.software.leanback',
  'android.hardware.type.television',
};

/// The release in Dart's Linux `Platform.operatingSystemVersion`, which joins
/// uname's name, release and build with spaces. A release has none of its own.
final _linuxRelease = RegExp(r'^Linux (\S+)');

/// What `package_info_plus` reports for an adb install from Android 14 on: the
/// shell that started it, since an adb install records no installer.
const _adbInstallSource = 'com.android.shell';

class SystemPugAutoPropertyProvider implements PugAutoPropertyProvider {
  SystemPugAutoPropertyProvider({
    Map<String, Object?> staticProperties = const {},
    this.installSource,
  }) : _staticProperties = Map<String, Object?>.unmodifiable(staticProperties);

  static Future<SystemPugAutoPropertyProvider> create({
    DeviceInfoPlugin? deviceInfo,
    Connectivity? connectivity,
    Future<PackageInfo> Function()? packageInfo,
    Future<String> Function()? localTimezone,
    PugLogger? logger,
  }) async {
    final properties = <String, Object?>{};
    String? installSource;

    try {
      final info = await (packageInfo ?? PackageInfo.fromPlatform)();
      properties[r'$appName'] = info.appName;
      properties[r'$appPackage'] = info.packageName;
      properties[r'$appVersion'] = info.version;
      properties[r'$appBuild'] = info.buildNumber;
      if (info.installerStore != _adbInstallSource) {
        installSource = info.installerStore;
      }
    } catch (error) {
      logger?.warn(
        'Pug could not read package info for auto properties: $error',
      );
    }

    try {
      final timezone = await (localTimezone ?? _systemTimezone)();
      if (timezone.isNotEmpty) {
        properties[r'$timezone'] = timezone;
      }
    } catch (error) {
      logger?.warn(
        'Pug could not read the IANA timezone for auto properties: $error',
      );
    }

    try {
      properties.addAll(
        await deviceProperties(
          deviceInfo ?? DeviceInfoPlugin(),
          isWeb: kIsWeb,
          operatingSystem: kIsWeb ? '' : Platform.operatingSystem,
          operatingSystemVersion: kIsWeb ? '' : Platform.operatingSystemVersion,
        ),
      );
    } catch (error) {
      logger?.warn(
        'Pug could not read device info for auto properties: $error',
      );
    }

    try {
      // Empty off the web. On web, the browser's $os/$osVersion, read the way
      // sdk-browser reads them.
      properties.addAll(await userAgentDataProperties(logger: logger));
    } catch (error) {
      logger?.warn(
        'Pug could not read browser client hints for auto properties: $error',
      );
    }

    try {
      final results =
          await (connectivity ?? Connectivity()).checkConnectivity();
      properties[r'$networkType'] = _networkType(results);
    } catch (error) {
      logger?.warn(
        'Pug could not read connectivity info for auto properties: $error',
      );
    }

    return SystemPugAutoPropertyProvider(
      staticProperties: properties,
      installSource: installSource,
    );
  }

  final Map<String, Object?> _staticProperties;

  /// Only `app_install` carries it, so it is kept out of [properties].
  final String? installSource;

  @override
  Map<String, Object?> properties() {
    // dart:io's Platform throws on web, so it is only read off the web. There,
    // $os/$osVersion come from the browser via _staticProperties, if at all.
    final operatingSystem = kIsWeb ? '' : Platform.operatingSystem;
    final type = deviceType(isWeb: kIsWeb, operatingSystem: operatingSystem);
    return {
      r'$platform': platformName(
        isWeb: kIsWeb,
        operatingSystem: operatingSystem,
      ),
      if (!kIsWeb) r'$os': operatingSystem,
      // Dart's whole version line, sent only when no clean version was
      // preloaded: create() puts one in _staticProperties, which overrides
      // this below.
      if (!kIsWeb) r'$osVersion': Platform.operatingSystemVersion,
      r'$locale': PlatformDispatcher.instance.locale.toLanguageTag(),
      // Fallback abbreviation (e.g. "CEST", locale-dependent); overridden by
      // the preloaded IANA identifier ($timezone in _staticProperties) when
      // flutter_timezone resolved it.
      r'$timezone': DateTime.now().timeZoneName,
      // androidProperties (`tv`) and appleProperties (`desktop`) override this
      // via _staticProperties below.
      if (type != null) r'$deviceType': type,
      ..._screenProperties(),
      ..._staticProperties,
    };
  }

  /// The cross-SDK `$platform` value, which the backend promotes into a column
  /// verbatim, so it has to match what the rest of the family sends.
  ///
  /// Deliberately not [defaultTargetPlatform]: that keeps the enum's casing,
  /// reports the browser's host OS on web, and throws outside its six members.
  @visibleForTesting
  static String platformName({
    required bool isWeb,
    required String operatingSystem,
  }) {
    if (isWeb) {
      return 'web';
    }
    return operatingSystem.toLowerCase();
  }

  /// Android TV reports `android` and an iOS app on a Mac `ios`, so only
  /// [androidProperties] can identify `tv` and only [appleProperties] the Mac's
  /// `desktop`. Null on web and unknown targets, so `$deviceType` is omitted
  /// rather than guessed into the wrong bucket.
  @visibleForTesting
  static String? deviceType({
    required bool isWeb,
    required String operatingSystem,
  }) {
    if (isWeb) {
      return null;
    }
    return switch (operatingSystem.toLowerCase()) {
      'ios' || 'android' => 'mobile',
      'macos' || 'windows' || 'linux' => 'desktop',
      _ => null,
    };
  }

  /// Takes [operatingSystem] and [operatingSystemVersion] rather than reading
  /// `Platform`, so the routing is testable on any host and without platform
  /// channels.
  @visibleForTesting
  static Future<Map<String, Object?>> deviceProperties(
    DeviceInfoPlugin plugin, {
    required bool isWeb,
    required String operatingSystem,
    String operatingSystemVersion = '',
  }) async {
    if (isWeb) {
      return const {};
    }
    switch (operatingSystem) {
      case 'android':
        return androidProperties((await plugin.androidInfo).data);
      case 'ios':
        return appleProperties((await plugin.iosInfo).data);
      case 'macos':
        return macosProperties((await plugin.macOsInfo).data);
      case 'linux':
        return linuxProperties(operatingSystemVersion);
      case 'windows':
        return windowsProperties((await plugin.windowsInfo).data);
      default:
        return const {};
    }
  }

  static Map<String, Object?> _screenProperties() {
    final views = PlatformDispatcher.instance.views;
    if (views.isEmpty) {
      return const {};
    }
    final view = views.first;
    final ratio = view.devicePixelRatio;
    if (ratio <= 0) {
      return const {};
    }
    return {
      r'$screenWidth': (view.physicalSize.width / ratio).round(),
      r'$screenHeight': (view.physicalSize.height / ratio).round(),
      r'$screenScale': ratio,
    };
  }

  /// Maps the raw Android device-info payload to auto-properties.
  ///
  /// Keyed on the plugin's `.data` map rather than the typed [AndroidDeviceInfo]
  /// so the mapping is unit-testable without constructing that heavyweight
  /// object. Deliberately omits `$deviceName`: user-assigned device names
  /// ("Praveen's Pixel") are PII.
  @visibleForTesting
  static Map<String, Object?> androidProperties(Map<String, dynamic> data) {
    final version = data['version'];
    final osVersion =
        version is Map ? (version['release']?.toString() ?? '') : '';
    final features = data['systemFeatures'];
    return {
      // Empty would clobber properties()' Platform.operatingSystemVersion.
      if (osVersion.isNotEmpty) r'$osVersion': osVersion,
      r'$deviceManufacturer': data['manufacturer']?.toString() ?? '',
      r'$deviceModel': data['model']?.toString() ?? '',
      if (features is List && features.any(_televisionFeatures.contains))
        r'$deviceType': 'tv',
    };
  }

  /// Sends the hardware identifier (`iPhone17,1`), not the plugin's marketing
  /// name: from pug v0.0.66 the server names `$device` from it. An iOS app
  /// running on a Mac gets the CPU architecture (`arm64`) instead, which lacks
  /// the comma every Apple identifier has; testing the comma rather than
  /// `isiOSAppOnMac` also covers device_info_plus before 11.2.0, which has no
  /// such flag. Omits the payload's `name`: user-assigned device names are PII.
  @visibleForTesting
  static Map<String, Object?> appleProperties(Map<String, dynamic> data) {
    final osVersion = data['systemVersion']?.toString() ?? '';
    final utsname = data['utsname'];
    final identifier =
        utsname is Map ? (utsname['machine']?.toString() ?? '') : '';
    return {
      if (osVersion.isNotEmpty) r'$osVersion': osVersion,
      r'$deviceManufacturer': 'Apple',
      if (identifier.contains(',')) r'$deviceModel': identifier,
      if (data['isiOSAppOnMac'] == true) r'$deviceType': 'desktop',
    };
  }

  /// Sends the kernel release, as `uname -r` prints it (`6.8.0-45-generic`),
  /// read from Dart's [Platform.operatingSystemVersion], which on Linux is
  /// uname's name, release and build together (`Linux 6.8.0-45-generic
  /// #45-Ubuntu SMP PREEMPT_DYNAMIC ...`). Sends no device fields:
  /// device_info_plus's Linux info is os-release, which names the distro, not
  /// the hardware, and has no kernel version.
  @visibleForTesting
  static Map<String, Object?> linuxProperties(String operatingSystemVersion) {
    final release = _linuxRelease.firstMatch(operatingSystemVersion)?.group(1);
    return {if (release != null) r'$osVersion': release};
  }

  /// Sends no `$deviceManufacturer`: Windows exposes no manufacturer, and its
  /// host-identity fields (computerName, userName, registeredOwner) are all
  /// user-set PII. Sends the version as major, minor and build (`10.0.22631`),
  /// where Dart's reads `"Windows 10 Pro" 10.0 (Build 22631)`. Windows 11
  /// reports 10.0 too; its builds start at 22000.
  @visibleForTesting
  static Map<String, Object?> windowsProperties(Map<String, dynamic> data) {
    final major = data['majorVersion'];
    final minor = data['minorVersion'];
    final build = data['buildNumber'];
    return {
      if (major is int && minor is int && build is int)
        r'$osVersion': '$major.$minor.$build',
      r'$deviceModel': data['productName']?.toString() ?? '',
    };
  }

  /// Keeps the marketing name, unlike iOS: the server names devices only on
  /// Android and iOS events. Sends the version as Apple writes it, with the
  /// patch only when it isn't 0 (`14.5`, `14.5.1`), as iOS's `systemVersion`
  /// does, where Dart's reads `Version 14.5 (Build 23F79)`.
  @visibleForTesting
  static Map<String, Object?> macosProperties(Map<String, dynamic> data) {
    final modelName = data['modelName']?.toString() ?? '';
    final major = data['majorVersion'];
    final minor = data['minorVersion'];
    final patch = data['patchVersion'];
    return {
      if (major is int && minor is int && patch is int)
        r'$osVersion': [major, minor, if (patch != 0) patch].join('.'),
      r'$deviceManufacturer': 'Apple',
      r'$deviceModel':
          modelName.isNotEmpty && modelName != _unknownMacModel
              ? modelName
              : data['model']?.toString() ?? '',
    };
  }

  static Future<String> _systemTimezone() async =>
      (await FlutterTimezone.getLocalTimezone()).identifier;

  static String _networkType(Object results) {
    final values =
        results is Iterable<ConnectivityResult>
            ? results
            : results is ConnectivityResult
            ? <ConnectivityResult>[results]
            : const <ConnectivityResult>[];
    final names = values.map((value) => value.name).toSet();
    if (names.contains('none')) {
      return 'none';
    }
    if (names.contains('wifi')) {
      return 'wifi';
    }
    if (names.contains('mobile')) {
      return 'mobile';
    }
    if (names.contains('ethernet')) {
      return 'ethernet';
    }
    if (names.contains('vpn')) {
      return 'vpn';
    }
    if (names.contains('bluetooth')) {
      return 'bluetooth';
    }
    if (names.contains('other')) {
      return 'other';
    }
    return 'unknown';
  }
}
