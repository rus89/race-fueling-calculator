// ABOUTME: Tests the structured warning text and severity styling in FlagCard.
// ABOUTME: Covers composed semantics and wrapping at large text sizes.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:race_fueling_app/presentation/theme/tokens.dart';
import 'package:race_fueling_app/presentation/widgets/flag_card.dart';
import 'package:race_fueling_core/core.dart';

import '../../test_helpers/google_fonts_setup.dart';

void main() {
  setUpAll(setUpGoogleFontsForTests);

  final critical = Warning(
    severity: Severity.critical,
    code: WarningCode.aidStationUndefined,
    title: 'Aid station #2 — location missing',
    detail: 'Set a time or distance — this aid station cannot be placed yet.',
  );
  final advisory = Warning(
    severity: Severity.advisory,
    code: WarningCode.fuelingGap,
    title: 'Long gap before fueling',
    detail: '40-minute gap before intake at 01:00.',
  );

  testWidgets('renders the full title and detail with the critical label', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: FlagCard(warning: critical)),
      ),
    );
    expect(find.text(critical.title), findsOneWidget);
    expect(
      tester.widget<Text>(find.text(critical.detail)).style?.color,
      BonkTokens.ink2,
    );
    expect(
      tester.widget<Text>(find.text('CRITICAL')).style?.color,
      BonkTokens.ink,
    );
  });

  testWidgets('renders the advisory label in ink', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: FlagCard(warning: advisory)),
      ),
    );
    expect(
      tester.widget<Text>(find.text('ADVISORY')).style?.color,
      BonkTokens.ink,
    );
  });

  testWidgets('announces severity, title, and detail once per card', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              FlagCard(warning: critical),
              FlagCard(warning: advisory),
            ],
          ),
        ),
      ),
    );
    expect(
      find.bySemanticsLabel('Critical. ${critical.title}. ${critical.detail}'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Advisory. ${advisory.title}. ${advisory.detail}'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('wraps details at 200% text scale', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: Scaffold(
            body: SizedBox(width: 320, child: FlagCard(warning: critical)),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.widget<Text>(find.text(critical.detail)).maxLines, isNull);
  });

  testWidgets('renders a previously serialized warning with empty detail', (
    tester,
  ) async {
    final restored = Warning.fromJson({'severity': 'advisory', 'message': ''});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: FlagCard(warning: restored)),
      ),
    );
    expect(find.text('Plan warning'), findsOneWidget);
    expect(find.text('ADVISORY'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('side rule color and width match the severity styling', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              FlagCard(warning: critical),
              FlagCard(warning: advisory),
            ],
          ),
        ),
      ),
    );
    final containers = tester.widgetList<Container>(
      find.descendant(
        of: find.byType(FlagCard),
        matching: find.byType(Container),
      ),
    );
    final rules = containers.map((container) {
      final decoration = container.decoration as BoxDecoration;
      return (decoration.border as Border).left;
    });
    expect(rules, [
      const BorderSide(color: BonkTokens.bad, width: 3),
      const BorderSide(color: BonkTokens.warn, width: 3),
    ]);
  });
}
