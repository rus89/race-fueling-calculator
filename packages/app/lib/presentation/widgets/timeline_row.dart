// ABOUTME: Shows a timed solid-fuel action or aid-station stop in the planner.
// ABOUTME: Shares the visible instruction and quantity with assistive technology.
import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

class TimelineRow extends StatelessWidget {
  final Duration time;
  final String instruction;
  final String? detail;
  final IconData icon;

  const TimelineRow._({
    required this.time,
    required this.instruction,
    this.detail,
    required this.icon,
  });

  factory TimelineRow.fuel(FuelEvent event) => TimelineRow._(
    time: event.time,
    instruction: 'Take ${_portion(event.portion)} × ${event.productName}',
    detail: [
      '${_amount(event.carbs)} g carbs',
      if (event.caffeineMg > 0) '${_amount(event.caffeineMg)} mg caffeine',
    ].join(' · '),
    icon: Icons.bolt_outlined,
  );

  factory TimelineRow.aidStation(
    Duration time,
    int refillCount, {
    List<String> refillNames = const [],
  }) => TimelineRow._(
    time: time,
    instruction: 'Aid station',
    detail: switch (refillCount) {
      0 => null,
      1 => ['Collect 1 refill item', ...refillNames].join(' · '),
      _ => ['Collect $refillCount refill items', ...refillNames].join(' · '),
    },
    icon: Icons.flag_outlined,
  );

  static String _amount(double value) =>
      value.toStringAsFixed(value.truncateToDouble() == value ? 0 : 1);

  static String _portion(double portion) =>
      portion == 0.5 ? '½' : _amount(portion);

  @override
  Widget build(BuildContext context) {
    final clock = formatElapsedClock(time);
    final notes = detail;

    return Semantics(
      container: true,
      label: [clock, instruction, if (notes != null) notes].join('. '),
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: BonkTokens.space12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: BonkTokens.rule2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 84,
                child: Text(clock, style: BonkType.mono(size: 12)),
              ),
              Icon(icon, size: 18, color: BonkTokens.ink2),
              const SizedBox(width: BonkTokens.space8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      instruction,
                      style: BonkType.sans(size: 14, w: FontWeight.w600),
                    ),
                    if (notes != null)
                      Text(
                        notes,
                        style: BonkType.sans(
                          size: 12,
                        ).copyWith(color: BonkTokens.ink2),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
