// This is a generated file - do not edit.
//
// Generated from sdk/recordings/v1/recordings.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $1;

import '../../../common/v1/recording.pb.dart' as $0;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

class GetRecordingSettingsRequest extends $pb.GeneratedMessage {
  factory GetRecordingSettingsRequest() => create();

  GetRecordingSettingsRequest._();

  factory GetRecordingSettingsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetRecordingSettingsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetRecordingSettingsRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'sdk.recordings.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRecordingSettingsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRecordingSettingsRequest copyWith(
          void Function(GetRecordingSettingsRequest) updates) =>
      super.copyWith(
              (message) => updates(message as GetRecordingSettingsRequest))
          as GetRecordingSettingsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetRecordingSettingsRequest create() =>
      GetRecordingSettingsRequest._();
  @$core.override
  GetRecordingSettingsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetRecordingSettingsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetRecordingSettingsRequest>(create);
  static GetRecordingSettingsRequest? _defaultInstance;
}

class GetRecordingSettingsResponse extends $pb.GeneratedMessage {
  factory GetRecordingSettingsResponse({
    $core.bool? enabled,
    $core.double? share,
    $core.int? minDurationMs,
    $0.RecordingTriggers? triggers,
    $core.bool? maskAllText,
  }) {
    final result = create();
    if (enabled != null) result.enabled = enabled;
    if (share != null) result.share = share;
    if (minDurationMs != null) result.minDurationMs = minDurationMs;
    if (triggers != null) result.triggers = triggers;
    if (maskAllText != null) result.maskAllText = maskAllText;
    return result;
  }

  GetRecordingSettingsResponse._();

