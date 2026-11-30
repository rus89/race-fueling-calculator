// ABOUTME: Tests how the rolling carb curve counts solids and sip credits.
// ABOUTME: Covers uneven slots, race boundaries, and plans without intake.
import 'package:race_fueling_core/src/engine/carb_curve.dart';
import 'package:race_fueling_core/src/models/fueling_plan.dart';
import 'package:test/test.dart';

PlanEntry _entry(int minute, {required double carbs, double drinkCarbs = 0}) =>
    PlanEntry(
      timeMark: Duration(minutes: minute),
      products: const [],
      carbsGlucose: 0,
      carbsFructose: 0,
      carbsTotal: carbs,
      cumulativeCarbs: 0,
      cumulativeCaffeine: 0,
      waterMl: 0,
      effectiveDrinkCarbs: drinkCarbs,
    );

void main() {
  test('spreads the credited sip carbs over each actual slot', () {
    const finish = Duration(minutes: 78, seconds: 30);
    final curve = buildCarbCurve([
      _entry(17, carbs: 42, drinkCarbs: 17),
      _entry(30, carbs: 26, drinkCarbs: 26),
      _entry(67, carbs: 10),
    ], finish);
    final rate = {
      for (final sample in curve) sample.time: sample.rollingGPerHr,
    };

    expect(rate[Duration.zero], 0);
    expect(rate[const Duration(minutes: 5)], 60);
    expect(rate[const Duration(minutes: 17)], closeTo(42 * 60 / 17, 1e-9));
    expect(rate[const Duration(minutes: 20)], 144);
    expect(rate[const Duration(minutes: 60)], 68);
    expect(rate[const Duration(minutes: 67)], 71);
    expect(curve.last.time, finish);
    expect(curve.last.rollingGPerHr, 33);
  });

  test('drops solid intake at the exact start of the trailing hour', () {
    final curve = buildCarbCurve([
      _entry(20, carbs: 25),
      _entry(80, carbs: 15),
    ], const Duration(minutes: 80));

    expect(curve[curve.length - 2].rollingGPerHr, 25);
    expect(curve.last.rollingGPerHr, 15);
  });

  test('has no samples when there is no scheduled carb intake', () {
    expect(
      buildCarbCurve([_entry(20, carbs: 0)], const Duration(hours: 1)),
      isEmpty,
    );
  });
}
