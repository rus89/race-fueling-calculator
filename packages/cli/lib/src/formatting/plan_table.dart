// ABOUTME: Renders timed solid-fuel actions and separate sip instructions.
// ABOUTME: Preserves terminal colors, distance marks, and independent aid stops.
import 'package:race_fueling_core/core.dart';
import 'color.dart';

const _separatorWidth = 3;

String formatPlanTable(FuelingPlan plan, {required bool useColor}) {
  final buf = StringBuffer();
  for (final drink in plan.drinks) {
    buf.writeln('Sip ${drink.productName}');
    for (final bottle in drink.bottles) {
      buf.writeln(
        '  ${_formatDuration(bottle.startTime)}–${_formatDuration(bottle.endTime)}: '
        '${_number(bottle.portion)} serving, ${_number(bottle.carbs)}g carbs',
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

  final stations = <({Duration time, AidStation station})>[];
  for (final station in plan.raceConfig.aidStations) {
    final minute = projectAidStationMin(
      station,
      totalKm: plan.raceConfig.distanceKm,
      durationMin: plan.raceConfig.duration.inMinutes,
    );
    if (minute != null &&
        minute >= 0 &&
        minute <= plan.raceConfig.duration.inMinutes) {
      stations.add((time: Duration(minutes: minute), station: station));
    }
  }
  stations.sort((a, b) => a.time.compareTo(b.time));
  var stationIndex = 0;
  for (final event in plan.events) {
    while (stationIndex < stations.length &&
        stations[stationIndex].time <= event.time) {
      final stop = stations[stationIndex++];
      buf.writeln(_aidStationLine(stop.time, stop.station, useColor: useColor));
    }
    final distance = event.distanceMark;
    buf.writeln(
      _row(
        [
          _formatDuration(event.time),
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
    buf.writeln(_aidStationLine(stop.time, stop.station, useColor: useColor));
  }
  return buf.toString();
}

String _aidStationLine(
  Duration time,
  AidStation station, {
  required bool useColor,
}) {
  final dash = useColor ? '──' : '--';
  final refill = station.refill.isEmpty
      ? '(no refill)'
      : 'refill: ${station.refill.join(', ')}';
  return '$dash AID @ ${_formatDuration(time)} (+${time.inMinutes}min) $dash $refill';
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

String _formatDuration(Duration time) =>
    '${time.inHours}:${time.inMinutes.remainder(60).toString().padLeft(2, '0')}';
