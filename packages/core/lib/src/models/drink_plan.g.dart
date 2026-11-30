// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'drink_plan.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

DrinkPlan _$DrinkPlanFromJson(Map<String, dynamic> json) => DrinkPlan(
  productId: json['productId'] as String,
  productName: json['productName'] as String,
  bottles: (json['bottles'] as List<dynamic>)
      .map((e) => BottleSegment.fromJson(e as Map<String, dynamic>))
      .toList(),
  servingVolumeMl: (json['servingVolumeMl'] as num?)?.toDouble(),
);

Map<String, dynamic> _$DrinkPlanToJson(DrinkPlan instance) => <String, dynamic>{
  'productId': instance.productId,
  'productName': instance.productName,
  'bottles': instance.bottles.map((e) => e.toJson()).toList(),
  'servingVolumeMl': ?instance.servingVolumeMl,
};

BottleSegment _$BottleSegmentFromJson(Map<String, dynamic> json) =>
    BottleSegment.withSips(
      startTime: durationFromJson((json['startTime'] as num).toInt()),
      endTime: durationFromJson((json['endTime'] as num).toInt()),
      portion: (json['portion'] as num).toDouble(),
      carbs: (json['carbs'] as num).toDouble(),
      sips:
          (json['sips'] as List<dynamic>?)
              ?.map((e) => SipSegment.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );

Map<String, dynamic> _$BottleSegmentToJson(BottleSegment instance) =>
    <String, dynamic>{
      'startTime': durationToJson(instance.startTime),
      'endTime': durationToJson(instance.endTime),
      'portion': instance.portion,
      'carbs': instance.carbs,
      'sips': instance.sips.map((e) => e.toJson()).toList(),
    };

SipSegment _$SipSegmentFromJson(Map<String, dynamic> json) => SipSegment(
  startTime: durationFromJson((json['startTime'] as num).toInt()),
  endTime: durationFromJson((json['endTime'] as num).toInt()),
  portion: (json['portion'] as num).toDouble(),
  carbs: (json['carbs'] as num).toDouble(),
);

Map<String, dynamic> _$SipSegmentToJson(SipSegment instance) =>
    <String, dynamic>{
      'startTime': durationToJson(instance.startTime),
      'endTime': durationToJson(instance.endTime),
      'portion': instance.portion,
      'carbs': instance.carbs,
    };
