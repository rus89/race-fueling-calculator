// ABOUTME: Formats elapsed times and carb rates for plan readouts.
// ABOUTME: Keeps the chart and gut-tolerance warning labels in sync.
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
