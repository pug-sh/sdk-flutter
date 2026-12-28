// This is a generated file - do not edit.
//
// Generated from common/events/v1/ad_events.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

/// What one campaign cost on one day, on any ad network. The Retention insight
/// divides what the campaign's people brought in by it (return on ad spend). It is a
/// report and nothing a person did, so its kind has no past tense.
///
///   - Its time is on the day the money was spent, also when it is sent later.
///   - `source`, `medium`, `campaign`, `term` and `content` are what the ads' links
///     have in `utm_source` and so on, letter for letter: they match `$utmSource` and
///     so on of the page people land on. `source` tells the networks apart.
///   - Several events of a day add up. Send a later correction as the difference,
///     which can be below 0.
class AdSpendProperties extends $pb.GeneratedMessage {
  factory AdSpendProperties({
    $core.double? amount,
    $core.String? currency,
    $core.String? source,
    $core.String? medium,
    $core.String? campaign,
    $core.String? term,
    $core.String? content,
    $core.int? impressions,
    $core.int? clicks,
  }) {
    final result = create();
    if (amount != null) result.amount = amount;
    if (currency != null) result.currency = currency;
    if (source != null) result.source = source;
    if (medium != null) result.medium = medium;
    if (campaign != null) result.campaign = campaign;
    if (term != null) result.term = term;
    if (content != null) result.content = content;
    if (impressions != null) result.impressions = impressions;
    if (clicks != null) result.clicks = clicks;
    return result;
  }

  AdSpendProperties._();

