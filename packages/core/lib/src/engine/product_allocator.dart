// ABOUTME: Allocates products to timeline slots using sip-as-background drinks,
// ABOUTME: a 65% drink cap, and a gel-debt accumulator across slots.
import '../formatting/fueling_readout.dart';
import '../models/drink_plan.dart';
import '../models/fuel_event.dart';
import '../models/product.dart';
import '../models/race_config.dart';
import '../models/warning.dart';
import 'aid_station_projection.dart';
import 'allocation_slot.dart';
import 'carb_curve.dart';
import 'timeline_builder.dart';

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

/// A half must improve the rolling fit by more than floating-point noise
/// in the carb total in order to displace a whole portion or a skip.
const _rollingFitToleranceGrams = 1e-9;

/// Tolerance for comparing equal sip rates after scaling to the same window.
const _sipToleranceGrams = 1e-9;

class _ActiveDrink {
  final Product product;
  final Duration startTime;
  final double portionPerStep;
  final sips = <SipSegment>[];
  int stepsRemaining;
  double totalCarbs = 0;

  _ActiveDrink({
    required this.product,
    required this.startTime,
    required this.stepsRemaining,
  }) : portionPerStep = 1.0 / stepsRemaining;

  void creditSip(Duration start, Duration end, double carbs) {
    if (carbs <= 0) return;
    totalCarbs += carbs;

    final previous = sips.lastOrNull;
    if (previous != null && previous.endTime == start && end > start) {
      final previousLength =
          (previous.endTime - previous.startTime).inMicroseconds;
      final length = (end - start).inMicroseconds;
      if (previousLength > 0 &&
          (previous.carbs * length / previousLength - carbs).abs() <=
              _sipToleranceGrams) {
        final combined = previous.carbs + carbs;
        sips[sips.length - 1] = SipSegment(
          startTime: previous.startTime,
          endTime: end,
          portion: combined / product.carbsPerServing,
          carbs: combined,
        );
        return;
      }
    }
    sips.add(
      SipSegment(
        startTime: start,
        endTime: end,
        portion: carbs / product.carbsPerServing,
        carbs: carbs,
      ),
    );
  }
}

