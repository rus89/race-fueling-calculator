// ABOUTME: Exercises empty-kit startup and explicit example loading through the UI.
// ABOUTME: Verifies kit edits, replacement confirmation, and saved working state.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:race_fueling_app/domain/domain.dart';
import 'package:race_fueling_app/domain/planner_state.dart';
import 'package:race_fueling_app/presentation/pages/planner_page.dart';
import 'package:race_fueling_app/presentation/panels/plan_canvas.dart';
import 'package:race_fueling_app/presentation/providers/plan_storage_provider.dart';
import 'package:race_fueling_app/presentation/providers/planner_notifier.dart';
import 'package:race_fueling_app/presentation/widgets/timeline_row.dart';

import '../../test_helpers/fake_plan_storage.dart';
import '../../test_helpers/google_fonts_setup.dart';

const _planPrompt = 'Add products to your kit to generate a plan';
const _exampleButton = 'Load Andalucía Stage 3 example';
Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required FakePlanStorage storage,
  Size size = const Size(1600, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [planStorageProvider.overrideWithValue(storage)],
      child: const MaterialApp(home: PlannerPage()),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(PlannerPage)));
}

Finder _planText(String text) =>
    find.descendant(of: find.byType(PlanCanvas), matching: find.text(text));

Future<void> _settleSave(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(setUpGoogleFontsForTests);

  testWidgets('fresh storage opens prefilled setup with no fuel or schedule', (
    tester,
  ) async {
    final storage = FakePlanStorage();
    final container = await _pump(tester, storage: storage);
    final state = container.read(plannerNotifierProvider).requireValue;
    expect(state.raceConfig.selectedProducts, isEmpty);
    expect(state.raceConfig.aidStations, isEmpty);
    expect(state.raceConfig.duration, const Duration(hours: 3));
    expect(state.raceConfig.distanceKm, isNull);
    expect(state.raceConfig.targetCarbsGPerHr, 60);
    expect(state.athleteProfile.bodyWeightKg, 70);
    expect(state.athleteProfile.gutToleranceGPerHr, 60);
    expect(state.athleteProfile.unitSystem, UnitSystem.metric);
    expect(_planText('Untitled race'), findsOneWidget);
    expect(_planText(_planPrompt).hitTestable(), findsOneWidget);
    expect(find.text(_exampleButton).hitTestable(), findsOneWidget);
    expect(find.text('Checks appear after you add fuel.'), findsOneWidget);
    expect(find.byType(TimelineRow), findsNothing);
    expect(storage.saveCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'first gel added through the picker generates a visible schedule',
    (tester) async {
      final storage = FakePlanStorage();
      final container = await _pump(tester, storage: storage);
      expect(_planText(_planPrompt), findsOneWidget);
      expect(find.byType(TimelineRow), findsNothing);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add product'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('setup.product_search')),
        'Gel 100',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maurten Gel 100'));
      await _settleSave(tester);
      final products = container
          .read(plannerNotifierProvider)
          .requireValue
          .raceConfig
          .selectedProducts;
      expect(products, hasLength(1));
      expect(products.single.productId, 'maurten-gel-100');
      expect(products.single.quantity, 1);
      expect(find.text('Fueling timeline'), findsOneWidget);
      expect(find.byType(TimelineRow), findsWidgets);
      expect(find.textContaining('× Maurten Gel 100'), findsWidgets);
      expect(find.text(_planPrompt), findsNothing);
      expect(find.text(_exampleButton), findsNothing);
      expect(find.text('Checks appear after you add fuel.'), findsNothing);
      expect(storage.lastSaved?.raceConfig.selectedProducts.single.quantity, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('removing the last saved product empties the plan and Checks', (
    tester,
  ) async {
    final seed = PlannerState.seed();
    final storage = FakePlanStorage()
      ..loaded = seed.copyWith(
        raceConfig: seed.raceConfig.copyWith(
          selectedProducts: const [
            ProductSelection(productId: 'maurten-gel-100', quantity: 1),
          ],
        ),
      );
    await _pump(tester, storage: storage);
    expect(find.byType(TimelineRow), findsWidgets);
    await tester.tap(find.byTooltip('Remove Maurten Gel 100'));
    await _settleSave(tester);
    expect(find.byType(TimelineRow), findsNothing);
    expect(_planText(_planPrompt).hitTestable(), findsOneWidget);
    expect(find.text('Checks appear after you add fuel.'), findsOneWidget);
    expect(storage.lastSaved?.raceConfig.selectedProducts, isEmpty);
  });

  testWidgets('an unavailable saved product is visible without a schedule', (
    tester,
  ) async {
    final seed = PlannerState.seed();
    final saved = seed.copyWith(
      raceConfig: seed.raceConfig.copyWith(
        selectedProducts: const [
          ProductSelection(productId: 'missing-gel', quantity: 2),
        ],
      ),
    );
    final storage = FakePlanStorage()..loaded = saved;
    final container = await _pump(tester, storage: storage);
    expect(find.text('Unavailable product'), findsOneWidget);
    expect(find.byTooltip('Remove missing-gel'), findsOneWidget);
    expect(_planText(_planPrompt), findsOneWidget);
    expect(find.text(_exampleButton), findsNothing);
    expect(find.text('Checks appear after you add fuel.'), findsOneWidget);
    expect(
      container.read(plannerNotifierProvider).requireValue.toJson(),
      saved.toJson(),
    );
    expect(storage.saveCount, 0);
  });

  testWidgets('untouched empty setup loads and saves named example directly', (
    tester,
  ) async {
    final storage = FakePlanStorage();
    final container = await _pump(tester, storage: storage);
    expect(find.text(_exampleButton), findsOneWidget);
    await tester.tap(find.text(_exampleButton));
    await tester.pumpAndSettle();
    expect(find.text('Replace your setup?'), findsNothing);
    expect(_planText('Andalucía Bike Race — Stage 3'), findsOneWidget);
    expect(find.text('Fueling timeline'), findsOneWidget);
    expect(find.byType(TimelineRow), findsWidgets);
    expect(find.text(_exampleButton), findsNothing);
    final example = PlannerState.andaluciaStage3Example().toJson();
    expect(
      container.read(plannerNotifierProvider).requireValue.toJson(),
      example,
    );
    expect(storage.lastSaved?.toJson(), example);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cancel preserves customized empty setup despite seed marker', (
    tester,
  ) async {
    final seed = PlannerState.seed();
    final customized = seed.copyWith(
      raceConfig: seed.raceConfig.copyWith(
        name: 'My mountain race',
        duration: const Duration(hours: 5),
      ),
      isSeedFallback: true,
    );
    final storage = FakePlanStorage()..loaded = customized;
    final container = await _pump(tester, storage: storage);
    expect(find.text(_exampleButton), findsOneWidget);
    await tester.tap(find.text(_exampleButton));
    await tester.pumpAndSettle();
    expect(find.text('Replace your setup?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await _settleSave(tester);
    expect(find.text('Replace your setup?'), findsNothing);
    expect(
      container.read(plannerNotifierProvider).requireValue.toJson(),
      customized.toJson(),
    );
    expect(_planText('My mountain race'), findsOneWidget);
    expect(find.text(_exampleButton), findsOneWidget);
    expect(storage.saveCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirmed replacement loads and saves named example', (
    tester,
  ) async {
    final seed = PlannerState.seed();
    final storage = FakePlanStorage()
      ..loaded = seed.copyWith(
        athleteProfile: seed.athleteProfile.copyWith(bodyWeightKg: 82),
        isSeedFallback: false,
      );
    final container = await _pump(tester, storage: storage);
    expect(find.text(_exampleButton), findsOneWidget);
    await tester.tap(find.text(_exampleButton));
    await tester.pumpAndSettle();
    expect(find.text('Replace your setup?'), findsOneWidget);
    await tester.tap(find.text('Load example'));
    await _settleSave(tester);
    expect(find.text('Replace your setup?'), findsNothing);
    final example = PlannerState.andaluciaStage3Example().toJson();
    expect(
      container.read(plannerNotifierProvider).requireValue.toJson(),
      example,
    );
    expect(storage.lastSaved?.toJson(), example);
    expect(_planText('Andalucía Bike Race — Stage 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('initial mobile Setup tab visibly explains how to add fuel', (
    tester,
  ) async {
    await _pump(tester, storage: FakePlanStorage(), size: const Size(390, 844));
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.text(_planPrompt).hitTestable(), findsOneWidget);
    expect(
      find.widgetWithText(OutlinedButton, 'Add product').hitTestable(),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('setup.duration_hours')).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(Tab, 'Plan'));
    await tester.pumpAndSettle();
    expect(_planText(_planPrompt).hitTestable(), findsOneWidget);
    expect(find.text(_exampleButton).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
