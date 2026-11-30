// ABOUTME: Tests planned sip instructions and scheduled drink pickups.
// ABOUTME: Covers accessible bottle details and narrow screens with large text.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:race_fueling_app/domain/domain.dart';
import 'package:race_fueling_app/domain/planner_state.dart';
import 'package:race_fueling_app/presentation/widgets/drink_strip.dart';

import '../../test_helpers/google_fonts_setup.dart';

void main() {
  setUpAll(setUpGoogleFontsForTests);

  final drink = DrinkPlan(
    productId: 'test-drink',
    productName: 'Race Mix',
    bottles: const [
      BottleSegment(
        startTime: Duration(hours: 1),
        endTime: Duration(hours: 2),
        portion: 0.5,
        carbs: 40,
      ),
    ],
  );
  final plan = FuelingPlan(
    raceConfig: PlannerState.seed().raceConfig.copyWith(aidStations: const []),
    drinks: [drink],
    summary: const PlanSummary(
      totalCarbs: 40,
      averageGPerHr: 40,
      totalCaffeineMg: 0,
      glucoseFructoseRatio: 1,
      totalWaterMl: 0,
    ),
  );

  testWidgets('a variable-rate bottle exposes each timed sip to sight and AT', (
    tester,
  ) async {
    final variablePlan = generatePlan(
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
    final handle = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: DrinkStrip(plan: variablePlan, products: builtInProducts),
            ),
          ),
        ),
      ),
    );

    const first = '00:00–00:30 · 32.5 g carbs · 406.25 mL/hr (65 g carbs/hr)';
    const second =
        '00:30–01:00 · 9.75 g carbs · 121.88 mL/hr (19.5 g carbs/hr)';
    expect(find.text('Bottle 1 · 00:00–01:00'), findsOneWidget);
    expect(find.text('Bottle 2 · 00:30–01:00'), findsNothing);
    expect(find.text(first), findsOneWidget);
    expect(find.text(second), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp(
          '^SiS Beta Fuel Drink\\. Bottle 1\\. 00:00–01:00\\..*'
          '${RegExp.escape(first)}.*${RegExp.escape(second)}',
        ),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('42.25 g carbs/hr'), findsNothing);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('a mix without known volume shows servings and carbs per hour', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DrinkStrip(plan: plan, products: const []),
        ),
      ),
    );
    expect(find.text('0.5 servings/hr (40 g carbs/hr)'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Race Mix. Bottle 1. 01:00–02:00. 0.5 servings/hr (40 g carbs/hr). 0.5 serving · 40 g carbs',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('drink details wrap on a 320px screen at 200% text scale', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: DrinkStrip(plan: plan, products: const []),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Bottle 1 · 01:00–02:00'), findsOneWidget);
    expect(find.text('Sip Race Mix'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
