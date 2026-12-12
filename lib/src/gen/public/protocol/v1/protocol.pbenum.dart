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

class PackageStatus extends $pb.ProtobufEnum {
  static const PackageStatus PACKAGE_STATUS_UNSPECIFIED =
      PackageStatus._(0, _omitEnumNames ? '' : 'PACKAGE_STATUS_UNSPECIFIED');
  static const PackageStatus PACKAGE_STATUS_SERVED =
      PackageStatus._(1, _omitEnumNames ? '' : 'PACKAGE_STATUS_SERVED');
  static const PackageStatus PACKAGE_STATUS_DEPRECATED =
      PackageStatus._(2, _omitEnumNames ? '' : 'PACKAGE_STATUS_DEPRECATED');
  static const PackageStatus PACKAGE_STATUS_DISABLED =
      PackageStatus._(3, _omitEnumNames ? '' : 'PACKAGE_STATUS_DISABLED');
  static const PackageStatus PACKAGE_STATUS_REMOVED =
      PackageStatus._(4, _omitEnumNames ? '' : 'PACKAGE_STATUS_REMOVED');

  static const $core.List<PackageStatus> values = <PackageStatus>[
    PACKAGE_STATUS_UNSPECIFIED,
    PACKAGE_STATUS_SERVED,
    PACKAGE_STATUS_DEPRECATED,
    PACKAGE_STATUS_DISABLED,
    PACKAGE_STATUS_REMOVED,
  ];

  static final $core.List<PackageStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static PackageStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PackageStatus._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
