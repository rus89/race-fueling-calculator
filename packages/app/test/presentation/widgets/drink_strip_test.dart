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
