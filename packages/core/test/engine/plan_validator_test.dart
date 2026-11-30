// ABOUTME: Tests that trigger every critical and advisory warning condition.
// ABOUTME: Verifies gut tolerance, caffeine limits, fuel gaps, and G:F ratio checks.
import 'package:test/test.dart';
import 'package:race_fueling_core/src/engine/plan_validator.dart';
import 'package:race_fueling_core/src/engine/carb_curve.dart';
import 'package:race_fueling_core/src/engine/allocation_slot.dart';
import 'package:race_fueling_core/src/models/athlete_profile.dart';
import 'package:race_fueling_core/src/models/race_config.dart';
import 'package:race_fueling_core/src/models/warning.dart';

AllocationSlot _entry({
  required int minutes,
  double glucose = 20,
  double fructose = 10,
  double caffeine = 0,
}) => AllocationSlot(
  timeMark: Duration(minutes: minutes),
  carbsGlucose: glucose,
  carbsFructose: fructose,
  carbsTotal: glucose + fructose,
  cumulativeCaffeine: caffeine,
  waterMl: 0,
);

List<Warning> _validateSlots(
  List<AllocationSlot> entries,
  AthleteProfile profile,
  Duration duration,
) => validatePlan(
  entries,
  profile,
  duration,
  carbCurve: buildCarbCurve(entries, duration),
);

Iterable<Warning> _ratioWarnings(List<Warning> warnings) => warnings.where(
  (w) =>
      w.code == WarningCode.lowGlucoseFructoseRatio ||
      w.code == WarningCode.highGlucoseFructoseRatio,
);