  factory AdSpendProperties.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AdSpendProperties.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AdSpendProperties',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'common.events.v1'),
      createEmptyInstance: create)
    ..aD(1, _omitFieldNames ? '' : 'amount')
    ..aOS(2, _omitFieldNames ? '' : 'currency')
    ..aOS(3, _omitFieldNames ? '' : 'source')
    ..aOS(4, _omitFieldNames ? '' : 'medium')
    ..aOS(5, _omitFieldNames ? '' : 'campaign')
    ..aOS(6, _omitFieldNames ? '' : 'term')
    ..aOS(7, _omitFieldNames ? '' : 'content')
    ..aI(8, _omitFieldNames ? '' : 'impressions')
    ..aI(9, _omitFieldNames ? '' : 'clicks')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdSpendProperties clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdSpendProperties copyWith(void Function(AdSpendProperties) updates) =>
      super.copyWith((message) => updates(message as AdSpendProperties))
          as AdSpendProperties;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AdSpendProperties create() => AdSpendProperties._();
  @$core.override
  AdSpendProperties createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AdSpendProperties getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AdSpendProperties>(create);
  static AdSpendProperties? _defaultInstance;

  @$pb.TagNumber(1)
  $core.double get amount => $_getN(0);
  @$pb.TagNumber(1)
  set amount($core.double value) => $_setDouble(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAmount() => $_has(0);
  @$pb.TagNumber(1)
  void clearAmount() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get currency => $_getSZ(1);
  @$pb.TagNumber(2)
  set currency($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCurrency() => $_has(1);
  @$pb.TagNumber(2)
  void clearCurrency() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get source => $_getSZ(2);
  @$pb.TagNumber(3)
  set source($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSource() => $_has(2);
  @$pb.TagNumber(3)
  void clearSource() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get medium => $_getSZ(3);
  @$pb.TagNumber(4)
  set medium($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMedium() => $_has(3);
  @$pb.TagNumber(4)
  void clearMedium() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get campaign => $_getSZ(4);
  @$pb.TagNumber(5)
  set campaign($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasCampaign() => $_has(4);
  @$pb.TagNumber(5)
  void clearCampaign() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get term => $_getSZ(5);
  @$pb.TagNumber(6)
  set term($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasTerm() => $_has(5);
  @$pb.TagNumber(6)
  void clearTerm() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get content => $_getSZ(6);
  @$pb.TagNumber(7)
  set content($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasContent() => $_has(6);
  @$pb.TagNumber(7)
  void clearContent() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.int get impressions => $_getIZ(7);
  @$pb.TagNumber(8)
  set impressions($core.int value) => $_setSignedInt32(7, value);
  @$pb.TagNumber(8)
  $core.bool hasImpressions() => $_has(7);
  @$pb.TagNumber(8)
  void clearImpressions() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.int get clicks => $_getIZ(8);
  @$pb.TagNumber(9)
  set clicks($core.int value) => $_setSignedInt32(8, value);
  @$pb.TagNumber(9)
  $core.bool hasClicks() => $_has(8);
  @$pb.TagNumber(9)
  void clearClicks() => $_clearField(9);
}

/// One ad shown to somebody, and what it earned. `amount` has the same name as in
/// `purchase`, so that one chart can add up both. The kind has no past tense, since
/// ad SDKs call it this.
///
///   - Send one for each ad, from where the ad SDK reports what it earned.
///   - `amount` is in dollars, euros and so on, and mostly less than 0.01. AdMob on
///     Android reports millionths (`valueMicros`), so divide those by 1,000,000.
///   - `source` is the ad network the ad came from. `format` is `banner`,
///     `interstitial`, `rewarded` and the like, `unit` the ad unit, and `placement`
///     where it was shown, such as `level_end`.
class AdImpressionProperties extends $pb.GeneratedMessage {
  factory AdImpressionProperties({
    $core.double? amount,
    $core.String? currency,
    $core.String? source,
    $core.String? format,
    $core.String? unit,
    $core.String? placement,
  }) {
    final result = create();
    if (amount != null) result.amount = amount;
    if (currency != null) result.currency = currency;
    if (source != null) result.source = source;
    if (format != null) result.format = format;
    if (unit != null) result.unit = unit;
    if (placement != null) result.placement = placement;
    return result;
  }

  AdImpressionProperties._();

  factory AdImpressionProperties.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AdImpressionProperties.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AdImpressionProperties',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'common.events.v1'),
      createEmptyInstance: create)
    ..aD(1, _omitFieldNames ? '' : 'amount')
    ..aOS(2, _omitFieldNames ? '' : 'currency')
    ..aOS(3, _omitFieldNames ? '' : 'source')
    ..aOS(4, _omitFieldNames ? '' : 'format')
    ..aOS(5, _omitFieldNames ? '' : 'unit')
    ..aOS(6, _omitFieldNames ? '' : 'placement')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdImpressionProperties clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AdImpressionProperties copyWith(
          void Function(AdImpressionProperties) updates) =>
      super.copyWith((message) => updates(message as AdImpressionProperties))
          as AdImpressionProperties;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AdImpressionProperties create() => AdImpressionProperties._();
  @$core.override
  AdImpressionProperties createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AdImpressionProperties getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AdImpressionProperties>(create);
  static AdImpressionProperties? _defaultInstance;

  @$pb.TagNumber(1)
  $core.double get amount => $_getN(0);
  @$pb.TagNumber(1)
  set amount($core.double value) => $_setDouble(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAmount() => $_has(0);
  @$pb.TagNumber(1)
  void clearAmount() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get currency => $_getSZ(1);
  @$pb.TagNumber(2)
  set currency($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCurrency() => $_has(1);
  @$pb.TagNumber(2)
  void clearCurrency() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get source => $_getSZ(2);
  @$pb.TagNumber(3)
  set source($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSource() => $_has(2);
  @$pb.TagNumber(3)
  void clearSource() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get format => $_getSZ(3);
  @$pb.TagNumber(4)
  set format($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFormat() => $_has(3);
  @$pb.TagNumber(4)
  void clearFormat() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get unit => $_getSZ(4);
  @$pb.TagNumber(5)
  set unit($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasUnit() => $_has(4);
  @$pb.TagNumber(5)
  void clearUnit() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get placement => $_getSZ(5);
  @$pb.TagNumber(6)
  set placement($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasPlacement() => $_has(5);
  @$pb.TagNumber(6)
  void clearPlacement() => $_clearField(6);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
