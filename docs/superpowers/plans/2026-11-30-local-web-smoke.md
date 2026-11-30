# Local Chrome release smoke check

1. Add `node scripts/smoke-web.mjs <preview-url>`. Use the installed Chrome and Node.js's built-in WebSocket to control it through the Chrome DevTools Protocol. Start Chrome headless with a temporary profile and a loopback debugging endpoint. Leave the separately started preview running when the check exits.
2. Seed an explicit Andalucía Bike Race Stage 3 working-plan fixture before Flutter starts. Check the 80 g/hr plan, then use Chrome input on Bonk's target slider to select 60 g/hr. At both settings check the displayed carb total, timed solid actions, five drink windows, and both SiS pickups.
3. Record uncaught browser errors and failed preview requests from before navigation. Repeat the smoke check against the local release and exercise its failure reporting. Document the command and record verification in the journal.
4. Run repository analysis and all three test suites. Run the Dart quality review, commit the smoke check, and verify the merge into local `main`.
