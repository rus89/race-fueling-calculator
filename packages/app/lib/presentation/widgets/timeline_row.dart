// ABOUTME: Shows a timed solid-fuel action or aid-station stop in the planner.
// ABOUTME: Shares the visible instruction and quantity with assistive technology.
import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../util/plan_readout.dart';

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
    instruction: formatSolidInstruction(event),
    detail: formatSolidDetails(event),
    icon: Icons.bolt_outlined,
  );

  factory TimelineRow.aidStation(
    Duration time,
    int refillCount, {
    List<String> refillNames = const [],
    List<String> unavailableIds = const [],
  }) => TimelineRow._(
    time: time,
    instruction: 'Aid station',
    detail: refillCount == 0 && unavailableIds.isEmpty
        ? null
        : [
            if (refillCount > 0)
              refillCount == 1
                  ? 'Collect 1 refill item'
                  : 'Collect $refillCount refill items',
            ...refillNames,
            if (unavailableIds.isNotEmpty)
              'Unavailable: ${unavailableIds.join(', ')}',
          ].join(' · '),
    icon: Icons.flag_outlined,
  );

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
