// This is a generated file - do not edit.
//
// Generated from public/protocol/v1/protocol.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

class Status extends $pb.ProtobufEnum {
  static const Status STATUS_UNSPECIFIED =
      Status._(0, _omitEnumNames ? '' : 'STATUS_UNSPECIFIED');
  static const Status STATUS_SERVED =
      Status._(1, _omitEnumNames ? '' : 'STATUS_SERVED');
  static const Status STATUS_DEPRECATED =
      Status._(2, _omitEnumNames ? '' : 'STATUS_DEPRECATED');
  static const Status STATUS_DISABLED =
      Status._(3, _omitEnumNames ? '' : 'STATUS_DISABLED');
  static const Status STATUS_REMOVED =
      Status._(4, _omitEnumNames ? '' : 'STATUS_REMOVED');

  static const $core.List<Status> values = <Status>[
    STATUS_UNSPECIFIED,
    STATUS_SERVED,
    STATUS_DEPRECATED,
    STATUS_DISABLED,
    STATUS_REMOVED,
  ];

  static final $core.List<Status?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static Status? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Status._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
