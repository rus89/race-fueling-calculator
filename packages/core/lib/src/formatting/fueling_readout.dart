// ABOUTME: Formats elapsed times, carb rates, and sip rates for plan readouts.
// ABOUTME: Shares display units and precision across plan consumers.
import '../models/drink_plan.dart';

String formatCarbRate(double rate) {
  final amount = rate.toStringAsFixed(2);
  return amount.contains('.') && !amount.contains('e')
      ? amount.replaceFirst(RegExp(r'\.?0+$'), '')
      : amount;
}

String formatElapsedClock(Duration time) {
  final hours = time.inHours.toString().padLeft(2, '0');
  final minutes = (time.inMinutes % 60).toString().padLeft(2, '0');
  final seconds = time.inSeconds % 60;
  if (seconds == 0) return '$hours:$minutes';
  return '$hours:$minutes:${seconds.toString().padLeft(2, '0')}';
}

/// Formats the average planned intake over the credited bottle window.
String formatDrinkSipRate(DrinkPlan drink, BottleSegment bottle) {
  final window = bottle.endTime - bottle.startTime;
  if (window <= Duration.zero) return '—';

  final hours = window.inMicroseconds / Duration.microsecondsPerHour;
  final servingsPerHour = bottle.portion / hours;
  final volume = drink.servingVolumeMl;
  final sipRate = volume == null
      ? '${formatCarbRate(servingsPerHour)} servings/hr'
      : '${formatCarbRate(volume * servingsPerHour)} mL/hr';
  return '$sipRate (${formatCarbRate(bottle.carbs / hours)} g carbs/hr)';
}
