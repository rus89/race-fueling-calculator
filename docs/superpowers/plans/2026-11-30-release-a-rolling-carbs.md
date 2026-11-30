# Release A rolling carbs and gut-tolerance checks

1. Pin the rolling intake and gut-tolerance behavior in engine and Flutter tests. Use the Andalucía Stage 3 kit at 80 and 60 g/hr with the same 75 g/hr trained tolerance.
2. Sample the previous hour of planned intake from the timed allocation. Count solids at their scheduled times and spread each slot’s drink carbs over that slot. Use the same samples for the chart and the gut-tolerance check.
3. Put the rolling chart above the action timeline with the planned peak, target band, and warning threshold. Keep the existing critical threshold of 15% above trained tolerance.
4. Run the workspace checks and rebuild the local web preview. Verify both targets in the browser before committing.
