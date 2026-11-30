// ABOUTME: Tests elapsed plan readouts for credited sip windows.
// ABOUTME: Covers partial bottles, product-name resolution, and missing refills.
import 'package:race_fueling_core/core.dart';
import 'package:test/test.dart';

void main() {
  test(
    'pickup names keep quantities, catalog names, and scheduled fallbacks',
    () {
      final plan = FuelingPlan(
        raceConfig: const RaceConfig(
          name: 'Refills',
          duration: Duration(hours: 1),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 15,
          targetCarbsGPerHr: 75,
          strategy: Strategy.steady,
          selectedProducts: [],
          aidStations: [
            AidStation(
              timeMinutes: 53,
              refill: ['gel', 'gel', 'drink', 'missing-id', 'missing-id'],
            ),
          ],
        ),
        events: const [
          FuelEvent(
            time: Duration(minutes: 15),
            productId: 'gel',
            productName: 'Scheduled gel',
            portion: 1,
            carbs: 25,
            caffeineMg: 0,
          ),
        ],
        drinks: [
          DrinkPlan(
            productId: 'drink',
            productName: 'Scheduled drink',
            bottles: const [],
          ),
        ],
        summary: const PlanSummary(
          totalCarbs: 25,
          averageGPerHr: 25,
          totalCaffeineMg: 0,
          glucoseFructoseRatio: 1,
          totalWaterMl: 0,
        ),
      );

      final stop = planAidStops(plan, [
        Product(
          id: 'gel',
          name: 'Current gel',
          type: ProductType.gel,
          carbsPerServing: 25,
        ),
      ]).single;

      expect(stop.number, 1);
      expect(stop.time, const Duration(minutes: 53));
      expect(stop.refillNames, [
        'Current gel',
        'Current gel',
        'Scheduled drink',
      ]);
      expect(stop.unavailableIds, ['missing-id']);
      expect(planAidStops(plan, const []).single.refillNames, [
        'Scheduled gel',
        'Scheduled gel',
        'Scheduled drink',
      ]);
    },
  );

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

  test('older bottle JSON keeps the average rate and has no sip windows', () {
    final bottleJson = bottle.toJson()..remove('sips');
    final drink = DrinkPlan.fromJson({
      'productId': 'mix',
      'productName': 'Mix',
      'bottles': [bottleJson],
    });
    final restored = drink.bottles.single;

    expect(restored, bottle);
    expect(formatBottleSipInstructions(drink, restored), isEmpty);
    expect(
      formatDrinkSipRate(drink, restored),
      '0.65 servings/hr (52 g carbs/hr)',
    );
  });
}
