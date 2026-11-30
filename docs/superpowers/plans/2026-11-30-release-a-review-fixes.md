# Release A Review Fixes Implementation Plan

Approved by Milan. Use the repository’s `tdd-dart` workflow and the [Release A design](../specs/2026-05-21-release-a-plan-experience-design.md). This plan addresses the five findings against `2b26ee4`. Finish the three P2 fixes before making either P3 fix. For each finding, run the new regression against the existing behavior and record the reason it fails before changing production code.

## 1. P2 — Preserve sip instructions within each bottle

- [x] Use the reviewed 60-minute time-based race with 15-minute intervals, 100 g/hr for the first half hour and 30 g/hr for the second, one SiS Beta Fuel drink and two PF 30 gels. Add engine, CLI `plan_table_test.dart`, and Flutter `drink_strip_test.dart` regressions. At 00:30 the first instruction credits 32.5 g (65 g/hr), agreeing with the rolling sample and the cumulative action total after subtracting solids. The remaining half hour credits 9.75 g (19.5 g/hr) from the same bottle. Confirm the displays fail on the existing 42.25 g/hr average.
- [x] Retain each bottle’s identity and total. In `product_allocator.dart`, record the actual credited sip subwindows and combine adjacent credits with the same effective rate. Use the real slot boundaries and retain gaps or pauses if a slot credits zero. Add the timed sip data to `drink_plan.dart` with an empty default for older generated-plan JSON. Cover serde round-trip and the missing-field case. Regenerate the serializer through `build_runner`.
- [x] Use the shared `fueling_readout.dart` formatting in CLI `plan_table.dart`, Flutter `drink_strip.dart`, and the copied plan in `race_plan_text.dart`. Keep the compact readout for a constant-rate bottle and show the time, carb amount, and rate for each part of a variable-rate bottle. Rerun the focused tests, including copied-plan coverage.

## 2. P2 — Keep the product picker reachable

- [x] In the Flutter picker or Setup test, open the real picker at 667 × 375 with device pixel ratio 1. Focus search, apply a 240 px bottom inset, enter a query, and verify that the matching item can be reached and selected with the inset still active. Confirm the existing layout overflows.
- [x] Give the header, search, and results a bounded scrollable layout in `product_picker.dart`. Rerun the regression and existing picker tests for browsing, searching, cancellation, and selection.

## 3. P2 — Generate CLI plans that start with a pickup

- [x] In `plan_command_test.dart`, save the reviewed two-hour plan with an empty starting kit, 15-minute intervals, 60 g/hr steady, and a SiS Beta Fuel pickup at 00:15. Assert successful generation, the timed pickup, and 39 g of carbs. Keep the exit 64 assertion for a plan with no products or refills. Confirm the new case fails at the preflight guard.
- [x] Let `plan generate` proceed when a scheduled pickup resolves against the product catalog. Preserve the empty-plan usage behavior and apply the existing missing-weight caffeine advisory to eligible pickup products. Rerun the CLI tests before starting either P3 fix.

## 4. P3 — Report unavailable refill products

- [x] Add regressions with a valid and a removed product at the same scheduled stop. Assert a `productNotFound` warning with the missing ID, displayed aid number, and time. In the CLI and Flutter readouts, assert the valid pickup remains and the removed ID is labelled unavailable outside the pickup instruction. Cover copied text. Confirm the existing warning/display failures.
- [x] Warn on unresolved IDs at the projected stop in core and exclude them from available refill inventory. Share the resolution of missing and available products between the readouts. Keep stop numbering and timing aligned with `projectAidStops`. Rerun the focused core, CLI, and Flutter tests.

## 5. P3 — Return zero intake totals without usable fuel

- [x] Extend `plan_engine_test.dart` with the reviewed two-hour empty-kit plan at 35 °C and 80% humidity. Assert empty events, bottles, and rolling samples, and zero values for all numeric summary fields. Confirm the old summary reports 1,200 mL. Exercise unavailable fuel and keep existing valid refill-only coverage.
- [x] Keep race setup and relevant diagnostics, and count no intake or environmental water in an empty schedule. Rerun the engine tests.

## Completion checks

- [x] Format changed Dart files and run `bash scripts/verify.sh` and Flutter analysis. Re-run the Andalucía Stage 3 fixture in the CLI and a fresh local web preview at 80 and 60 g/hr. Compare totals, timed actions, bottle instructions, pickups, and rolling peaks. Record the red regressions, results, and decisions in `JOURNAL.md`.
- [x] Run the read-only `dart-quality-reviewer` on the complete task diff.

Commit using the repository hooks, then run `bash scripts/verify.sh --check-generated` with the serializers clean. Push the task branch and verify its GitHub Actions run on the committed SHA. Follow the repository’s merge policy and confirm commit ancestry against freshly fetched `origin/main`.
