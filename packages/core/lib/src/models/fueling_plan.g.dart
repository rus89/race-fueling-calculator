// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'fueling_plan.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PlanSummary _$PlanSummaryFromJson(Map<String, dynamic> json) => PlanSummary(
  totalCarbs: (json['totalCarbs'] as num).toDouble(),
  averageGPerHr: (json['averageGPerHr'] as num).toDouble(),
  totalCaffeineMg: (json['totalCaffeineMg'] as num).toDouble(),
  glucoseFructoseRatio: (json['glucoseFructoseRatio'] as num).toDouble(),
  totalWaterMl: (json['totalWaterMl'] as num).toDouble(),
  totalGlucose: (json['totalGlucose'] as num?)?.toDouble() ?? 0.0,
  totalFructose: (json['totalFructose'] as num?)?.toDouble() ?? 0.0,
  environmentalNotes:
      (json['environmentalNotes'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
);

Map<String, dynamic> _$PlanSummaryToJson(PlanSummary instance) =>
    <String, dynamic>{
      'totalCarbs': instance.totalCarbs,
      'averageGPerHr': instance.averageGPerHr,
      'totalCaffeineMg': instance.totalCaffeineMg,
      'glucoseFructoseRatio': instance.glucoseFructoseRatio,
      'totalGlucose': instance.totalGlucose,
      'totalFructose': instance.totalFructose,
      'totalWaterMl': instance.totalWaterMl,
      'environmentalNotes': instance.environmentalNotes,
    };

FuelingPlan _$FuelingPlanFromJson(Map<String, dynamic> json) => FuelingPlan(
  raceConfig: RaceConfig.fromJson(json['raceConfig'] as Map<String, dynamic>),
  events:
      (json['events'] as List<dynamic>?)
          ?.map((e) => FuelEvent.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  drinks:
      (json['drinks'] as List<dynamic>?)
          ?.map((e) => DrinkPlan.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  carbCurve:
      (json['carbCurve'] as List<dynamic>?)
          ?.map((e) => CarbSample.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  summary: PlanSummary.fromJson(json['summary'] as Map<String, dynamic>),
  warnings:
      (json['warnings'] as List<dynamic>?)
          ?.map((e) => Warning.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$FuelingPlanToJson(FuelingPlan instance) =>
    <String, dynamic>{
      'raceConfig': instance.raceConfig.toJson(),
      'events': instance.events.map((e) => e.toJson()).toList(),
      'drinks': instance.drinks.map((e) => e.toJson()).toList(),
      'carbCurve': instance.carbCurve.map((e) => e.toJson()).toList(),
      'summary': instance.summary.toJson(),
      'warnings': instance.warnings.map((e) => e.toJson()).toList(),
    };
