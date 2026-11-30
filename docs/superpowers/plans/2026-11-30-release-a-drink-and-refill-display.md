# Release A drink and refill display

1. Add focused tests for a half portion, a refill at 01:23 whose sip window starts at 01:30, and a solids-only plan. Check that CLI cumulative carbs come from the engine’s event totals, including drink credit before and between events.
2. Use the credited amount and duration of each bottle window for its planned sip rate. Show volume per hour where the product supplies a bottle volume, with mixed servings per hour as the fallback. Use the race’s aid-station projection for pickup times so a refill can appear before its bottle window. Keep the allocator’s schedule and carb totals intact.
3. Add a Flutter drink strip above the action timeline, and give the CLI a separate drink and refill block. Keep solid fuel and aid stops in the timed lists. Use product names for scheduled pickups and retain elapsed times.
4. Verify Andalucía Stage 3 at 80 and 60 g/hr through the CLI and rebuilt local web preview. Compare the CLI’s event rows, drink windows, and totals with the generated plan.
5. Run workspace and Flutter analysis, all three test suites, and the Dart quality review. Commit on a task branch, merge into `main`, and verify the landed commit.
