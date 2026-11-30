// ABOUTME: Center pane with race stats and a timeline of timed fueling actions.
// ABOUTME: Reads plannerNotifierProvider + planProvider; surfaces AsyncError.
import 'dart:collection';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/plan_storage.dart';
import '../../domain/domain.dart';
import '../../domain/planner_state.dart';
import '../providers/plan_provider.dart';
import '../providers/planner_notifier.dart';
import '../providers/product_library_provider.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../util/plan_readout.dart';
import '../util/race_plan_text.dart';
import '../widgets/carb_curve_chart.dart';
import '../widgets/drink_strip.dart';
import '../widgets/stat_card.dart';
import '../widgets/timeline_row.dart';

// Sports-nutrition consensus: dual-source carbs absorb best at glucose:fructose
// in the 1:0.7 to 1:1.2 band — equivalently, glucose/fructose 0.9 to 1.5.
const double _ratioOkLow = 0.9;
const double _ratioOkHigh = 1.5;

class PlanCanvas extends ConsumerWidget {
  const PlanCanvas({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncState = ref.watch(plannerNotifierProvider);
    final asyncPlan = ref.watch(planProvider);
    final products = ref.watch(productLibraryProvider);

    return asyncState.when(
      loading: () => Center(
        child: Semantics(
          liveRegion: true,
          label: 'Loading plan',
          child: const CircularProgressIndicator(),
        ),
      ),
      error: (e, st) => _ErrorFallback(error: e),
      data: (state) => asyncPlan.when(
        loading: () => Center(
          child: Semantics(
            liveRegion: true,
            label: 'Loading plan',
            child: const CircularProgressIndicator(),
          ),
        ),
        error: (e, st) => _ErrorFallback(error: e),
        data: (plan) => _Body(
          plan: plan,
          config: plan?.raceConfig ?? state.raceConfig,
          products: products,
          gutWarningThreshold: state.athleteProfile.gutWarningThresholdGPerHr,
          onLoadExample: state.hasConfiguredFuel
              ? null
              : () => _loadExample(context, ref, state),
        ),
      ),
    );
  }

  Future<void> _loadExample(
    BuildContext context,
    WidgetRef ref,
    PlannerState shown,
  ) async {
    if (!shown.isUntouchedSeed) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Replace your setup?'),
          content: const Text(
            'Loading the Andalucía Stage 3 example replaces your current '
            'race settings and athlete profile.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Load example'),
            ),
          ],
        ),
      );
      if (replace != true || !context.mounted) return;
    }
    ref
        .read(plannerNotifierProvider.notifier)
        .loadAndaluciaStage3Example(shown);
  }
}

class _Body extends StatelessWidget {
  final FuelingPlan? plan;
  final RaceConfig config;
  final double gutWarningThreshold;
  final List<Product> products;
  final VoidCallback? onLoadExample;
  const _Body({
    required this.plan,
    required this.config,
    required this.products,
    required this.gutWarningThreshold,
    required this.onLoadExample,
  });

  Future<void> _copyRacePlan(BuildContext context, FuelingPlan plan) async {
    final text = formatRacePlanText(plan, products);
    String message;
    try {
      await Clipboard.setData(ClipboardData(text: text));
      message = 'Race plan copied';
    } on Exception {
      message = 'Could not copy race plan. Try again.';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final plan = this.plan;
    final drinkIds = {
      for (final product in products)
        if (product.sipMinutes != null) product.id,
    };
    final hasDrinkPickup =
        plan != null &&
        projectAidStops(
          config,
        ).any((stop) => stop.refill.any(drinkIds.contains));
    final hasSchedule =
        plan != null &&
        (plan.events.isNotEmpty || plan.drinks.isNotEmpty || hasDrinkPickup);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 80),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('02 / PLAN', style: BonkType.railEyebrow),
          const SizedBox(height: 4),
          Semantics(
            header: true,
            child: Text(
              formatRaceName(config.name),
              style: BonkType.sans(
                size: 32,
                w: FontWeight.w600,
              ).copyWith(letterSpacing: -0.5),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (hasSchedule)
            TextButton.icon(
              onPressed: () => _copyRacePlan(context, plan),
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Copy race plan'),
            ),
          const SizedBox(height: 22),
          if (plan == null)
            _EmptyState(
              guidance: 'Add products to your kit to generate a plan',
              onLoadExample: onLoadExample,
            )
          else if (!hasSchedule)
            const _EmptyState(
              guidance:
                  'Set a duration and add at least one product in Setup to compute your plan.',
            )
          else ...[
            _StatsGrid(plan: plan, target: config.targetCarbsGPerHr),
            const SizedBox(height: 28),
            if (plan.carbCurve.isNotEmpty) ...[
              CarbCurveChart(
                samples: plan.carbCurve,
                target: config.targetCarbsGPerHr,
                warningThreshold: gutWarningThreshold,
              ),
              const SizedBox(height: 28),
            ],
            DrinkStrip(plan: plan, products: products),
            _Timeline(plan: plan, products: products),
          ],
        ],
      ),
    );
  }
}

class _ErrorFallback extends StatelessWidget {
  final Object error;
  const _ErrorFallback({required this.error});

