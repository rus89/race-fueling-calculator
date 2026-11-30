// ABOUTME: Tests timed fuel actions and separate drink instructions in the CLI.
// ABOUTME: Covers portions, aid stops, distance, terminal colors, and alignment.
import 'package:test/test.dart';
import 'package:race_fueling_cli/src/formatting/plan_table.dart';
import 'package:race_fueling_cli/src/formatting/color.dart';
import 'package:race_fueling_core/core.dart';

void main() {
  final testConfig = RaceConfig(
    name: 'Test Race',
    duration: Duration(hours: 2),
    timelineMode: TimelineMode.timeBased,
    intervalMinutes: 20,
    targetCarbsGPerHr: 75.0,
    strategy: Strategy.steady,
    selectedProducts: [],
  );

  PlanSummary summary() => PlanSummary(
    totalCarbs: 50.0,
    averageGPerHr: 75.0,
    totalCaffeineMg: 0.0,
    glucoseFructoseRatio: 0.67,
    totalWaterMl: 200.0,
  );

  test('renders discrete actions even when there are no public slots', () {
    final plan = FuelingPlan(
      raceConfig: testConfig,
      events: const [
        FuelEvent(
          time: Duration(minutes: 20),
          productId: 'gel',
          productName: 'Test Gel',
          portion: 0.5,
          carbs: 12.5,
          caffeineMg: 25,
        ),
      ],
      summary: summary(),
    );
    final output = formatPlanTable(plan, useColor: false);
    expect(output, contains('Test Gel'));
    expect(output, contains('Portion'));
    expect(output, contains('0.5'));
    expect(output, contains('12.5g'));
  });

  FuelingPlan actionPlan({
    String name = 'Test Gel',
    bool half = true,
    List<DrinkPlan> drinks = const [],
    bool empty = false,
  }) => FuelingPlan(
    raceConfig: testConfig,
    events: empty
        ? const []
        : [
            FuelEvent(
              time: const Duration(minutes: 20),
              productId: 'gel',
              productName: name,
              portion: half ? 0.5 : 1,
              carbs: 12.5,
              caffeineMg: 25,
              cumulativeCarbs: 30.5,
            ),
          ],
    drinks: drinks,
    summary: summary(),
  );

  test('drinks print separately with each sip window and credited amount', () {
    final output = formatPlanTable(
      actionPlan(
        drinks: [
          DrinkPlan(
            productId: 'mix',
            productName: 'Mix',
            bottles: const [
              BottleSegment(
                startTime: Duration.zero,
                endTime: Duration(hours: 1),
                portion: 0.65,
                carbs: 52,
              ),
              BottleSegment(
                startTime: Duration(hours: 1),
                endTime: Duration(hours: 2),
                portion: 0.5,
                carbs: 40,
              ),
            ],
          ),
        ],
      ),
      useColor: false,
    );
    expect(output, contains('Sip Mix'));
    expect(output, contains('00:00–01:00'));
    expect(output, contains('0.65'));
    expect(output, contains('52g'));
    expect(output, contains('01:00–02:00'));
    expect(output.indexOf('Sip Mix'), lessThan(output.indexOf('Test Gel')));
  });

  test('drink block shows the credited sip rate for each bottle window', () {
    final output = formatPlanTable(
      actionPlan(
        drinks: [
          DrinkPlan(
            productId: 'mix',
            productName: 'Mix',
            bottles: const [
              BottleSegment(
                startTime: Duration.zero,
                endTime: Duration(hours: 1),
                portion: 0.65,
                carbs: 52,
              ),
              BottleSegment(
                startTime: Duration(hours: 1),
                endTime: Duration(minutes: 90),
                portion: 0.25,
                carbs: 20,
              ),
            ],
          ),
        ],
      ),
      useColor: false,
    );
    expect(output, contains('DRINKS'));
    expect(output, contains('0.65 servings/hr (52 g carbs/hr)'));
    expect(output, contains('0.5 servings/hr (40 g carbs/hr)'));
  });

  test('refill pickup keeps its elapsed time before the later sip window', () {
    final config = testConfig.copyWith(
      duration: const Duration(minutes: 105),
      targetCarbsGPerHr: 80,
      intervalMinutes: 15,
      selectedProducts: const [
        ProductSelection(productId: 'sis-beta-fuel-drink', quantity: 1),
      ],
      aidStations: const [
        AidStation(timeMinutes: 83, refill: ['sis-beta-fuel-drink']),
      ],
    );
    final plan = generatePlan(
      config,
      const AthleteProfile(
        gutToleranceGPerHr: 75,
        unitSystem: UnitSystem.metric,
      ),
      builtInProducts,
    );
    final output = formatPlanTable(plan, useColor: false);
    expect(output, contains('01:23 (+83min) · Aid 1 · SiS Beta Fuel Drink'));
    expect(output, contains('01:30–01:45'));
    final refillBlock = output.substring(output.indexOf('REFILLS'));
    expect(refillBlock, contains('01:23'));
    expect(refillBlock, isNot(contains('01:30–01:45')));
    expect(output, contains('AID 1 @ 01:23'));
  });

  test('a variable-rate bottle prints timed sips without an average rate', () {
    final plan = generatePlan(
      testConfig.copyWith(
        duration: const Duration(hours: 1),
        intervalMinutes: 15,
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

    final output = formatPlanTable(plan, useColor: false);

    expect(plan.drinks.single.bottles, hasLength(1));
    expect(output, contains('00:00–01:00'));
    expect(output, contains('42.25g carbs'));
    expect(
      output,
      contains('00:00–00:30 · 32.5 g carbs · 406.25 mL/hr (65 g carbs/hr)'),
    );
    expect(
      output,
      contains('00:30–01:00 · 9.75 g carbs · 121.88 mL/hr (19.5 g carbs/hr)'),
    );
    expect(output, isNot(contains('42.25 g carbs/hr')));
  });

  test('mixed refills separate available names from unavailable IDs', () {
    final plan = FuelingPlan(
      raceConfig: testConfig.copyWith(
        aidStations: const [
          AidStation(timeMinutes: 53, refill: ['gel', 'mix', 'missing-id']),
        ],
      ),
      summary: summary(),
    );
    final output = formatPlanTable(
      plan,
      useColor: false,
      products: [
        Product(
          id: 'gel',
          name: 'My race gel',
          type: ProductType.gel,
          carbsPerServing: 25,
        ),
        Product(
          id: 'mix',
          name: 'My bottle mix',
          type: ProductType.liquid,
          carbsPerServing: 80,
          sipMinutes: 60,
        ),
      ],
    );

    expect(
      output,
      contains(
        '00:53 (+53min) · Aid 1 · My race gel, My bottle mix · Unavailable: missing-id',
      ),
    );
    expect(output, isNot(contains('My bottle mix, missing-id')));
  });

  test(
    'a solids-only plan omits drink instructions and preserves half portions',
    () {
      final output = formatPlanTable(actionPlan(), useColor: false);
      expect(output, isNot(contains('DRINKS')));
      expect(output, isNot(contains('Sip ')));
      final event = output
          .split('\n')
          .singleWhere((line) => line.contains('Test Gel'));
      expect(event.split(' | ').map((cell) => cell.trim()), [
        '00:20',
        'Test Gel',
        '0.5',
        '12.5g',
        '30.5g',
      ]);
    },
  );

  for (final target in [80.0, 60.0]) {
    test('generated event totals include all drink credit at $target g/hr', () {
      final config = testConfig.copyWith(
        duration: const Duration(hours: 4, minutes: 30),
        distanceKm: 90.0,
        intervalMinutes: 15,
        targetCarbsGPerHr: target,
        discipline: Discipline.xcm,
        selectedProducts: const [
          ProductSelection(productId: 'sis-beta-fuel-drink', quantity: 2),
          ProductSelection(productId: 'maurten-160', quantity: 4),
          ProductSelection(productId: 'maurten-gel-100-caf', quantity: 2),
          ProductSelection(productId: 'precision-pf30-gel', quantity: 2),
          ProductSelection(productId: 'clif-bloks', quantity: 1),
        ],
        aidStations: const [
          AidStation(timeMinutes: 90, refill: ['sis-beta-fuel-drink']),
          AidStation(
            timeMinutes: 180,
            refill: ['sis-beta-fuel-drink', 'maurten-gel-100-caf'],
          ),
        ],
      );
      final plan = generatePlan(
        config,
        const AthleteProfile(
          gutToleranceGPerHr: 75,
          unitSystem: UnitSystem.metric,
        ),
        builtInProducts,
      );
      final rows = formatPlanTable(plan, useColor: false)
          .split('\n')
          .where((line) => line.contains(' | ') && !line.startsWith('Time'))
          .toList();
      expect(rows, hasLength(plan.events.length));
      for (var i = 0; i < plan.events.length; i++) {
        final event = plan.events[i];
        final cells = rows[i].split(' | ').map((cell) => cell.trim()).toList();
        expect(
          double.parse(cells.last.replaceAll('g', '')),
          closeTo(event.cumulativeCarbs, 0.005),
        );
        final solidCarbs = plan.events
            .take(i + 1)
            .fold(0.0, (sum, e) => sum + e.carbs);
        var drinkCarbs = 0.0;
        for (final bottle in plan.drinks.expand((drink) => drink.bottles)) {
          final elapsed = (event.time - bottle.startTime).inMicroseconds.clamp(
            0,
            (bottle.endTime - bottle.startTime).inMicroseconds,
          );
          drinkCarbs +=
              bottle.carbs *
              elapsed /
              (bottle.endTime - bottle.startTime).inMicroseconds;
        }
        expect(event.cumulativeCarbs, closeTo(solidCarbs + drinkCarbs, 1e-9));
      }
      expect(
        plan.events.last.cumulativeCarbs,
        closeTo(plan.summary.totalCarbs, 1e-9),
      );
    });
  }

  test('cumulative carbs come from the shared event total including drink', () {
    expect(formatPlanTable(actionPlan(), useColor: false), contains('30.5g'));
  });

  test('empty plan emits only header and divider', () {
    expect(
      formatPlanTable(
        actionPlan(empty: true),
        useColor: false,
      ).trim().split('\n'),
      hasLength(2),
    );
  });

  test('disabled color emits ASCII separators without ANSI', () {
    final output = formatPlanTable(actionPlan(), useColor: false);
    expect(output, contains(' | '));
    expect(output, isNot(contains('\x1B')));
    expect(output, isNot(matches(RegExp(r'[│─]'))));
  });

  test('enabled color emits bold header and Unicode separators', () {
    final output = formatPlanTable(actionPlan(), useColor: true);
    expect(output, contains('\x1B[1m'));
    expect(output, contains(' │ '));
    expect(output, contains('─' * 10));
  });

  for (final color in [false, true]) {
    test('aligns header, divider and action rows with color=$color', () {
      final lines = formatPlanTable(actionPlan(), useColor: color).split('\n');
      expect(visibleWidth(lines[0]), visibleWidth(lines[1]));
      expect(visibleWidth(lines[2]), visibleWidth(lines[1]));
    });
  }

  test('truncates overflowing names and preserves exact-width names', () {
    final exact = formatPlanTable(actionPlan(name: 'A' * 25), useColor: false);
    final long = formatPlanTable(actionPlan(name: 'A' * 26), useColor: false);
    expect(exact, contains('A' * 25));
    expect(exact, isNot(contains('…')));
    expect(long, contains('${'A' * 24}…'));
    expect(long, isNot(contains('A' * 25)));
  });
  test(
    'preserves explicit event distance marks without time interpolation',
    () {
      final plan = FuelingPlan(
        raceConfig: testConfig,
        events: const [
          FuelEvent(
            time: Duration(minutes: 17),
            distanceMark: 7.5,
            productId: 'gel',
            productName: 'Gel',
            portion: 1,
            carbs: 25,
            caffeineMg: 0,
          ),
        ],
        summary: summary(),
      );
      final output = formatPlanTable(plan, useColor: false);
      expect(output, contains('Dist'));
      expect(output, contains('7.5km'));
    },
  );

  test('aid stops print chronologically even without a solid intake', () {
    final plan = FuelingPlan(
      raceConfig: testConfig.copyWith(
        aidStations: const [
          AidStation(timeMinutes: 90, refill: ['mix']),
          AidStation(timeMinutes: 10),
        ],
      ),
      events: const [
        FuelEvent(
          time: Duration(minutes: 20),
          productId: 'gel',
          productName: 'Gel',
          portion: 1,
          carbs: 25,
          caffeineMg: 0,
        ),
      ],
      summary: summary(),
    );
    final output = formatPlanTable(plan, useColor: false);
    expect(output, contains('AID 2 @ 00:10'));
    expect(output, contains('AID 1 @ 01:30'));
    expect(output, contains('01:30 (+90min) · Aid 1 · Unavailable: mix'));
    expect(output.indexOf('AID 2 @ 00:10'), lessThan(output.indexOf('Gel')));
    expect(output.indexOf('AID 1 @ 01:30'), greaterThan(output.indexOf('Gel')));
  });

  test('projects distance-defined aid stops independently of events', () {
    final plan = FuelingPlan(
      raceConfig: testConfig.copyWith(
        distanceKm: 60.0,
        aidStations: const [
          AidStation(distanceKm: 30, refill: ['mix']),
        ],
      ),
      events: const [],
      summary: summary(),
    );
    expect(formatPlanTable(plan, useColor: false), contains('AID 1 @ 01:00'));
  });
}