  factory GetRecordingSettingsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GetRecordingSettingsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetRecordingSettingsResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'sdk.recordings.v1'),
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'enabled')
    ..aD(2, _omitFieldNames ? '' : 'share')
    ..aI(3, _omitFieldNames ? '' : 'minDurationMs')
    ..aOM<$0.RecordingTriggers>(4, _omitFieldNames ? '' : 'triggers',
        subBuilder: $0.RecordingTriggers.create)
    ..aOB(5, _omitFieldNames ? '' : 'maskAllText')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRecordingSettingsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRecordingSettingsResponse copyWith(
          void Function(GetRecordingSettingsResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetRecordingSettingsResponse))
          as GetRecordingSettingsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GetRecordingSettingsResponse create() =>
      GetRecordingSettingsResponse._();
  @$core.override
  GetRecordingSettingsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GetRecordingSettingsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetRecordingSettingsResponse>(create);
  static GetRecordingSettingsResponse? _defaultInstance;

  /// False when recording is off, for any reason. Every other field is then empty.
  @$pb.TagNumber(1)
  $core.bool get enabled => $_getBF(0);
  @$pb.TagNumber(1)
  set enabled($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEnabled() => $_has(0);
  @$pb.TagNumber(1)
  void clearEnabled() => $_clearField(1);

  /// Share of sessions to record, from 0 to 1.
  @$pb.TagNumber(2)
  $core.double get share => $_getN(1);
  @$pb.TagNumber(2)
  set share($core.double value) => $_setDouble(1, value);
  @$pb.TagNumber(2)
  $core.bool hasShare() => $_has(1);
  @$pb.TagNumber(2)
  void clearShare() => $_clearField(2);

  /// Sessions shorter than this, across all their pages, are kept until retention
  /// but never listed, readable or metered.
  @$pb.TagNumber(3)
  $core.int get minDurationMs => $_getIZ(2);
  @$pb.TagNumber(3)
  set minDurationMs($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMinDurationMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearMinDurationMs() => $_clearField(3);

  @$pb.TagNumber(4)
  $0.RecordingTriggers get triggers => $_getN(3);
  @$pb.TagNumber(4)
  set triggers($0.RecordingTriggers value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasTriggers() => $_has(3);
  @$pb.TagNumber(4)
  void clearTriggers() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.RecordingTriggers ensureTriggers() => $_ensure(3);

  @$pb.TagNumber(5)
  $core.bool get maskAllText => $_getBF(4);
  @$pb.TagNumber(5)
  set maskAllText($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMaskAllText() => $_has(4);
  @$pb.TagNumber(5)
  void clearMaskAllText() => $_clearField(5);
}

/// UploadRecordingChunkRequest is one chunk of one stream: about 10 seconds of one page load's
/// recording, compressed. Times are the device's.
class UploadRecordingChunkRequest extends $pb.GeneratedMessage {
  factory UploadRecordingChunkRequest({
    $core.String? sessionId,
    $core.String? streamId,
    $core.int? sequenceNumber,
    $core.String? distinctId,
    $1.Timestamp? sessionStartTime,
    $1.Timestamp? streamStartTime,
    $1.Timestamp? firstEventTime,
    $1.Timestamp? lastEventTime,
    $core.String? pageUrl,
    $0.RecordingPlatform? platform,
    $core.String? sdkVersion,
    $0.RecordingTrigger? trigger,
    $core.int? rageClickCount,
    $core.int? deadClickCount,
    $core.List<$core.int>? data,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (streamId != null) result.streamId = streamId;
    if (sequenceNumber != null) result.sequenceNumber = sequenceNumber;
    if (distinctId != null) result.distinctId = distinctId;
    if (sessionStartTime != null) result.sessionStartTime = sessionStartTime;
    if (streamStartTime != null) result.streamStartTime = streamStartTime;
    if (firstEventTime != null) result.firstEventTime = firstEventTime;
    if (lastEventTime != null) result.lastEventTime = lastEventTime;
    if (pageUrl != null) result.pageUrl = pageUrl;
    if (platform != null) result.platform = platform;
    if (sdkVersion != null) result.sdkVersion = sdkVersion;
    if (trigger != null) result.trigger = trigger;
    if (rageClickCount != null) result.rageClickCount = rageClickCount;
    if (deadClickCount != null) result.deadClickCount = deadClickCount;
    if (data != null) result.data = data;
    return result;
  }

  UploadRecordingChunkRequest._();

  factory UploadRecordingChunkRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory UploadRecordingChunkRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UploadRecordingChunkRequest',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'sdk.recordings.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aOS(2, _omitFieldNames ? '' : 'streamId')
    ..aI(3, _omitFieldNames ? '' : 'sequenceNumber')
    ..aOS(4, _omitFieldNames ? '' : 'distinctId')
    ..aOM<$1.Timestamp>(5, _omitFieldNames ? '' : 'sessionStartTime',
        subBuilder: $1.Timestamp.create)
    ..aOM<$1.Timestamp>(6, _omitFieldNames ? '' : 'streamStartTime',
        subBuilder: $1.Timestamp.create)
    ..aOM<$1.Timestamp>(7, _omitFieldNames ? '' : 'firstEventTime',
        subBuilder: $1.Timestamp.create)
    ..aOM<$1.Timestamp>(8, _omitFieldNames ? '' : 'lastEventTime',
        subBuilder: $1.Timestamp.create)
    ..aOS(9, _omitFieldNames ? '' : 'pageUrl')
    ..aE<$0.RecordingPlatform>(10, _omitFieldNames ? '' : 'platform',
        enumValues: $0.RecordingPlatform.values)
    ..aOS(11, _omitFieldNames ? '' : 'sdkVersion')
    ..aE<$0.RecordingTrigger>(12, _omitFieldNames ? '' : 'trigger',
        enumValues: $0.RecordingTrigger.values)
    ..aI(13, _omitFieldNames ? '' : 'rageClickCount')
    ..aI(14, _omitFieldNames ? '' : 'deadClickCount')
    ..a<$core.List<$core.int>>(
        15, _omitFieldNames ? '' : 'data', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadRecordingChunkRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadRecordingChunkRequest copyWith(
          void Function(UploadRecordingChunkRequest) updates) =>
      super.copyWith(
              (message) => updates(message as UploadRecordingChunkRequest))
          as UploadRecordingChunkRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static UploadRecordingChunkRequest create() =>
      UploadRecordingChunkRequest._();
  @$core.override
  UploadRecordingChunkRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static UploadRecordingChunkRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UploadRecordingChunkRequest>(create);
  static UploadRecordingChunkRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// One page load in one tab.
  @$pb.TagNumber(2)
  $core.String get streamId => $_getSZ(1);
  @$pb.TagNumber(2)
  set streamId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasStreamId() => $_has(1);
  @$pb.TagNumber(2)
  void clearStreamId() => $_clearField(2);

  /// The chunk's number within its stream, from 0.
  @$pb.TagNumber(3)
  $core.int get sequenceNumber => $_getIZ(2);
  @$pb.TagNumber(3)
  set sequenceNumber($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSequenceNumber() => $_has(2);
  @$pb.TagNumber(3)
  void clearSequenceNumber() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get distinctId => $_getSZ(3);
  @$pb.TagNumber(4)
  set distinctId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDistinctId() => $_has(3);
  @$pb.TagNumber(4)
  void clearDistinctId() => $_clearField(4);

  /// When the session started, as every tab of it reports. Its UTC day files the
  /// session in storage, so a session that crosses midnight stays whole.
  @$pb.TagNumber(5)
  $1.Timestamp get sessionStartTime => $_getN(4);
  @$pb.TagNumber(5)
  set sessionStartTime($1.Timestamp value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasSessionStartTime() => $_has(4);
  @$pb.TagNumber(5)
  void clearSessionStartTime() => $_clearField(5);
  @$pb.TagNumber(5)
  $1.Timestamp ensureSessionStartTime() => $_ensure(4);

  @$pb.TagNumber(6)
  $1.Timestamp get streamStartTime => $_getN(5);
  @$pb.TagNumber(6)
  set streamStartTime($1.Timestamp value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasStreamStartTime() => $_has(5);
  @$pb.TagNumber(6)
  void clearStreamStartTime() => $_clearField(6);
  @$pb.TagNumber(6)
  $1.Timestamp ensureStreamStartTime() => $_ensure(5);

  @$pb.TagNumber(7)
  $1.Timestamp get firstEventTime => $_getN(6);
  @$pb.TagNumber(7)
  set firstEventTime($1.Timestamp value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasFirstEventTime() => $_has(6);
  @$pb.TagNumber(7)
  void clearFirstEventTime() => $_clearField(7);
  @$pb.TagNumber(7)
  $1.Timestamp ensureFirstEventTime() => $_ensure(6);

  @$pb.TagNumber(8)
  $1.Timestamp get lastEventTime => $_getN(7);
  @$pb.TagNumber(8)
  set lastEventTime($1.Timestamp value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasLastEventTime() => $_has(7);
  @$pb.TagNumber(8)
  void clearLastEventTime() => $_clearField(8);
  @$pb.TagNumber(8)
  $1.Timestamp ensureLastEventTime() => $_ensure(7);

  /// The page's URL, already scrubbed. Sent with a stream's first chunk only.
  @$pb.TagNumber(9)
  $core.String get pageUrl => $_getSZ(8);
  @$pb.TagNumber(9)
  set pageUrl($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasPageUrl() => $_has(8);
  @$pb.TagNumber(9)
  void clearPageUrl() => $_clearField(9);

  @$pb.TagNumber(10)
  $0.RecordingPlatform get platform => $_getN(9);
  @$pb.TagNumber(10)
  set platform($0.RecordingPlatform value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasPlatform() => $_has(9);
  @$pb.TagNumber(10)
  void clearPlatform() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.String get sdkVersion => $_getSZ(10);
  @$pb.TagNumber(11)
  set sdkVersion($core.String value) => $_setString(10, value);
  @$pb.TagNumber(11)
  $core.bool hasSdkVersion() => $_has(10);
  @$pb.TagNumber(11)
  void clearSdkVersion() => $_clearField(11);

  /// What started this session's recording.
  @$pb.TagNumber(12)
  $0.RecordingTrigger get trigger => $_getN(11);
  @$pb.TagNumber(12)
  set trigger($0.RecordingTrigger value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasTrigger() => $_has(11);
  @$pb.TagNumber(12)
  void clearTrigger() => $_clearField(12);

  @$pb.TagNumber(13)
  $core.int get rageClickCount => $_getIZ(12);
  @$pb.TagNumber(13)
  set rageClickCount($core.int value) => $_setSignedInt32(12, value);
  @$pb.TagNumber(13)
  $core.bool hasRageClickCount() => $_has(12);
  @$pb.TagNumber(13)
  void clearRageClickCount() => $_clearField(13);

  @$pb.TagNumber(14)
  $core.int get deadClickCount => $_getIZ(13);
  @$pb.TagNumber(14)
  set deadClickCount($core.int value) => $_setSignedInt32(13, value);
  @$pb.TagNumber(14)
  $core.bool hasDeadClickCount() => $_has(13);
  @$pb.TagNumber(14)
  void clearDeadClickCount() => $_clearField(14);

  /// The chunk, gzip-compressed, at most 900 KiB: with its record it must fit in a NATS message, 1 MiB by default.
  @$pb.TagNumber(15)
  $core.List<$core.int> get data => $_getN(14);
  @$pb.TagNumber(15)
  set data($core.List<$core.int> value) => $_setBytes(14, value);
  @$pb.TagNumber(15)
  $core.bool hasData() => $_has(14);
  @$pb.TagNumber(15)
  void clearData() => $_clearField(15);
}

class UploadRecordingChunkResponse extends $pb.GeneratedMessage {
  factory UploadRecordingChunkResponse() => create();

  UploadRecordingChunkResponse._();

  factory UploadRecordingChunkResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory UploadRecordingChunkResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UploadRecordingChunkResponse',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'sdk.recordings.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadRecordingChunkResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadRecordingChunkResponse copyWith(
          void Function(UploadRecordingChunkResponse) updates) =>
      super.copyWith(
              (message) => updates(message as UploadRecordingChunkResponse))
          as UploadRecordingChunkResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static UploadRecordingChunkResponse create() =>
      UploadRecordingChunkResponse._();
  @$core.override
  UploadRecordingChunkResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static UploadRecordingChunkResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UploadRecordingChunkResponse>(create);
  static UploadRecordingChunkResponse? _defaultInstance;
}

/// Session replay for the SDKs. A server without file storage doesn't serve it. A
/// project records only once an admin turns recording on (and, on Pug Cloud, an
/// operator enables the org).
class RecordingsServiceApi {
  final $pb.RpcClient _client;

  RecordingsServiceApi(this._client);

  /// GetRecordingSettings is the one read on the SDK boundary, an approved exception to its
  /// write-only rule. It returns what an SDK needs to decide whether to record, and
  /// never why recording is off. It is a Connect GET, so a browser can send JSON.
  $async.Future<GetRecordingSettingsResponse> getRecordingSettings(
          $pb.ClientContext? ctx, GetRecordingSettingsRequest request) =>
      _client.invoke<GetRecordingSettingsResponse>(ctx, 'RecordingsService',
          'GetRecordingSettings', request, GetRecordingSettingsResponse());

  /// UploadRecordingChunk takes one chunk of a session's recording.
  $async.Future<UploadRecordingChunkResponse> uploadRecordingChunk(
          $pb.ClientContext? ctx, UploadRecordingChunkRequest request) =>
      _client.invoke<UploadRecordingChunkResponse>(ctx, 'RecordingsService',
          'UploadRecordingChunk', request, UploadRecordingChunkResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
