# Release A Setup and Kit Implementation Plan

> Implement each approved task in order using the Superpowers executing-plans workflow and the repository’s `tdd-dart` skill.

Approved by Milan. This plan covers [Release A §7](../specs/2026-05-21-release-a-plan-experience-design.md#7-app--setup-rail-essentials-first). The [empty-kit change](2026-11-30-release-a-empty-kit.md) already landed in `9b8174c`. The Flutter app uses Riverpod for working state and SharedPreferences for persistence.

Keep the 3-hour, 70-kg, 60-g/hr fresh defaults, the saved-plan schema and key, the existing reset and recovery paths, and the explicit Andalucía example. Use the built-in library and existing Bonk controls. The kit, available products, and plan all derive from working state and the library.

## 1. Put essentials first

- [x] Add regressions in `packages/app/test/presentation/panels/setup_rail_test.dart`. A fresh Setup shows duration, body mass, and the 60 g/hr target while Refine is closed. Opening Refine exposes race name, distance, discipline, gut-trained ceiling, distribution, aid stations, and unit system. Switching to imperial updates body mass and total-distance labels and display values while preserving stored kg and km. Update existing tests for moved controls to open Refine before interacting.
- [x] Run `flutter test test/presentation/panels/setup_rail_test.dart` from `packages/app`. Confirm the default layout and Refine tests fail against the existing rail.
- [x] Restructure `packages/app/lib/presentation/panels/setup_rail.dart` into Essentials, Your kit, and Refine. Keep the existing duration and target controls and split the existing mass and distance inputs between Essentials and Refine. Reuse the current edit callbacks. Give Refine an accessible collapsed/expanded control and use `PlannerNotifier.updateAthleteProfile` for the Metric/Imperial choice.
- [x] Rerun the focused tests. Check that toggling Refine preserves edits and works at the existing 280 px rail test width.

## 2. Add the searchable picker and ordered kit

- [x] Add widget regressions in `setup_rail_test.dart`, `packages/app/test/presentation/widgets/inventory_row_test.dart`, and `packages/app/test/presentation/pages/empty_kit_flow_test.dart`. A fresh kit has no rows. Add product opens a browsable list. Search is case-insensitive across brand, product name, and type, with a no-results state. Selecting an item adds one serving and closes the picker. Cancelling leaves the kit intact. Verify existing rows are excluded from the picker, quantity changes preserve row and stored order, and removing a product makes it available again. Load a saved kit with a different order from the library and verify its amounts and ordering.
- [x] Run the affected widget tests from `packages/app`. Confirm the picker and selected-only regressions fail against the inventory wall.
- [x] Add `ProductPicker` in `packages/app/lib/presentation/widgets/product_picker.dart`. Use an accessible dialog, a labelled search input, and a bounded scrolling results list. In Setup, render `RaceConfig.selectedProducts` in saved order with `InventoryRow`, the existing stepper, and a named Remove action. Keep positive counts for selected products. Change quantities in place, append new selections, and update the latest `RaceConfig` after the dialog returns. Keep an unavailable saved selection visible and removable by its ID without discarding it on load.
- [x] Rerun the focused widget tests. Verify the picker and kit remain usable within a narrow rail, including with enlarged text.

## 3. Generate live when there is usable fuel

- [x] Add regressions in `empty_kit_flow_test.dart` and `packages/app/test/presentation/providers/plan_provider_test.dart`. Assert the exact empty prompt on Plan and the initial mobile Setup tab, generation after adding the first usable product, and the return to the empty state after removing the last one. Assert a saved kit with only unavailable IDs or nonpositive quantities remains stored and shows the empty state. Retain the reset, saved kit, named example, and valid refill-only assertions.
- [x] Run the two affected test files from `packages/app`. Confirm the tests for empty copy and unusable selections fail before editing the production gate.
- [x] Make plan availability depend on a positive starting selection or a configured refill that resolves to a product in the library. Keep unavailable rows and existing mixed-kit diagnostics. In `packages/app/lib/presentation/panels/plan_canvas.dart` and the Setup kit, use “Add products to your kit to generate a plan” when fuel is unavailable. Keep the example action and confirmation semantics for the existing empty setup path, and preserve the separate guidance for a usable kit that produces no schedule.
- [x] Rerun the focused tests. Check that Plan and Checks update together on adding and removing fuel.

## 4. Verify the rebuilt web app and workspace

- [x] Run `dart format` on touched Dart files, `flutter analyze` from `packages/app`, and `bash scripts/verify.sh --journal --web` from the root. The workspace analyzer and three test suites should pass, and the existing Chrome smoke should explicitly load `scripts/fixtures/andalucia-stage-3.json` and pass at 80 and 60 g/hr.
- [x] Run `python3 scripts/preview-web.py` and verify the fresh release in Chrome at desktop and mobile sizes with clean working-plan storage. Check visible essentials, collapsed and editable Refine, product search and selection, live schedule, saved kit after reload, and removal back to the empty state. Check for browser errors and failed preview requests. Record actual results in `JOURNAL.md`.

## 5. Review and land

- [x] Run the repository’s read-only `dart-quality-reviewer` on the task diff. Resolve any findings and rerun affected checks.
- Commit on `codex/release-a-setup-kit` with hooks enabled, push the task branch, and wait for its workspace verification to pass. Merge into `main` through the repository’s applicable workflow. Fetch `origin/main` and verify that the landed change is present before completing the goal.
