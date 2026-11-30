// ABOUTME: Tests for summary block and warnings section with explicit useColor contract.
// ABOUTME: Covers full output, empty notes/warnings, severity-only variants, and ANSI stripping.
import 'package:test/test.dart';
import 'package:race_fueling_cli/src/formatting/summary_block.dart';
import 'package:race_fueling_core/core.dart';

void main() {
  final criticalWarning = Warning(
    severity: Severity.critical,
    code: WarningCode.gutToleranceExceeded,
    title: 'Gut tolerance exceeded',
    detail: 'Peak 102 g/hr at 03:15 exceeds the 86.25 g/hr threshold.',
  );
  final advisoryWarning = Warning(
    severity: Severity.advisory,
    code: WarningCode.fuelingGap,
    title: 'Long gap before fueling',
    detail: 'Last intake was 40 minutes ago — consider fueling more often.',
  );

  final testConfig = RaceConfig(
    name: 'Test Race',
    duration: Duration(hours: 3),
    timelineMode: TimelineMode.timeBased,
    intervalMinutes: 20,
    targetCarbsGPerHr: 80.0,
    strategy: Strategy.steady,
    selectedProducts: [],
  );

  FuelingPlan buildPlan({
    List<String> environmentalNotes = const [],
    List<Warning> warnings = const [],
    List<CarbSample> carbCurve = const [],
    double glucoseFructoseRatio = 0.80,
  }) {
    return FuelingPlan(
      raceConfig: testConfig,
      carbCurve: carbCurve,
      summary: PlanSummary(
        totalCarbs: 240.0,
        averageGPerHr: 80.0,
        totalCaffeineMg: 200.0,
        glucoseFructoseRatio: glucoseFructoseRatio,
        totalWaterMl: 1200.0,
        environmentalNotes: environmentalNotes,
      ),
      warnings: warnings,
    );
  }

  test('reports the shared peak rate and earliest time without a warning', () {
    final plan = buildPlan(
      carbCurve: [
        CarbSample(time: const Duration(minutes: 45), rollingGPerHr: 71.25),
        CarbSample(time: const Duration(minutes: 60), rollingGPerHr: 71.25),
      ],
    );
    final output = formatSummaryBlock(plan, useColor: false);
    expect(output, contains('Peak rolling:     71.25g/hr at 00:45'));
    expect(output, isNot(contains('WARNINGS')));
  });

  test('omits peak rolling row when the curve is empty', () {
    expect(
      formatSummaryBlock(buildPlan(), useColor: false),
      isNot(contains('Peak rolling:')),
    );
  });

  group('formatSummaryBlock — full populated', () {
    test('includes all summary fields and warning sections', () {
      final plan = buildPlan(
        environmentalNotes: ['Altitude adjustment: +7%'],
        warnings: [advisoryWarning, criticalWarning],
      );

      final output = formatSummaryBlock(plan, useColor: false);

      expect(output, contains('=== SUMMARY ==='));
      expect(output, contains('240'));
      expect(output, contains('80'));
      expect(output, contains('200'));
      expect(output, contains('1200'));
      expect(output, contains('Altitude'));
      expect(
        output,
        contains(
          '=== WARNINGS ===\n'
          'CRITICAL:\n  • ${criticalWarning.title}\n    ${criticalWarning.detail}\n'
          'ADVISORY:\n  • ${advisoryWarning.title}\n    ${advisoryWarning.detail}\n',
        ),
      );
    });
  });

  group('formatSummaryBlock — G:F ratio label format', () {
    test('renders "G:F ratio:        1:0.80" with two-decimal formatting', () {
      final plan = buildPlan(glucoseFructoseRatio: 0.80);
      final output = formatSummaryBlock(plan, useColor: false);
      expect(output, contains('G:F ratio:        1:0.80'));
    });
  });

  group('formatSummaryBlock — empty environmentalNotes', () {
    test('does not emit a blank line before the (absent) notes section', () {
      final plan = buildPlan(); // empty notes, no warnings
      final output = formatSummaryBlock(plan, useColor: false);

      expect(output, isNot(contains('Altitude')));
      // Header → totals → no extra trailing blank line before EOF.
      final lines = output.split('\n');
      // Remove the final empty string from the trailing newline.
      final trimmed = lines.last.isEmpty
          ? lines.sublist(0, lines.length - 1)
          : lines;
      expect(trimmed.last.trim(), isNotEmpty);
    });
  });

  group('formatSummaryBlock — empty warnings', () {
    test('does not emit WARNINGS header when both lists are empty', () {
      final plan = buildPlan();
      final output = formatSummaryBlock(plan, useColor: false);
      expect(output, isNot(contains('WARNINGS')));
      expect(output, isNot(contains('CRITICAL')));
      expect(output, isNot(contains('ADVISORY')));
    });
  });

  group('formatSummaryBlock — severity-only variants', () {
    test('only critical: emits CRITICAL block, no ADVISORY block', () {
      final plan = buildPlan(warnings: [criticalWarning]);
      final output = formatSummaryBlock(plan, useColor: false);
      expect(output, contains('CRITICAL'));
      expect(output, isNot(contains('ADVISORY')));
    });

    test('only advisory: emits ADVISORY block, no CRITICAL block', () {
      final plan = buildPlan(warnings: [advisoryWarning]);
      final output = formatSummaryBlock(plan, useColor: false);
      expect(output, contains('ADVISORY'));
      expect(output, isNot(contains('CRITICAL')));
    });
  });

  group('formatSummaryBlock — color contract', () {
    test('useColor: false output contains zero ANSI escapes', () {
      final plan = buildPlan(
        environmentalNotes: ['Heat advisory'],
        warnings: [criticalWarning],
      );
      final output = formatSummaryBlock(plan, useColor: false);
      expect(output.contains('\x1B'), isFalse);
    });

    test('useColor: true emits red for critical and yellow for advisory', () {
      final plan = buildPlan(warnings: [criticalWarning, advisoryWarning]);
      final output = formatSummaryBlock(plan, useColor: true);
      expect(output, contains('\x1B[31m'), reason: 'red for critical');
      expect(output, contains('\x1B[33m'), reason: 'yellow for advisory');
    });
  });
}
