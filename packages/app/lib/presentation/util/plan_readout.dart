// ABOUTME: Shares race names, timed instructions, and pickup names across plan readouts.
// ABOUTME: Keeps the screen and copied schedule consistent.
import '../../domain/domain.dart';

String formatRaceName(String name) => name.isEmpty ? 'Untitled race' : name;

String formatSolidInstruction(FuelEvent event) {
  final portion = event.portion == 0.5 ? '½' : _solidAmount(event.portion);
  return 'Take $portion × ${event.productName}';
}

String formatSolidDetails(FuelEvent event) => [
  '${_solidAmount(event.carbs)} g carbs',
  if (event.caffeineMg > 0) '${_solidAmount(event.caffeineMg)} mg caffeine',
].join(' · ');

String _solidAmount(double value) =>
    value.toStringAsFixed(value.truncateToDouble() == value ? 0 : 1);

String formatBottleWindow(BottleSegment bottle) =>
    '${formatElapsedClock(bottle.startTime)}–${formatElapsedClock(bottle.endTime)}';

String formatBottleAmount(BottleSegment bottle) =>
    '${formatCarbRate(bottle.portion)} serving · ${formatCarbRate(bottle.carbs)} g carbs';

List<({int number, Duration time, List<String> refillNames})> planAidStops(
  FuelingPlan plan,
  Iterable<Product> products,
) {
  final names = {
    for (final product in products) product.id: product.name,
    for (final drink in plan.drinks) drink.productId: drink.productName,
    for (final event in plan.events) event.productId: event.productName,
  };
  return [
    for (final stop in projectAidStops(plan.raceConfig))
      (
        number: stop.number,
        time: stop.time,
        refillNames: [for (final id in stop.refill) names[id] ?? id],
      ),
  ];
}
