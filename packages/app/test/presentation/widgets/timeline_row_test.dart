// ABOUTME: Tests visible instructions and accessibility for fueling timeline rows.
// ABOUTME: Covers solid fuel portions and aid-station refill cues.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:race_fueling_app/domain/domain.dart';
import 'package:race_fueling_app/presentation/widgets/timeline_row.dart';

import '../../test_helpers/google_fonts_setup.dart';

void main() {
  setUpAll(setUpGoogleFontsForTests);

  Widget wrap(TimelineRow row) => MaterialApp(home: Scaffold(body: row));

  testWidgets('a gel shows the portion, carbs, and caffeine at its time', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      wrap(
        TimelineRow.fuel(
          const FuelEvent(
            time: Duration(minutes: 45),
            productId: 'test-gel',
            productName: 'Race Gel',
            portion: 1,
            carbs: 25,
            caffeineMg: 100,
          ),
        ),
      ),
    );

    expect(find.text('00:45'), findsOneWidget);
    expect(find.text('Take 1 × Race Gel'), findsOneWidget);
    expect(find.text('25 g carbs · 100 mg caffeine'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        '00:45. Take 1 × Race Gel. 25 g carbs · 100 mg caffeine',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('a half gel shows an actionable half portion', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      wrap(
        TimelineRow.fuel(
          const FuelEvent(
            time: Duration(minutes: 15),
            productId: 'test-gel',
            productName: 'Race Gel',
            portion: 0.5,
            carbs: 12.5,
            caffeineMg: 50,
          ),
        ),
      ),
    );

    expect(find.text('Take ½ × Race Gel'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        '00:15. Take ½ × Race Gel. 12.5 g carbs · 50 mg caffeine',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('a caffeine-free gel omits the caffeine amount', (tester) async {
    await tester.pumpWidget(
      wrap(
        TimelineRow.fuel(
          const FuelEvent(
            time: Duration(minutes: 30),
            productId: 'test-gel',
            productName: 'Race Gel',
            portion: 1,
            carbs: 25,
            caffeineMg: 0,
          ),
        ),
      ),
    );

    expect(find.text('25 g carbs'), findsOneWidget);
    expect(find.textContaining('caffeine'), findsNothing);
  });

  testWidgets('aid stops show how many refill items to collect', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    const time = Duration(hours: 2);
    await tester.pumpWidget(wrap(TimelineRow.aidStation(time, 2)));
    expect(
      find.bySemanticsLabel('02:00. Aid station. Collect 2 refill items'),
      findsOneWidget,
    );

    await tester.pumpWidget(wrap(TimelineRow.aidStation(time, 1)));
    expect(find.text('Collect 1 refill item'), findsOneWidget);

    await tester.pumpWidget(wrap(TimelineRow.aidStation(time, 0)));
    expect(find.textContaining('Collect'), findsNothing);
    expect(find.bySemanticsLabel('02:00. Aid station'), findsOneWidget);
    handle.dispose();
  });
}
