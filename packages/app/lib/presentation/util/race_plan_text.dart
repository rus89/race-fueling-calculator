// ABOUTME: Formats the generated race schedule for the plain-text clipboard.
// ABOUTME: Uses the same fueling readouts as the Plan view.
import 'dart:collection';

import '../../domain/domain.dart';
import 'plan_readout.dart';

String formatRacePlanText(FuelingPlan plan, Iterable<Product> products) {
  final actions = SplayTreeMap<Duration, List<String>>();
  void addAction(Duration time, List<String> parts) {
    actions
        .putIfAbsent(time, () => [])
        .add([formatElapsedClock(time), ...parts].join(' · '));
  }

  for (final stop in planAidStops(plan, products)) {
    addAction(stop.time, [
      'Aid ${stop.number}',
      if (stop.refillNames.isNotEmpty) 'Collect ${stop.refillNames.join(', ')}',
      if (stop.unavailableIds.isNotEmpty)
        'Unavailable: ${stop.unavailableIds.join(', ')}',
    ]);
  }
  for (final event in plan.events) {
    addAction(event.time, [
      formatSolidInstruction(event),
      formatSolidDetails(event),
    ]);
  }

  final drinks = [
    for (final drink in plan.drinks)
      for (final bottle in drink.bottles) _formatDrinkBottle(drink, bottle),
  ];
  final warnings = [
    for (final warning in plan.warnings) ...[
      '${warning.severity == Severity.critical ? 'Critical' : 'Advisory'} · ${warning.title}',
      if (warning.detail.isNotEmpty) warning.detail,
    ],
  ];

  return [
    formatRaceName(plan.raceConfig.name),
    if (actions.isNotEmpty)
      ['Fuel & pickups', ...actions.values.expand((group) => group)].join('\n'),
    if (drinks.isNotEmpty) ['Drinks', ...drinks].join('\n'),
    if (warnings.isNotEmpty) ['Warnings', ...warnings].join('\n'),
  ].join('\n\n');
}

String _formatDrinkBottle(DrinkPlan drink, BottleSegment bottle) {
  final sipInstructions = formatBottleSipInstructions(drink, bottle);
  return [
    [
      formatBottleWindow(bottle),
      'Sip ${drink.productName}',
      if (sipInstructions.isEmpty) formatDrinkSipRate(drink, bottle),
      formatBottleAmount(bottle),
    ].join(' · '),
    for (final instruction in sipInstructions) '  $instruction',
  ].join('\n');
}
