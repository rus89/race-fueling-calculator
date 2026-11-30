// ABOUTME: Setup rail for essential inputs, the working kit, and optional refinements.
// ABOUTME: All inputs route through PlannerNotifier; recompute is automatic.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import '../../domain/planner_state.dart';
import '../providers/planner_notifier.dart';
import '../providers/product_library_provider.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../util/units.dart';
import '../widgets/aid_station_row.dart';
import '../widgets/field_shell.dart';
import '../widgets/inventory_row.dart';
import '../widgets/product_picker.dart';
import '../widgets/seg_control.dart';
import '../widgets/text_input.dart';

class SetupRail extends ConsumerWidget {
  /// Whether to paint the right-side rule that separates the rail from the
  /// canvas in the desktop three-pane layout. Mobile TabBarView places the
  /// rail as a tab child; suppressing the rule prevents a stray vertical
  /// line at the tab content's edge.
  final bool showSideRule;
  const SetupRail({super.key, this.showSideRule = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncState = ref.watch(plannerNotifierProvider);
    return asyncState.when(
      loading: () => Semantics(
        liveRegion: true,
        label: 'Loading planner',
        child: const Center(child: CircularProgressIndicator()),
      ),
      // The actionable recovery affordance lives in the BonkRecoveryBanner
      // (F1b). The rail signposts the banner rather than duplicating its
      // retry/discard controls. Exception details are intentionally not
      // interpolated — the banner carries typed-error bucketing; the rail
      // just stays non-empty. Layout-agnostic copy: the banner may render
      // above or beside the rail depending on viewport.
      error: (e, _) => Semantics(
        liveRegion: true,
        container: true,
        label: 'Setup unavailable — see recovery options.',
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Setup unavailable — see recovery options.',
              style: BonkType.sans().copyWith(color: BonkTokens.ink2),
            ),
          ),
        ),
      ),
      data: (state) => _RailBody(state: state, showSideRule: showSideRule),
    );
  }
}

class _RailBody extends ConsumerWidget {
  final PlannerState state;
  final bool showSideRule;
  const _RailBody({required this.state, required this.showSideRule});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(plannerNotifierProvider.notifier);
    return Container(
      key: const Key('setup-rail.outer'),
      decoration: BoxDecoration(
        border: showSideRule
            ? const Border(right: BorderSide(color: BonkTokens.rule))
            : null,
        color: BonkTokens.bg,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('01 / SETUP', style: BonkType.railEyebrow),
                  const SizedBox(height: 4),
                  Text('Race parameters', style: BonkType.railTitle),
                ],
              ),
            ),
            const Divider(height: 1, color: BonkTokens.rule),
            const _SectionLabel(label: 'Essentials'),
            const _DurationRow(),
            const SizedBox(height: 12),
            const _BodyMassField(),
            const SizedBox(height: 12),
            BonkFieldShell(
              label:
                  'Target intake — ${state.raceConfig.targetCarbsGPerHr.round()} g/hr',
              child: Slider(
                min: 30,
                max: 120,
                divisions: 18,
                value: state.raceConfig.targetCarbsGPerHr.clamp(30.0, 120.0),
                onChanged: (v) => notifier.updateRaceConfig(
                  (c) => c.copyWith(targetCarbsGPerHr: v),
                ),
              ),
            ),
            const Divider(height: 1, color: BonkTokens.rule),
            const _KitSection(),
            const Divider(height: 1, color: BonkTokens.rule),
            const _RefineSection(),
          ],
        ),
      ),
    );
  }
}

class _RefineSection extends ConsumerWidget {
  const _RefineSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(plannerNotifierProvider).requireValue;
    final notifier = ref.read(plannerNotifierProvider.notifier);
    return ExpansionTile(
      title: Text('Refine', style: BonkType.sectionLabel),
      tilePadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BonkFieldShell(
              label: 'Name',
              // No labelText: BonkFieldShell renders the canonical label
              // ("Name") above the input AND exposes it via Semantics. A
              // floating labelText here would duplicate "Race name" inside
              // the OutlineInputBorder and truncate on narrow rail widths.
              child: BonkTextInput(
                key: const Key('setup.race_name'),
                value: state.raceConfig.name,
                maxLength: 100,
                onChanged: (v) =>
                    notifier.updateRaceConfig((c) => c.copyWith(name: v)),
              ),
            ),
            const SizedBox(height: 12),
            const _TotalDistanceField(),
            const SizedBox(height: 12),
            BonkFieldShell(
              label: 'Discipline',
              child: BonkSegControl<Discipline>(
                key: const Key('setup.discipline'),
                value: state.raceConfig.discipline ?? Discipline.xcm,
                options: const [
                  (Discipline.xcm, 'MTB XCM'),
                  (Discipline.road, 'Road'),
                  (Discipline.run, 'Run'),
                  (Discipline.tri, 'Tri'),
                  (Discipline.ultra, 'Ultra'),
                ],
                onChanged: (d) =>
                    notifier.updateRaceConfig((c) => c.copyWith(discipline: d)),
              ),
            ),
            const SizedBox(height: 12),
            BonkFieldShell(
              label:
                  'Gut-trained ceiling — ${state.athleteProfile.gutToleranceGPerHr.round()} g/hr',
              child: Slider(
                min: 30,
                max: 120,
                divisions: 18,
                value: state.athleteProfile.gutToleranceGPerHr.clamp(
                  30.0,
                  120.0,
                ),
                onChanged: (v) => notifier.updateAthleteProfile(
                  (p) => p.copyWith(gutToleranceGPerHr: v),
                ),
              ),
            ),
            const SizedBox(height: 12),
            BonkFieldShell(
              label: 'Distribution',
              child: BonkSegControl<Strategy>(
                value: state.raceConfig.strategy,
                options: const [
                  (Strategy.frontLoad, 'Front-load'),
                  (Strategy.steady, 'Steady'),
                  (Strategy.backLoad, 'Back-load'),
                ],
                onChanged: (s) =>
                    notifier.updateRaceConfig((c) => c.copyWith(strategy: s)),
              ),
            ),
            const SizedBox(height: 12),
            BonkFieldShell(
              label: 'Unit system',
              child: BonkSegControl<UnitSystem>(
                value: state.athleteProfile.unitSystem,
                options: const [
                  (UnitSystem.metric, 'Metric'),
                  (UnitSystem.imperial, 'Imperial'),
                ],
                onChanged: (units) => notifier.updateAthleteProfile(
                  (profile) => profile.copyWith(unitSystem: units),
                ),
              ),
            ),
            const _AidStationsSection(),
          ],
        ),
      ],
    );
  }
}

