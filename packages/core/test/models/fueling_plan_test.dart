// ABOUTME: Tests FuelingPlan and PlanSummary construction and serialization.
// ABOUTME: Verifies raceConfig round-trip, warnings attachment, and cumulative stats fields.
import 'package:test/test.dart';
import 'package:race_fueling_core/src/models/fueling_plan.dart';
import 'package:race_fueling_core/src/models/fuel_event.dart';
import 'package:race_fueling_core/src/models/drink_plan.dart';
import 'package:race_fueling_core/src/models/carb_sample.dart';
import 'package:race_fueling_core/src/models/race_config.dart';
import 'package:race_fueling_core/src/models/warning.dart';

void main() {
  final warning = Warning(
    severity: Severity.advisory,
    code: WarningCode.fuelingGap,
    title: 'Long gap before fueling',
    detail: '40-minute gap before intake at 01:00.',
  );

  group('PlanSummary', () {
    test('creates correctly', () {
      final summary = PlanSummary(
        totalCarbs: 200.0,
        averageGPerHr: 66.7,
        totalCaffeineMg: 120.0,
        glucoseFructoseRatio: 0.8,
        totalWaterMl: 1500.0,
        environmentalNotes: ['Altitude adjustment: +5%'],
      );
      expect(summary.averageGPerHr, 66.7);
    });

    test('glucoseToFructoseRatio returns 0 when fructose is 0', () {
      final summary = PlanSummary(
        totalCarbs: 100.0,
        averageGPerHr: 50.0,
        totalCaffeineMg: 0.0,
        glucoseFructoseRatio: 0.0,
        totalGlucose: 100.0,
        totalFructose: 0.0,
        totalWaterMl: 0.0,
      );
      expect(summary.glucoseToFructoseRatio, 0.0);
    });

    test(
      'glucoseToFructoseRatio returns glucose / fructose for valid case',
      () {
        final summary = PlanSummary(
          totalCarbs: 100.0,
          averageGPerHr: 50.0,
          totalCaffeineMg: 0.0,
          glucoseFructoseRatio: 0.5,
          totalGlucose: 60.0,
          totalFructose: 40.0,
          totalWaterMl: 0.0,
        );
        expect(summary.glucoseToFructoseRatio, closeTo(1.5, 1e-9));
      },
    );

    test('glucoseToFructoseRatio is the inverse of glucoseFructoseRatio', () {
      final summary = PlanSummary(
        totalCarbs: 100.0,
        averageGPerHr: 50.0,
        totalCaffeineMg: 0.0,
        glucoseFructoseRatio: 40.0 / 60.0,
        totalGlucose: 60.0,
        totalFructose: 40.0,
        totalWaterMl: 0.0,
      );
      expect(
        summary.glucoseToFructoseRatio * summary.glucoseFructoseRatio,
        closeTo(1.0, 1e-9),
      );
    });
  });

  final testConfig = RaceConfig(
    name: 'Test Race',
    duration: Duration(hours: 1),
    timelineMode: TimelineMode.timeBased,
    intervalMinutes: 20,
    targetCarbsGPerHr: 60.0,
    strategy: Strategy.steady,
    selectedProducts: [],
  );

  group('FuelingPlan', () {
    test('serializes timed nutrition without public slot entries', () {
      final plan = FuelingPlan(
        raceConfig: testConfig,
        events: const [
          FuelEvent(
            time: Duration(minutes: 20),
            distanceMark: 12,
            productId: 'gel',
            productName: 'Gel',
            portion: 0.5,
            carbs: 12.5,
            caffeineMg: 15,
            cumulativeCarbs: 32.5,
          ),
        ],
        drinks: [
          DrinkPlan(
            productId: 'drink',
            productName: 'Drink',
            bottles: const [
              BottleSegment(
                startTime: Duration.zero,
                endTime: Duration(hours: 1),
                portion: 1,
                carbs: 60,
              ),
            ],
          ),
        ],
        carbCurve: [
          CarbSample(time: const Duration(minutes: 20), rollingGPerHr: 97.5),
        ],
        summary: const PlanSummary(
          totalCarbs: 72.5,
          averageGPerHr: 72.5,
          totalCaffeineMg: 15,
          glucoseFructoseRatio: 0.8,
          totalWaterMl: 50,
        ),
      );

      final json = plan.toJson();
      expect(json, isNot(contains('entries')));
      expect(FuelingPlan.fromJson(json), plan);
    });

    test('JSON round-trip accepts a plan saved before timed actions', () {
      final plan = FuelingPlan(
        raceConfig: testConfig,
        summary: PlanSummary(
          totalCarbs: 25.0,
          averageGPerHr: 75.0,
          totalCaffeineMg: 0.0,
          glucoseFructoseRatio: 0.8,
          totalWaterMl: 100.0,
        ),
        warnings: [warning],
      );
      final json = plan.toJson()
        ..remove('events')
        ..remove('drinks')
        ..remove('carbCurve');
      final restored = FuelingPlan.fromJson(json);
      expect(restored.raceConfig.name, 'Test Race');
      expect(restored.toJson(), isNot(contains('entries')));
      expect(restored.warnings, [warning]);
      expect(restored.events, isEmpty);
      expect(restored.drinks, isEmpty);
      expect(restored.carbCurve, isEmpty);
    });
  });
}
