// ABOUTME: Generates a fueling plan when the working setup has usable fuel.
// ABOUTME: Distinguishes an empty kit from loading and plan errors.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/domain.dart';
import 'planner_notifier.dart';
import 'product_library_provider.dart';

// PB-ARCH-10: an auto-saving planner should fail loudly when state goes
// AsyncError rather than render stale plan data under a banner. unwrapPrevious()
// strips the cached prior value off AsyncError, leaving a clean
// AsyncError(error, stack) for consumers — F1's recovery banner is the
// recovery primitive here, not silent stale-data carryover. The UI branches
// on (hasError, hasValue) independently.
final planProvider = Provider<AsyncValue<FuelingPlan?>>((ref) {
  final asyncState = ref.watch(plannerNotifierProvider);
  final library = ref.watch(productLibraryProvider);
  return asyncState.unwrapPrevious().whenData((state) {
    if (!state.hasUsableFuel(library)) return null;
    return generatePlan(state.raceConfig, state.athleteProfile, library);
  });
});

/// The current load/engine error from the planner notifier, BEFORE
/// planProvider's `unwrapPrevious()` strips it. The recovery banner
/// reads this to render the right branch even when planProvider has a
/// preserved prior value. Returns null on the happy path.
final loadErrorProvider = Provider<Object?>((ref) {
  return ref.watch(plannerNotifierProvider).error;
});
