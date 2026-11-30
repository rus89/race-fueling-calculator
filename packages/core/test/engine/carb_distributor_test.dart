// ABOUTME: Tests for carb distribution across timeline slots for all strategy modes.
// ABOUTME: Verifies steady, front-load, back-load, and custom curve distributions.
import 'package:test/test.dart';
import 'package:race_fueling_core/src/engine/carb_distributor.dart';
import 'package:race_fueling_core/src/engine/timeline_builder.dart';
import 'package:race_fueling_core/src/models/race_config.dart';
import 'package:race_fueling_core/src/models/warning.dart';

void main() {
  group('distributeCarbs — steady', () {
    test('60g/hr with 20-min intervals gives 20g per slot', () {
      final slots = [
        TimeSlot(timeMark: Duration(minutes: 20)),
        TimeSlot(timeMark: Duration(minutes: 40)),
        TimeSlot(timeMark: Duration(minutes: 60)),
      ];
      final config = RaceConfig(
        name: 'Test',
        duration: Duration(hours: 1),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [],
      );

      final targets = distributeCarbs(slots, config, config.targetCarbsGPerHr);

      expect(targets.length, 3);
      expect(targets[0], closeTo(20.0, 0.1));
      expect(targets[1], closeTo(20.0, 0.1));
      expect(targets[2], closeTo(20.0, 0.1));
    });

    test('handles uneven intervals correctly', () {
      // Slots at 20, 40, 45 (aid station), 60 — gaps are 20, 20, 5, 15 minutes
      final slots = [
        TimeSlot(timeMark: Duration(minutes: 20)),
        TimeSlot(timeMark: Duration(minutes: 40)),
        TimeSlot(timeMark: Duration(minutes: 45), isAidStation: true),
        TimeSlot(timeMark: Duration(minutes: 60)),
      ];
      final config = RaceConfig(
        name: 'Test',
        duration: Duration(hours: 1),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [],
      );

      final targets = distributeCarbs(slots, config, config.targetCarbsGPerHr);

      // Each slot's target is proportional to its time gap
      expect(targets[0], closeTo(20.0, 0.1)); // 20min gap
      expect(targets[1], closeTo(20.0, 0.1)); // 20min gap
      expect(targets[2], closeTo(5.0, 0.1)); // 5min gap
      expect(targets[3], closeTo(15.0, 0.1)); // 15min gap
    });
  });

  group('distributeCarbs — front-load', () {
    test('first third gets ~110%, last third gets ~90%', () {
      final slots = List.generate(
        9,
        (i) => TimeSlot(timeMark: Duration(minutes: (i + 1) * 20)),
      );
      final config = RaceConfig(
        name: 'Test',
        duration: Duration(hours: 3),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.frontLoad,
        selectedProducts: [],
      );

      final targets = distributeCarbs(slots, config, config.targetCarbsGPerHr);

      // First third (slots 0-2): ~22g each (20*1.1)
      expect(targets[0], closeTo(22.0, 0.5));
      // Last third (slots 6-8): ~18g each (20*0.9)
      expect(targets[8], closeTo(18.0, 0.5));
    });
  });

  group('distributeCarbs — back-load', () {
    test('first third gets ~90%, last third gets ~110%', () {
      final slots = List.generate(
        9,
        (i) => TimeSlot(timeMark: Duration(minutes: (i + 1) * 20)),
      );
      final config = RaceConfig(
        name: 'Test',
        duration: Duration(hours: 3),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 20,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.backLoad,
        selectedProducts: [],
      );

      final targets = distributeCarbs(slots, config, config.targetCarbsGPerHr);

      // First third (slots 0-2): ~18g each (20*0.9)
      expect(targets[0], closeTo(18.0, 0.5));
      // Last third (slots 6-8): ~22g each (20*1.1)
      expect(targets[8], closeTo(22.0, 0.5));
    });
  });

  group('distributeCarbs — custom', () {
    test('applies custom curve segments', () {
      final slots = [
        TimeSlot(timeMark: Duration(minutes: 30)),
        TimeSlot(timeMark: Duration(minutes: 60)),
        TimeSlot(timeMark: Duration(minutes: 90)),
        TimeSlot(timeMark: Duration(minutes: 120)),
      ];
      final config = RaceConfig(
        name: 'Test',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 30,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.custom,
        selectedProducts: [],
        customCurve: [
          CurveSegment(durationMinutes: 60, targetGPerHr: 80.0),
          CurveSegment(durationMinutes: 60, targetGPerHr: 40.0),
        ],
      );

      final targets = distributeCarbs(slots, config, config.targetCarbsGPerHr);

      // First 60 min: 80g/hr -> 40g per 30min slot
      expect(targets[0], closeTo(40.0, 0.5));
      expect(targets[1], closeTo(40.0, 0.5));
      // Last 60 min: 40g/hr -> 20g per 30min slot
      expect(targets[2], closeTo(20.0, 0.5));
      expect(targets[3], closeTo(20.0, 0.5));
    });
  });

  group('detectCustomCurveCoverageWarning', () {
    test('returns null when curve covers full duration', () {
      final config = RaceConfig(
        name: 'Test',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 30,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.custom,
        selectedProducts: [],
        customCurve: [
          CurveSegment(durationMinutes: 60, targetGPerHr: 80.0),
          CurveSegment(durationMinutes: 60, targetGPerHr: 40.0),
        ],
      );

      final warning = detectCustomCurveCoverageWarning(
        config,
        config.targetCarbsGPerHr,
      );

      expect(warning, isNull);
    });

    test('returns advisory when curve covers only first half', () {
      // Race is 120 min; curve covers only first 60 min.
      final config = RaceConfig(
        name: 'Test',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 30,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.custom,
        selectedProducts: [],
        customCurve: [CurveSegment(durationMinutes: 60, targetGPerHr: 80.0)],
      );

      final warning = detectCustomCurveCoverageWarning(
        config,
        config.targetCarbsGPerHr,
      );

      expect(warning, isNotNull);
      expect(warning!.severity, Severity.advisory);
      expect(warning.code, WarningCode.customCurveIncomplete);
      expect(warning.title, 'Custom carb curve ends early');
      expect(
        warning.detail,
        'The curve covers 60 of 120 minutes. The base rate of 60 g/hr '
        'applies for the final 60 minutes.',
      );
    });

    test(
      'returns advisory when total curve duration is less than race even with multiple segments',
      () {
        // Race is 180 min; curve covers 60 + 30 = 90 min.
        final config = RaceConfig(
          name: 'Test',
          duration: Duration(hours: 3),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 30,
          targetCarbsGPerHr: 70.0,
          strategy: Strategy.custom,
          selectedProducts: [],
          customCurve: [
            CurveSegment(durationMinutes: 60, targetGPerHr: 90.0),
            CurveSegment(durationMinutes: 30, targetGPerHr: 50.0),
          ],
        );

        final warning = detectCustomCurveCoverageWarning(
          config,
          config.targetCarbsGPerHr,
        );

        expect(warning, isNotNull);
        expect(warning!.severity, Severity.advisory);
        expect(warning.code, WarningCode.customCurveIncomplete);
        expect(warning.detail, contains('90 of 180 minutes'));
        expect(warning.detail, contains('the final 90 minutes'));
      },
    );

    test(
      'returns advisory with full-fallback wording when curve list is empty',
      () {
        final config = RaceConfig(
          name: 'Test',
          duration: Duration(hours: 1),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 20,
          targetCarbsGPerHr: 60.0,
          strategy: Strategy.custom,
          selectedProducts: [],
          customCurve: [],
        );

        final warning = detectCustomCurveCoverageWarning(
          config,
          config.targetCarbsGPerHr,
        );

        expect(warning, isNotNull);
        expect(warning!.severity, Severity.advisory);
        expect(warning.code, WarningCode.customCurveIncomplete);
        expect(warning.detail, contains('0 of 60 minutes'));
      },
    );

    test('returns null when strategy is not custom', () {
      final config = RaceConfig(
        name: 'Test',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 30,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.steady,
        selectedProducts: [],
      );

      final warning = detectCustomCurveCoverageWarning(
        config,
        config.targetCarbsGPerHr,
      );

      expect(warning, isNull);
    });

    test(
      'returns advisory when customCurve is null (treated as zero coverage)',
      () {
        // Edge: strategy=custom but curve is null. The distributor falls back
        // entirely; surface the same advisory as an empty list.
        final config = RaceConfig(
          name: 'Test',
          duration: Duration(hours: 1),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 20,
          targetCarbsGPerHr: 60.0,
          strategy: Strategy.custom,
          selectedProducts: [],
          customCurve: null,
        );

        final warning = detectCustomCurveCoverageWarning(
          config,
          config.targetCarbsGPerHr,
        );

        expect(warning, isNotNull);
        expect(warning!.severity, Severity.advisory);
        expect(warning.code, WarningCode.customCurveIncomplete);
        expect(warning.detail, contains('0 of 60 minutes'));
      },
    );
  });

  group('distributeCarbs — custom fallback behavior', () {
    test('falls back to base rate for slots beyond curve coverage', () {
      // Curve covers first 60 min only; slots at 90 and 120 should fall back.
      final slots = [
        TimeSlot(timeMark: Duration(minutes: 30)),
        TimeSlot(timeMark: Duration(minutes: 60)),
        TimeSlot(timeMark: Duration(minutes: 90)),
        TimeSlot(timeMark: Duration(minutes: 120)),
      ];
      final config = RaceConfig(
        name: 'Test',
        duration: Duration(hours: 2),
        timelineMode: TimelineMode.timeBased,
        intervalMinutes: 30,
        targetCarbsGPerHr: 60.0,
        strategy: Strategy.custom,
        selectedProducts: [],
        customCurve: [CurveSegment(durationMinutes: 60, targetGPerHr: 80.0)],
      );

      final targets = distributeCarbs(slots, config, config.targetCarbsGPerHr);

      // First 60 min: 80g/hr -> 40g per 30min slot
      expect(targets[0], closeTo(40.0, 0.5));
      expect(targets[1], closeTo(40.0, 0.5));
      // Beyond curve: base 60g/hr -> 30g per 30min slot
      expect(targets[2], closeTo(30.0, 0.5));
      expect(targets[3], closeTo(30.0, 0.5));
    });
  });
}
