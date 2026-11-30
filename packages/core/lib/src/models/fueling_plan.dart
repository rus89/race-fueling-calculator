// ABOUTME: Defines the generated FuelingPlan, timed intake, and aggregate stats.
// ABOUTME: Exposes timed solid events, drink plans, rolling intake, and warnings.
import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';
import 'carb_sample.dart';
import 'drink_plan.dart';
import 'fuel_event.dart';
import 'race_config.dart';
import 'warning.dart';

part 'fueling_plan.g.dart';

@JsonSerializable()
class PlanSummary extends Equatable {
  final double totalCarbs;
  final double averageGPerHr;
  final double totalCaffeineMg;
  final double glucoseFructoseRatio;
  @JsonKey(defaultValue: 0.0)
  final double totalGlucose;
  @JsonKey(defaultValue: 0.0)
  final double totalFructose;
  final double totalWaterMl;
  final List<String> environmentalNotes;

  const PlanSummary({
    required this.totalCarbs,
    required this.averageGPerHr,
    required this.totalCaffeineMg,
    required this.glucoseFructoseRatio,
    required this.totalWaterMl,
    this.totalGlucose = 0.0,
    this.totalFructose = 0.0,
    this.environmentalNotes = const [],
  });

  /// glucose / fructose. Inverse of [glucoseFructoseRatio]. Returns 0.0 when
  /// fructose is 0 to keep the math safe and let UIs render an em-dash.
  double get glucoseToFructoseRatio =>
      totalFructose <= 0 ? 0.0 : totalGlucose / totalFructose;

  factory PlanSummary.fromJson(Map<String, dynamic> json) =>
      _$PlanSummaryFromJson(json);

  Map<String, dynamic> toJson() => _$PlanSummaryToJson(this);

  @override
  List<Object?> get props => [
    totalCarbs,
    averageGPerHr,
    totalCaffeineMg,
    glucoseFructoseRatio,
    totalGlucose,
    totalFructose,
    totalWaterMl,
    environmentalNotes,
  ];
}

@JsonSerializable(explicitToJson: true)
class FuelingPlan extends Equatable {
  final RaceConfig raceConfig;
  final List<FuelEvent> events;
  final List<DrinkPlan> drinks;
  final List<CarbSample> carbCurve;
  final PlanSummary summary;
  final List<Warning> warnings;

  const FuelingPlan({
    required this.raceConfig,
    this.events = const [],
    this.drinks = const [],
    this.carbCurve = const [],
    required this.summary,
    this.warnings = const [],
  });

  factory FuelingPlan.fromJson(Map<String, dynamic> json) =>
      _$FuelingPlanFromJson(json);

  Map<String, dynamic> toJson() => _$FuelingPlanToJson(this);

  @override
  List<Object?> get props => [
    raceConfig,
    events,
    drinks,
    carbCurve,
    summary,
    warnings,
  ];
}
