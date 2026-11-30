// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'warning.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Warning _$WarningFromJson(Map<String, dynamic> json) => Warning(
  severity: $enumDecode(_$SeverityEnumMap, json['severity']),
  code: $enumDecode(_$WarningCodeEnumMap, json['code']),
  title: json['title'] as String,
  detail: json['detail'] as String,
  context: json['context'] as Map<String, dynamic>?,
);

Map<String, dynamic> _$WarningToJson(Warning instance) => <String, dynamic>{
  'severity': _$SeverityEnumMap[instance.severity]!,
  'code': _$WarningCodeEnumMap[instance.code]!,
  'title': instance.title,
  'detail': instance.detail,
  'context': ?instance.context,
};

const _$SeverityEnumMap = {
  Severity.critical: 'critical',
  Severity.advisory: 'advisory',
};

const _$WarningCodeEnumMap = {
  WarningCode.gutToleranceExceeded: 'gutToleranceExceeded',
  WarningCode.singleSourceOverload: 'singleSourceOverload',
  WarningCode.caffeineCeiling: 'caffeineCeiling',
  WarningCode.fuelingGap: 'fuelingGap',
  WarningCode.lowGlucoseFructoseRatio: 'lowGlucoseFructoseRatio',
  WarningCode.highGlucoseFructoseRatio: 'highGlucoseFructoseRatio',
  WarningCode.carbDrop: 'carbDrop',
  WarningCode.aidStationUndefined: 'aidStationUndefined',
  WarningCode.aidStationTimeOutOfRange: 'aidStationTimeOutOfRange',
  WarningCode.aidStationDistanceOutOfRange: 'aidStationDistanceOutOfRange',
  WarningCode.aidStationRaceDistanceMissing: 'aidStationRaceDistanceMissing',
  WarningCode.aidStationsMerged: 'aidStationsMerged',
  WarningCode.intervalCarbsOverTarget: 'intervalCarbsOverTarget',
  WarningCode.productNotFound: 'productNotFound',
  WarningCode.productDepleted: 'productDepleted',
  WarningCode.customCurveIncomplete: 'customCurveIncomplete',
  WarningCode.altitudeTargetUnderdelivered: 'altitudeTargetUnderdelivered',
  WarningCode.unspecified: 'unspecified',
};
