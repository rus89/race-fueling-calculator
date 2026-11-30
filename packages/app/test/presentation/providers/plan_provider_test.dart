// ABOUTME: Smoke tests for plan_provider and warnings_provider.
// ABOUTME: Verifies engine wiring through PlannerNotifier with FakePlanStorage.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:race_fueling_app/domain/domain.dart';
import 'package:race_fueling_app/domain/planner_state.dart';
import 'package:race_fueling_app/presentation/providers/plan_provider.dart';
import 'package:race_fueling_app/presentation/providers/plan_storage_provider.dart';
import 'package:race_fueling_app/presentation/providers/planner_notifier.dart';
import 'package:race_fueling_app/presentation/providers/warnings_provider.dart';

import '../../test_helpers/fake_plan_storage.dart';

ProviderContainer _makeContainer(FakePlanStorage fake) =>
    ProviderContainer(overrides: [planStorageProvider.overrideWithValue(fake)]);

FakePlanStorage _exampleStorage() =>
    FakePlanStorage()..loaded = PlannerState.andaluciaStage3Example();

void main() {
  test('planProvider is AsyncLoading while planner state is still loading', () {
    final fake = FakePlanStorage()..loadGate = Completer<void>();
    final c = _makeContainer(fake);
    addTearDown(c.dispose);
    final async = c.read(planProvider);
    expect(async.isLoading, isTrue);
    expect(async.hasValue, isFalse);
    expect(async.hasError, isFalse);
  });

  test('an empty kit resolves without a generated plan', () async {
    final c = _makeContainer(FakePlanStorage());
    addTearDown(c.dispose);
    await c.read(plannerNotifierProvider.future);

    final plan = c.read(planProvider);
    expect(plan.hasValue, isTrue);
    expect(plan.value, isNull);
    expect(c.read(warningsProvider), isEmpty);
  });

  test('unknown products and zero quantities do not supply fuel', () async {
    const selections = [
      ProductSelection(productId: 'unknown-gel', quantity: 2),
      ProductSelection(productId: 'maurten-gel-100', quantity: 0),
    ];
    final seed = PlannerState.seed();
    final storage = FakePlanStorage()
      ..loaded = seed.copyWith(
        raceConfig: seed.raceConfig.copyWith(
          selectedProducts: selections,
          aidStations: const [
            AidStation(timeMinutes: 45, refill: ['unknown-drink']),
          ],
        ),
      );
    final c = _makeContainer(storage);
    addTearDown(c.dispose);
    await c.read(plannerNotifierProvider.future);

    expect(c.read(planProvider).requireValue, isNull);
    expect(c.read(warningsProvider), isEmpty);
    expect(
      c.read(plannerNotifierProvider).requireValue.raceConfig.selectedProducts,
      selections,
    );
    expect(storage.saveCount, 0);
  });

  test(
    'a saved kit can get its first fuel from an aid-station refill',
    () async {
      final seed = PlannerState.seed();
      final c = _makeContainer(
        FakePlanStorage()
          ..loaded = seed.copyWith(
            isSeedFallback: false,
            raceConfig: seed.raceConfig.copyWith(
              selectedProducts: const [],
              aidStations: const [
                AidStation(timeMinutes: 45, refill: ['sis-beta-fuel-drink']),
              ],
            ),
          ),
      );
      addTearDown(c.dispose);
      await c.read(plannerNotifierProvider.future);

      expect(
        c.read(planProvider).value?.drinks.map((drink) => drink.productId),
        contains('sis-beta-fuel-drink'),
      );
    },
  );

  test('planProvider returns AsyncData(plan) once the example loads', () async {
    final c = _makeContainer(_exampleStorage());
    addTearDown(c.dispose);
    await c.read(plannerNotifierProvider.future);
    final async = c.read(planProvider);
    expect(async.hasValue, isTrue);
    expect(async.requireValue?.events, isNotEmpty);
    expect(async.requireValue?.drinks, isNotEmpty);
    expect(async.requireValue?.carbCurve, isNotEmpty);
  });

  test('planProvider preserves AsyncError when storage load throws', () async {
    final fake = FakePlanStorage()..loadError = StateError('boom');
    final c = _makeContainer(fake);
    addTearDown(c.dispose);

    await c
        .read(plannerNotifierProvider.future)
        .then<Object?>((s) => null, onError: (Object e) => e);

    final async = c.read(planProvider);
    expect(async.hasError, isTrue);
    expect(async.error, isA<StateError>());
    // Stack traces are required for L1 telemetry and any debug surface F1
    // wires; preserving them through the unwrapPrevious() pipe is the point.
    expect(async.stackTrace, isNotNull);
  });

  test('warningsProvider returns const [] for AsyncLoading', () {
    final fake = FakePlanStorage()..loadGate = Completer<void>();
    final c = _makeContainer(fake);
    addTearDown(c.dispose);
    expect(c.read(warningsProvider), isEmpty);
  });

  test('warningsProvider returns const [] for AsyncError', () async {
    final fake = FakePlanStorage()..loadError = StateError('boom');
    final c = _makeContainer(fake);
    addTearDown(c.dispose);
    await c
        .read(plannerNotifierProvider.future)
        .then<Object?>((s) => null, onError: (Object e) => e);
    expect(c.read(warningsProvider), isEmpty);
  });

  test('warningsProvider returns plan.warnings for AsyncData', () async {
    final c = _makeContainer(_exampleStorage());
    addTearDown(c.dispose);
    await c.read(plannerNotifierProvider.future);
    final warnings = c.read(warningsProvider);
    final plan = c.read(planProvider).requireValue;
    expect(warnings, equals(plan?.warnings));
  });

  test('planProvider recomputes after raceConfig mutation', () async {
    final c = _makeContainer(_exampleStorage());
    addTearDown(c.dispose);
    await c.read(plannerNotifierProvider.future);
    final initialTotal = c.read(planProvider).requireValue!.summary.totalCarbs;

    c
        .read(plannerNotifierProvider.notifier)
        .updateRaceConfig((cfg) => cfg.copyWith(targetCarbsGPerHr: 120));
    await Future<void>.delayed(Duration.zero);

    // 120 g/hr × 4.5h ≈ 540g vs the example's 80 × 4.5 = 360g. Allocator
    // quantization keeps the exact value vague, but totals must differ.
    expect(
      c.read(planProvider).requireValue!.summary.totalCarbs,
      isNot(equals(initialTotal)),
    );
  });

  test('warningsProvider re-derives after state mutation', () async {
    final c = _makeContainer(_exampleStorage());
    addTearDown(c.dispose);
    await c.read(plannerNotifierProvider.future);
    final initialWarnings = c.read(warningsProvider);

    c
        .read(plannerNotifierProvider.notifier)
        .updateRaceConfig((cfg) => cfg.copyWith(targetCarbsGPerHr: 200));
    await Future<void>.delayed(Duration.zero);

    // Driving carb target far past the gut-tolerance ceiling fires
    // additional warnings. The list differs from the starting warnings.
    final updatedWarnings = c.read(warningsProvider);
    expect(updatedWarnings, isNot(equals(initialWarnings)));
  });

  test('planProvider recomputes after athleteProfile mutation', () async {
    final c = _makeContainer(_exampleStorage());
    addTearDown(c.dispose);
    await c.read(plannerNotifierProvider.future);
    final initialWarnings = c.read(planProvider).requireValue!.warnings;

    // Slamming gut tolerance below the carb target should re-derive the
    // warnings list — this exercises the engine path that depends on
    // athleteProfile, not just raceConfig.
    c
        .read(plannerNotifierProvider.notifier)
        .updateAthleteProfile((p) => p.copyWith(gutToleranceGPerHr: 30));
    await Future<void>.delayed(Duration.zero);

    expect(
      c.read(planProvider).requireValue!.warnings,
      isNot(equals(initialWarnings)),
    );
  });
}
