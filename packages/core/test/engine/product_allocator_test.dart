// ABOUTME: Tests for the drink-as-sip + 65% cap + gel-debt allocator.
// ABOUTME: Covers sip background, cap math, gel debt accumulation, refills.
import 'package:test/test.dart';
import 'package:race_fueling_core/src/data/built_in_products.dart';
import 'package:race_fueling_core/src/engine/product_allocator.dart';
import 'package:race_fueling_core/src/engine/timeline_builder.dart';
import 'package:race_fueling_core/src/models/product.dart';
import 'package:race_fueling_core/src/models/race_config.dart';
import 'package:race_fueling_core/src/models/warning.dart';

const _stepMin = 15;

List<TimeSlot> _slots(int count) => List.generate(
  count,
  (i) => TimeSlot(timeMark: Duration(minutes: (i + 1) * _stepMin)),
);

List<double> _evenTargets(int count, double gPerHr) {
  final perStep = gPerHr * (_stepMin / 60.0);
  return List.filled(count, perStep);
}

Product _drink({int sip = 60, double carbs = 80}) => Product(
  id: 'drink-$carbs-$sip',
  name: 'Test Drink',
  type: ProductType.liquid,
  carbsPerServing: carbs,
  glucoseGrams: carbs / 1.8,
  fructoseGrams: carbs * 0.8 / 1.8,
  sipMinutes: sip,
);

Product _gel({double carbs = 25, double caffeine = 0, double water = 0}) =>
    Product(
      id: 'gel-$carbs-$caffeine',
      name: 'Test Gel',
      type: ProductType.gel,
      carbsPerServing: carbs,
      glucoseGrams: carbs * 0.55,
      fructoseGrams: carbs * 0.45,
      caffeineMg: caffeine,
      waterRequiredMl: water,
    );

