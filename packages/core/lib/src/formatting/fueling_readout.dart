// ABOUTME: Formats elapsed times, pickup names, carb rates, and sip rates.
// ABOUTME: Shares display units and precision across plan consumers.
import '../engine/aid_station_projection.dart';
import '../models/drink_plan.dart';
import '../models/fueling_plan.dart';
import '../models/product.dart';

/// Resolves pickup names while keeping unavailable products out of the kit.
List<
  ({
    int number,
    Duration time,
    List<String> refillNames,
    List<String> unavailableIds,
  })
>
planAidStops(FuelingPlan plan, Iterable<Product> products) {
  final names = {
    for (final event in plan.events) event.productId: event.productName,
    for (final drink in plan.drinks) drink.productId: drink.productName,
    for (final product in products) product.id: product.name,
  };
  return [
    for (final stop in projectAidStops(plan.raceConfig))
      (
        number: stop.number,
        time: stop.time,
        refillNames: [
          for (final id in stop.refill)
            if (names[id] case final name?) name,
        ],
        unavailableIds: stop.refill
            .where((id) => !names.containsKey(id))
            .toSet()
            .toList(),
      ),
  ];
}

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
String formatDrinkSipRate(DrinkPlan drink, BottleSegment bottle) =>
    _formatSipRate(
      drink,
      bottle.endTime - bottle.startTime,
      bottle.portion,
      bottle.carbs,
    );

/// Formats instructions only when intake varies within the bottle window.
List<String> formatBottleSipInstructions(
  DrinkPlan drink,
  BottleSegment bottle,
) {
  if (bottle.sips.isEmpty ||
      (bottle.sips.length == 1 &&
          bottle.sips.first.startTime == bottle.startTime &&
          bottle.sips.first.endTime == bottle.endTime)) {
    return const [];
  }

  return [
    for (final sip in bottle.sips)
      [
        if (sip.endTime > sip.startTime)
          '${formatElapsedClock(sip.startTime)}–${formatElapsedClock(sip.endTime)}'
        else
          formatElapsedClock(sip.startTime),
        '${formatCarbRate(sip.carbs)} g carbs',
        if (sip.endTime > sip.startTime)
          _formatSipRate(
            drink,
            sip.endTime - sip.startTime,
            sip.portion,
            sip.carbs,
          ),
      ].join(' · '),
  ];
}

String _formatSipRate(
  DrinkPlan drink,
  Duration window,
  double portion,
  double carbs,
) {
  if (window <= Duration.zero) return '—';

  final hours = window.inMicroseconds / Duration.microsecondsPerHour;
  final servingsPerHour = portion / hours;
  final volume = drink.servingVolumeMl;
  final sipRate = volume == null
      ? '${formatCarbRate(servingsPerHour)} servings/hr'
      : '${formatCarbRate(volume * servingsPerHour)} mL/hr';
  return '$sipRate (${formatCarbRate(carbs / hours)} g carbs/hr)';
}
