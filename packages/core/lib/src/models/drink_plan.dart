// ABOUTME: Defines the scheduled bottle windows for a drink in a race plan.
// ABOUTME: Records the portion and carbs actually allocated to each window.
import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';

import 'duration_converter.dart';

part 'drink_plan.g.dart';

@JsonSerializable(explicitToJson: true)
class DrinkPlan extends Equatable {
  final String productId;
  final String productName;
  final List<BottleSegment> bottles;
  @JsonKey(includeIfNull: false)
  final double? servingVolumeMl;

  DrinkPlan({
    required this.productId,
    required this.productName,
    required List<BottleSegment> bottles,
    this.servingVolumeMl,
  }) : bottles = List.unmodifiable(bottles);

  factory DrinkPlan.fromJson(Map<String, dynamic> json) =>
      _$DrinkPlanFromJson(json);

  Map<String, dynamic> toJson() => _$DrinkPlanToJson(this);

  @override
  List<Object?> get props => [productId, productName, bottles, servingVolumeMl];
}

@JsonSerializable(constructor: 'withSips', explicitToJson: true)
class BottleSegment extends Equatable {
  @JsonKey(fromJson: durationFromJson, toJson: durationToJson)
  final Duration startTime;
  @JsonKey(fromJson: durationFromJson, toJson: durationToJson)
  final Duration endTime;

  /// Fraction of one mixed serving the athlete should sip during the window.
  final double portion;
  final double carbs;

  /// Credited sip windows ordered by time, with gaps when sipping pauses.
  final List<SipSegment> sips;

  const BottleSegment({
    required this.startTime,
    required this.endTime,
    required this.portion,
    required this.carbs,
  }) : sips = const [];

  BottleSegment.withSips({
    required this.startTime,
    required this.endTime,
    required this.portion,
    required this.carbs,
    List<SipSegment> sips = const [],
  }) : sips = List.unmodifiable(sips);

  factory BottleSegment.fromJson(Map<String, dynamic> json) =>
      _$BottleSegmentFromJson(json);

  Map<String, dynamic> toJson() => _$BottleSegmentToJson(this);

  @override
  List<Object?> get props => [startTime, endTime, portion, carbs, sips];
}

/// A credited portion of a bottle at a constant rate over the given window.
@JsonSerializable()
class SipSegment extends Equatable {
  @JsonKey(fromJson: durationFromJson, toJson: durationToJson)
  final Duration startTime;
  @JsonKey(fromJson: durationFromJson, toJson: durationToJson)
  final Duration endTime;
  final double portion;
  final double carbs;

  const SipSegment({
    required this.startTime,
    required this.endTime,
    required this.portion,
    required this.carbs,
  });

  factory SipSegment.fromJson(Map<String, dynamic> json) =>
      _$SipSegmentFromJson(json);

  Map<String, dynamic> toJson() => _$SipSegmentToJson(this);

  @override
  List<Object?> get props => [startTime, endTime, portion, carbs];
}