class _KitSection extends ConsumerWidget {
  const _KitSection();

  Future<void> _addProduct(
    BuildContext context,
    WidgetRef ref,
    List<Product> available,
  ) async {
    final productId = await showDialog<String>(
      context: context,
      builder: (_) => ProductPicker(products: available),
    );
    if (!context.mounted || productId == null) return;

    final current = ref.read(plannerNotifierProvider).value;
    if (current == null ||
        current.raceConfig.selectedProducts.any(
          (s) => s.productId == productId,
        )) {
      return;
    }
    ref
        .read(plannerNotifierProvider.notifier)
        .updateRaceConfig(
          (config) => config.copyWith(
            selectedProducts: [
              ...config.selectedProducts,
              ProductSelection(productId: productId, quantity: 1),
            ],
          ),
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(plannerNotifierProvider).requireValue;
    final selections = state.raceConfig.selectedProducts;
    final notifier = ref.read(plannerNotifierProvider.notifier);
    final library = ref.watch(productLibraryProvider);
    final products = {for (final product in library) product.id: product};
    final selectedIds = selections
        .map((selection) => selection.productId)
        .toSet();
    final available = library
        .where((p) => !selectedIds.contains(p.id))
        .toList();

    void remove(String productId) => notifier.updateRaceConfig(
      (config) => config.copyWith(
        selectedProducts: [
          for (final selection in config.selectedProducts)
            if (selection.productId != productId) selection,
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel(label: 'Your kit'),
        if (!state.hasUsableFuel(library)) ...[
          Text(
            'Add products to your kit to generate a plan',
            style: BonkType.railSub,
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(
          onPressed: () => _addProduct(context, ref, available),
          icon: const Icon(Icons.add),
          label: const Text('Add product'),
        ),
        for (final selection in selections)
          if (products[selection.productId] case final Product product)
            InventoryRow(
              product: product,
              count: selection.quantity,
              onChanged: (quantity) => notifier.updateRaceConfig(
                (config) => config.copyWith(
                  selectedProducts: [
                    for (final entry in config.selectedProducts)
                      if (entry.productId == selection.productId)
                        ProductSelection(
                          productId: entry.productId,
                          quantity: quantity,
                        )
                      else
                        entry,
                  ],
                ),
              ),
              onRemove: () => remove(selection.productId),
            )
          else
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Unavailable product'),
              subtitle: Text('${selection.productId} · ${selection.quantity}'),
              trailing: IconButton(
                onPressed: () => remove(selection.productId),
                tooltip: 'Remove ${selection.productId}',
                icon: const Icon(Icons.close, size: 18),
              ),
            ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _AidStationsSection extends ConsumerWidget {
  const _AidStationsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(plannerNotifierProvider).requireValue;
    final notifier = ref.read(plannerNotifierProvider.notifier);
    final library = ref.watch(productLibraryProvider);
    final stations = state.raceConfig.aidStations;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel(label: 'AID STATIONS'),
        if (stations.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              "No aid stations. You're carrying everything.",
              style: BonkType.sans(size: 12).copyWith(color: BonkTokens.ink3),
            ),
          ),
        for (var i = 0; i < stations.length; i++)
          Semantics(
            container: true,
            label: 'Aid station ${i + 1}',
            child: AidStationRow(
              key: ValueKey('aid-$i'),
              station: stations[i],
              library: library,
              onChanged: (next) {
                final updated = [...stations]..[i] = next;
                notifier.updateRaceConfig(
                  (c) => c.copyWith(aidStations: updated),
                );
              },
              onRemove: () {
                final updated = [...stations]..removeAt(i);
                notifier.updateRaceConfig(
                  (c) => c.copyWith(aidStations: updated),
                );
              },
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () {
            final mid = state.raceConfig.duration.inMinutes ~/ 2;
            final updated = [...stations, AidStation(timeMinutes: mid)];
            notifier.updateRaceConfig((c) => c.copyWith(aidStations: updated));
          },
          child: const Text('+ Add aid station'),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Semantics(
      header: true,
      child: Text(label, style: BonkType.sectionLabel),
    ),
  );
}

class _DurationRow extends ConsumerWidget {
  const _DurationRow();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(plannerNotifierProvider).requireValue;
    final notifier = ref.read(plannerNotifierProvider.notifier);
    final dur = state.raceConfig.duration;
    final h = dur.inHours;
    final m = dur.inMinutes % 60;
    return BonkFieldShell(
      label: 'Duration',
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: BonkTextInput(
              key: const Key('setup.duration_hours'),
              value: '$h',
              monoFont: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (v) {
                final newH = int.tryParse(v) ?? h;
                notifier.updateRaceConfig(
                  (c) => c.copyWith(
                    duration: Duration(hours: newH, minutes: m),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 4),
          ExcludeSemantics(
            child: Text(
              'h',
              style: BonkType.mono(size: 11).copyWith(color: BonkTokens.ink3),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 56,
            child: BonkTextInput(
              key: const Key('setup.duration_minutes'),
              value: '$m',
              monoFont: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (v) {
                final newM = int.tryParse(v) ?? m;
                notifier.updateRaceConfig(
                  (c) => c.copyWith(
                    duration: Duration(hours: h, minutes: newM),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 4),
          ExcludeSemantics(
            child: Text(
              'm',
              style: BonkType.mono(size: 11).copyWith(color: BonkTokens.ink3),
            ),
          ),
        ],
      ),
    );
  }
}

final _decimalFormatter = FilteringTextInputFormatter.allow(
  RegExp(r'^\d*\.?\d*$'),
);

class _BodyMassField extends ConsumerWidget {
  const _BodyMassField();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref
        .watch(plannerNotifierProvider)
        .requireValue
        .athleteProfile;
    final notifier = ref.read(plannerNotifierProvider.notifier);
    final isImperial = profile.unitSystem == UnitSystem.imperial;
    final unit = isImperial ? 'lb' : 'kg';
    final storedKg = profile.bodyWeightKg;
    final kg = (storedKg != null && storedKg.isFinite && storedKg > 0)
        ? storedKg
        : 70.0;

    return _MeasurementField(
      inputKey: const Key('setup.body_mass'),
      label: 'Body mass',
      unit: unit,
      value: isImperial ? kgToLb(kg).toStringAsFixed(1) : '${kg.round()}',
      onChanged: (value) {
        final typed = double.tryParse(value);
        if (typed == null || !typed.isFinite || typed <= 0) return;
        notifier.updateAthleteProfile(
          (profile) => profile.copyWith(
            bodyWeightKg: isImperial ? lbToKg(typed) : typed,
          ),
        );
      },
    );
  }
}

class _TotalDistanceField extends ConsumerWidget {
  const _TotalDistanceField();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(plannerNotifierProvider).requireValue;
    final notifier = ref.read(plannerNotifierProvider.notifier);
    final isImperial = state.athleteProfile.unitSystem == UnitSystem.imperial;
    final unit = isImperial ? 'mi' : 'km';
    final km = state.raceConfig.distanceKm;
    final String display;
    if (km == null || !km.isFinite || km <= 0) {
      display = '';
    } else {
      display = isImperial ? kmToMi(km).toStringAsFixed(1) : '${km.round()}';
    }

    return _MeasurementField(
      inputKey: const Key('setup.distance_km'),
      label: 'Total distance',
      unit: unit,
      value: display,
      onChanged: (value) {
        if (value.isEmpty) {
          notifier.updateRaceConfig(
            (config) => config.copyWith(distanceKm: null),
          );
          return;
        }
        final typed = double.tryParse(value);
        if (typed == null || !typed.isFinite) return;
        notifier.updateRaceConfig(
          (config) =>
              config.copyWith(distanceKm: isImperial ? miToKm(typed) : typed),
        );
      },
    );
  }
}

class _MeasurementField extends StatelessWidget {
  final Key inputKey;
  final String label;
  final String unit;
  final String value;
  final ValueChanged<String> onChanged;

  const _MeasurementField({
    required this.inputKey,
    required this.label,
    required this.unit,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => BonkFieldShell(
    label: '$label ($unit)',
    child: Row(
      children: [
        SizedBox(
          width: 80,
          child: BonkTextInput(
            key: inputKey,
            value: value,
            monoFont: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_decimalFormatter],
            onChanged: onChanged,
          ),
        ),
        const SizedBox(width: 4),
        ExcludeSemantics(
          child: Text(
            unit,
            style: BonkType.mono(size: 11).copyWith(color: BonkTokens.ink3),
          ),
        ),
      ],
    ),
  );
}
