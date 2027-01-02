// This is a generated file - do not edit.
//
// Generated from common/events/v1/mcp_events.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/duration.pb.dart'
    as $0;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

/// An assistant called one of the server's tools (`tools/call` in MCP), whether it
/// worked or not.
///
///   - Send it once for each call, when the tool is done. Since MCP version
///     2026-07-28, a tool that asks the person something answers `input_required` and
///     gets the call again with what they chose, so send nothing for
///     `input_required`.
///   - `is_error` is true when the result says so (`isError`) and when the call failed
///     without a result. `error_type` is the kind of error, such as `timeout`, and
///     never its message.
///   - `duration` leaves out the time the person took to answer.
///   - `user_action` is what the person did when the tool asked them something:
///     `accept`, `decline`, or `cancel` when they closed the question. If it asked more
///     than once, the last one counts, and if it asked nothing, leave it out. When it
///     sent them to a web page, `accept` only means that they agreed to open it.
///   - Never send the tool's arguments or its answer, which can hold personal data.
class McpToolCalledProperties extends $pb.GeneratedMessage {
  factory McpToolCalledProperties({
    $core.String? toolName,
    $core.bool? isError,
    $core.String? errorType,
    $0.Duration? duration,
    $core.String? userAction,
    $core.String? serverName,
    $core.String? clientName,
    $core.String? clientVersion,
  }) {
    final result = create();
    if (toolName != null) result.toolName = toolName;
    if (isError != null) result.isError = isError;
    if (errorType != null) result.errorType = errorType;
    if (duration != null) result.duration = duration;
    if (userAction != null) result.userAction = userAction;
    if (serverName != null) result.serverName = serverName;
    if (clientName != null) result.clientName = clientName;
    if (clientVersion != null) result.clientVersion = clientVersion;
    return result;
  }

  McpToolCalledProperties._();

