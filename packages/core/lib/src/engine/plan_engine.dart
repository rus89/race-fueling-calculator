// ABOUTME: Orchestrates plan generation from race config, athlete profile, and product list.
// ABOUTME: Composes timeline building, carb distribution, product allocation, validation, and environmental adjustments.
import '../models/product.dart';
import '../models/athlete_profile.dart';
import '../models/race_config.dart';
import '../models/fueling_plan.dart';
import '../models/warning.dart';
import 'timeline_builder.dart';
import 'carb_curve.dart';
import 'carb_distributor.dart';
import 'product_allocator.dart';
import 'plan_validator.dart';
import 'environmental.dart';

/// Threshold for the under-delivery advisory: when an altitude-adjusted
/// plan delivers below this fraction of the adjusted carb target,
/// surface an advisory so the user knows the altitude compensation is
/// not actually reflected in the product mix. Ratios at or above this
/// fraction are treated as on-target.
const _underDeliveryThreshold = 0.90;

FuelingPlan generatePlan(
  RaceConfig config,
  AthleteProfile profile,
  List<Product> products,
) {
  // Step 1: Environmental adjustments
  final adjustments = calculateAdjustments(
    temperature: config.temperature,
    humidity: config.humidity,
    altitudeM: config.altitudeM,
  );

  // Step 2: Build timeline
  final slots = buildTimeline(config);

  // Step 3: Distribute carbs, applying altitude multiplier to the target rate
  final adjustedRate = config.targetCarbsGPerHr * adjustments.carbMultiplier;
  final targetCarbs = distributeCarbs(slots, config, adjustedRate);
  final curveCoverageWarning = detectCustomCurveCoverageWarning(
    config,
    adjustedRate,
  );

  // Step 4: Allocate products
  final stepMin = slots.length >= 2
      ? slots[1].timeMark.inMinutes - slots[0].timeMark.inMinutes
      : (slots.isNotEmpty
            ? slots[0].timeMark.inMinutes
            : (config.intervalMinutes ?? 20));
  final allocation = allocateProducts(
    slots: slots,
    targetCarbsPerSlot: targetCarbs,
    products: products,
    selections: config.selectedProducts,
    aidStations: config.aidStations,
    stepMin: stepMin,
    discipline: config.discipline,
    totalKm: config.distanceKm,
    durationMin: config.duration.inMinutes,
  );

  // Step 5: Adjust water for heat when there is scheduled intake.
  final hasIntake =
      allocation.events.isNotEmpty || allocation.drinks.isNotEmpty;
  final adjustedEntries = hasIntake && adjustments.additionalWaterMlPerSlot > 0
      ? [
          for (final entry in allocation.entries)
            entry.copyWith(
              waterMl: entry.waterMl + adjustments.additionalWaterMlPerSlot,
            ),
        ]
      : allocation.entries;

  // Step 6: Sample rolling intake and validate against the same curve.
  final carbCurve = buildCarbCurve(adjustedEntries, config.duration);
  final validationWarnings = validatePlan(
    adjustedEntries,
    profile,
    config.duration,
    carbCurve: carbCurve,
  );
  final aidStationWarnings = validateAidStationDefinitions(config);

  // Step 6b: Detect under-delivery vs. altitude-adjusted carb target.
  // Without this, the altitude carb multiplier scales the target rate
  // but its effect can be invisible if the available product mix can't
  // reach the boosted target — the user would think the plan compensates
  // when it doesn't. Heat affects water only (not carbs), so it does not
  // gate this warning.
  final carbTargetAdjusted = adjustments.carbMultiplier > 1.0;
  final adjustedTargetTotal = targetCarbs.fold<double>(
    0.0,
    (sum, t) => sum + t,
  );
  final actualTotal = adjustedEntries.fold<double>(
    0.0,
    (sum, e) => sum + e.carbsTotal,
  );
  Warning? underDeliveryWarning;
  if (carbTargetAdjusted && adjustedTargetTotal > 0) {
    final ratio = actualTotal / adjustedTargetTotal;
    if (ratio < _underDeliveryThreshold) {
      underDeliveryWarning = Warning(
        severity: Severity.advisory,
        code: WarningCode.altitudeTargetUnderdelivered,
        title: 'Altitude-adjusted carb target missed',
        detail:
            'The plan provides ${actualTotal.toStringAsFixed(0)} g of the '
            '${adjustedTargetTotal.toStringAsFixed(0)} g altitude-adjusted '
            'target (${(ratio * 100).toStringAsFixed(0)}%). Add more fuel to '
            'reach the adjusted target.',
        context: {
          'actualGrams': actualTotal,
          'adjustedTargetGrams': adjustedTargetTotal,
        },
      );
    }
  }

  final allWarnings = <Warning>[
    ...aidStationWarnings,
    ...validationWarnings,
    ...allocation.warnings,
    if (curveCoverageWarning != null) curveCoverageWarning,
    if (underDeliveryWarning != null) underDeliveryWarning,
  ];

  // Step 7: Build summary
  final totalCarbs = actualTotal;
  final totalCaffeine = adjustedEntries.isEmpty
      ? 0.0
      : adjustedEntries.last.cumulativeCaffeine;
  final totalWater = adjustedEntries.fold(0.0, (sum, e) => sum + e.waterMl);
  final totalGlucose = adjustedEntries.fold(
    0.0,
    (sum, e) => sum + e.carbsGlucose,
  );
  final totalFructose = adjustedEntries.fold(
    0.0,
    (sum, e) => sum + e.carbsFructose,
  );
  final hours = config.duration.inMinutes / 60.0;

  final summary = PlanSummary(
    totalCarbs: totalCarbs,
    averageGPerHr: hours > 0 ? totalCarbs / hours : 0,
    totalCaffeineMg: totalCaffeine,
    glucoseFructoseRatio: totalGlucose > 0 ? totalFructose / totalGlucose : 0,
    totalGlucose: totalGlucose,
    totalFructose: totalFructose,
    totalWaterMl: totalWater,
    environmentalNotes: adjustments.advisories,
  );

  return FuelingPlan(
    raceConfig: config,
    events: allocation.events,
    drinks: allocation.drinks,
    carbCurve: carbCurve,
    summary: summary,
    warnings: allWarnings,
  );
}
