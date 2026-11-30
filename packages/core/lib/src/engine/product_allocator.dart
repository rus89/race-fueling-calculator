// ABOUTME: Allocates products to timeline slots using sip-as-background drinks,
// ABOUTME: a 65% drink cap, and a gel-debt accumulator across slots.
import '../formatting/fueling_readout.dart';
import '../models/drink_plan.dart';
import '../models/fuel_event.dart';
import '../models/fueling_plan.dart';
import '../models/product.dart';
import '../models/race_config.dart';
import '../models/warning.dart';
import 'timeline_builder.dart';
import 'aid_station_projection.dart';

/// Drink contribution to a slot is capped at this fraction of the slot's
/// target so gels stay in the rotation. Source: design's engine.js.
const _drinkCapFraction = 0.65;

/// Gels fire only when the accumulated debt across slots is at or above
/// this threshold AND the candidate gel is a reasonable fit (see
/// [_gelOversizeFactor] and [_gelOversizeCushion]).
const _gelDebtFireThreshold = 12.0;

/// A gel is rejected as "too big" only when BOTH conditions hold:
/// `carbs > debt × _gelOversizeFactor` AND `carbs > debt + _gelOversizeCushion`.
/// If either fails, the gel fires.
const _gelOversizeFactor = 1.6;
const _gelOversizeCushion = 6.0;

/// Hard ceiling on gel picks per slot to prevent runaway loops if
/// inventory and debt math get into a degenerate state.
const _maxGelPicksPerSlot = 5;

/// Threshold below which the engine starts a new drink: only when the
/// per-hour unmet target ≥ this value.
const _drinkStartGramsPerHr = 30.0;

/// Negative-debt floor: caps how much "credit" a single oversized gel
/// can buy, so it doesn't suppress future picks for too many slots.
const _gelDebtFloorFactor = 0.5;

/// Slot-level overage advisory threshold. A debt-justified gel that
/// barely clears the oversize cutoff can push a slot above target;
/// surface that as a gut-tolerance hint.
const _slotOverageAdvisoryThreshold = 0.20;

class _ActiveDrink {
  final Product product;
  final Duration startTime;
  final double portionPerStep;
  int stepsRemaining;
  double totalCarbs = 0;

  _ActiveDrink({
    required this.product,
    required this.startTime,
    required this.stepsRemaining,
  }) : portionPerStep = 1.0 / stepsRemaining;
}

class AllocationResult {
  final List<PlanEntry> entries;
  final List<FuelEvent> events;
  final List<DrinkPlan> drinks;
  final List<Warning> warnings;
  const AllocationResult({
    required this.entries,
    required this.events,
    required this.drinks,
    this.warnings = const [],
  });
}

