// ABOUTME: Shows planned sip rates and bottle windows apart from solid actions.
// ABOUTME: Lists scheduled drink pickups at their elapsed aid-station times.
import 'package:flutter/material.dart';

import '../../domain/domain.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../util/plan_readout.dart';

class DrinkStrip extends StatelessWidget {
  final FuelingPlan plan;
  final List<Product> products;

  const DrinkStrip({super.key, required this.plan, required this.products});

  @override
  Widget build(BuildContext context) {
    final drinkNames = {
      for (final product in products)
        if (product.sipMinutes != null) product.id: product.name,
      for (final drink in plan.drinks) drink.productId: drink.productName,
    };
    final pickups = [
      for (final stop in projectAidStops(plan.raceConfig))
        for (final id in stop.refill)
          if (drinkNames[id] case final name?)
            'Aid ${stop.number} · ${formatElapsedClock(stop.time)} · Refill $name',
    ];
    if (plan.drinks.isEmpty && pickups.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 28),
      padding: const EdgeInsets.all(BonkTokens.space16),
      decoration: BoxDecoration(
        color: BonkTokens.paper,
        border: Border.all(color: BonkTokens.rule),
        borderRadius: BorderRadius.circular(BonkTokens.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('Drinks & refills', style: BonkType.railTitle),
          ),
          for (final drink in plan.drinks) ...[
            const SizedBox(height: BonkTokens.space12),
            Semantics(
              header: true,
              child: Text(
                'Sip ${drink.productName}',
                style: BonkType.sans(size: 14, w: FontWeight.w600),
              ),
            ),
            for (final (index, bottle) in drink.bottles.indexed)
              _BottleWindow(drink: drink, bottle: bottle, number: index + 1),
          ],
          for (final pickup in pickups)
            Padding(
              padding: const EdgeInsets.only(top: BonkTokens.space12),
              child: Semantics(
                container: true,
                label: pickup,
                child: ExcludeSemantics(
                  child: Text(
                    pickup,
                    style: BonkType.sans(
                      size: 13,
                    ).copyWith(color: BonkTokens.ink),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BottleWindow extends StatelessWidget {
  final DrinkPlan drink;
  final BottleSegment bottle;
  final int number;

  const _BottleWindow({
    required this.drink,
    required this.bottle,
    required this.number,
  });

  @override
  Widget build(BuildContext context) {
    final window = formatBottleWindow(bottle);
    final sipInstructions = formatBottleSipInstructions(drink, bottle);
    final amount = formatBottleAmount(bottle);
    final rate = sipInstructions.isEmpty
        ? formatDrinkSipRate(drink, bottle)
        : null;
    return Semantics(
      container: true,
      label: [
        drink.productName,
        'Bottle $number',
        window,
        if (rate != null) rate,
        amount,
        ...sipInstructions,
      ].join('. '),
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(top: BonkTokens.space8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: BonkTokens.space16,
                runSpacing: BonkTokens.space4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Bottle $number · $window',
                    style: BonkType.mono(
                      size: 12,
                    ).copyWith(color: BonkTokens.ink),
                  ),
                  if (rate != null)
                    Text(
                      rate,
                      style: BonkType.sans(
                        size: 13,
                      ).copyWith(color: BonkTokens.ink),
                    ),
                  Text(
                    amount,
                    style: BonkType.sans(
                      size: 12,
                    ).copyWith(color: BonkTokens.ink2),
                  ),
                ],
              ),
              for (final instruction in sipInstructions)
                Padding(
                  padding: const EdgeInsets.only(top: BonkTokens.space4),
                  child: Text(
                    instruction,
                    style: BonkType.sans(
                      size: 13,
                    ).copyWith(color: BonkTokens.ink),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