void main() {
  group('allocator — half portions', () {
    AllocationResult allocate(List<double> targets, Product gel) {
      return allocateProducts(
        slots: _slots(targets.length),
        targetCarbsPerSlot: targets,
        products: [gel],
        selections: [ProductSelection(productId: gel.id, quantity: 1)],
        aidStations: [],
        stepMin: _stepMin,
      );
    }

    test('half beats a permitted whole serving and skipping', () {
      // At 00:15, the rolling target is 80 g/hr. Half delivers 60 g/hr,
      // versus 120 g/hr from a whole serving or zero from skipping.
      final result = allocate([20], _gel(carbs: 30, caffeine: 80, water: 240));

      expect(result.events.single.portion, 0.5);
      expect(result.events.single.carbs, 15);
      expect(result.events.single.caffeineMg, 40);
      expect(result.entries.single.carbsGlucose, closeTo(8.25, 0.001));
      expect(result.entries.single.carbsFructose, closeTo(6.75, 0.001));
      expect(result.entries.single.waterMl, 120);
      expect(result.warnings, isEmpty);
    });

    test('two half portions use exactly one serving of inventory', () {
      final result = allocate([
        20,
        20,
        20,
      ], _gel(carbs: 30, caffeine: 80, water: 240));

      expect(result.events.map((event) => event.portion), [0.5, 0.5]);
      expect(result.events.map((event) => event.time.inMinutes), [15, 30]);
      expect(result.entries.map((entry) => entry.waterMl), [120, 120, 0]);
      expect(result.entries.last.cumulativeCaffeine, 80);
      expect(result.warnings.single.code, WarningCode.productDepleted);
      expect(result.warnings.single.context?['timeMinutes'], 30);
    });

    test('chooses whole when its rolling fit ties half', () {
      final result = allocate([22.5], _gel(carbs: 30));

      expect(result.events.single.portion, 1);
    });

    test('skips a legal half when debt includes a target outside the hour', () {
      // At 01:15 debt is 13 g, but only 3 g is still in the trailing-hour
      // target. A legal 12 g half would move intake farther from that target.
      final result = allocate([10, 0, 0, 0, 3], _gel(carbs: 24));

      expect(result.events, isEmpty);
    });
  });

  group('allocator — drink as sip background', () {
    test('500ml drink with sipMinutes 60 spreads across 4 slots of 15min', () {
      final drink = _drink(sip: 60, carbs: 80);
      final result = allocateProducts(
        slots: _slots(18), // 4h30 race
        targetCarbsPerSlot: _evenTargets(18, 80),
        products: [drink],
        selections: [ProductSelection(productId: drink.id, quantity: 1)],
        aidStations: [],
        stepMin: _stepMin,
      );
      // Drink contributes 80/4 = 20g/slot for the first 4 slots
      final sipContributions = result.entries
          .take(4)
          .map((e) => e.effectiveDrinkCarbs)
          .toList();
      // Cap = 0.65 * 20 = 13g — drink is capped
      for (final c in sipContributions) {
        expect(c, closeTo(13.0, 0.01));
      }
      // Slots 4 onward: drink is exhausted (quantity:1, no refill). Verify
      // no continued sip contribution.
      for (var i = 4; i < result.entries.length; i++) {
        expect(
          result.entries[i].effectiveDrinkCarbs,
          0,
          reason: 'slot $i should have no drink contribution after sip ends',
        );
      }
    });

    test('a drink uses a bottle window instead of a solid event', () {
      final drink = _drink(sip: 60, carbs: 80);
      final result = allocateProducts(
        slots: _slots(18),
        targetCarbsPerSlot: _evenTargets(18, 80),
        products: [drink],
        selections: [ProductSelection(productId: drink.id, quantity: 1)],
        aidStations: [],
        stepMin: _stepMin,
      );
      expect(result.events, isEmpty);
      expect(result.drinks.single.productId, drink.id);
      final bottle = result.drinks.single.bottles.single;
      expect(bottle.startTime, Duration.zero);
      expect(bottle.endTime, const Duration(hours: 1));
      expect(bottle.carbs, 52);
      expect(bottle.portion, 0.65);
    });

    test('drink does NOT start when target rate is below 30 g/hr threshold', () {
      // target = 20 g/hr × 0.25 hr/slot = 5 g/slot. unmetPerHr = 5 / 0.25 = 20.
      // 20 < 30 → drink-start guard skips; effectiveDrinkCarbs stays 0
      // throughout, no drink ever picked.
      final drink = _drink(sip: 60, carbs: 80);
      final result = allocateProducts(
        slots: _slots(4),
        targetCarbsPerSlot: _evenTargets(4, 20), // very low target
        products: [drink],
        selections: [ProductSelection(productId: drink.id, quantity: 1)],
        aidStations: [],
        stepMin: _stepMin,
      );
      for (final entry in result.entries) {
        expect(
          entry.effectiveDrinkCarbs,
          0,
          reason: 'low-rate race should never start a sip drink',
        );
      }
    });
  });

  group('allocator — gel debt accumulation', () {
    test('debt accumulates across slots and fires gel when threshold met', () {
      final drink = _drink(sip: 60, carbs: 80);
      final gel = _gel(carbs: 25);
      final result = allocateProducts(
        slots: _slots(18),
        targetCarbsPerSlot: _evenTargets(18, 80),
        products: [drink, gel],
        selections: [
          ProductSelection(productId: drink.id, quantity: 2),
          ProductSelection(productId: gel.id, quantity: 6),
        ],
        aidStations: [],
        stepMin: _stepMin,
      );
      final portionsUsed = result.events.fold<double>(
        0,
        (sum, e) => sum + e.portion,
      );
      expect(portionsUsed, inInclusiveRange(3, 6));
    });

    test('slot over-delivery surfaces advisory warning', () {
      // Construct: target = 20g/slot, drink covers 13g (cap), debt builds
      // until half of a 25g gel fits. The 12.5g gel + 13g drink = 25.5g
      // against a 20g target, which exceeds the 20% advisory threshold.
      final drink = _drink(sip: 60, carbs: 80);
      final gel = _gel(carbs: 25);
      final result = allocateProducts(
        slots: _slots(18),
        targetCarbsPerSlot: _evenTargets(18, 80),
        products: [drink, gel],
        selections: [
          ProductSelection(productId: drink.id, quantity: 2),
          ProductSelection(productId: gel.id, quantity: 6),
        ],
        aidStations: [],
        stepMin: _stepMin,
      );
      final overageWarnings = result.warnings
          .where((w) => w.code == WarningCode.intervalCarbsOverTarget)
          .toList();
      expect(
        overageWarnings,
        isNotEmpty,
        reason:
            'a debt-justified gel firing on top of a sip slot should '
            'surface the slot-overage advisory at least once',
      );
      final warning = overageWarnings.first;
      expect(warning.severity, Severity.advisory);
      expect(warning.title, 'Carbs above interval target');
      expect(warning.detail, contains('6 g (28%) above its carb target'));
    });

    test('40g gel can fire as a half when pooled debt is 14g', () {
      final drink = _drink(sip: 60, carbs: 80);
      final bigGel = _gel(carbs: 40);
      final result = allocateProducts(
        slots: _slots(2), // 30 min total — only ~14g debt
        targetCarbsPerSlot: _evenTargets(2, 80),
        products: [drink, bigGel],
        selections: [
          ProductSelection(productId: drink.id, quantity: 1),
          ProductSelection(productId: bigGel.id, quantity: 5),
        ],
        aidStations: [],
        stepMin: _stepMin,
      );
      expect(result.events.single.portion, 0.5);
      expect(result.events.single.carbs, 20);
    });

    test('a half must also pass the oversize cutoff', () {
      final drink = _drink(sip: 60, carbs: 80);
      final bigGel = _gel(carbs: 50);
      final result = allocateProducts(
        slots: _slots(2),
        targetCarbsPerSlot: _evenTargets(2, 80),
        products: [drink, bigGel],
        selections: [
          ProductSelection(productId: drink.id, quantity: 1),
          ProductSelection(productId: bigGel.id, quantity: 1),
        ],
        aidStations: [],
        stepMin: _stepMin,
      );
      expect(result.events, isEmpty, reason: '25g is too big for 14g of debt');
    });
  });

  group('allocator — depletion warnings', () {
    test(
      'sip drink finishing in the last slot does NOT trip depletion warning',
      () {
        // 4-slot race × 15min = 60 min. One drink with sipMinutes=60 → 4 steps,
        // exactly fits. lastContribSlot tracking should mark the drink as
        // contributing through the final slot — no false 'ran out early'
        // warning.
        final drink = _drink(sip: 60, carbs: 80);
        final result = allocateProducts(
          slots: _slots(4),
          targetCarbsPerSlot: _evenTargets(4, 80),
          products: [drink],
          selections: [ProductSelection(productId: drink.id, quantity: 1)],
          aidStations: [],
          stepMin: _stepMin,
        );
        expect(
          result.warnings,
          isEmpty,
          reason: 'drink finishes its sip on the final slot — not a depletion',
        );
      },
    );

    test(
      'inventory exhausted before plan ends DOES trip depletion warning',
      () {
        // 12-slot race (3 hours). One bottle (60min sip) + 2 small gels.
        // The drink finishes at slot 4 with no refill; inventory empty after.
        // Depletion warning should fire on the drink (last contribution slot
        // 4 of 12).
        final drink = _drink(sip: 60, carbs: 80);
        final gel = _gel(carbs: 25);
        final result = allocateProducts(
          slots: _slots(12),
          targetCarbsPerSlot: _evenTargets(12, 80),
          products: [drink, gel],
          selections: [
            ProductSelection(productId: drink.id, quantity: 1),
            ProductSelection(productId: gel.id, quantity: 2),
          ],
          aidStations: [],
          stepMin: _stepMin,
        );
        final warning = result.warnings.singleWhere(
          (w) =>
              w.code == WarningCode.productDepleted &&
              w.context?['productId'] == drink.id,
        );
        expect(warning.severity, Severity.critical);
        expect(warning.title, 'Test Drink runs out early');
        expect(warning.detail, 'The plan uses the last serving by 01:00.');
      },
    );

    test(
      'selection referencing unknown product ID emits a missing-product warning',
      () {
        final drink = _drink();
        final result = allocateProducts(
          slots: _slots(4),
          targetCarbsPerSlot: _evenTargets(4, 80),
          products: [drink],
          selections: [
            ProductSelection(productId: drink.id, quantity: 1),
            ProductSelection(productId: 'phantom-id', quantity: 3),
          ],
          aidStations: [],
          stepMin: _stepMin,
        );
        final warning = result.warnings.singleWhere(
          (w) => w.code == WarningCode.productNotFound,
        );
        expect(warning.severity, Severity.critical);
        expect(warning.title, 'Product missing from library');
        expect(warning.detail, contains('skipped product ID "phantom-id"'));
      },
    );
  });

  group('allocator — aid station refill', () {
    test('missing refill warnings retain Setup number, pickup time and ID', () {
      final gel = _gel();
      AllocationResult run(List<AidStation> stations) => allocateProducts(
        slots: _slots(4),
        targetCarbsPerSlot: _evenTargets(4, 120),
        products: [gel],
        selections: [],
        aidStations: stations,
        stepMin: _stepMin,
      );
      final result = run([
        AidStation(timeMinutes: 45, refill: ['removed-gel', gel.id]),
        AidStation(
          timeMinutes: 17,
          refill: [gel.id, gel.id, 'removed-gel', 'removed-gel'],
        ),
      ]);
      final availableOnly = run([
        AidStation(timeMinutes: 45, refill: [gel.id]),
        AidStation(timeMinutes: 17, refill: [gel.id, gel.id]),
      ]);

      final warnings = result.warnings
          .where((w) => w.code == WarningCode.productNotFound)
          .toList();
      expect(warnings, hasLength(2));
      expect(warnings.map((w) => w.context), [
        {'productId': 'removed-gel', 'stationNumber': 1, 'timeMinutes': 45},
        {'productId': 'removed-gel', 'stationNumber': 2, 'timeMinutes': 17},
      ]);
      expect(warnings.every((w) => w.severity == Severity.critical), isTrue);
      expect(warnings.first.detail, contains('Aid 1'));
      expect(warnings.first.detail, contains('00:45'));
      expect(warnings.first.detail, contains('removed-gel'));
      expect(warnings.last.detail, contains('Aid 2'));
      expect(warnings.last.detail, contains('00:17'));
      expect(result.events, availableOnly.events);
      expect(
        result.events.fold<double>(0, (sum, event) => sum + event.portion),
        3,
      );
    });

    test('unreachable missing refills emit no pickup warning', () {
      final result = allocateProducts(
        slots: _slots(4),
        targetCarbsPerSlot: _evenTargets(4, 60),
        products: [],
        selections: [],
        aidStations: const [
          AidStation(timeMinutes: 0, refill: ['at-start']),
          AidStation(timeMinutes: -1, refill: ['before-start']),
          AidStation(timeMinutes: 61, refill: ['after-finish']),
          AidStation(distanceKm: 10, refill: ['unprojectable']),
        ],
        stepMin: _stepMin,
      );

      expect(result.warnings, isEmpty);
      expect(result.events, isEmpty);
      expect(result.drinks, isEmpty);
    });

    test('warns about a scheduled pickup after the last allocation slot', () {
      final result = allocateProducts(
        slots: _slots(4),
        targetCarbsPerSlot: _evenTargets(4, 60),
        products: [],
        selections: [],
        aidStations: const [
          AidStation(timeMinutes: 63, refill: ['removed-gel']),
        ],
        stepMin: _stepMin,
        durationMin: 65,
      );

      expect(result.warnings.single.code, WarningCode.productNotFound);
      expect(result.warnings.single.context, {
        'productId': 'removed-gel',
        'stationNumber': 1,
        'timeMinutes': 63,
      });
    });

    test('refill at minute 90 is available from the next sip window', () {
      final drink = _drink(sip: 60, carbs: 80);
      final result = allocateProducts(
        slots: _slots(18),
        targetCarbsPerSlot: _evenTargets(18, 80),
        products: [drink],
        selections: [ProductSelection(productId: drink.id, quantity: 1)],
        aidStations: [
          AidStation(timeMinutes: 90, refill: [drink.id]),
        ],
        stepMin: _stepMin,
      );
      expect(result.entries[5].effectiveDrinkCarbs, 0);
      expect(result.entries[6].effectiveDrinkCarbs, 13);
      expect(
        result.drinks.single.bottles.last.startTime,
        const Duration(minutes: 90),
      );
    });

    test('a refill at the finish adds no drink window', () {
      final drink = _drink(sip: 60, carbs: 80);
      final result = allocateProducts(
        slots: _slots(4),
        targetCarbsPerSlot: _evenTargets(4, 80),
        products: [drink],
        selections: [ProductSelection(productId: drink.id, quantity: 1)],
        aidStations: [
          AidStation(timeMinutes: 60, refill: [drink.id]),
        ],
        stepMin: _stepMin,
      );
      expect(result.drinks.single.bottles, hasLength(1));
      expect(
        result.drinks.single.bottles.single.endTime,
        const Duration(hours: 1),
      );
    });

    test('merged refills report the station minute within the interval', () {
      final drink = _drink();
      final result = allocateProducts(
        slots: _slots(4),
        targetCarbsPerSlot: _evenTargets(4, 80),
        products: [drink],
        selections: [],
        aidStations: [
          AidStation(timeMinutes: 17, refill: [drink.id]),
          AidStation(timeMinutes: 17, refill: [drink.id]),
        ],
        stepMin: _stepMin,
      );

      final warning = result.warnings.single;
      expect(warning.code, WarningCode.aidStationsMerged);
      expect(warning.severity, Severity.advisory);
      expect(warning.title, 'Aid station refills combined');
      expect(
        warning.detail,
        '2 aid stations share minute 17. Their refill lists are combined.',
      );
    });
  });

  group('allocator — discipline parameter ignored (data-only)', () {
    test(
      'two configs differing only by discipline produce identical actions',
      () {
        final drink = _drink();
        final gel = _gel();
        AllocationResult run(Discipline? d) {
          return allocateProducts(
            slots: _slots(8),
            targetCarbsPerSlot: _evenTargets(8, 80),
            products: [drink, gel],
            selections: [
              ProductSelection(productId: drink.id, quantity: 1),
              ProductSelection(productId: gel.id, quantity: 4),
            ],
            aidStations: [],
            stepMin: _stepMin,
            discipline: d,
          );
        }

        final xcm = run(Discipline.xcm);
        final road = run(Discipline.road);
        expect(xcm.events, road.events);
        expect(xcm.drinks, road.drinks);
      },
    );
  });

  group('allocator — Andalucía Bike Race seed scenario', () {
    test(
      'average within ±5 g/hr of target, gels appear, and an overage is reported',
      () {
        final lib = builtInProducts;
        Product byId(String id) => lib.firstWhere((p) => p.id == id);
        final selections = [
          ProductSelection(
            productId: byId('sis-beta-fuel-drink').id,
            quantity: 2,
          ),
          ProductSelection(productId: byId('maurten-160').id, quantity: 4),
          ProductSelection(
            productId: byId('maurten-gel-100-caf').id,
            quantity: 2,
          ),
          ProductSelection(
            productId: byId('precision-pf30-gel').id,
            quantity: 2,
          ),
          ProductSelection(productId: byId('clif-bloks').id, quantity: 1),
        ];
        final result = allocateProducts(
          slots: _slots(18),
          targetCarbsPerSlot: _evenTargets(18, 80),
          products: lib,
          selections: selections,
          aidStations: [
            AidStation(timeMinutes: 90, refill: ['sis-beta-fuel-drink']),
            AidStation(
              timeMinutes: 180,
              refill: ['sis-beta-fuel-drink', 'maurten-gel-100-caf'],
            ),
          ],
          stepMin: _stepMin,
        );
        final total = result.entries.fold<double>(
          0,
          (s, e) => s + e.carbsTotal,
        );
        final hours = (18 * _stepMin) / 60.0;
        final avg = total / hours;
        expect(
          avg,
          inInclusiveRange(75, 85),
          reason: 'avg=$avg should be ±5 of 80g/hr target',
        );
        expect(result.events, isNotEmpty);
        expect(
          result.warnings.any(
            (w) =>
                w.severity == Severity.advisory &&
                w.code == WarningCode.intervalCarbsOverTarget,
          ),
          isTrue,
          reason:
              'high-rate seed scenario should surface at least one '
              'interval overage advisory',
        );
      },
    );
  });
}
