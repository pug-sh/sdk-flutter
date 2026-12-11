// This is a generated file - do not edit.
//
// Generated from public/protocol/v1/protocol.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'protocol.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'protocol.pbenum.dart';

/// Sizes are the only rules: CheckCompatibility must never refuse a future SDK
/// for the shape of what it sends, or that SDK could never start.
class CheckCompatibilityRequest extends $pb.GeneratedMessage {
  factory CheckCompatibilityRequest({
    $core.String? sdk,
    $core.String? sdkVersion,
    $core.Iterable<$core.MapEntry<$core.String, $core.int>>? requiredMinors,
  }) {
    final result = create();
    if (sdk != null) result.sdk = sdk;
    if (sdkVersion != null) result.sdkVersion = sdkVersion;
    if (requiredMinors != null)
      result.requiredMinors.addEntries(requiredMinors);
    return result;
  }

  CheckCompatibilityRequest._();

  factory CheckCompatibilityRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CheckCompatibilityRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CheckCompatibilityRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'public.protocol.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sdk')
    ..aOS(2, _omitFieldNames ? '' : 'sdkVersion')
    ..m<$core.String, $core.int>(3, _omitFieldNames ? '' : 'requiredMinors',
        entryClassName: 'CheckCompatibilityRequest.RequiredMinorsEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.O3,
        packageName: const $pb.PackageName('public.protocol.v1'))
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckCompatibilityRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckCompatibilityRequest copyWith(
          void Function(CheckCompatibilityRequest) updates) =>
      super.copyWith((message) => updates(message as CheckCompatibilityRequest))
          as CheckCompatibilityRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CheckCompatibilityRequest create() => CheckCompatibilityRequest._();
  @$core.override
  CheckCompatibilityRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CheckCompatibilityRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CheckCompatibilityRequest>(create);
  static CheckCompatibilityRequest? _defaultInstance;

  /// The SDK, named as its repository: "sdk-go", "sdk-browser".
  @$pb.TagNumber(1)
  $core.String get sdk => $_getSZ(0);
  @$pb.TagNumber(1)
  set sdk($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSdk() => $_has(0);
  @$pb.TagNumber(1)
  void clearSdk() => $_clearField(1);

  /// Its release: "0.2.0".
  @$pb.TagNumber(2)
  $core.String get sdkVersion => $_getSZ(1);
  @$pb.TagNumber(2)
  set sdkVersion($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSdkVersion() => $_has(1);
  @$pb.TagNumber(2)
  void clearSdkVersion() => $_clearField(2);

  /// The packages the SDK's enabled operations call, each with the minor it
  /// was built against. An opt-in feature that is switched off is absent.
  @$pb.TagNumber(3)
  $pb.PbMap<$core.String, $core.int> get requiredMinors => $_getMap(2);
}

class CheckCompatibilityResponse extends $pb.GeneratedMessage {
  factory CheckCompatibilityResponse({
    $core.Iterable<Package>? packages,
    $core.String? serverVersion,
  }) {
    final result = create();
    if (packages != null) result.packages.addAll(packages);
    if (serverVersion != null) result.serverVersion = serverVersion;
    return result;
  }

  CheckCompatibilityResponse._();

  factory CheckCompatibilityResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CheckCompatibilityResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CheckCompatibilityResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'public.protocol.v1'),
      createEmptyInstance: create)
    ..pPM<Package>(1, _omitFieldNames ? '' : 'packages',
        subBuilder: Package.create)
    ..aOS(2, _omitFieldNames ? '' : 'serverVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckCompatibilityResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckCompatibilityResponse copyWith(
          void Function(CheckCompatibilityResponse) updates) =>
      super.copyWith(
              (message) => updates(message as CheckCompatibilityResponse))
          as CheckCompatibilityResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CheckCompatibilityResponse create() => CheckCompatibilityResponse._();
  @$core.override
  CheckCompatibilityResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CheckCompatibilityResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CheckCompatibilityResponse>(create);
  static CheckCompatibilityResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Package> get packages => $_getList(0);

  /// The pug release this server was built from: "0.0.72". Absent when built
  /// from source.
  @$pb.TagNumber(2)
  $core.String get serverVersion => $_getSZ(1);
  @$pb.TagNumber(2)
  set serverVersion($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasServerVersion() => $_has(1);
  @$pb.TagNumber(2)
  void clearServerVersion() => $_clearField(2);
}

class Package extends $pb.GeneratedMessage {
  factory Package({
    $core.String? name,
    $core.int? minor,
    PackageStatus? status,
    $core.String? sunsetDate,
  }) {
    final result = create();
    if (name != null) result.name = name;
    if (minor != null) result.minor = minor;
    if (status != null) result.status = status;
    if (sunsetDate != null) result.sunsetDate = sunsetDate;
    return result;
  }

  Package._();

