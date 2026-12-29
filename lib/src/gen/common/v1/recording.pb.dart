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

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'recording.pbenum.dart';

/// What records a session the share didn't pick.
class RecordingTriggers extends $pb.GeneratedMessage {
  factory RecordingTriggers({
    $core.bool? rageClicked,
    $core.bool? deadClicked,
    $core.Iterable<$core.String>? eventNames,
  }) {
    final result = create();
    if (rageClicked != null) result.rageClicked = rageClicked;
    if (deadClicked != null) result.deadClicked = deadClicked;
    if (eventNames != null) result.eventNames.addAll(eventNames);
    return result;
  }

  RecordingTriggers._();

  factory RecordingTriggers.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RecordingTriggers.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RecordingTriggers',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'common.v1'),
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'rageClicked')
    ..aOB(2, _omitFieldNames ? '' : 'deadClicked')
    ..pPS(3, _omitFieldNames ? '' : 'eventNames')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordingTriggers clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RecordingTriggers copyWith(void Function(RecordingTriggers) updates) =>
      super.copyWith((message) => updates(message as RecordingTriggers))
          as RecordingTriggers;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RecordingTriggers create() => RecordingTriggers._();
  @$core.override
  RecordingTriggers createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RecordingTriggers getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RecordingTriggers>(create);
  static RecordingTriggers? _defaultInstance;

  /// Record a session once a rage click happens in it.
  @$pb.TagNumber(1)
  $core.bool get rageClicked => $_getBF(0);
  @$pb.TagNumber(1)
  set rageClicked($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRageClicked() => $_has(0);
  @$pb.TagNumber(1)
  void clearRageClicked() => $_clearField(1);

  /// Record a session once a dead click happens in it.
  @$pb.TagNumber(2)
  $core.bool get deadClicked => $_getBF(1);
  @$pb.TagNumber(2)
  set deadClicked($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeadClicked() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeadClicked() => $_clearField(2);

  /// Event kinds, with the same character set and length limit as an event's kind.
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get eventNames => $_getList(2);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
