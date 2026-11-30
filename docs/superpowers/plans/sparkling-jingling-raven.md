# Fix Remaining Gaps in v1 Plan (Round 2)

## Context

Second review of the implementation plan (`docs/superpowers/plans/v1.md`) after the first round of 9 fixes was applied and committed on `fix/plan-gaps`. This review found 5 remaining issues — 2 high (dead code features), 2 medium (runtime crash scenarios), 1 low (consistency bug).

## Files to modify
- `docs/superpowers/plans/v1.md` — all fixes are plan edits

## Fixes

### High #1: `--aid-station` flag is dead code

**Problem:** `plan products add --aid-station` marks a product as aid-station-only, but there's no CLI command to define WHERE aid stations are. `aidStations` in RaceConfig is always `[]`, so the timeline builder never creates `isAidStation: true` slots, and aid-station-only products are never allocated.

**Fix:** Remove `--aid-station` flag from `_PlanProductsAddCommand`. Keep all core models (`AidStation`, `isAidStationOnly` on `ProductSelection`, `isAidStation` on `TimeSlot`) intact for future Flutter app. Add a plan note: "Aid station location management deferred to v2/Flutter — models retained but not exposed via CLI."

**Changes in v1.md:**
- Remove `argParser.addFlag('aid-station', ...)` from `_PlanProductsAddCommand`
- Remove `isAidStation` variable and usage; hardcode `isAidStationOnly: false` in `ProductSelection`
- Remove `--aid-station` from any integration test usage

### High #2: `--strategy custom` is dead code from CLI

**Problem:** Custom strategy is selectable via `--strategy custom`, but there's no `--custom-curve` CLI flag. `customCurve` is always null, so `_distributeCustom()` silently degrades to steady behavior with no warning.

**Fix:** Remove `custom` from CLI strategy options (keep `steady`, `front_load`, `back_load`). Keep all core engine code (`Strategy.custom`, `CurveSegment`, `_distributeCustom()`, its tests) intact for future use. If someone types `--strategy custom`, print a message that it's not available via CLI.

**Changes in v1.md:**
- Update strategy help text to remove "custom"
- Add validation that rejects `custom` with a helpful message
- This also resolves the "silent fallback" issue (Gap 6 below)

### Medium #3: Product allocator crashes on missing product IDs

**Problem:** `productMap[selection.productId]!` force-unwraps at 3 locations. Crashes if a product is referenced by ID but no longer exists (e.g., user deleted a custom product still in a saved plan).

**Fix:** Replace force-unwraps with null checks. Skip missing products. Emit a warning for each missing product.

**Changes in v1.md:**
- In sorting comparator: handle null products (push to end)
- In allocation loop: `final product = productMap[selection.productId]; if (product == null) continue;`
- Add missing-product warnings alongside depletion warnings
- Add test case: selection referencing non-existent product ID → no crash, warning emitted

### Medium #4: Distance-based mode without `--distance` produces empty plan

**Problem:** `--mode distance` without `--distance` creates a config with `distanceBased` mode but null distance. Timeline builder generates zero slots → empty plan with no feedback. (Missing `--interval-km` is handled by a 10km default in core, but user isn't informed.)

**Fix:** Add CLI validation in `_PlanCreateCommand.run()`:
- If `distanceBased` and no `--distance`: print error, abort
- If `distanceBased` and no `--interval-km`: print informational note about 10km default

### Low #5: Missing `validateSchemaVersion` in `loadUserProducts`

**Problem:** `loadProfile` and `loadPlan` both call `validateSchemaVersion()`. `loadUserProducts` skips it — inconsistency.

**Fix:** Add `validateSchemaVersion(decoded, currentVersion: 1)` call after JSON decode. Add test that a products.json with `schema_version: 999` throws `SchemaVersionException`.

## Execution order

1. Fix #5 (trivial, isolated)
2. Fix #3 (isolated to product_allocator, needs new test)
3. Fix #4 (isolated to plan_command)
4. Fix #2 (remove custom from CLI strategy)
5. Fix #1 (remove --aid-station from CLI)

## Verification

After applying fixes:
1. Grep for `--aid-station` — should only appear in core models, not CLI commands
2. Grep for `custom` in strategy help text — should not appear
3. Grep for `productId]!` — no force-unwraps in product_allocator.dart
4. Verify `loadUserProducts` calls `validateSchemaVersion`
5. Verify distance-based mode validation exists in plan_command create
