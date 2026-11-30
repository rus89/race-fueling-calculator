// ABOUTME: End-to-end smoke flow — load the example, raise target above gut
// ABOUTME: tolerance via the notifier, confirm validator warning renders.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:race_fueling_app/app.dart';
import 'package:race_fueling_app/presentation/providers/planner_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setPrefix(
    'bonk_test.planner_flow.${DateTime.now().microsecondsSinceEpoch}.',
  );

  testWidgets(
    'example loads from empty storage and higher target triggers warning',
    (tester) async {
      final preferences = await SharedPreferences.getInstance();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await preferences.clear();
      });
      await tester.binding.setSurfaceSize(const Size(1600, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const ProviderScope(child: BonkApp()));
      await tester.pumpAndSettle();

      expect(find.text('Untitled race'), findsOneWidget);
      await tester.tap(find.text('Load Andalucía Stage 3 example'));
      await tester.pumpAndSettle();

      // The explicitly selected example should be visible.
      expect(find.text('Andalucía Bike Race — Stage 3'), findsOneWidget);
      expect(find.textContaining('Target intake — 80 g/hr'), findsOneWidget);

      // Push the target above gut tolerance via the notifier. Tester.drag on
      // a Slider is non-deterministic across surface sizes — driving the
      // notifier directly keeps the test stable while still exercising the
      // recompute + warning path end-to-end. The example gutToleranceGPerHr is
      // 75 g/hr; 110 sits comfortably above the 1.15× threshold.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(BonkApp)),
      );
      container
          .read(plannerNotifierProvider.notifier)
          .updateRaceConfig((c) => c.copyWith(targetCarbsGPerHr: 110));
      await tester.pumpAndSettle();

      expect(find.text('Gut tolerance exceeded'), findsOneWidget);
    },
  );
}
