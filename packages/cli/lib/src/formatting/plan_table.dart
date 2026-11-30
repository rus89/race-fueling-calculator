// ABOUTME: Renders timed solid-fuel actions and separate sip instructions.
// ABOUTME: Preserves terminal colors, distance marks, and independent aid stops.
import 'package:race_fueling_core/core.dart';
import 'color.dart';

const _separatorWidth = 3;

String formatPlanTable(
  FuelingPlan plan, {
  required bool useColor,
  Iterable<Product> products = const [],
}) {
  final buf = StringBuffer();
  final stations = planAidStops(plan, products);
  if (plan.drinks.isNotEmpty) {
    buf.writeln(bold('DRINKS', enabled: useColor));
  }
  for (final drink in plan.drinks) {
    buf.writeln('Sip ${drink.productName}');
    for (final bottle in drink.bottles) {
      final sipInstructions = formatBottleSipInstructions(drink, bottle);
      buf.writeln(
        '  ${formatElapsedClock(bottle.startTime)}–${formatElapsedClock(bottle.endTime)} · '
        '${_number(bottle.portion)} serving, ${_number(bottle.carbs)}g carbs'
        '${sipInstructions.isEmpty ? ' · ${formatDrinkSipRate(drink, bottle)}' : ''}',
      );
      for (final instruction in sipInstructions) {
        buf.writeln('    $instruction');
      }
    }
    buf.writeln();
  }

  final refills = stations.where(
    (stop) => stop.refillNames.isNotEmpty || stop.unavailableIds.isNotEmpty,
  );
  if (refills.isNotEmpty) {
    buf.writeln(bold('REFILLS', enabled: useColor));
    for (final stop in refills) {
      buf.writeln(
        [
          '  ${formatElapsedClock(stop.time)} (+${stop.time.inMinutes}min)',
          'Aid ${stop.number}',
          if (stop.refillNames.isNotEmpty) stop.refillNames.join(', '),
          if (stop.unavailableIds.isNotEmpty)
            'Unavailable: ${stop.unavailableIds.join(', ')}',
        ].join(' · '),
      );
    }
    buf.writeln();
  }

  final hasDistance = plan.events.any((event) => event.distanceMark != null);
  final headers = [
    'Time',
    if (hasDistance) 'Dist',
    'Product',
    'Portion',
    'Carbs',
    'Cumul.',
  ];
  final widths = [8, if (hasDistance) 7, 25, 8, 10, 10];
  final totalWidth =
      widths.reduce((a, b) => a + b) + (widths.length - 1) * _separatorWidth;
  buf.writeln(_row(headers, widths, useColor: useColor, bolded: true));
  buf.writeln((useColor ? '─' : '-') * totalWidth);

  var stationIndex = 0;
  for (final event in plan.events) {
    while (stationIndex < stations.length &&
        stations[stationIndex].time <= event.time) {
      final stop = stations[stationIndex++];
      buf.writeln(_aidStationLine(stop.number, stop.time, useColor: useColor));
    }
    final distance = event.distanceMark;
    buf.writeln(
      _row(
        [
          formatElapsedClock(event.time),
          if (hasDistance) distance == null ? '' : '${_number(distance)}km',
          _productCell(event.productName),
          _number(event.portion),
          '${_number(event.carbs)}g',
          '${_number(event.cumulativeCarbs)}g',
        ],
        widths,
        useColor: useColor,
      ),
    );
  }
  while (stationIndex < stations.length) {
    final stop = stations[stationIndex++];
    buf.writeln(_aidStationLine(stop.number, stop.time, useColor: useColor));
  }
  return buf.toString();
}

String _aidStationLine(int number, Duration time, {required bool useColor}) {
  final dash = useColor ? '──' : '--';
  return '$dash AID $number @ ${formatElapsedClock(time)} '
      '(+${time.inMinutes}min) $dash';
}

String _productCell(String name) =>
    visibleWidth(name) > 25 ? '${name.substring(0, 24)}…' : name;

String _number(double value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

String _row(
  List<String> cells,
  List<int> widths, {
  required bool useColor,
  bool bolded = false,
}) {
  final separator = useColor ? ' │ ' : ' | ';
  final line = [
    for (var i = 0; i < cells.length; i++) padVisibleRight(cells[i], widths[i]),
  ].join(separator);
  return bolded ? bold(line, enabled: useColor) : line;
}
