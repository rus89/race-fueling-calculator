// ABOUTME: Renders the plan summary block and grouped warnings section below the plan table.
// ABOUTME: Engine stores ratio as fructose/glucose, so '1:${ratio}' reads as glucose:fructose.
import 'package:race_fueling_core/core.dart';
import 'color.dart';

String formatSummaryBlock(FuelingPlan plan, {required bool useColor}) {
  final buf = StringBuffer();
  final s = plan.summary;

  buf.writeln('');
  buf.writeln(
    useColor ? bold('═══ SUMMARY ═══', enabled: true) : '=== SUMMARY ===',
  );
  buf.writeln('Total carbs:      ${s.totalCarbs.toStringAsFixed(0)}g');
  buf.writeln('Average:          ${s.averageGPerHr.toStringAsFixed(1)}g/hr');
  final peak = CarbSample.peakOf(plan.carbCurve);
  if (peak != null) {
    buf.writeln(
      'Peak rolling:     ${formatCarbRate(peak.rollingGPerHr)}g/hr at ${formatElapsedClock(peak.time)}',
    );
  }
  buf.writeln('Total caffeine:   ${s.totalCaffeineMg.toStringAsFixed(0)}mg');
  buf.writeln(
    'G:F ratio:        1:${s.glucoseFructoseRatio.toStringAsFixed(2)}',
  );
  buf.writeln('Total water:      ${s.totalWaterMl.toStringAsFixed(0)}ml');

  if (s.environmentalNotes.isNotEmpty) {
    buf.writeln('');
    for (final note in s.environmentalNotes) {
      buf.writeln(dim('  $note', enabled: useColor));
    }
  }

  if (plan.warnings.isNotEmpty) {
    buf.writeln('');
    buf.writeln(
      useColor ? bold('═══ WARNINGS ═══', enabled: true) : '=== WARNINGS ===',
    );

    for (final severity in Severity.values) {
      final warnings = plan.warnings.where((w) => w.severity == severity);
      if (warnings.isEmpty) continue;

      final color = switch (severity) {
        Severity.critical => red,
        Severity.advisory => yellow,
      };
      buf.writeln(color('${severity.name.toUpperCase()}:', enabled: useColor));
      for (final warning in warnings) {
        buf.writeln(color('  • ${warning.title}', enabled: useColor));
        if (warning.detail.isNotEmpty) buf.writeln('    ${warning.detail}');
      }
    }
  }

  return buf.toString();
}
