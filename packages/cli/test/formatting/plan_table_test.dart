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
    expect(output, contains('0:00–1:00'));
    expect(output, contains('0.65'));
    expect(output, contains('52g'));
    expect(output, contains('1:00–2:00'));
    expect(output.indexOf('Sip Mix'), lessThan(output.indexOf('Test Gel')));
  });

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
    expect(output, contains('AID @ 0:10'));
    expect(output, contains('(no refill)'));
    expect(output, contains('AID @ 1:30'));
    expect(output, contains('refill: mix'));
    expect(output.indexOf('AID @ 0:10'), lessThan(output.indexOf('Gel')));
    expect(output.indexOf('AID @ 1:30'), greaterThan(output.indexOf('Gel')));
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
    expect(formatPlanTable(plan, useColor: false), contains('AID @ 1:00'));
  });
}