void main() {
  final profile = AthleteProfile(
    gutToleranceGPerHr: 60.0,
    unitSystem: UnitSystem.metric,
    bodyWeightKg: 70.0,
  );

  group('validatePlan', () {
    test('no warnings for a clean plan', () {
      final entries = [
        _entry(minutes: 20, glucose: 12, fructose: 8),
        _entry(minutes: 40, glucose: 12, fructose: 8),
        _entry(minutes: 60, glucose: 12, fructose: 8),
      ];

      final warnings = _validateSlots(entries, profile, Duration(hours: 1));
      expect(warnings, isEmpty);
    });

    test('critical: gut tolerance exceeded by >15%', () {
      // 3 entries in 60 min with 30g each = 90g/hr (150% of 60g tolerance)
      final entries = [
        _entry(minutes: 20, glucose: 20, fructose: 10),
        _entry(minutes: 40, glucose: 20, fructose: 10),
        _entry(minutes: 60, glucose: 20, fructose: 10),
      ];

      final warnings = _validateSlots(entries, profile, Duration(hours: 1));
      expect(
        warnings.any(
          (w) =>
              w.severity == Severity.critical &&
              w.code == WarningCode.gutToleranceExceeded,
        ),
        true,
      );
    });

    test('gut tolerance uses the elapsed rate before the first hour', () {
      final warnings = _validateSlots(
        [_entry(minutes: 15, glucose: 12, fructose: 8)],
        profile,
        const Duration(minutes: 45),
      );

      final warning = warnings.singleWhere(
        (w) => w.code == WarningCode.gutToleranceExceeded,
      );
      expect(warning.severity, Severity.critical);
      expect(warning.title, 'Gut tolerance exceeded');
      expect(
        warning.detail,
        'Peak 80 g/hr at 00:15 exceeds the 69 g/hr warning threshold '
        '(trained at 60 g/hr).',
      );
      expect(warning.context, containsPair('thresholdGPerHr', 69));
    });

    test('gut tolerance allows a rate exactly 15% above training', () {
      final warnings = _validateSlots(
        [_entry(minutes: 60, glucose: 72, fructose: 43)],
        profile.copyWith(gutToleranceGPerHr: 100),
        const Duration(hours: 1),
      );

      expect(
        warnings.where((w) => w.code == WarningCode.gutToleranceExceeded),
        isEmpty,
      );
    });

    test('critical: single-source >60g/hr', () {
      final entries = [
        _entry(minutes: 20, glucose: 25, fructose: 0),
        _entry(minutes: 40, glucose: 25, fructose: 0),
        _entry(minutes: 60, glucose: 25, fructose: 0),
      ];

      final warnings = _validateSlots(entries, profile, Duration(hours: 1));
      final warning = warnings.singleWhere(
        (w) => w.code == WarningCode.singleSourceOverload,
      );
      expect(warning.severity, Severity.critical);
      expect(warning.title, 'Single-source carbs above limit');
      expect(warning.detail, contains('75 g of glucose and no fructose'));
    });

    test('critical: caffeine >400mg', () {
      // cumulativeCaffeine must be the running total, not per-entry value.
      // 3 x 150mg = 450mg cumulative, which exceeds the 400mg threshold.
      final entries = [
        _entry(minutes: 20, caffeine: 150),
        AllocationSlot(
          timeMark: Duration(minutes: 40),
          carbsGlucose: 20,
          carbsFructose: 10,
          carbsTotal: 30,
          cumulativeCaffeine: 300,
          waterMl: 0,
        ),
        AllocationSlot(
          timeMark: Duration(minutes: 60),
          carbsGlucose: 20,
          carbsFructose: 10,
          carbsTotal: 30,
          cumulativeCaffeine: 450,
          waterMl: 0,
        ),
      ];

      final warnings = _validateSlots(entries, profile, Duration(hours: 1));
      final warning = warnings.singleWhere(
        (w) => w.code == WarningCode.caffeineCeiling,
      );
      expect(warning.severity, Severity.critical);
      expect(warning.title, 'Caffeine limit exceeded');
      expect(warning.detail, 'The plan totals 450 mg, above the 400 mg limit.');
    });

    test('critical: caffeine exceeds 6mg/kg body weight', () {
      // 60kg athlete, 370mg caffeine = 6.17mg/kg (above 6mg/kg threshold)
      // 370mg is under the absolute 400mg limit, so only per-kg check fires
      final lightProfile = AthleteProfile(
        gutToleranceGPerHr: 60.0,
        unitSystem: UnitSystem.metric,
        bodyWeightKg: 60.0,
      );
      final entries = [
        _entry(minutes: 20),
        AllocationSlot(
          timeMark: Duration(minutes: 40),
          carbsGlucose: 20,
          carbsFructose: 10,
          carbsTotal: 30,
          cumulativeCaffeine: 200,
          waterMl: 0,
        ),
        AllocationSlot(
          timeMark: Duration(minutes: 60),
          carbsGlucose: 20,
          carbsFructose: 10,
          carbsTotal: 30,
          cumulativeCaffeine: 370,
          waterMl: 0,
        ),
      ];

      final warnings = _validateSlots(
        entries,
        lightProfile,
        Duration(hours: 1),
      );
      final warning = warnings.singleWhere(
        (w) => w.code == WarningCode.caffeineCeiling,
      );
      expect(warning.severity, Severity.critical);
      expect(warning.title, 'Caffeine limit exceeded');
      expect(
        warning.detail,
        'The plan totals 370 mg (6.2 mg/kg), above the 6 mg/kg limit.',
      );
    });

    test('advisory: gap >30 min with no fuel', () {
      final entries = [
        _entry(minutes: 20, glucose: 15, fructose: 5),
        // 40-min gap with nothing
        _entry(minutes: 60, glucose: 15, fructose: 5),
      ];

      final warnings = _validateSlots(entries, profile, Duration(hours: 1));
      final warning = warnings.singleWhere(
        (w) => w.code == WarningCode.fuelingGap,
      );
      expect(warning.severity, Severity.advisory);
      expect(warning.title, 'Long gap before fueling');
      expect(warning.detail, contains('40-minute gap before intake at 01:00'));
    });

    test('advisory: glucose:fructose ratio outside range', () {
      // The fructose-to-glucose share is below 0.5 even with dual-source carbs.
      final entries = [
        _entry(minutes: 20, glucose: 30, fructose: 2),
        _entry(minutes: 40, glucose: 30, fructose: 2),
        _entry(minutes: 60, glucose: 30, fructose: 2),
      ];

      final warnings = _validateSlots(entries, profile, Duration(hours: 1));
      final warning = _ratioWarnings(warnings).single;
      expect(warning.code, WarningCode.lowGlucoseFructoseRatio);
      expect(warning.severity, Severity.advisory);
      expect(warning.title, 'Carb source ratio out of range');
      expect(warning.detail, contains('1:0.07 in the hour starting at 00:00'));
    });

    test('no ratio warning at lower bound G:F = 0.5', () {
      // 60g/hr split as 40g glucose + 20g fructose → ratio = 0.5 (boundary)
      // Above 50g/hr threshold so the ratio check engages.
      final highGutProfile = AthleteProfile(
        gutToleranceGPerHr: 90.0,
        unitSystem: UnitSystem.metric,
        bodyWeightKg: 70.0,
      );
      final entries = [
        _entry(minutes: 20, glucose: 14, fructose: 7),
        _entry(minutes: 40, glucose: 14, fructose: 7),
        _entry(minutes: 60, glucose: 12, fructose: 6),
      ];

      final warnings = _validateSlots(
        entries,
        highGutProfile,
        Duration(hours: 1),
      );
      expect(_ratioWarnings(warnings), isEmpty);
    });

    test('advisory: ratio below new lower bound (G:F = 0.45)', () {
      // 58g/hr split: 40g glucose + 18g fructose → ratio ≈ 0.45 (below 0.5)
      final highGutProfile = AthleteProfile(
        gutToleranceGPerHr: 90.0,
        unitSystem: UnitSystem.metric,
        bodyWeightKg: 70.0,
      );
      final entries = [
        _entry(minutes: 20, glucose: 14, fructose: 6),
        _entry(minutes: 40, glucose: 14, fructose: 6),
        _entry(minutes: 60, glucose: 12, fructose: 6),
      ];

      final warnings = _validateSlots(
        entries,
        highGutProfile,
        Duration(hours: 1),
      );
      final warning = _ratioWarnings(warnings).single;
      expect(warning.code, WarningCode.lowGlucoseFructoseRatio);
      expect(warning.severity, Severity.advisory);
      expect(warning.detail, contains('1:0.45'));
    });

    test('no ratio warning at G:F = 0.7 (mid-range)', () {
      // 51g/hr: 30g glucose + 21g fructose → ratio = 0.7
      final highGutProfile = AthleteProfile(
        gutToleranceGPerHr: 90.0,
        unitSystem: UnitSystem.metric,
        bodyWeightKg: 70.0,
      );
      final entries = [
        _entry(minutes: 20, glucose: 10, fructose: 7),
        _entry(minutes: 40, glucose: 10, fructose: 7),
        _entry(minutes: 60, glucose: 10, fructose: 7),
      ];

      final warnings = _validateSlots(
        entries,
        highGutProfile,
        Duration(hours: 1),
      );
      expect(_ratioWarnings(warnings), isEmpty);
    });

    test('no ratio warning at upper bound G:F = 1.0', () {
      // 60g/hr: 30g glucose + 30g fructose → ratio = 1.0 (boundary)
      final highGutProfile = AthleteProfile(
        gutToleranceGPerHr: 90.0,
        unitSystem: UnitSystem.metric,
        bodyWeightKg: 70.0,
      );
      final entries = [
        _entry(minutes: 20, glucose: 10, fructose: 10),
        _entry(minutes: 40, glucose: 10, fructose: 10),
        _entry(minutes: 60, glucose: 10, fructose: 10),
      ];

      final warnings = _validateSlots(
        entries,
        highGutProfile,
        Duration(hours: 1),
      );
      expect(_ratioWarnings(warnings), isEmpty);
    });

    test('advisory: ratio above upper bound (G:F = 1.05)', () {
      // 51.25g/hr: 25g glucose + 26.25g fructose → ratio = 1.05 (above 1.0)
      final highGutProfile = AthleteProfile(
        gutToleranceGPerHr: 90.0,
        unitSystem: UnitSystem.metric,
        bodyWeightKg: 70.0,
      );
      final entries = [
        _entry(minutes: 20, glucose: 8.33, fructose: 8.75),
        _entry(minutes: 40, glucose: 8.33, fructose: 8.75),
        _entry(minutes: 60, glucose: 8.34, fructose: 8.75),
      ];

      final warnings = _validateSlots(
        entries,
        highGutProfile,
        Duration(hours: 1),
      );
      final warning = _ratioWarnings(warnings).single;
      expect(warning.code, WarningCode.highGlucoseFructoseRatio);
      expect(warning.severity, Severity.advisory);
      expect(warning.title, 'Carb source ratio out of range');
      expect(warning.detail, contains('1:1.05'));
    });

    test('no ratio warning when glucose is zero (divide-by-zero guard)', () {
      // Pure fructose above threshold; ratio check requires both > 0.
      final highGutProfile = AthleteProfile(
        gutToleranceGPerHr: 90.0,
        unitSystem: UnitSystem.metric,
        bodyWeightKg: 70.0,
      );
      final entries = [
        _entry(minutes: 20, glucose: 0, fructose: 20),
        _entry(minutes: 40, glucose: 0, fructose: 20),
        _entry(minutes: 60, glucose: 0, fructose: 20),
      ];

      final warnings = _validateSlots(
        entries,
        highGutProfile,
        Duration(hours: 1),
      );
      expect(_ratioWarnings(warnings), isEmpty);
    });

    test('advisory: significant carb drop in second half', () {
      // First half: 3 entries x 30g = 90g; second half: 3 entries x 10g = 30g
      // 30g < 90g * 0.8 = 72g → should warn
      final entries = [
        _entry(minutes: 20, glucose: 20, fructose: 10),
        _entry(minutes: 40, glucose: 20, fructose: 10),
        _entry(minutes: 60, glucose: 20, fructose: 10),
        _entry(minutes: 80, glucose: 6, fructose: 4),
        _entry(minutes: 100, glucose: 6, fructose: 4),
        _entry(minutes: 120, glucose: 6, fructose: 4),
      ];

      final warnings = _validateSlots(entries, profile, Duration(hours: 2));
      final warning = warnings.singleWhere(
        (w) => w.code == WarningCode.carbDrop,
      );
      expect(warning.severity, Severity.advisory);
      expect(warning.title, 'Carbs drop in the second half');
      expect(
        warning.detail,
        contains('90 g in the first half and 30 g in the second'),
      );
    });

    test('no carb drop warning when distribution is even', () {
      final entries = [
        _entry(minutes: 20, glucose: 20, fructose: 10),
        _entry(minutes: 40, glucose: 20, fructose: 10),
        _entry(minutes: 60, glucose: 20, fructose: 10),
        _entry(minutes: 80, glucose: 20, fructose: 10),
        _entry(minutes: 100, glucose: 20, fructose: 10),
        _entry(minutes: 120, glucose: 20, fructose: 10),
      ];

      final warnings = _validateSlots(entries, profile, Duration(hours: 2));
      expect(
        warnings.map((w) => w.code),
        isNot(contains(WarningCode.carbDrop)),
      );
    });

    test('empty plan produces no warnings', () {
      final warnings = _validateSlots([], profile, Duration(hours: 2));
      expect(warnings, isEmpty);
    });
  });

  group('validateAidStationDefinitions', () {
    test(
      'emits critical with station index when aid station has no time and no distance',
      () {
        final cfg = RaceConfig(
          name: 'X',
          duration: const Duration(hours: 4),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 20,
          targetCarbsGPerHr: 80,
          strategy: Strategy.steady,
          selectedProducts: [],
          aidStations: [
            const AidStation(timeMinutes: 60),
            const AidStation(), // broken — gets index #2
          ],
        );
        final warning = validateAidStationDefinitions(cfg).single;
        expect(warning.severity, Severity.critical);
        expect(warning.code, WarningCode.aidStationUndefined);
        expect(warning.title, 'Aid station location missing');
        expect(warning.detail, 'Set a time or distance for aid station #2.');
        expect(warning.context, containsPair('stationNumber', 2));
      },
    );

    test('emits advisory when distance set without total race distance', () {
      final cfg = RaceConfig(
        name: 'X',
        duration: const Duration(hours: 4),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        selectedProducts: [],
        aidStations: [const AidStation(distanceKm: 30)],
      );
      final warning = validateAidStationDefinitions(cfg).single;
      expect(warning.severity, Severity.advisory);
      expect(warning.code, WarningCode.aidStationRaceDistanceMissing);
      expect(warning.title, 'Aid station needs the race distance');
      expect(warning.detail, contains('aid station #1 at 30 km'));
    });

    test('emits critical when timeMinutes is negative', () {
      final cfg = RaceConfig(
        name: 'X',
        duration: const Duration(hours: 4),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        selectedProducts: [],
        aidStations: [const AidStation(timeMinutes: -5)],
      );
      final warning = validateAidStationDefinitions(cfg).single;
      expect(warning.severity, Severity.critical);
      expect(warning.code, WarningCode.aidStationTimeOutOfRange);
      expect(warning.title, 'Aid station time out of range');
      expect(warning.detail, contains('Aid station #1 is set to -5 min'));
    });

    test('emits critical when distanceKm is negative', () {
      final cfg = RaceConfig(
        name: 'X',
        duration: const Duration(hours: 4),
        distanceKm: 90,
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        selectedProducts: [],
        aidStations: [const AidStation(distanceKm: -1)],
      );
      final warning = validateAidStationDefinitions(cfg).single;
      expect(warning.severity, Severity.critical);
      expect(warning.code, WarningCode.aidStationDistanceOutOfRange);
      expect(warning.title, 'Aid station distance out of range');
      expect(warning.detail, contains('Aid station #1 is set to -1 km'));
    });

    test('emits critical when timeMinutes exceeds race duration', () {
      final cfg = RaceConfig(
        name: 'X',
        duration: const Duration(hours: 2), // 120 min
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        selectedProducts: [],
        aidStations: [const AidStation(timeMinutes: 200)],
      );
      final warning = validateAidStationDefinitions(cfg).single;
      expect(warning.severity, Severity.critical);
      expect(warning.code, WarningCode.aidStationTimeOutOfRange);
      expect(
        warning.detail,
        'Aid station #1 at minute 200 is beyond race duration (120 min).',
      );
    });

    test('emits critical when distanceKm exceeds total race distance', () {
      final cfg = RaceConfig(
        name: 'X',
        duration: const Duration(hours: 4),
        distanceKm: 90,
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        selectedProducts: [],
        aidStations: [const AidStation(distanceKm: 90.5)],
      );
      final warning = validateAidStationDefinitions(cfg).single;
      expect(warning.severity, Severity.critical);
      expect(warning.code, WarningCode.aidStationDistanceOutOfRange);
      expect(
        warning.detail,
        'Aid station #1 at 90.5 km is beyond the race distance (90 km).',
      );
    });

    test('multi-station aggregation includes index in each detail', () {
      final cfg = RaceConfig(
        name: 'X',
        duration: const Duration(hours: 4),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        selectedProducts: [],
        aidStations: [
          const AidStation(), // #1 critical
          const AidStation(distanceKm: 30), // #2 advisory
          const AidStation(timeMinutes: 90), // #3 ok
        ],
      );
      final warnings = validateAidStationDefinitions(cfg);
      expect(warnings, hasLength(2));
      expect(warnings.map((w) => w.context?['stationNumber']), [1, 2]);
    });

    test('no warning when distance + total are both set', () {
      final cfg = RaceConfig(
        name: 'X',
        duration: const Duration(hours: 4),
        distanceKm: 90,
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        selectedProducts: [],
        aidStations: [const AidStation(distanceKm: 30)],
      );
      expect(validateAidStationDefinitions(cfg), isEmpty);
    });

    test(
      'no warning when timeMinutes is set (regardless of distance fields)',
      () {
        final cfg = RaceConfig(
          name: 'X',
          duration: const Duration(hours: 4),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 20,
          targetCarbsGPerHr: 80,
          strategy: Strategy.steady,
          selectedProducts: [],
          aidStations: [const AidStation(timeMinutes: 90)],
        );
        expect(validateAidStationDefinitions(cfg), isEmpty);
      },
    );

    test('returns empty list when aidStations is empty', () {
      final cfg = RaceConfig(
        name: 'X',
        duration: const Duration(hours: 4),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 80,
        strategy: Strategy.steady,
        selectedProducts: [],
        aidStations: [],
      );
      expect(validateAidStationDefinitions(cfg), isEmpty);
    });
  });
}
