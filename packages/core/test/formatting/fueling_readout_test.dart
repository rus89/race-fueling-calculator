// ABOUTME: Tests elapsed plan readouts for credited sip windows.
// ABOUTME: Covers partial bottles with and without a known serving volume.
import 'package:race_fueling_core/core.dart';
import 'package:test/test.dart';

void main() {
  const bottle = BottleSegment(
    startTime: Duration(minutes: 90),
    endTime: Duration(minutes: 105),
    portion: 0.1625,
    carbs: 13,
  );

  test('rates account for both the credited portion and window length', () {
    final drink = DrinkPlan(
      productId: 'mix',
      productName: 'Mix',
      bottles: [bottle],
      servingVolumeMl: 500,
    );

    expect(formatDrinkSipRate(drink, bottle), '325 mL/hr (52 g carbs/hr)');
    expect(DrinkPlan.fromJson(drink.toJson()), drink);
  });

  test('a drink with no serving volume shows mixed servings per hour', () {
    final drink = DrinkPlan.fromJson({
      'productId': 'mix',
      'productName': 'Mix',
      'bottles': [bottle.toJson()],
    });

    expect(
      formatDrinkSipRate(drink, bottle),
      '0.65 servings/hr (52 g carbs/hr)',
    );
  });
}