  factory McpToolCalledProperties.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory McpToolCalledProperties.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'McpToolCalledProperties',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'common.events.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'toolName')
    ..aOB(2, _omitFieldNames ? '' : 'isError')
    ..aOS(3, _omitFieldNames ? '' : 'errorType')
    ..aOM<$0.Duration>(4, _omitFieldNames ? '' : 'duration',
        subBuilder: $0.Duration.create)
    ..aOS(5, _omitFieldNames ? '' : 'userAction')
    ..aOS(6, _omitFieldNames ? '' : 'serverName')
    ..aOS(7, _omitFieldNames ? '' : 'clientName')
    ..aOS(8, _omitFieldNames ? '' : 'clientVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpToolCalledProperties clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpToolCalledProperties copyWith(
          void Function(McpToolCalledProperties) updates) =>
      super.copyWith((message) => updates(message as McpToolCalledProperties))
          as McpToolCalledProperties;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static McpToolCalledProperties create() => McpToolCalledProperties._();
  @$core.override
  McpToolCalledProperties createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static McpToolCalledProperties getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<McpToolCalledProperties>(create);
  static McpToolCalledProperties? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get toolName => $_getSZ(0);
  @$pb.TagNumber(1)
  set toolName($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasToolName() => $_has(0);
  @$pb.TagNumber(1)
  void clearToolName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get isError => $_getBF(1);
  @$pb.TagNumber(2)
  set isError($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIsError() => $_has(1);
  @$pb.TagNumber(2)
  void clearIsError() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get errorType => $_getSZ(2);
  @$pb.TagNumber(3)
  set errorType($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasErrorType() => $_has(2);
  @$pb.TagNumber(3)
  void clearErrorType() => $_clearField(3);

  @$pb.TagNumber(4)
  $0.Duration get duration => $_getN(3);
  @$pb.TagNumber(4)
  set duration($0.Duration value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasDuration() => $_has(3);
  @$pb.TagNumber(4)
  void clearDuration() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Duration ensureDuration() => $_ensure(3);

  @$pb.TagNumber(5)
  $core.String get userAction => $_getSZ(4);
  @$pb.TagNumber(5)
  set userAction($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasUserAction() => $_has(4);
  @$pb.TagNumber(5)
  void clearUserAction() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get serverName => $_getSZ(5);
  @$pb.TagNumber(6)
  set serverName($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasServerName() => $_has(5);
  @$pb.TagNumber(6)
  void clearServerName() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get clientName => $_getSZ(6);
  @$pb.TagNumber(7)
  set clientName($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasClientName() => $_has(6);
  @$pb.TagNumber(7)
  void clearClientName() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get clientVersion => $_getSZ(7);
  @$pb.TagNumber(8)
  set clientVersion($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasClientVersion() => $_has(7);
  @$pb.TagNumber(8)
  void clearClientVersion() => $_clearField(8);
}

/// An assistant asked the server which tools it has (`tools/list` in MCP).
///
///   - It doesn't count connected assistants, since one may keep the list for a while.
///     For a person who connects one, send `integration_connected`.
///   - `tool_count` is how many tools the assistant got. A list in several pages is one
///     event.
class McpToolsListedProperties extends $pb.GeneratedMessage {
  factory McpToolsListedProperties({
    $core.int? toolCount,
    $core.String? serverName,
    $core.String? clientName,
    $core.String? clientVersion,
  }) {
    final result = create();
    if (toolCount != null) result.toolCount = toolCount;
    if (serverName != null) result.serverName = serverName;
    if (clientName != null) result.clientName = clientName;
    if (clientVersion != null) result.clientVersion = clientVersion;
    return result;
  }

  McpToolsListedProperties._();

  factory McpToolsListedProperties.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory McpToolsListedProperties.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'McpToolsListedProperties',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'common.events.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'toolCount')
    ..aOS(2, _omitFieldNames ? '' : 'serverName')
    ..aOS(3, _omitFieldNames ? '' : 'clientName')
    ..aOS(4, _omitFieldNames ? '' : 'clientVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpToolsListedProperties clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpToolsListedProperties copyWith(
          void Function(McpToolsListedProperties) updates) =>
      super.copyWith((message) => updates(message as McpToolsListedProperties))
          as McpToolsListedProperties;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static McpToolsListedProperties create() => McpToolsListedProperties._();
  @$core.override
  McpToolsListedProperties createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static McpToolsListedProperties getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<McpToolsListedProperties>(create);
  static McpToolsListedProperties? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get toolCount => $_getIZ(0);
  @$pb.TagNumber(1)
  set toolCount($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasToolCount() => $_has(0);
  @$pb.TagNumber(1)
  void clearToolCount() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get serverName => $_getSZ(1);
  @$pb.TagNumber(2)
  set serverName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasServerName() => $_has(1);
  @$pb.TagNumber(2)
  void clearServerName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get clientName => $_getSZ(2);
  @$pb.TagNumber(3)
  set clientName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasClientName() => $_has(2);
  @$pb.TagNumber(3)
  void clearClientName() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get clientVersion => $_getSZ(3);
  @$pb.TagNumber(4)
  set clientVersion($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasClientVersion() => $_has(3);
  @$pb.TagNumber(4)
  void clearClientVersion() => $_clearField(4);
}

/// An assistant read one of the server's resources, such as a file or a page
/// (`resources/read` in MCP), whether it worked or not.
///
///   - When to send it, and what `is_error`, `error_type` and `duration` are, is as in
///     `mcp_tool_called`.
///   - `resource_name` is the name that the server lists the resource or its template
///     under. Never send its address or what it holds, which can be personal data.
class McpResourceReadProperties extends $pb.GeneratedMessage {
  factory McpResourceReadProperties({
    $core.String? resourceName,
    $core.bool? isError,
    $core.String? errorType,
    $0.Duration? duration,
    $core.String? serverName,
    $core.String? clientName,
    $core.String? clientVersion,
  }) {
    final result = create();
    if (resourceName != null) result.resourceName = resourceName;
    if (isError != null) result.isError = isError;
    if (errorType != null) result.errorType = errorType;
    if (duration != null) result.duration = duration;
    if (serverName != null) result.serverName = serverName;
    if (clientName != null) result.clientName = clientName;
    if (clientVersion != null) result.clientVersion = clientVersion;
    return result;
  }

  McpResourceReadProperties._();

  factory McpResourceReadProperties.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory McpResourceReadProperties.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'McpResourceReadProperties',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'common.events.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'resourceName')
    ..aOB(2, _omitFieldNames ? '' : 'isError')
    ..aOS(3, _omitFieldNames ? '' : 'errorType')
    ..aOM<$0.Duration>(4, _omitFieldNames ? '' : 'duration',
        subBuilder: $0.Duration.create)
    ..aOS(5, _omitFieldNames ? '' : 'serverName')
    ..aOS(6, _omitFieldNames ? '' : 'clientName')
    ..aOS(7, _omitFieldNames ? '' : 'clientVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpResourceReadProperties clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpResourceReadProperties copyWith(
          void Function(McpResourceReadProperties) updates) =>
      super.copyWith((message) => updates(message as McpResourceReadProperties))
          as McpResourceReadProperties;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static McpResourceReadProperties create() => McpResourceReadProperties._();
  @$core.override
  McpResourceReadProperties createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static McpResourceReadProperties getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<McpResourceReadProperties>(create);
  static McpResourceReadProperties? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get resourceName => $_getSZ(0);
  @$pb.TagNumber(1)
  set resourceName($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasResourceName() => $_has(0);
  @$pb.TagNumber(1)
  void clearResourceName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get isError => $_getBF(1);
  @$pb.TagNumber(2)
  set isError($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIsError() => $_has(1);
  @$pb.TagNumber(2)
  void clearIsError() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get errorType => $_getSZ(2);
  @$pb.TagNumber(3)
  set errorType($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasErrorType() => $_has(2);
  @$pb.TagNumber(3)
  void clearErrorType() => $_clearField(3);

  @$pb.TagNumber(4)
  $0.Duration get duration => $_getN(3);
  @$pb.TagNumber(4)
  set duration($0.Duration value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasDuration() => $_has(3);
  @$pb.TagNumber(4)
  void clearDuration() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Duration ensureDuration() => $_ensure(3);

  @$pb.TagNumber(5)
  $core.String get serverName => $_getSZ(4);
  @$pb.TagNumber(5)
  set serverName($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasServerName() => $_has(4);
  @$pb.TagNumber(5)
  void clearServerName() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get clientName => $_getSZ(5);
  @$pb.TagNumber(6)
  set clientName($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasClientName() => $_has(5);
  @$pb.TagNumber(6)
  void clearClientName() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get clientVersion => $_getSZ(6);
  @$pb.TagNumber(7)
  set clientVersion($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasClientVersion() => $_has(6);
  @$pb.TagNumber(7)
  void clearClientVersion() => $_clearField(7);
}

/// Somebody picked one of the server's ready-made prompts, for example as a slash
/// command (`prompts/get` in MCP).
///
///   - Send nothing for `input_required`, as with `mcp_tool_called`.
///   - Never send what they filled in, which can be personal data.
class McpPromptUsedProperties extends $pb.GeneratedMessage {
  factory McpPromptUsedProperties({
    $core.String? promptName,
    $core.String? serverName,
    $core.String? clientName,
    $core.String? clientVersion,
  }) {
    final result = create();
    if (promptName != null) result.promptName = promptName;
    if (serverName != null) result.serverName = serverName;
    if (clientName != null) result.clientName = clientName;
    if (clientVersion != null) result.clientVersion = clientVersion;
    return result;
  }

  McpPromptUsedProperties._();

  factory McpPromptUsedProperties.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory McpPromptUsedProperties.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'McpPromptUsedProperties',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'common.events.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'promptName')
    ..aOS(2, _omitFieldNames ? '' : 'serverName')
    ..aOS(3, _omitFieldNames ? '' : 'clientName')
    ..aOS(4, _omitFieldNames ? '' : 'clientVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpPromptUsedProperties clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpPromptUsedProperties copyWith(
          void Function(McpPromptUsedProperties) updates) =>
      super.copyWith((message) => updates(message as McpPromptUsedProperties))
          as McpPromptUsedProperties;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static McpPromptUsedProperties create() => McpPromptUsedProperties._();
  @$core.override
  McpPromptUsedProperties createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static McpPromptUsedProperties getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<McpPromptUsedProperties>(create);
  static McpPromptUsedProperties? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get promptName => $_getSZ(0);
  @$pb.TagNumber(1)
  set promptName($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPromptName() => $_has(0);
  @$pb.TagNumber(1)
  void clearPromptName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get serverName => $_getSZ(1);
  @$pb.TagNumber(2)
  set serverName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasServerName() => $_has(1);
  @$pb.TagNumber(2)
  void clearServerName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get clientName => $_getSZ(2);
  @$pb.TagNumber(3)
  set clientName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasClientName() => $_has(2);
  @$pb.TagNumber(3)
  void clearClientName() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get clientVersion => $_getSZ(3);
  @$pb.TagNumber(4)
  set clientVersion($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasClientVersion() => $_has(3);
  @$pb.TagNumber(4)
  void clearClientVersion() => $_clearField(4);
}

/// A tool asked the person something before going on: to confirm, to fill in a form or
/// to open a web page (`elicitation/create` in MCP).
///
///   - Send it each time a tool asks the person, and never when it asks something of
///     the assistant itself, such as to use its model.
///   - What the person did comes with the call, as `user_action` of `mcp_tool_called`.
///     When they never answer, the tool may never be done, and none comes.
///   - Leave `tool_name` out when it was a prompt or a resource that asked.
///   - Never send the question or what they typed, which can be personal data.
class McpUserInputRequestedProperties extends $pb.GeneratedMessage {
  factory McpUserInputRequestedProperties({
    $core.String? toolName,
    $core.String? serverName,
    $core.String? clientName,
    $core.String? clientVersion,
  }) {
    final result = create();
    if (toolName != null) result.toolName = toolName;
    if (serverName != null) result.serverName = serverName;
    if (clientName != null) result.clientName = clientName;
    if (clientVersion != null) result.clientVersion = clientVersion;
    return result;
  }

  McpUserInputRequestedProperties._();

  factory McpUserInputRequestedProperties.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory McpUserInputRequestedProperties.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'McpUserInputRequestedProperties',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'common.events.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'toolName')
    ..aOS(2, _omitFieldNames ? '' : 'serverName')
    ..aOS(3, _omitFieldNames ? '' : 'clientName')
    ..aOS(4, _omitFieldNames ? '' : 'clientVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpUserInputRequestedProperties clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  McpUserInputRequestedProperties copyWith(
          void Function(McpUserInputRequestedProperties) updates) =>
      super.copyWith(
              (message) => updates(message as McpUserInputRequestedProperties))
          as McpUserInputRequestedProperties;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static McpUserInputRequestedProperties create() =>
      McpUserInputRequestedProperties._();
  @$core.override
  McpUserInputRequestedProperties createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static McpUserInputRequestedProperties getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<McpUserInputRequestedProperties>(
          create);
  static McpUserInputRequestedProperties? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get toolName => $_getSZ(0);
  @$pb.TagNumber(1)
  set toolName($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasToolName() => $_has(0);
  @$pb.TagNumber(1)
  void clearToolName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get serverName => $_getSZ(1);
  @$pb.TagNumber(2)
  set serverName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasServerName() => $_has(1);
  @$pb.TagNumber(2)
  void clearServerName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get clientName => $_getSZ(2);
  @$pb.TagNumber(3)
  set clientName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasClientName() => $_has(2);
  @$pb.TagNumber(3)
  void clearClientName() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get clientVersion => $_getSZ(3);
  @$pb.TagNumber(4)
  set clientVersion($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasClientVersion() => $_has(3);
  @$pb.TagNumber(4)
  void clearClientVersion() => $_clearField(4);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
