// ABOUTME: Validates a generated fueling plan and aid-station definitions
// ABOUTME: against the race config; produces critical and advisory warnings.
import '../formatting/fueling_readout.dart';
import '../models/athlete_profile.dart';
import '../models/carb_sample.dart';
import '../models/fueling_plan.dart';
import '../models/race_config.dart';
import '../models/warning.dart';
import 'carb_curve.dart';

List<Warning> validatePlan(
  List<PlanEntry> entries,
  AthleteProfile profile,
  Duration raceDuration, {
  List<CarbSample>? carbCurve,
}) {
  final warnings = <Warning>[];

  final gutWarning = _checkGutTolerance(
    carbCurve ?? buildCarbCurve(entries, raceDuration),
    profile,
  );
  if (gutWarning != null) warnings.add(gutWarning);
  warnings.addAll(_checkSingleSource(entries, raceDuration));
  warnings.addAll(_checkCaffeine(entries, profile));
  warnings.addAll(_checkGaps(entries));
  warnings.addAll(_checkRatio(entries, raceDuration));
  warnings.addAll(_checkCarbDrop(entries, raceDuration));

  return warnings;
}

/// Validates aid station definitions against the race configuration.
///
/// Emits:
/// - **critical** when a station has neither `timeMinutes` nor `distanceKm`
///   (cannot be placed on the timeline).
/// - **critical** when `timeMinutes` is negative or beyond `config.duration`.
/// - **critical** when `distanceKm` is negative or beyond `config.distanceKm`.
/// - **advisory** when a station uses `distanceKm` but the race has no
///   `distanceKm` set (the projection would return null, dropping the
///   station silently).
List<Warning> validateAidStationDefinitions(RaceConfig config) {
  final out = <Warning>[];
  final raceMinutes = config.duration.inMinutes;
  final raceKm = config.distanceKm;
  for (var i = 0; i < config.aidStations.length; i++) {
    final s = config.aidStations[i];
    final n = i + 1;
    if (s.timeMinutes == null && s.distanceKm == null) {
      out.add(
        Warning(
          severity: Severity.critical,
          code: WarningCode.aidStationUndefined,
          title: 'Aid station location missing',
          detail: 'Set a time or distance for aid station #$n.',
          context: {'stationNumber': n},
        ),
      );
      continue;
    }
    final t = s.timeMinutes;
    if (t != null) {
      if (t < 0) {
        out.add(
          Warning(
            severity: Severity.critical,
            code: WarningCode.aidStationTimeOutOfRange,
            title: 'Aid station time out of range',
            detail: 'Aid station #$n is set to $t min, before the race start.',
            context: {'stationNumber': n, 'timeMinutes': t},
          ),
        );
      } else if (t > raceMinutes) {
        out.add(
          Warning(
            severity: Severity.critical,
            code: WarningCode.aidStationTimeOutOfRange,
            title: 'Aid station time out of range',
            detail:
                'Aid station #$n at minute $t is beyond race duration '
                '($raceMinutes min).',
            context: {
              'stationNumber': n,
              'timeMinutes': t,
              'raceMinutes': raceMinutes,
            },
          ),
        );
      }
    }
    final km = s.distanceKm;
    if (km != null) {
      if (km < 0) {
        out.add(
          Warning(
            severity: Severity.critical,
            code: WarningCode.aidStationDistanceOutOfRange,
            title: 'Aid station distance out of range',
            detail:
                'Aid station #$n is set to ${_formatDistanceKm(km)} km, '
                'before the race start.',
            context: {'stationNumber': n, 'distanceKm': km},
          ),
        );
      } else if (raceKm != null && km > raceKm) {
        out.add(
          Warning(
            severity: Severity.critical,
            code: WarningCode.aidStationDistanceOutOfRange,
            title: 'Aid station distance out of range',
            detail:
                'Aid station #$n at ${_formatDistanceKm(km)} km is beyond '
                'the race distance (${_formatDistanceKm(raceKm)} km).',
            context: {
              'stationNumber': n,
              'distanceKm': km,
              'raceDistanceKm': raceKm,
            },
          ),
        );
      } else if (t == null && raceKm == null) {
        out.add(
          Warning(
            severity: Severity.advisory,
            code: WarningCode.aidStationRaceDistanceMissing,
            title: 'Aid station needs the race distance',
            detail:
                'Set the total race distance to place aid station #$n '
                'at ${_formatDistanceKm(km)} km on the timeline.',
            context: {'stationNumber': n, 'distanceKm': km},
          ),
        );
      }
    }
  }
  return out;
}