class AllocationResult {
  final List<AllocationSlot> entries;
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
  // Integer half servings keep repeated picks and whole refills exact.
  final halfServings = <String, int>{
    for (final s in selections) s.productId: s.quantity * 2,
  };
  final entries = <AllocationSlot>[];
  final events = <FuelEvent>[];
  final bottlesByProduct = <Product, List<BottleSegment>>{};
  final warnings = <Warning>[];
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
  final raceMinutes = durationMin ?? slots.length * stepMin;
  final stationByMin = <int, List<AidStation>>{};
  for (final (index, station) in aidStations.indexed) {
    final minute = projectAidStationMin(
      station,
      totalKm: totalKm,
      durationMin: raceMinutes,
    );
    if (minute == null) continue;
    stationByMin.putIfAbsent(minute, () => []).add(station);

    // A scheduled stop can fall after the last full allocation interval.
    if (minute <= 0 || minute > raceMinutes) continue;
    final stationNumber = index + 1;
    for (final id in station.refill.toSet()) {
      if (productMap.containsKey(id)) continue;
      warnings.add(
        Warning(
          severity: Severity.critical,
          code: WarningCode.productNotFound,
          title: 'Product missing from library',
          detail:
              'Aid $stationNumber at '
              '${formatElapsedClock(Duration(minutes: minute))} '
              'cannot supply product ID "$id" because it is '
              'missing from the library.',
          context: {
            'productId': id,
            'stationNumber': stationNumber,
            'timeMinutes': minute,
          },
        ),
      );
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

    // 1. Use a bottle available at the start of this window. Bottles
    // collected during the window can begin with the next one.
    final stepHrs = stepMin / 60.0;
    var drink = activeDrink;
    if (drink == null &&
        stepHrs > 0 &&
        target / stepHrs >= _drinkStartGramsPerHr) {
      final candidates =
          halfServings.entries
              .where((e) => e.value >= 2)
              .map((e) => productMap[e.key])
              .whereType<Product>()
              .where((p) => p.sipMinutes != null)
              .toList()
            ..sort((a, b) => b.carbsPerServing.compareTo(a.carbsPerServing));
      if (candidates.firstOrNull case final product?) {
        final sipMinutes = product.sipMinutes ?? stepMin;
        halfServings.update(product.id, (quantity) => quantity - 2);
        drink = _ActiveDrink(
          product: product,
          startTime: startTime,
          stepsRemaining: (sipMinutes / stepMin).round().clamp(1, 1 << 30),
        );
        activeDrink = drink;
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
      drink.creditSip(startTime, slot.timeMark, effectiveDrink);
      if (effectiveDrink > 0) lastContribSlot[product.id] = i;

      drink.stepsRemaining--;
      if (drink.stepsRemaining == 0 || i == slots.length - 1) {
        if (drink.totalCarbs > 0) {
          bottlesByProduct
              .putIfAbsent(product, () => [])
              .add(
                BottleSegment.withSips(
                  startTime: drink.startTime,
                  endTime: slot.timeMark,
                  portion: (drink.totalCarbs / product.carbsPerServing).clamp(
                    0.0,
                    1.0,
                  ),
                  carbs: drink.totalCarbs,
                  sips: drink.sips,
                ),
              );
        }
        activeDrink = null;
      }
    }
    gelDebt += (target - effectiveDrink).clamp(0.0, double.infinity);

    // 3. Collect refills before choosing solids, which are taken at the
    // end of the window. Merge refill lists that project to the same minute.
    for (final entry in stationByMin.entries) {
      if (entry.key > tStart && entry.key <= tEnd) {
        final stations = entry.value;
        for (final station in stations) {
          for (final pid in station.refill) {
            if (!productMap.containsKey(pid)) continue;
            halfServings.update(
              pid,
              (quantity) => quantity + 2,
              ifAbsent: () => 2,
            );
          }
        }
        if (stations.length > 1) {
          warnings.add(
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
    final rollingDeficit = gelDebt >= _gelDebtFireThreshold
        ? _rollingCarbDeficit(
            slots,
            targetCarbsPerSlot,
            entries,
            i,
            effectiveDrink,
          )
        : 0.0;
    var picks = 0;
    while (gelDebt >= _gelDebtFireThreshold && picks < _maxGelPicksPerSlot) {
      final pick = _pickSolid(
        productMap,
        halfServings,
        gelDebt,
        rollingDeficit - solidCarbs,
      );
      if (pick == null) break;
      picks++;
      final (product, units) = pick;
      final portion = units / 2;
      final carbs = product.carbsPerServing * portion;
      final caffeine = product.caffeineMg * portion;
      halfServings.update(product.id, (quantity) => quantity - units);
      solidCarbs += carbs;
      solidGlu += product.glucoseGrams * portion;
      solidFru += product.fructoseGrams * portion;
      solidCaf += caffeine;
      solidWater += product.waterRequiredMl * portion;
      events.add(
        FuelEvent(
          time: slot.timeMark,
          distanceMark: slot.distanceMark,
          productId: product.id,
          productName: product.name,
          portion: portion,
          carbs: carbs,
          caffeineMg: caffeine,
          cumulativeCarbs: cumulativeCarbs + effectiveDrink + solidCarbs,
        ),
      );
      lastContribSlot[product.id] = i;
      gelDebt -= carbs;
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
      warnings.add(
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
      AllocationSlot(
        timeMark: slot.timeMark,
        carbsGlucose: stepGlucose,
        carbsFructose: stepFructose,
        carbsTotal: stepCarbs,
        cumulativeCaffeine: cumulativeCaffeine,
        waterMl: stepWater,
        effectiveDrinkCarbs: effectiveDrink,
      ),
    );
  }

  // Depletion warnings — products that ran out before plan ended.
  // For sip drinks, lastContribSlot tracks the actual final-contribution slot
  // (not just the start), so a bottle that finishes sipping in the last slot
  // does not trip a false "ran out early" warning.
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
    if ((halfServings[s.productId] ?? 0) <= 0) {
      final lastUsed = lastContribSlot[s.productId];
      if (lastUsed != null && lastUsed < slots.length - 1) {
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
          servingVolumeMl: product.servingVolumeMl,
        ),
    ]),
    warnings: warnings,
  );
}

double _rollingCarbDeficit(
  List<TimeSlot> slots,
  List<double> targets,
  List<AllocationSlot> entries,
  int slotIndex,
  double drinkCarbs,
) {
  final time = slots[slotIndex].timeMark;
  final start = rollingCarbWindowStart(time);
  final slotStart = slotIndex == 0
      ? Duration.zero
      : slots[slotIndex - 1].timeMark;
  final drinkInWindow = time > slotStart
      ? prorateCarbs(drinkCarbs, slotStart, time, start, time)
      : drinkCarbs;
  var targetInWindow = 0.0;
  for (var i = slotIndex; i >= 0 && slots[i].timeMark > start; i--) {
    final targetStart = i == 0 ? Duration.zero : slots[i - 1].timeMark;
    targetInWindow += prorateCarbs(
      targets[i],
      targetStart,
      slots[i].timeMark,
      start,
      time,
    );
  }
  return targetInWindow - rollingCarbsAt(entries, time) - drinkInWindow;
}

(Product, int)? _pickSolid(
  Map<String, Product> products,
  Map<String, int> halfServings,
  double debt,
  double rollingDeficit,
) {
  Product? whole;
  Product? half;
  var wholeDebtError = double.infinity;
  var wholeRollingError = double.infinity;
  var halfRollingError = rollingDeficit.abs(); // Skipping this pick.
  for (final MapEntry(key: id, value: quantity) in halfServings.entries) {
    final product = products[id];
    if (quantity < 1 || product == null || product.type == ProductType.liquid) {
      continue;
    }
    final carbs = product.carbsPerServing;
    if (quantity >= 2 && _fitsDebt(carbs, debt)) {
      final debtError = (debt - carbs).abs();
      if (debtError < wholeDebtError) {
        whole = product;
        wholeDebtError = debtError;
      }
      final rollingError = (rollingDeficit - carbs).abs();
      if (rollingError < wholeRollingError) wholeRollingError = rollingError;
    }

    final halfCarbs = carbs / 2;
    final rollingError = (rollingDeficit - halfCarbs).abs();
    if (rollingError + _rollingFitToleranceGrams < halfRollingError &&
        _fitsDebt(halfCarbs, debt)) {
      half = product;
      halfRollingError = rollingError;
    }
  }
  if (half != null &&
      halfRollingError + _rollingFitToleranceGrams < wholeRollingError) {
    return (half, 1);
  }
  if (whole != null) return (whole, 2);
  return null;
}

bool _fitsDebt(double carbs, double debt) =>
    carbs <= debt * _gelOversizeFactor || carbs <= debt + _gelOversizeCushion;
