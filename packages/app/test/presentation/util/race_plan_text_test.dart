// ABOUTME: Tests the plain-text schedule copied from the planner.
// ABOUTME: Checks timed portions, drink rates, pickups, and active warnings.
import 'package:flutter_test/flutter_test.dart';
import 'package:race_fueling_app/domain/domain.dart';
import 'package:race_fueling_app/domain/planner_state.dart';
import 'package:race_fueling_app/presentation/util/race_plan_text.dart';

const _emptySummary = PlanSummary(
  totalCarbs: 0,
  averageGPerHr: 0,
  totalCaffeineMg: 0,
  glucoseFructoseRatio: 0,
  totalWaterMl: 0,
);

void main() {
  test('copied mixed refills distinguish missing IDs from collected items', () {
    final plan = FuelingPlan(
      raceConfig: PlannerState.seed().raceConfig.copyWith(
        aidStations: const [
          AidStation(
            timeMinutes: 53,
            refill: ['precision-pf30-gel', 'sis-beta-fuel-drink', 'removed-id'],
          ),
        ],
      ),
      summary: _emptySummary,
    );

    expect(
      formatRacePlanText(plan, builtInProducts),
      'Untitled race\n\nFuel & pickups\n'
      '00:53 · Aid 1 · Collect Precision Fuel PF 30 Gel, SiS Beta Fuel Drink · Unavailable: removed-id',
    );
  });

  test('copies timed sip changes beneath their original bottle window', () {
    final plan = generatePlan(
      PlannerState.seed().raceConfig.copyWith(
        duration: const Duration(hours: 1),
        intervalMinutes: 15,
        targetCarbsGPerHr: 75,
        strategy: Strategy.custom,
        customCurve: const [
          CurveSegment(durationMinutes: 30, targetGPerHr: 100),
          CurveSegment(durationMinutes: 30, targetGPerHr: 30),
        ],
        selectedProducts: const [
          ProductSelection(productId: 'sis-beta-fuel-drink', quantity: 1),
          ProductSelection(productId: 'precision-pf30-gel', quantity: 2),
        ],
      ),
      const AthleteProfile(
        bodyWeightKg: 72,
        gutToleranceGPerHr: 75,
        unitSystem: UnitSystem.metric,
      ),
      builtInProducts,
    );

    final text = formatRacePlanText(plan, builtInProducts);

    expect(
      text,
      contains(
        '00:00–01:00 · Sip SiS Beta Fuel Drink · 0.53 serving · 42.25 g carbs\n'
        '  00:00–00:30 · 32.5 g carbs · 406.25 mL/hr (65 g carbs/hr)\n'
        '  00:30–01:00 · 9.75 g carbs · 121.88 mL/hr (19.5 g carbs/hr)',
      ),
    );
    expect(text, isNot(contains('42.25 g carbs/hr')));
  });

  test('copies the generated race name and timed portions', () {
    final state = PlannerState.andaluciaStage3Example();
    final plan = generatePlan(
      state.raceConfig,
      state.athleteProfile,
      builtInProducts,
    );

    final text = formatRacePlanText(plan, builtInProducts);

    expect(
      text,
      startsWith('Andalucía Bike Race — Stage 3\n\nFuel & pickups\n'),
    );
    expect(
      text,
      contains('00:30 · Take ½ × Precision Fuel PF 30 Gel · 15 g carbs'),
    );
    expect(
      text,
      contains(
        '01:00 · Take ½ × Maurten Gel 100 CAF 100 · 12.5 g carbs · 50 mg caffeine',
      ),
    );
    expect(
      text,
      contains(
        '01:30 · Aid 1 · Collect SiS Beta Fuel Drink\n'
        '01:30 · Take ½ × Precision Fuel PF 30 Gel · 15 g carbs',
      ),
    );
    expect(
      text,
      contains(
        '03:00 · Aid 2 · Collect SiS Beta Fuel Drink, Maurten Gel 100 CAF 100',
      ),
    );
    expect(
      text,
      contains(
        '\n\nDrinks\n'
        '00:00–01:00 · Sip SiS Beta Fuel Drink · 325 mL/hr (52 g carbs/hr) · 0.65 serving · 52 g carbs',
      ),
    );
    expect(
      text,
      contains(
        '04:00–04:30 · Sip Maurten Drink Mix 160 · 500 mL/hr (40 g carbs/hr) · 0.5 serving · 20 g carbs',
      ),
    );
    final warnings = text.split('\n\nWarnings\n').last;
    expect(plan.warnings, isNotEmpty);
    expect(warnings.split('\n').length, plan.warnings.length * 2);
    for (final warning in plan.warnings) {
      expect(warnings, contains('${warning.title}\n${warning.detail}'));
    }
  });

  test('preserves off-grid and final pickups with the setup aid numbers', () {
    final config = PlannerState.seed().raceConfig.copyWith(
      distanceKm: 90.0,
      aidStations: const [
        AidStation(timeMinutes: 180, refill: ['precision-pf30-gel']),
        AidStation(distanceKm: 41.5, refill: ['sis-beta-fuel-drink']),
        AidStation(timeMinutes: 181, refill: ['maurten-160']),
      ],
    );
    final plan = FuelingPlan(raceConfig: config, summary: _emptySummary);

    expect(
      formatRacePlanText(plan, builtInProducts),
      'Untitled race\n\nFuel & pickups\n'
      '01:23 · Aid 2 · Collect SiS Beta Fuel Drink\n'
      '03:00 · Aid 1 · Collect Precision Fuel PF 30 Gel',
    );
  });

  test('copies servings per hour for a drink with no volume', () {
    final plan = FuelingPlan(
      raceConfig: PlannerState.seed().raceConfig,
      summary: _emptySummary,
      drinks: [
        DrinkPlan(
          productId: 'custom-mix',
          productName: 'Custom mix',
          bottles: const [
            BottleSegment(
              startTime: Duration(minutes: 5, seconds: 30),
              endTime: Duration(minutes: 20, seconds: 30),
              portion: 0.25,
              carbs: 10,
            ),
          ],
        ),
      ],
    );

    expect(
      formatRacePlanText(plan, const []),
      'Untitled race\n\nDrinks\n'
      '00:05:30–00:20:30 · Sip Custom mix · 1 servings/hr (40 g carbs/hr) · 0.25 serving · 10 g carbs',
    );
  });

  test('copies warning severity, title, and optional detail in plan order', () {
    final plan = FuelingPlan(
      raceConfig: PlannerState.seed().raceConfig,
      summary: _emptySummary,
      warnings: [
        Warning(
          severity: Severity.critical,
          code: WarningCode.gutToleranceExceeded,
          title: 'Gut tolerance exceeded',
          detail: 'Peak intake was 90 g/hr.',
        ),
        Warning(
          severity: Severity.advisory,
          code: WarningCode.unspecified,
          title: 'Stock is low',
          detail: '',
        ),
      ],
    );

    expect(
      formatRacePlanText(plan, const []),
      'Untitled race\n\nWarnings\n'
      'Critical · Gut tolerance exceeded\n'
      'Peak intake was 90 g/hr.\n'
      'Advisory · Stock is low',
    );
  });
}
