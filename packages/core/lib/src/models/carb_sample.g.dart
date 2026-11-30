// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'carb_sample.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CarbSample _$CarbSampleFromJson(Map<String, dynamic> json) => CarbSample(
  time: Duration(microseconds: (json['time'] as num).toInt()),
  rollingGPerHr: (json['rollingGPerHr'] as num).toDouble(),
);

Map<String, dynamic> _$CarbSampleToJson(CarbSample instance) =>
    <String, dynamic>{
      'time': instance.time.inMicroseconds,
      'rollingGPerHr': instance.rollingGPerHr,
    };
