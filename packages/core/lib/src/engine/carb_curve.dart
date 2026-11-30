// ABOUTME: Samples rolling carb intake from the timed allocations.
// ABOUTME: Counts solids at intake and prorates actual drink carbs by overlap.
import '../models/carb_sample.dart';
import '../models/fueling_plan.dart';

const _sampleInterval = Duration(minutes: 5);
const _hour = Duration(hours: 1);

/// Samples every five minutes and at intake slot ends and the finish.
/// Each sample uses the interval (time − 60 min, time]. In the first hour it
/// counts all intake so far and scales it to an hourly rate.
List<CarbSample> buildCarbCurve(List<PlanEntry> entries, Duration duration) {
  if (duration <= Duration.zero || !entries.any((e) => e.carbsTotal > 0)) {
    return const [];
  }

  final times = <Duration>{Duration.zero, duration};
  for (var time = _sampleInterval; time < duration; time += _sampleInterval) {
    times.add(time);
  }
  for (final entry in entries) {
    final time = entry.timeMark;
    if (entry.carbsTotal > 0 && time > Duration.zero && time < duration) {
      times.add(time);
    }
  }
  final orderedTimes = times.toList()..sort();
  final samples = [CarbSample(time: Duration.zero, rollingGPerHr: 0)];
  var firstSlot = 0;

  for (final time in orderedTimes.skip(1)) {
    final window = time < _hour ? time : _hour;
    final start = time - window;
    if (time >= _hour) {
      while (firstSlot < entries.length &&
          entries[firstSlot].timeMark <= start) {
        firstSlot++;
      }
    }

    var carbs = 0.0;
    var slotStart = firstSlot == 0
        ? Duration.zero
        : entries[firstSlot - 1].timeMark;
    for (var i = firstSlot; i < entries.length && slotStart <= time; i++) {
      final entry = entries[i];
      final slotEnd = entry.timeMark;
      final slotDuration = slotEnd - slotStart;
      // Distance-based slots can round to the same minute. Any drink credit
      // in a zero-length slot is counted at that minute with the solids.
      final drinkCarbs = slotDuration > Duration.zero
          ? entry.effectiveDrinkCarbs
          : 0.0;
      if (slotEnd <= time) carbs += entry.carbsTotal - drinkCarbs;
      if (drinkCarbs > 0) {
        final overlapStart = slotStart > start ? slotStart : start;
        final overlapEnd = slotEnd < time ? slotEnd : time;
        final overlap = overlapEnd - overlapStart;
        carbs +=
            drinkCarbs * (overlap.inMicroseconds / slotDuration.inMicroseconds);
      }
      slotStart = slotEnd;
    }

    final rate = carbs * (_hour.inMicroseconds / window.inMicroseconds);
    samples.add(
      CarbSample(
        time: time,
        rollingGPerHr: rate.isFinite && rate >= 0 ? rate : 0,
      ),
    );
  }

  return List.unmodifiable(samples);
}