  factory Package.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Package.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Package',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'public.protocol.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aI(2, _omitFieldNames ? '' : 'minor')
    ..aE<PackageStatus>(3, _omitFieldNames ? '' : 'status',
        enumValues: PackageStatus.values)
    ..aOS(4, _omitFieldNames ? '' : 'sunsetDate')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Package clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Package copyWith(void Function(Package) updates) =>
      super.copyWith((message) => updates(message as Package)) as Package;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Package create() => Package._();
  @$core.override
  Package createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Package getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Package>(create);
  static Package? _defaultInstance;

  /// "sdk.events.v1".
  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get minor => $_getIZ(1);
  @$pb.TagNumber(2)
  set minor($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMinor() => $_has(1);
  @$pb.TagNumber(2)
  void clearMinor() => $_clearField(2);

  @$pb.TagNumber(3)
  PackageStatus get status => $_getN(2);
  @$pb.TagNumber(3)
  set status(PackageStatus value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasStatus() => $_has(2);
  @$pb.TagNumber(3)
  void clearStatus() => $_clearField(3);

  /// Only on a deprecated package whose removal date is decided: the first
  /// day a pug release may stop serving it, as YYYY-MM-DD.
  @$pb.TagNumber(4)
  $core.String get sunsetDate => $_getSZ(3);
  @$pb.TagNumber(4)
  set sunsetDate($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSunsetDate() => $_has(3);
  @$pb.TagNumber(4)
  void clearSunsetDate() => $_clearField(4);
}

/// TableEntry is one package of the version table, which table.proto carries
/// as file options. cmd/protocol writes it from protocol.json.
class TableEntry extends $pb.GeneratedMessage {
  factory TableEntry({
    $core.String? name,
    $core.int? minor,
    PackageStatus? status,
    $core.String? sunsetDate,
    $core.String? configurationRequirement,
  }) {
    final result = create();
    if (name != null) result.name = name;
    if (minor != null) result.minor = minor;
    if (status != null) result.status = status;
    if (sunsetDate != null) result.sunsetDate = sunsetDate;
    if (configurationRequirement != null)
      result.configurationRequirement = configurationRequirement;
    return result;
  }

  TableEntry._();

  factory TableEntry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TableEntry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TableEntry',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'public.protocol.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aI(2, _omitFieldNames ? '' : 'minor')
    ..aE<PackageStatus>(3, _omitFieldNames ? '' : 'status',
        enumValues: PackageStatus.values)
    ..aOS(4, _omitFieldNames ? '' : 'sunsetDate')
    ..aOS(5, _omitFieldNames ? '' : 'configurationRequirement')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TableEntry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TableEntry copyWith(void Function(TableEntry) updates) =>
      super.copyWith((message) => updates(message as TableEntry)) as TableEntry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TableEntry create() => TableEntry._();
  @$core.override
  TableEntry createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TableEntry getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TableEntry>(create);
  static TableEntry? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get minor => $_getIZ(1);
  @$pb.TagNumber(2)
  set minor($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMinor() => $_has(1);
  @$pb.TagNumber(2)
  void clearMinor() => $_clearField(2);

  /// SERVED, DEPRECATED or REMOVED. Disabled depends on a server's
  /// configuration, so the table never says it.
  @$pb.TagNumber(3)
  PackageStatus get status => $_getN(2);
  @$pb.TagNumber(3)
  set status(PackageStatus value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasStatus() => $_has(2);
  @$pb.TagNumber(3)
  void clearStatus() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get sunsetDate => $_getSZ(3);
  @$pb.TagNumber(4)
  set sunsetDate($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSunsetDate() => $_has(3);
  @$pb.TagNumber(4)
  void clearSunsetDate() => $_clearField(4);

  /// What a server needs to serve the package, when it serves it only if
  /// configured: "S3-compatible storage".
  @$pb.TagNumber(5)
  $core.String get configurationRequirement => $_getSZ(4);
  @$pb.TagNumber(5)
  set configurationRequirement($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasConfigurationRequirement() => $_has(4);
  @$pb.TagNumber(5)
  void clearConfigurationRequirement() => $_clearField(5);
}

class Protocol {
  static final packages = $pb.Extension<TableEntry>.repeated(
      _omitMessageNames ? '' : 'google.protobuf.FileOptions',
      _omitFieldNames ? '' : 'packages',
      52001,
      $pb.PbFieldType.PM,
      check: $pb.getCheckFunction($pb.PbFieldType.PM),
      subBuilder: TableEntry.create);
  static void registerAllExtensions($pb.ExtensionRegistry registry) {
    registry.add(packages);
  }
}

/// ProtocolService tells an SDK which SDK-facing packages this server serves
/// (docs/architecture/protocol.md). It never gets a v2: CheckCompatibility only
/// gains fields.
class ProtocolServiceApi {
  final $pb.RpcClient _client;

  ProtocolServiceApi(this._client);

  /// CheckCompatibility says which SDK-facing packages this server's release
  /// has, at which minor, and whether this server serves each one. The answer
  /// is the same for every caller.
  $async.Future<CheckCompatibilityResponse> checkCompatibility(
          $pb.ClientContext? ctx, CheckCompatibilityRequest request) =>
      _client.invoke<CheckCompatibilityResponse>(ctx, 'ProtocolService',
          'CheckCompatibility', request, CheckCompatibilityResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
