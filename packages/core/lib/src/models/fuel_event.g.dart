// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'fuel_event.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

FuelEvent _$FuelEventFromJson(Map<String, dynamic> json) => FuelEvent(
  time: durationFromJson((json['time'] as num).toInt()),
  productId: json['productId'] as String,
  productName: json['productName'] as String,
  portion: (json['portion'] as num).toDouble(),
  carbs: (json['carbs'] as num).toDouble(),
  caffeineMg: (json['caffeineMg'] as num).toDouble(),
);

Map<String, dynamic> _$FuelEventToJson(FuelEvent instance) => <String, dynamic>{
  'time': durationToJson(instance.time),
  'productId': instance.productId,
  'productName': instance.productName,
  'portion': instance.portion,
  'carbs': instance.carbs,
  'caffeineMg': instance.caffeineMg,
};
