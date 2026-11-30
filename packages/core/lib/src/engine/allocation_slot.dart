// ABOUTME: Holds internal nutrition totals for one allocator time interval.
// ABOUTME: Supplies validation and rolling intake without exposing slot output.
class AllocationSlot {
  final Duration timeMark;
  final double carbsGlucose;
  final double carbsFructose;
  final double carbsTotal;
  final double cumulativeCaffeine;
  final double waterMl;
  final double effectiveDrinkCarbs;

  const AllocationSlot({
    required this.timeMark,
    required this.carbsGlucose,
    required this.carbsFructose,
    required this.carbsTotal,
    required this.cumulativeCaffeine,
    required this.waterMl,
    this.effectiveDrinkCarbs = 0,
  });

  AllocationSlot copyWith({double? waterMl}) => AllocationSlot(
    timeMark: timeMark,
    carbsGlucose: carbsGlucose,
    carbsFructose: carbsFructose,
    carbsTotal: carbsTotal,
    cumulativeCaffeine: cumulativeCaffeine,
    waterMl: waterMl ?? this.waterMl,
    effectiveDrinkCarbs: effectiveDrinkCarbs,
  );
}
