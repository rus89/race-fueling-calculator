// ABOUTME: Defines a timed solid-fuel action in a generated race plan.
// ABOUTME: Carries the portion and nutrition to display with the instruction.
import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';

import 'duration_converter.dart';

part 'fuel_event.g.dart';

@JsonSerializable()
class FuelEvent extends Equatable {
  @JsonKey(fromJson: durationFromJson, toJson: durationToJson)
  final Duration time;
  @JsonKey(includeIfNull: false)
  final double? distanceMark;
  final String productId;
  final String productName;
  final double portion;
  final double carbs;
  final double caffeineMg;
  @JsonKey(defaultValue: 0.0)
  final double cumulativeCarbs;

  const FuelEvent({
    required this.time,
    this.distanceMark,
    required this.productId,
    required this.productName,
    required this.portion,
    required this.carbs,
    required this.caffeineMg,
    this.cumulativeCarbs = 0.0,
  });

  factory FuelEvent.fromJson(Map<String, dynamic> json) =>
      _$FuelEventFromJson(json);

  Map<String, dynamic> toJson() => _$FuelEventToJson(this);

  @override
  List<Object?> get props => [
    time,
    distanceMark,
    productId,
    productName,
    portion,
    carbs,
    caffeineMg,
    cumulativeCarbs,
  ];
}