AllocationResult allocateProducts({
  required List<TimeSlot> slots,
  required List<double> targetCarbsPerSlot,
  required List<Product> products,
  required List<ProductSelection> selections,
  required List<AidStation> aidStations,
  required int stepMin,
  Discipline? discipline,
  double? totalKm,
  int? durationMin,
}) {
  final productMap = {for (final p in products) p.id: p};
  final inventory = <String, int>{
    for (final s in selections) s.productId: s.quantity,
  };
  final entries = <PlanEntry>[];
  final events = <FuelEvent>[];
  final bottlesByProduct = <Product, List<BottleSegment>>{};
  _ActiveDrink? activeDrink;
  // Track the last slot index a sip drink actually contributed carbs to,
  // not just the slot it started in. Used by the depletion warning so a
  // bottle that finishes its sip in the final slot doesn't trip a false
  // "ran out early" warning.
  final lastContribSlot = <String, int>{};
  var cumulativeCarbs = 0.0;
  var cumulativeCaffeine = 0.0;
  var gelDebt = 0.0;

  // Pre-project aid stations to their effective minute marks. Multiple
  // stations may project to the same minute; aggregate them so all
  // refill lists are honored at that slot.
  final stationByMin = <int, List<AidStation>>{};
  for (final s in aidStations) {
    final m = projectAidStationMin(
      s,
      totalKm: totalKm,
      durationMin: durationMin ?? slots.length * stepMin,
    );
    if (m != null) {
      stationByMin.putIfAbsent(m, () => <AidStation>[]).add(s);
    }
  }

  for (var i = 0; i < slots.length; i++) {
    final slot = slots[i];
    // Each slot ends at its timeMark. Use the previous mark as the start,
    // since distance intervals can round to different numbers of minutes.
    final startTime = i == 0 ? Duration.zero : slots[i - 1].timeMark;
    final tStart = startTime.inMinutes;
    final tEnd = slot.timeMark.inMinutes;
    final target = targetCarbsPerSlot[i];
    final servings = <ProductServing>[];
    final slotWarnings = <Warning>[];

    // 1. Use a bottle available at the start of this window. Bottles
    // collected during the window can begin with the next one.
    final stepHrs = stepMin / 60.0;
    var drink = activeDrink;
    if (drink == null &&
        stepHrs > 0 &&
        target / stepHrs >= _drinkStartGramsPerHr) {
      final candidates =
          inventory.entries
              .where((e) => e.value > 0)
              .map((e) => productMap[e.key])
              .whereType<Product>()
              .where((p) => p.sipMinutes != null)
              .toList()
            ..sort((a, b) => b.carbsPerServing.compareTo(a.carbsPerServing));
      if (candidates.firstOrNull case final product?) {
        final sipMinutes = product.sipMinutes ?? stepMin;
        inventory[product.id] = (inventory[product.id] ?? 0) - 1;
        drink = _ActiveDrink(
          product: product,
          startTime: startTime,
          stepsRemaining: (sipMinutes / stepMin).round().clamp(1, 1 << 30),
        );
        activeDrink = drink;
        servings.add(
          ProductServing(
            productId: product.id,
            productName: '${product.name} (sip start)',
            servings: 1,
            isDrinkStart: true,
          ),
        );
      }
    }

    // 2. Credit the sip contribution, capped at 65% of the slot target.
    var effectiveDrink = 0.0,
        effGlu = 0.0,
        effFru = 0.0,
        effCaf = 0.0,
        effWater = 0.0;
    if (drink != null) {
      final product = drink.product;
      final drinkCarbs = product.carbsPerServing * drink.portionPerStep;
      final drinkCap = (target * _drinkCapFraction).clamp(0.0, double.infinity);
      effectiveDrink = drinkCarbs < drinkCap ? drinkCarbs : drinkCap;
      final portion = effectiveDrink / product.carbsPerServing;
      effGlu = product.glucoseGrams * portion;
      effFru = product.fructoseGrams * portion;
      effCaf = product.caffeineMg * portion;
      effWater = product.waterRequiredMl * portion;
      drink.totalCarbs += effectiveDrink;
      if (effectiveDrink > 0) lastContribSlot[product.id] = i;

      drink.stepsRemaining--;
      if (drink.stepsRemaining == 0 || i == slots.length - 1) {
        if (drink.totalCarbs > 0) {
          bottlesByProduct
              .putIfAbsent(product, () => [])
              .add(
                BottleSegment(
                  startTime: drink.startTime,
                  endTime: slot.timeMark,
                  portion: (drink.totalCarbs / product.carbsPerServing).clamp(
                    0.0,
                    1.0,
                  ),
                  carbs: drink.totalCarbs,
                ),
              );
        }
        activeDrink = null;
      }
    }
    gelDebt += (target - effectiveDrink).clamp(0.0, double.infinity);

    // 3. Collect refills before choosing solids, which are taken at the
    // end of the window. Merge refill lists that project to the same minute.
    AidStation? aidHere;
    for (final entry in stationByMin.entries) {
      if (entry.key > tStart && entry.key <= tEnd) {
        final stations = entry.value;
        aidHere ??= stations.first;
        for (final s in stations) {
          for (final pid in s.refill) {
            inventory[pid] = (inventory[pid] ?? 0) + 1;
          }
        }
        if (stations.length > 1) {
          slotWarnings.add(
            Warning(
              severity: Severity.advisory,
              code: WarningCode.aidStationsMerged,
              title: 'Aid station refills combined',
              detail:
                  '${stations.length} aid stations share minute ${entry.key}. '
                  'Their refill lists are combined.',
              context: {
                'timeMinutes': entry.key,
                'stationCount': stations.length,
              },
            ),
          );
        }
      }
    }

    // 4. Pick gels until debt drops below the threshold or no candidates fit.
    var solidCarbs = 0.0,
        solidGlu = 0.0,
        solidFru = 0.0,
        solidCaf = 0.0,
        solidWater = 0.0;
    var picks = 0;
    while (gelDebt >= _gelDebtFireThreshold && picks < _maxGelPicksPerSlot) {
      picks++;
      final candidates =
          inventory.entries
              .where((e) => e.value > 0)
              .map((e) => productMap[e.key])
              .where((p) => p != null && p.type != ProductType.liquid)
              .cast<Product>()
              .toList()
            ..sort(
              (a, b) => (a.carbsPerServing - gelDebt).abs().compareTo(
                (b.carbsPerServing - gelDebt).abs(),
              ),
            );
      if (candidates.isEmpty) break;
      final pick = candidates.first;
      if (pick.carbsPerServing > gelDebt * _gelOversizeFactor &&
          pick.carbsPerServing > gelDebt + _gelOversizeCushion) {
        break;
      }
      inventory[pick.id] = (inventory[pick.id] ?? 0) - 1;
      servings.add(
        ProductServing(productId: pick.id, productName: pick.name, servings: 1),
      );
      events.add(
        FuelEvent(
          time: slot.timeMark,
          productId: pick.id,
          productName: pick.name,
          portion: 1,
          carbs: pick.carbsPerServing,
          caffeineMg: pick.caffeineMg,
        ),
      );
      solidCarbs += pick.carbsPerServing;
      solidGlu += pick.glucoseGrams;
      solidFru += pick.fructoseGrams;
      solidCaf += pick.caffeineMg;
      solidWater += pick.waterRequiredMl;
      lastContribSlot[pick.id] = i;
      gelDebt -= pick.carbsPerServing;
    }
    if (gelDebt < -target * _gelDebtFloorFactor) {
      gelDebt = -target * _gelDebtFloorFactor;
    }

    final stepCarbs = effectiveDrink + solidCarbs;
    final stepGlucose = effGlu + solidGlu;
    final stepFructose = effFru + solidFru;
    final stepCaffeine = effCaf + solidCaf;
    final stepWater = effWater + solidWater;
    cumulativeCarbs += stepCarbs;
    cumulativeCaffeine += stepCaffeine;

    final overageDelta = stepCarbs - target;
    if (target > 0 && overageDelta > target * _slotOverageAdvisoryThreshold) {
      final overagePercent = overageDelta / target * 100;
      slotWarnings.add(
        Warning(
          severity: Severity.advisory,
          code: WarningCode.intervalCarbsOverTarget,
          title: 'Carbs above interval target',
          detail:
              'The interval ending at ${formatElapsedClock(slot.timeMark)} '
              'is ${overageDelta.toStringAsFixed(0)} g '
              '(${overagePercent.toStringAsFixed(0)}%) above its carb target.',
          context: {
            'timeMinutes': tEnd,
            'overageGrams': overageDelta,
            'overagePercent': overagePercent,
          },
        ),
      );
    }

    entries.add(
      PlanEntry(
        timeMark: slot.timeMark,
        distanceMark: slot.distanceMark,
        products: servings,
        carbsGlucose: stepGlucose,
        carbsFructose: stepFructose,
        carbsTotal: stepCarbs,
        cumulativeCarbs: cumulativeCarbs,
        cumulativeCaffeine: cumulativeCaffeine,
        waterMl: stepWater,
        warnings: slotWarnings,
        effectiveDrinkCarbs: effectiveDrink,
        aidStation: aidHere,
      ),
    );
  }

  // Depletion warnings — products that ran out before plan ended.
  // For sip drinks, lastContribSlot tracks the actual final-contribution slot
  // (not just the start), so a bottle that finishes sipping in the last slot
  // does not trip a false "ran out early" warning.
  final warnings = <Warning>[];
  for (final s in selections) {
    final p = productMap[s.productId];
    if (p == null) {
      warnings.add(
        Warning(
          severity: Severity.critical,
          code: WarningCode.productNotFound,
          title: 'Product missing from library',
          detail:
              'The plan skipped product ID "${s.productId}" because '
              'it is missing from the library.',
          context: {'productId': s.productId},
        ),
      );
      continue;
    }
    if ((inventory[s.productId] ?? 0) <= 0) {
      final lastUsed =
          lastContribSlot[s.productId] ??
          entries.lastIndexWhere(
            (e) => e.products.any((sv) => sv.productId == s.productId),
          );
      if (lastUsed >= 0 && lastUsed < slots.length - 1) {
        final lastUsedTime = slots[lastUsed].timeMark;
        warnings.add(
          Warning(
            severity: Severity.critical,
            code: WarningCode.productDepleted,
            title: '${p.name} runs out early',
            detail:
                'The plan uses the last serving '
                'by ${formatElapsedClock(lastUsedTime)}.',
            context: {'productId': p.id, 'timeMinutes': lastUsedTime.inMinutes},
          ),
        );
      }
    }
  }

  return AllocationResult(
    entries: entries,
    events: List.unmodifiable(events),
    drinks: List.unmodifiable([
      for (final MapEntry(key: product, value: bottles)
          in bottlesByProduct.entries)
        DrinkPlan(
          productId: product.id,
          productName: product.name,
          bottles: bottles,
        ),
    ]),
    warnings: warnings,
  );
}