  @override
  Widget build(BuildContext context) {
    // Typed-error bucketing matching BonkRecoveryBanner: PlanStorageException
    // is a storage-layer failure (saved blob unreadable), anything else is
    // an engine-layer failure. The banner above the three-pane body is the
    // canonical recovery affordance — the canvas just signposts it.
    // PlanStorageException.toString() excludes rawBytes, so debugPrint is
    // safe for L1 telemetry; users see the static copy. kDebugMode guard
    // matches the planner_notifier pattern — release builds stay silent.
    if (kDebugMode) debugPrint('PlanCanvas error: $error');
    final message = error is PlanStorageException
        ? 'Saved plan unreadable — see recovery options.'
        : "Couldn't compute plan — see recovery options.";
    return Center(
      child: Semantics(
        liveRegion: true,
        container: true,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 4, height: 32, color: BonkTokens.bad),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  message,
                  style: BonkType.sans(
                    size: 14,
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

class _StatsGrid extends StatelessWidget {
  final FuelingPlan plan;
  final double target;
  const _StatsGrid({required this.plan, required this.target});

  // Canvas-local wrap threshold: NOT the page breakpoint. The canvas sits
  // inside the three-pane layout, so its own width is what governs whether
  // six stat cards fit in one row. At sub-880 px canvas widths, drop to a
  // 2-up Wrap.
  static const double _statsWrapBelow = 880;

  @override
  Widget build(BuildContext context) {
    final summary = plan.summary;
    // PlanSummary.glucoseFructoseRatio is fructose/glucose. The Glu:Fru card
    // and the diagnostics RatioBar (E1) display glucose/fructose, so consume
    // PlanSummary.glucoseToFructoseRatio (the inverse) to stay consistent
    // with §7.3 of the spec.
    final ratio = summary.glucoseToFructoseRatio;
    final ratioOk = ratio >= _ratioOkLow && ratio <= _ratioOkHigh;
    final cards = [
      StatCard(
        label: 'Avg carbs / hr',
        value: summary.averageGPerHr.toStringAsFixed(0),
        unit: 'g',
        sub: 'target ${target.round()}',
        isHero: true,
      ),
      StatCard(
        label: 'Total carbs',
        value: summary.totalCarbs.toStringAsFixed(0),
        unit: 'g',
      ),
      StatCard(
        label: 'Glu : Fru',
        value: ratio == 0 || !ratio.isFinite
            ? '—'
            : '${ratio.toStringAsFixed(2)}:1',
        severity: !ratioOk && ratio > 0 ? StatSeverity.warn : null,
      ),
      StatCard(
        label: 'Caffeine',
        value: summary.totalCaffeineMg.toStringAsFixed(0),
        unit: 'mg',
      ),
      StatCard(
        label: 'Fluid w/ fuel',
        value: (summary.totalWaterMl / 1000).toStringAsFixed(1),
        unit: 'L',
      ),
      StatCard(
        label: 'Items',
        value:
            (plan.events.length +
                    plan.drinks.fold<int>(
                      0,
                      (count, drink) => count + drink.bottles.length,
                    ))
                .toString(),
      ),
    ];
    // Cards have varying intrinsic heights (the hero card uses statHero at
    // size 36; non-hero cards use statValue at size 20). A fixed-aspect
    // GridView clips the hero. Row + Expanded + IntrinsicHeight lets the
    // tallest card set the row height and stretches the others to match.
    // F1c-RESPONSIVE: below _statsWrapBelow the six-card Row overflows;
    // switch to a 2-up Wrap so cards stack into three rows at mobile
    // viewports.
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= _statsWrapBelow) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final card in cards) Expanded(child: card)],
            ),
          );
        }
        const spacing = BonkTokens.space4;
        // 2-up grid: subtract the single inter-card gap from total width and
        // halve. Floor at 0 so a degenerate maxWidth doesn't blow up.
        final cardWidth = ((c.maxWidth - spacing) / 2).clamp(
          0.0,
          double.infinity,
        );
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final card in cards) SizedBox(width: cardWidth, child: card),
          ],
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String guidance;
  final VoidCallback? onLoadExample;
  const _EmptyState({required this.guidance, this.onLoadExample});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'No plan yet. $guidance',
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Text(
                'No plan yet.',
                style: BonkType.sans(
                  size: 20,
                  w: FontWeight.w600,
                ).copyWith(color: BonkTokens.ink),
              ),
            ),
            const SizedBox(height: 6),
            ExcludeSemantics(
              child: Text(
                guidance,
                style: BonkType.sans(size: 13).copyWith(color: BonkTokens.ink2),
              ),
            ),
            if (onLoadExample != null) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: onLoadExample,
                child: const Text('Load Andalucía Stage 3 example'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  final FuelingPlan plan;
  final List<Product> products;
  const _Timeline({required this.plan, required this.products});

  @override
  Widget build(BuildContext context) {
    final rows = SplayTreeMap<Duration, List<TimelineRow>>();
    void add(TimelineRow row) => rows.putIfAbsent(row.time, () => []).add(row);

    for (final stop in planAidStops(plan, products)) {
      add(
        TimelineRow.aidStation(
          stop.time,
          stop.refillNames.length,
          refillNames: stop.refillNames,
          unavailableIds: stop.unavailableIds,
        ),
      );
    }
    for (final event in plan.events) {
      add(TimelineRow.fuel(event));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text('Fueling timeline', style: BonkType.railTitle),
        ),
        const Divider(height: BonkTokens.space12, color: BonkTokens.rule),
        ...rows.values.expand((group) => group),
      ],
    );
  }
}