String _formatDistanceKm(double km) =>
    km.toString().replaceFirst(RegExp(r'\.0$'), '');

Warning? _checkGutTolerance(
  List<CarbSample> carbCurve,
  AthleteProfile profile,
) {
  final peak = CarbSample.peakOf(carbCurve);
  final threshold = profile.gutWarningThresholdGPerHr;
  if (peak == null || peak.rollingGPerHr <= threshold) return null;

  return Warning(
    severity: Severity.critical,
    code: WarningCode.gutToleranceExceeded,
    title: 'Gut tolerance exceeded',
    detail:
        'Peak ${formatCarbRate(peak.rollingGPerHr)} g/hr '
        'at ${formatElapsedClock(peak.time)} exceeds the '
        '${formatCarbRate(threshold)} g/hr warning threshold '
        '(trained at ${formatCarbRate(profile.gutToleranceGPerHr)} g/hr).',
    context: {
      'peakGPerHr': peak.rollingGPerHr,
      'timeSeconds': peak.time.inSeconds,
      'thresholdGPerHr': threshold,
      'trainedGPerHr': profile.gutToleranceGPerHr,
    },
  );
}

List<Warning> _checkSingleSource(
  List<PlanEntry> entries,
  Duration raceDuration,
) {
  const limitGPerHr = 60;
  final warnings = <Warning>[];
  final totalMin = raceDuration.inMinutes;

  for (var startMin = 0; startMin < totalMin; startMin += 20) {
    final endMin = startMin + 60;
    final hourEntries = entries.where(
      (e) => e.timeMark.inMinutes > startMin && e.timeMark.inMinutes <= endMin,
    );

    final hourGlucose = hourEntries.fold(0.0, (sum, e) => sum + e.carbsGlucose);
    final hourFructose = hourEntries.fold(
      0.0,
      (sum, e) => sum + e.carbsFructose,
    );

    if (hourGlucose > limitGPerHr && hourFructose == 0) {
      final startTime = formatElapsedClock(Duration(minutes: startMin));
      warnings.add(
        Warning(
          severity: Severity.critical,
          code: WarningCode.singleSourceOverload,
          title: 'Single-source carbs above limit',
          detail:
              'The hour starting at $startTime '
              'has ${formatCarbRate(hourGlucose)} g of glucose and no '
              'fructose, above the $limitGPerHr g/hr single-source limit.',
          context: {'startMinute': startMin, 'glucoseGrams': hourGlucose},
        ),
      );
      break;
    }
  }

  return warnings;
}

// TODO(v1.1): caffeine thresholds are one-size-fits-all — 400 mg absolute cap
// and 6 mg/kg with no athlete-level sensitivity override. To fix, add a
// `caffeineSensitivity` field to AthleteProfile (low / normal / high),
// regenerate .g.dart, write a storage migration for existing profiles, and
// gate these thresholds on the field. Tracked in JOURNAL.md KI-9.
List<Warning> _checkCaffeine(List<PlanEntry> entries, AthleteProfile profile) {
  const limitMg = 400;
  const limitMgPerKg = 6;
  final warnings = <Warning>[];
  final totalCaffeine = entries.isEmpty ? 0.0 : entries.last.cumulativeCaffeine;

  if (totalCaffeine > limitMg) {
    warnings.add(
      Warning(
        severity: Severity.critical,
        code: WarningCode.caffeineCeiling,
        title: 'Caffeine limit exceeded',
        detail:
            'The plan totals ${totalCaffeine.toStringAsFixed(0)} mg, '
            'above the $limitMg mg limit.',
        context: {'totalCaffeineMg': totalCaffeine, 'limitMg': limitMg},
      ),
    );
  } else {
    final kg = profile.bodyWeightKg;
    if (kg != null) {
      final mgPerKg = totalCaffeine / kg;
      if (mgPerKg > limitMgPerKg) {
        warnings.add(
          Warning(
            severity: Severity.critical,
            code: WarningCode.caffeineCeiling,
            title: 'Caffeine limit exceeded',
            detail:
                'The plan totals ${totalCaffeine.toStringAsFixed(0)} mg '
                '(${mgPerKg.toStringAsFixed(1)} mg/kg), above the '
                '$limitMgPerKg mg/kg limit.',
            context: {
              'totalCaffeineMg': totalCaffeine,
              'mgPerKg': mgPerKg,
              'limitMgPerKg': limitMgPerKg,
            },
          ),
        );
      }
    }
  }

  return warnings;
}

