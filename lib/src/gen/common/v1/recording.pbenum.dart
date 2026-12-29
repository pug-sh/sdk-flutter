// This is a generated file - do not edit.
//
// Generated from common/v1/recording.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// Where a session recording was made. Session replay's SDK upload, its chunks
/// waiting in NATS and the dashboard's reads all use it.
class RecordingPlatform extends $pb.ProtobufEnum {
  static const RecordingPlatform RECORDING_PLATFORM_UNSPECIFIED =
      RecordingPlatform._(
          0, _omitEnumNames ? '' : 'RECORDING_PLATFORM_UNSPECIFIED');

  /// A website, recorded as page changes by the browser SDK.
  static const RecordingPlatform RECORDING_PLATFORM_WEB =
      RecordingPlatform._(1, _omitEnumNames ? '' : 'RECORDING_PLATFORM_WEB');

  /// An app, recorded as masked screenshots by a mobile SDK.
  static const RecordingPlatform RECORDING_PLATFORM_APP =
      RecordingPlatform._(2, _omitEnumNames ? '' : 'RECORDING_PLATFORM_APP');

  static const $core.List<RecordingPlatform> values = <RecordingPlatform>[
    RECORDING_PLATFORM_UNSPECIFIED,
    RECORDING_PLATFORM_WEB,
    RECORDING_PLATFORM_APP,
  ];

  static final $core.List<RecordingPlatform?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static RecordingPlatform? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RecordingPlatform._(super.value, super.name);
}

/// Why a session was recorded.
class RecordingTrigger extends $pb.ProtobufEnum {
  static const RecordingTrigger RECORDING_TRIGGER_UNSPECIFIED =
      RecordingTrigger._(
          0, _omitEnumNames ? '' : 'RECORDING_TRIGGER_UNSPECIFIED');

  /// The project's share of sessions picked it.
  static const RecordingTrigger RECORDING_TRIGGER_SHARE =
      RecordingTrigger._(1, _omitEnumNames ? '' : 'RECORDING_TRIGGER_SHARE');
  static const RecordingTrigger RECORDING_TRIGGER_RAGE_CLICK =
      RecordingTrigger._(
          2, _omitEnumNames ? '' : 'RECORDING_TRIGGER_RAGE_CLICK');
  static const RecordingTrigger RECORDING_TRIGGER_DEAD_CLICK =
      RecordingTrigger._(
          3, _omitEnumNames ? '' : 'RECORDING_TRIGGER_DEAD_CLICK');

  /// An event the project's admin named.
  static const RecordingTrigger RECORDING_TRIGGER_EVENT =
      RecordingTrigger._(4, _omitEnumNames ? '' : 'RECORDING_TRIGGER_EVENT');

  static const $core.List<RecordingTrigger> values = <RecordingTrigger>[
    RECORDING_TRIGGER_UNSPECIFIED,
    RECORDING_TRIGGER_SHARE,
    RECORDING_TRIGGER_RAGE_CLICK,
    RECORDING_TRIGGER_DEAD_CLICK,
    RECORDING_TRIGGER_EVENT,
  ];

  static final $core.List<RecordingTrigger?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static RecordingTrigger? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RecordingTrigger._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
