// ABOUTME: Shows a timed solid, sip window, or aid-station stop in the planner.
// ABOUTME: Shares the visible instruction and quantity with assistive technology.
import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

class TimelineRow extends StatelessWidget {
  final Duration time;
  final Duration? endTime;
  final String instruction;
  final String? detail;
  final IconData icon;

  const TimelineRow._({
    required this.time,
    this.endTime,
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

  factory TimelineRow.sip(
    DrinkPlan drink,
    BottleSegment bottle,
  ) => TimelineRow._(
    time: bottle.startTime,
    endTime: bottle.endTime,
    instruction: 'Sip ${drink.productName}',
    detail:
        '${_bottleAmount(bottle.portion)} · ${_amount(bottle.carbs)} g carbs',
    icon: Icons.water_drop_outlined,
  );

  factory TimelineRow.aidStation(Duration time, int refillCount) =>
      TimelineRow._(
        time: time,
        instruction: 'Aid station',
        detail: switch (refillCount) {
          0 => null,
          1 => 'Collect 1 refill item',
          _ => 'Collect $refillCount refill items',
        },
        icon: Icons.flag_outlined,
      );

  static String _clock(Duration time) =>
      '${time.inHours.toString().padLeft(2, '0')}:'
      '${(time.inMinutes % 60).toString().padLeft(2, '0')}';

  static String _amount(double value) =>
      value.toStringAsFixed(value.truncateToDouble() == value ? 0 : 1);

  static String _portion(double portion) =>
      portion == 0.5 ? '½' : _amount(portion);

  static String _bottleAmount(double portion) =>
      portion == 1 ? '1 serving' : '${(portion * 100).round()}% of a serving';

  @override
  Widget build(BuildContext context) {
    final start = _clock(time);
    final end = endTime;
    final notes = detail;
    final clock = end == null ? start : '$start to ${_clock(end)}';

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
                child: Text(
                  end == null ? start : '$start\nto ${_clock(end)}',
                  style: BonkType.mono(size: 12),
                ),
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