List<Warning> _checkGaps(List<PlanEntry> entries) {
  final warnings = <Warning>[];
  var prevMin = 0;

  for (final entry in entries) {
    final minute = entry.timeMark.inMinutes;
    final gap = minute - prevMin;

    if (gap > 30 && entry.carbsTotal > 0) {
      warnings.add(
        Warning(
          severity: Severity.advisory,
          code: WarningCode.fuelingGap,
          title: 'Long gap before fueling',
          detail:
              '$gap-minute gap before intake at ${formatElapsedClock(entry.timeMark)}. '
              'Consider more frequent fueling.',
          context: {'timeMinutes': minute, 'gapMinutes': gap},
        ),
      );
    }

    if (entry.carbsTotal > 0) {
      prevMin = minute;
    }
  }

  return warnings;
}

List<Warning> _checkRatio(List<PlanEntry> entries, Duration raceDuration) {
  final warnings = <Warning>[];
  final totalMin = raceDuration.inMinutes;

  for (var startMin = 0; startMin < totalMin; startMin += 20) {
    final endMin = startMin + 60;
    final hourEntries = entries.where(
      (e) => e.timeMark.inMinutes > startMin && e.timeMark.inMinutes <= endMin,
    );

    final hourGlucose = hourEntries.fold(0.0, (sum, e) => sum + e.carbsGlucose);
    final hourFructose = hourEntries.fold(
      0.0,
      (sum, e) => sum + e.carbsFructose,
    );
    final hourCarbs = hourGlucose + hourFructose;

    // Only check ratio if above 50g/hr where dual-source matters
    if (hourCarbs > 50 && hourFructose > 0 && hourGlucose > 0) {
      final ratio = hourFructose / hourGlucose;
      // Acceptable G:F ratio range: [0.5, 1.0] (fructose/glucose).
      // Reference: Jeukendrup AE (2014) "A step towards personalized sports
      // nutrition: carbohydrate intake during exercise" Sports Med
      // 44(Suppl 1):S25-S33. For >60 g/hr targets, multi-transporter
      // co-ingestion (glucose + fructose) at 1:0.8–1:1 is recommended.
      if (ratio < 0.5 || ratio > 1.0) {
        final startTime = formatElapsedClock(Duration(minutes: startMin));
        warnings.add(
          Warning(
            severity: Severity.advisory,
            code: ratio < 0.5
                ? WarningCode.lowGlucoseFructoseRatio
                : WarningCode.highGlucoseFructoseRatio,
            title: 'Carb source ratio out of range',
            detail:
                'The glucose-to-fructose ratio is 1:${ratio.toStringAsFixed(2)} '
                'in the hour starting at $startTime. '
                'The range for this check is 1:0.5 to 1:1.0.',
            context: {'startMinute': startMin, 'fructoseToGlucose': ratio},
          ),
        );
        break; // One warning is enough
      }
    }
  }

  return warnings;
}

// Warns when the second half of the race averages significantly fewer
// carbs than the first half and the strategy is not back-load.
// A >20% drop suggests the plan front-loads by accident, not design.
List<Warning> _checkCarbDrop(List<PlanEntry> entries, Duration raceDuration) {
  final warnings = <Warning>[];
  if (entries.isEmpty) return warnings;

  final halfMin = raceDuration.inMinutes / 2;
  final firstHalf = entries
      .where((e) => e.timeMark.inMinutes <= halfMin)
      .fold(0.0, (sum, e) => sum + e.carbsTotal);
  final secondHalf = entries
      .where((e) => e.timeMark.inMinutes > halfMin)
      .fold(0.0, (sum, e) => sum + e.carbsTotal);

  if (firstHalf > 0 && secondHalf < firstHalf * 0.8) {
    warnings.add(
      Warning(
        severity: Severity.advisory,
        code: WarningCode.carbDrop,
        title: 'Carbs drop in the second half',
        detail:
            'The plan schedules ${firstHalf.toStringAsFixed(0)} g in the '
            'first half and ${secondHalf.toStringAsFixed(0)} g in the second. '
            'Move some fuel later for steadier intake.',
        context: {'firstHalfGrams': firstHalf, 'secondHalfGrams': secondHalf},
      ),
    );
  }

  return warnings;
}
