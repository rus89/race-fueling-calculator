// ABOUTME: Samples rolling carb intake from the timed allocations.
// ABOUTME: Counts solids at intake and prorates actual drink carbs by overlap.
import '../models/carb_sample.dart';
import 'allocation_slot.dart';

const _sampleInterval = Duration(minutes: 5);
const _hour = Duration(hours: 1);

/// Samples every five minutes and at intake slot ends and the finish.
/// Each sample uses the interval (time − 60 min, time]. In the first hour it
/// counts all intake so far and scales it to an hourly rate.
List<CarbSample> buildCarbCurve(
  List<AllocationSlot> entries,
  Duration duration,
) {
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
  for (final time in orderedTimes.skip(1)) {
    final window = time - rollingCarbWindowStart(time);
    final carbs = rollingCarbsAt(entries, time);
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

Duration rollingCarbWindowStart(Duration time) =>
    time < _hour ? Duration.zero : time - _hour;

/// Returns the grams in the rolling window before hourly normalization.
double rollingCarbsAt(List<AllocationSlot> entries, Duration time) {
  final start = rollingCarbWindowStart(time);
  var first = 0;
  if (time >= _hour) {
    var end = entries.length;
    while (first < end) {
      final middle = (first + end) ~/ 2;
      if (entries[middle].timeMark <= start) {
        first = middle + 1;
      } else {
        end = middle;
      }
    }
  }

  var carbs = 0.0;
  var slotStart = first == 0 ? Duration.zero : entries[first - 1].timeMark;
  for (var i = first; i < entries.length && slotStart <= time; i++) {
    final entry = entries[i];
    final slotEnd = entry.timeMark;
    // A distance interval can round to zero minutes. Assign any drink
    // credit on that interval to the same instant as its solids.
    final drinkCarbs = slotEnd > slotStart ? entry.effectiveDrinkCarbs : 0.0;
    if (slotEnd <= time) carbs += entry.carbsTotal - drinkCarbs;
    if (drinkCarbs > 0) {
      carbs += prorateCarbs(drinkCarbs, slotStart, slotEnd, start, time);
    }
    slotStart = slotEnd;
  }
  return carbs;
}

double prorateCarbs(
  double carbs,
  Duration slotStart,
  Duration slotEnd,
  Duration windowStart,
  Duration windowEnd,
) {
  final overlapStart = slotStart > windowStart ? slotStart : windowStart;
  final overlapEnd = slotEnd < windowEnd ? slotEnd : windowEnd;
  if (overlapEnd <= overlapStart) return 0;
  return carbs *
      ((overlapEnd - overlapStart).inMicroseconds /
          (slotEnd - slotStart).inMicroseconds);
}
