// ABOUTME: Integration tests for the full plan generation pipeline.
// ABOUTME: Verifies that generatePlan produces correct timelines, totals, and warnings.
import 'package:test/test.dart';
import 'package:race_fueling_core/src/data/built_in_products.dart';
import 'package:race_fueling_core/src/engine/plan_engine.dart';
import 'package:race_fueling_core/src/models/fueling_plan.dart';
import 'package:race_fueling_core/src/models/product.dart';
import 'package:race_fueling_core/src/models/athlete_profile.dart';
import 'package:race_fueling_core/src/models/race_config.dart';
import 'package:race_fueling_core/src/models/warning.dart';

void main() {
  final gel = Product(
    id: 'gel-1',
    name: 'Test Gel',
    type: ProductType.gel,
    carbsPerServing: 25.0,
    glucoseGrams: 14.0,
    fructoseGrams: 11.0,
    caffeineMg: 30.0,
    waterRequiredMl: 100.0,
  );

  final profile = AthleteProfile(
    gutToleranceGPerHr: 80.0,
    unitSystem: UnitSystem.metric,
  );

  group('generatePlan', () {
    test('schedules solid actions and drink windows for a 90 km XCM race', () {
      // Match the Andalucía example loaded by the Flutter planner.
      const config = RaceConfig(
        name: 'Andalucía Bike Race — Stage 3',
        duration: Duration(hours: 4, minutes: 30),
        distanceKm: 90,
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 15,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        discipline: Discipline.xcm,
        selectedProducts: [
          ProductSelection(productId: 'sis-beta-fuel-drink', quantity: 2),
          ProductSelection(productId: 'maurten-160', quantity: 4),
          ProductSelection(productId: 'maurten-gel-100-caf', quantity: 2),
          ProductSelection(productId: 'precision-pf30-gel', quantity: 2),
          ProductSelection(productId: 'clif-bloks', quantity: 1),
        ],
        aidStations: [
          AidStation(timeMinutes: 90, refill: ['sis-beta-fuel-drink']),
          AidStation(
            timeMinutes: 180,
            refill: ['sis-beta-fuel-drink', 'maurten-gel-100-caf'],
          ),
        ],
      );
      final plan = generatePlan(config, profile, builtInProducts);

      expect(
        plan.events.map(
          (e) => (e.time.inMinutes, e.productId, e.portion, e.carbs),
        ),
        [
          (30, 'precision-pf30-gel', 0.5, 15),
          (60, 'maurten-gel-100-caf', 0.5, 12.5),
          (90, 'precision-pf30-gel', 0.5, 15),
          (120, 'maurten-gel-100-caf', 0.5, 12.5),
          (150, 'precision-pf30-gel', 0.5, 15),
          (180, 'maurten-gel-100-caf', 0.5, 12.5),
          (210, 'precision-pf30-gel', 0.5, 15),
          (240, 'maurten-gel-100-caf', 0.5, 12.5),
          (270, 'clif-bloks', 1, 24),
        ],
      );

      expect(plan.drinks.map((d) => d.productId), [
        'sis-beta-fuel-drink',
        'maurten-160',
      ]);
      final bottles = plan.drinks.expand((d) => d.bottles);
      expect(
        bottles.map(
          (b) =>
              (b.startTime.inMinutes, b.endTime.inMinutes, b.portion, b.carbs),
        ),
        [
          (0, 60, 0.65, 52),
          (60, 120, 0.65, 52),
          (120, 180, 0.65, 52),
          (180, 240, 0.65, 52),
          (240, 270, 0.5, 20),
        ],
      );
      expect(plan.summary.totalCarbs, 362);
      expect(plan.events.first.cumulativeCarbs, 41);
      expect(plan.events.last.cumulativeCarbs, 362);
      expect(plan.carbCurve, hasLength(55));
      expect(plan.carbCurve[1].rollingGPerHr, closeTo(52, 1e-9));
      expect(FuelingPlan.fromJson(plan.toJson()), plan);
      expect(plan.toJson(), isNot(contains('entries')));
    });

    test('opens an aid-station bottle only after it can be collected', () {
      const config = RaceConfig(
        name: 'XCM with one bottle hand-up',
        duration: Duration(minutes: 105),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 15,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        discipline: Discipline.xcm,
        selectedProducts: [
          ProductSelection(productId: 'sis-beta-fuel-drink', quantity: 1),
        ],
        aidStations: [
          AidStation(timeMinutes: 83, refill: ['sis-beta-fuel-drink']),
        ],
      );
      final plan = generatePlan(config, profile, builtInProducts);
      expect(plan.drinks.single.toJson()['servingVolumeMl'], 500);
      expect(
        plan.drinks.single.bottles.map(
          (b) => (b.startTime.inMinutes, b.endTime.inMinutes, b.carbs),
        ),
        [(0, 60, 52), (90, 105, 13)],
      );
      expect(plan.summary.totalCarbs, 65);
    });

    test(
      'bottle sip timing agrees with the running total and rolling curve',
      () {
        const config = RaceConfig(
          name: 'Variable sip rate',
          duration: Duration(hours: 1),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 15,
          targetCarbsGPerHr: 75,
          strategy: Strategy.custom,
          customCurve: [
            CurveSegment(durationMinutes: 30, targetGPerHr: 100),
            CurveSegment(durationMinutes: 30, targetGPerHr: 30),
          ],
          selectedProducts: [
            ProductSelection(productId: 'sis-beta-fuel-drink', quantity: 1),
            ProductSelection(productId: 'precision-pf30-gel', quantity: 2),
          ],
        );
        const rider = AthleteProfile(
          gutToleranceGPerHr: 75,
          unitSystem: UnitSystem.metric,
          bodyWeightKg: 72,
        );
        final plan = generatePlan(config, rider, builtInProducts);
        const cutoff = Duration(minutes: 30);
        final solids = plan.events.where((event) => event.time <= cutoff);
        final solidCarbs = solids.fold(0.0, (sum, event) => sum + event.carbs);
        expect(solids.last.time, cutoff);
        expect(solids.last.cumulativeCarbs - solidCarbs, 32.5);
        final sample = plan.carbCurve.singleWhere(
          (sample) => sample.time == cutoff,
        );
        expect(sample.rollingGPerHr / 2 - solidCarbs, 32.5);

        final bottle = plan.drinks.single.bottles.single;
        expect(bottle.carbs, 42.25);
        expect(bottle.toJson()['sips'], [
          {'startTime': 0, 'endTime': 30, 'portion': 0.40625, 'carbs': 32.5},
          {'startTime': 30, 'endTime': 60, 'portion': 0.121875, 'carbs': 9.75},
        ]);
        expect(FuelingPlan.fromJson(plan.toJson()), plan);
      },
    );

    test('keeps equal sip rates on either side of a pause separate', () {
      const config = RaceConfig(
        name: 'Paused bottle',
        duration: Duration(hours: 1),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 15,
        targetCarbsGPerHr: 75,
        strategy: Strategy.custom,
        customCurve: [
          CurveSegment(durationMinutes: 15, targetGPerHr: 80),
          CurveSegment(durationMinutes: 15, targetGPerHr: 0),
          CurveSegment(durationMinutes: 30, targetGPerHr: 80),
        ],
        selectedProducts: [
          ProductSelection(productId: 'sis-beta-fuel-drink', quantity: 1),
        ],
      );
      final plan = generatePlan(config, profile, builtInProducts);

      expect(plan.drinks.single.bottles.single.toJson()['sips'], [
        {'startTime': 0, 'endTime': 15, 'portion': 0.1625, 'carbs': 13},
        {'startTime': 30, 'endTime': 60, 'portion': 0.325, 'carbs': 26},
      ]);
    });

    test('publishes merged refill warnings without slot output', () {
      const config = RaceConfig(
        name: 'Shared hand-up',
        duration: Duration(hours: 1),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 15,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        selectedProducts: [],
        aidStations: [
          AidStation(timeMinutes: 17, refill: ['gel-1']),
          AidStation(timeMinutes: 17, refill: ['gel-1']),
        ],
      );
      final plan = generatePlan(config, profile, [gel]);
      final warning = plan.warnings.singleWhere(
        (warning) => warning.code == WarningCode.aidStationsMerged,
      );
      expect(warning.context?['timeMinutes'], 17);
      expect(warning.context?['stationCount'], 2);
    });

    test('publishes an interval overage warning without slot output', () {
      const config = RaceConfig(
        name: 'Sip and gel',
        duration: Duration(minutes: 30),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 15,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        selectedProducts: [
          ProductSelection(productId: 'sis-beta-fuel-drink', quantity: 1),
          ProductSelection(productId: 'gel-1', quantity: 1),
        ],
      );
      final plan = generatePlan(config, profile, [...builtInProducts, gel]);
      final warning = plan.warnings.singleWhere(
        (warning) => warning.code == WarningCode.intervalCarbsOverTarget,
      );
      expect(warning.context?['timeMinutes'], 30);
      expect(warning.context?['overageGrams'], 5.5);
    });

    test('simple 2-hour race with steady strategy', () {
      final config = RaceConfig(
        name: 'Test Race',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [ProductSelection(productId: 'gel-1', quantity: 8)],
      );

      final plan = generatePlan(config, profile, [gel]);

      expect(plan.events, isNotEmpty);
      expect(plan.events.every((event) => event.carbs > 0), isTrue);
      expect(plan.summary.totalCarbs, greaterThan(0));
      expect(plan.summary.averageGPerHr, greaterThan(0));
      expect(
        plan.warnings.where((w) => w.severity == Severity.critical),
        isEmpty,
      );
    });

    test('altitude adjustment increases total carbs vs flat race', () {
      // The drink cap scales linearly with the per-slot target, so a sip
      // drink with ample supply makes the altitude carb multiplier
      // measurable. With 25g gels, debt-driven picks quantize and can hide
      // a 5% target bump.
      final drink = Product(
        id: 'sip-drink',
        name: 'Sip Drink',
        type: ProductType.liquid,
        carbsPerServing: 80.0,
        glucoseGrams: 44.0,
        fructoseGrams: 36.0,
        sipMinutes: 60,
      );

      final configFlat = RaceConfig(
        name: 'Flat',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [
          ProductSelection(productId: 'sip-drink', quantity: 4),
        ],
      );
      final configMountain = RaceConfig(
        name: 'Mountain',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [
          ProductSelection(productId: 'sip-drink', quantity: 4),
        ],
        altitudeM: 2500,
      );

      final planFlat = generatePlan(configFlat, profile, [drink]);
      final planMountain = generatePlan(configMountain, profile, [drink]);

      expect(
        planMountain.summary.totalCarbs,
        greaterThan(planFlat.summary.totalCarbs),
      );
      expect(planMountain.summary.environmentalNotes, isNotEmpty);
    });

    test('insufficient products triggers a warning', () {
      final config = RaceConfig(
        name: 'Long Race',
        duration: Duration(hours: 4),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 80.0,
        strategy: Strategy.steady,
        selectedProducts: [ProductSelection(productId: 'gel-1', quantity: 3)],
      );

      final plan = generatePlan(config, profile, [gel]);

      expect(plan.warnings, isNotEmpty);
    });

    test('zero-duration race produces an empty plan', () {
      final config = RaceConfig(
        name: 'Zero',
        duration: Duration.zero,
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [ProductSelection(productId: 'gel-1', quantity: 4)],
      );

      final plan = generatePlan(config, profile, [gel]);

      expect(plan.events, isEmpty);
      expect(plan.drinks, isEmpty);
      expect(plan.carbCurve, isEmpty);
      expect(plan.summary.totalCarbs, 0);
      expect(plan.summary.averageGPerHr, 0);
      expect(plan.summary.totalWaterMl, 0);
    });

    test('empty product catalog produces no timed intake', () {
      final config = RaceConfig(
        name: 'Starved',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [ProductSelection(productId: 'gel-1', quantity: 4)],
      );

      final plan = generatePlan(config, profile, const []);

      expect(plan.events, isEmpty);
      expect(plan.drinks, isEmpty);
      expect(plan.carbCurve, isEmpty);
      expect(plan.summary.totalCarbs, 0);
    });

    test('empty selectedProducts produces no timed intake', () {
      final config = RaceConfig(
        name: 'Unpacked',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: const [],
      );

      final plan = generatePlan(config, profile, [gel]);

      expect(plan.events, isEmpty);
      expect(plan.drinks, isEmpty);
      expect(plan.carbCurve, isEmpty);
      expect(plan.summary.totalCarbs, 0);
    });

    group('hot weather and available fuel', () {
      const hot = RaceConfig(
        name: 'Hot race',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 15,
        targetCarbsGPerHr: 60,
        strategy: Strategy.steady,
        selectedProducts: [],
        temperature: 35,
        humidity: 80,
      );

      test('empty kit has no timed intake and only zero numeric totals', () {
        final plan = generatePlan(hot, profile, builtInProducts);

        expect(plan.events, isEmpty);
        expect(plan.drinks, isEmpty);
        expect(plan.carbCurve, isEmpty);
        expect(plan.summary.totalCarbs, 0);
        expect(plan.summary.averageGPerHr, 0);
        expect(plan.summary.totalCaffeineMg, 0);
        expect(plan.summary.totalGlucose, 0);
        expect(plan.summary.totalFructose, 0);
        expect(plan.summary.glucoseFructoseRatio, 0);
        expect(plan.summary.glucoseToFructoseRatio, 0);
        expect(plan.summary.totalWaterMl, 0);
        expect(plan.summary.environmentalNotes, isNotEmpty);
      });

      test('a missing refill item does not create a water total', () {
        final plan = generatePlan(
          hot.copyWith(
            aidStations: const [
              AidStation(timeMinutes: 15, refill: ['removed-mix']),
            ],
          ),
          profile,
          builtInProducts,
        );

        expect(plan.events, isEmpty);
        expect(plan.drinks, isEmpty);
        expect(plan.carbCurve, isEmpty);
        expect(plan.summary.totalWaterMl, 0);
      });

      test(
        'a usable refill still generates intake with heat-adjusted water',
        () {
          final plan = generatePlan(
            hot.copyWith(
              aidStations: const [
                AidStation(timeMinutes: 15, refill: ['sis-beta-fuel-drink']),
              ],
            ),
            profile,
            builtInProducts,
          );

          expect(plan.drinks.single.bottles.single.carbs, 39);
          expect(plan.summary.totalWaterMl, 1200);
        },
      );
    });

    test('zero-duration race emits no warnings', () {
      final config = RaceConfig(
        name: 'Zero',
        duration: Duration.zero,
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [ProductSelection(productId: 'gel-1', quantity: 4)],
      );

      final plan = generatePlan(config, profile, [gel]);

      expect(plan.warnings, isEmpty);
    });

    test('empty product catalog with selections warns product not found', () {
      final config = RaceConfig(
        name: 'Starved',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [ProductSelection(productId: 'gel-1', quantity: 4)],
      );

      final plan = generatePlan(config, profile, const []);

      expect(plan.warnings, hasLength(1));
      expect(plan.warnings.single.code, WarningCode.productNotFound);
      expect(plan.warnings.single.title, 'Product missing from library');
    });

    test('empty selectedProducts with non-empty catalog emits no warnings', () {
      final config = RaceConfig(
        name: 'Unpacked',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: const [],
      );

      final plan = generatePlan(config, profile, [gel]);

      expect(plan.warnings, isEmpty);
    });

    test('altitude under-delivery triggers advisory warning', () {
      // 2-hour race at 2500m altitude → 5% carb boost, target 63g/hr,
      // total adjusted target ≈ 126g. Provide only 4 gels × 25g = 100g supply,
      // so allocator can deliver at most 100g — below 90% of 126g (113g).
      // The under-delivery warning must fire.
      final config = RaceConfig(
        name: 'Mountain Short',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [ProductSelection(productId: 'gel-1', quantity: 4)],
        altitudeM: 2500,
      );

      final plan = generatePlan(config, profile, [gel]);

      final warning = plan.warnings.singleWhere(
        (w) => w.code == WarningCode.altitudeTargetUnderdelivered,
      );
      expect(warning.severity, Severity.advisory);
      expect(warning.title, 'Altitude-adjusted carb target missed');
      expect(
        warning.detail,
        contains('100 g of the 126 g altitude-adjusted target'),
      );
    });

    test(
      'altitude with sufficient product emits no under-delivery warning',
      () {
        // 2-hour race at 2500m, plenty of gels. Plan should reach the
        // boosted target → no under-delivery advisory.
        final config = RaceConfig(
          name: 'Mountain Stocked',
          duration: Duration(hours: 2),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 20,
          targetCarbsGPerHr: 60.0,
          strategy: Strategy.steady,
          selectedProducts: [
            ProductSelection(productId: 'gel-1', quantity: 12),
          ],
          altitudeM: 2500,
        );

        final plan = generatePlan(config, profile, [gel]);

        expect(
          plan.warnings.any(
            (w) => w.code == WarningCode.altitudeTargetUnderdelivered,
          ),
          false,
          reason: 'sufficient supply must not emit under-delivery advisory',
        );
      },
    );

    test(
      'plan surfaces aid-station warning for station with no time/distance',
      () {
        final config = RaceConfig(
          name: 'X',
          duration: Duration(hours: 4),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 20,
          targetCarbsGPerHr: 80.0,
          strategy: Strategy.steady,
          selectedProducts: const [],
          aidStations: const [AidStation()],
        );

        final plan = generatePlan(config, profile, [gel]);

        expect(
          plan.warnings.any(
            (w) =>
                w.severity == Severity.critical &&
                w.code == WarningCode.aidStationUndefined,
          ),
          isTrue,
        );
      },
    );

    test('plan surfaces aid-station warning for time beyond race duration', () {
      final config = RaceConfig(
        name: 'X',
        duration: Duration(hours: 2), // 120 min
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 80.0,
        strategy: Strategy.steady,
        selectedProducts: const [],
        aidStations: const [AidStation(timeMinutes: 200)],
      );

      final plan = generatePlan(config, profile, [gel]);

      expect(
        plan.warnings.any(
          (w) =>
              w.severity == Severity.critical &&
              w.code == WarningCode.aidStationTimeOutOfRange,
        ),
        isTrue,
      );
    });

    test('valid aid stations produce no aid-station warnings in the plan', () {
      final config = RaceConfig(
        name: 'X',
        duration: Duration(hours: 4),
        distanceKm: 100,
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 80.0,
        strategy: Strategy.steady,
        selectedProducts: const [],
        aidStations: const [
          AidStation(timeMinutes: 60),
          AidStation(distanceKm: 50),
        ],
      );

      final plan = generatePlan(config, profile, [gel]);

      final aidWarnings = plan.warnings
          .where(
            (w) => const {
              WarningCode.aidStationUndefined,
              WarningCode.aidStationTimeOutOfRange,
              WarningCode.aidStationDistanceOutOfRange,
              WarningCode.aidStationRaceDistanceMissing,
            }.contains(w.code),
          )
          .toList();
      expect(aidWarnings, isEmpty);
    });

    test('engine populates summary.totalGlucose and totalFructose', () {
      final config = RaceConfig(
        name: 'Macro split',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [ProductSelection(productId: 'gel-1', quantity: 8)],
      );

      final plan = generatePlan(config, profile, [gel]);

      final portions = plan.events.fold<double>(0, (sum, e) => sum + e.portion);
      final expectedGlucose = portions * gel.glucoseGrams;
      final expectedFructose = portions * gel.fructoseGrams;
      expect(plan.summary.totalGlucose, closeTo(expectedGlucose, 1e-9));
      expect(plan.summary.totalFructose, closeTo(expectedFructose, 1e-9));
    });

    test(
      'heat-only under-delivery does not trigger altitude-carb advisory',
      () {
        // 2-hour race at 35°C / 80% RH (Danger heat zone) but altitude 0.
        // Heat affects water only — carb target stays at baseline 60g/hr.
        // Even with insufficient supply, the altitude-adjusted-carb-target
        // advisory must NOT fire because no carb adjustment is in effect.
        final config = RaceConfig(
          name: 'Hot Flat',
          duration: Duration(hours: 2),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 20,
          targetCarbsGPerHr: 60.0,
          strategy: Strategy.steady,
          selectedProducts: [ProductSelection(productId: 'gel-1', quantity: 4)],
          temperature: 35.0,
          humidity: 80.0,
        );

        final plan = generatePlan(config, profile, [gel]);

        expect(
          plan.warnings.any(
            (w) => w.code == WarningCode.altitudeTargetUnderdelivered,
          ),
          false,
          reason:
              'heat without altitude must not emit a carb-target advisory '
              '(heat scales water only, not carbs)',
        );
      },
    );
  });
}
