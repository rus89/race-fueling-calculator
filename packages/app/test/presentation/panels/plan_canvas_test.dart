// ABOUTME: Widget tests for PlanCanvas — header stats and timeline rendering.
// ABOUTME: Checks plan actions, headline stats, race title, and recovery states.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:race_fueling_app/data/plan_storage.dart';
import 'package:race_fueling_app/domain/domain.dart';
import 'package:race_fueling_app/domain/planner_state.dart';
import 'package:race_fueling_app/presentation/panels/plan_canvas.dart';
import 'package:race_fueling_app/presentation/providers/plan_storage_provider.dart';
import 'package:race_fueling_app/presentation/widgets/stat_card.dart';

import '../../test_helpers/fake_plan_storage.dart';
import '../../test_helpers/google_fonts_setup.dart';

void main() {
  setUpAll(setUpGoogleFontsForTests);

  Widget wrap(FakePlanStorage fake) => ProviderScope(
    overrides: [planStorageProvider.overrideWithValue(fake)],
    child: const MaterialApp(home: Scaffold(body: PlanCanvas())),
  );

  Future<List<String>> captureDebugOutput(
    Future<void> Function() action,
  ) async {
    final messages = <String>[];
    final previous = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) messages.add(message);
    };
    try {
      await action();
      return messages;
    } finally {
      debugPrint = previous;
    }
  }

  final statGridWrap = find.ancestor(
    of: find.text('Avg carbs / hr'),
    matching: find.byType(Wrap),
  );

  Future<void> sizeCanvas(WidgetTester tester) async {
    // Wide enough that the 6-column stat grid lays out at the canvas's
    // production widths; tall enough that the timeline + grid don't
    // overflow inside the SingleChildScrollView during layout.
    await tester.binding.setSurfaceSize(const Size(1200, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  testWidgets(
    'mixed aid refills count available products and label missing IDs',
    (tester) async {
      await sizeCanvas(tester);
      final handle = tester.ensureSemantics();
      final seed = PlannerState.andaluciaStage3Example();
      await tester.pumpWidget(
        wrap(
          FakePlanStorage()
            ..loaded = seed.copyWith(
              raceConfig: seed.raceConfig.copyWith(
                aidStations: const [
                  AidStation(
                    timeMinutes: 53,
                    refill: [
                      'precision-pf30-gel',
                      'sis-beta-fuel-drink',
                      'removed-id',
                    ],
                  ),
                ],
              ),
            ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel(
          '00:53. Aid station. Collect 2 refill items · Precision Fuel PF 30 Gel · SiS Beta Fuel Drink · Unavailable: removed-id',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Collect 3 refill items'), findsNothing);
      handle.dispose();
    },
  );

  group('Copy race plan', () {
    final copyAction = find.text('Copy race plan');

    void stubClipboard(Future<Object?> Function(MethodCall) handler) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, handler);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });
    }

    testWidgets('copies the displayed schedule before announcing success', (
      tester,
    ) async {
      await sizeCanvas(tester);
      final clipboardGate = Completer<void>();
      addTearDown(() {
        if (!clipboardGate.isCompleted) clipboardGate.complete();
      });
      String? copied;
      stubClipboard((call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
          await clipboardGate.future;
        }
        return null;
      });
      await tester.pumpWidget(
        wrap(FakePlanStorage()..loaded = PlannerState.andaluciaStage3Example()),
      );
      await tester.pumpAndSettle();
      expect(copyAction, findsOneWidget);
      expect(
        tester
            .getSemantics(copyAction)
            .getSemanticsData()
            .flagsCollection
            .isButton,
        isTrue,
      );
      await tester.tap(copyAction);
      await tester.pump();
      expect(copied, contains('Andalucía Bike Race — Stage 3'));
      expect(copied, contains('00:30'));
      expect(copied, contains('Take ½ × Precision Fuel PF 30 Gel'));
      expect(copied, contains('00:00–01:00'));
      expect(copied, contains('325 mL/hr (52 g carbs/hr)'));
      expect(copied, contains('0.65 serving'));
      expect(copied, contains('52 g carbs'));
      expect(copied, contains('01:30'));
      expect(copied, contains('SiS Beta Fuel Drink'));
      expect(find.text('Race plan copied'), findsNothing);
      clipboardGate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Race plan copied'), findsOneWidget);
      expect(
        tester
            .getSemantics(find.text('Race plan copied'))
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('announces a failed clipboard write without success', (
      tester,
    ) async {
      await sizeCanvas(tester);
      stubClipboard((call) async {
        if (call.method == 'Clipboard.setData') {
          throw PlatformException(code: 'clipboard-denied');
        }
        return null;
      });
      await tester.pumpWidget(
        wrap(FakePlanStorage()..loaded = PlannerState.andaluciaStage3Example()),
      );
      await tester.pumpAndSettle();
      await tester.tap(copyAction);
      await tester.pumpAndSettle();
      final failure = find.text('Could not copy race plan. Try again.');
      expect(failure, findsOneWidget);
      expect(find.text('Race plan copied'), findsNothing);
      expect(
        tester
            .getSemantics(failure)
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('is absent while loading and for an empty kit', (tester) async {
      await sizeCanvas(tester);
      final gate = Completer<void>();
      final fake = FakePlanStorage()..loadGate = gate;
      await tester.pumpWidget(wrap(fake));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(copyAction, findsNothing);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('No plan yet.'), findsOneWidget);
      expect(copyAction, findsNothing);
    });

    testWidgets('is absent when the generated schedule is empty', (
      tester,
    ) async {
      await sizeCanvas(tester);
      final example = PlannerState.andaluciaStage3Example();
      await tester.pumpWidget(
        wrap(
          FakePlanStorage()
            ..loaded = example.copyWith(
              raceConfig: example.raceConfig.copyWith(duration: Duration.zero),
            ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No plan yet.'), findsOneWidget);
      expect(copyAction, findsNothing);
    });

    testWidgets('is absent on a load error', (tester) async {
      await sizeCanvas(tester);
      final messages = await captureDebugOutput(() async {
        await tester.pumpWidget(
          wrap(
            FakePlanStorage()
              ..loadError = const PlanStorageException('corrupt blob'),
          ),
        );
        await tester.pumpAndSettle();
      });
      expect(messages.join('\n'), contains('PlanCanvas error:'));
      expect(copyAction, findsNothing);
    });

    testWidgets('copies a drink-only schedule', (tester) async {
      await sizeCanvas(tester);
      String? copied;
      stubClipboard((call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      final seed = PlannerState.seed();
      await tester.pumpWidget(
        wrap(
          FakePlanStorage()
            ..loaded = seed.copyWith(
              raceConfig: seed.raceConfig.copyWith(
                duration: const Duration(hours: 1),
                selectedProducts: const [
                  ProductSelection(
                    productId: 'sis-beta-fuel-drink',
                    quantity: 1,
                  ),
                ],
                aidStations: const [],
              ),
            ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Take '), findsNothing);
      expect(copyAction, findsOneWidget);
      await tester.tap(copyAction);
      await tester.pumpAndSettle();
      expect(copied, contains('Untitled race'));
      expect(copied, contains('00:00–01:00'));
      expect(copied, contains('SiS Beta Fuel Drink'));
      expect(copied, isNot(contains('Take ')));
      expect(find.text('Race plan copied'), findsOneWidget);
    });

    testWidgets('copies a scheduled pickup without any bottle window', (
      tester,
    ) async {
      await sizeCanvas(tester);
      String? copied;
      stubClipboard((call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      final seed = PlannerState.seed();
      await tester.pumpWidget(
        wrap(
          FakePlanStorage()
            ..loaded = seed.copyWith(
              raceConfig: seed.raceConfig.copyWith(
                duration: const Duration(hours: 1),
                targetCarbsGPerHr: 30,
                selectedProducts: const [],
                aidStations: const [
                  AidStation(timeMinutes: 60, refill: ['sis-beta-fuel-drink']),
                ],
              ),
            ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('mL/hr'), findsNothing);
      expect(copyAction, findsOneWidget);
      await tester.tap(copyAction);
      await tester.pumpAndSettle();
      expect(copied, contains('01:00'));
      expect(copied, contains('SiS Beta Fuel Drink'));
      expect(copied, contains('01:00 · Aid 1 · Collect SiS Beta Fuel Drink'));
      expect(find.text('Race plan copied'), findsOneWidget);
    });

    testWidgets('remains reachable at 320px with 200% text', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      stubClipboard((call) async => null);
      final fake = FakePlanStorage()
        ..loaded = PlannerState.andaluciaStage3Example();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [planStorageProvider.overrideWithValue(fake)],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const Scaffold(body: PlanCanvas()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(copyAction, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(copyAction);
      await tester.tap(copyAction);
      await tester.pumpAndSettle();
      expect(find.text('Race plan copied'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('renders 6 stat cards and race title', (tester) async {
    await sizeCanvas(tester);
    final fake = FakePlanStorage()
      ..loaded = PlannerState.andaluciaStage3Example();
    await tester.pumpWidget(wrap(fake));
    await tester.pumpAndSettle();
    expect(find.text('Avg carbs / hr'), findsOneWidget);
    expect(find.text('Total carbs'), findsOneWidget);
    expect(find.text('Glu : Fru'), findsOneWidget);
    expect(find.text('Caffeine'), findsOneWidget);
    expect(find.text('Fluid w/ fuel'), findsOneWidget);
    expect(find.text('Items'), findsOneWidget);
  });

  testWidgets('renders the race name as the canvas title', (tester) async {
    await sizeCanvas(tester);
    final fake = FakePlanStorage()
      ..loaded = PlannerState.andaluciaStage3Example();
    await tester.pumpWidget(wrap(fake));
    await tester.pumpAndSettle();
    expect(find.text('Andalucía Bike Race — Stage 3'), findsOneWidget);
  });

  testWidgets('shows timed sip windows and half gels for the XCM example', (
    tester,
  ) async {
    await sizeCanvas(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      wrap(FakePlanStorage()..loaded = PlannerState.andaluciaStage3Example()),
    );
    await tester.pumpAndSettle();

    final firstBottle = find.bySemanticsLabel(
      'SiS Beta Fuel Drink. Bottle 1. 00:00–01:00. 325 mL/hr (52 g carbs/hr). 0.65 serving · 52 g carbs',
    );
    final firstGel = find.bySemanticsLabel(
      '00:30. Take ½ × Precision Fuel PF 30 Gel. 15 g carbs',
    );
    final aidStop = find.bySemanticsLabel(
      '01:30. Aid station. Collect 1 refill item · SiS Beta Fuel Drink',
    );
    final gelAtAid = find.bySemanticsLabel(
      '01:30. Take ½ × Precision Fuel PF 30 Gel. 15 g carbs',
    );
    final lastBottle = find.bySemanticsLabel(
      'Maurten Drink Mix 160. Bottle 1. 04:00–04:30. 500 mL/hr (40 g carbs/hr). 0.5 serving · 20 g carbs',
    );

    expect(firstBottle, findsOneWidget);
    expect(firstGel, findsOneWidget);
    expect(aidStop, findsOneWidget);
    expect(gelAtAid, findsOneWidget);
    expect(lastBottle, findsOneWidget);
    expect(
      tester.getTopLeft(firstBottle).dy,
      lessThan(tester.getTopLeft(firstGel).dy),
    );
    expect(
      tester.getTopLeft(lastBottle).dy,
      lessThan(tester.getTopLeft(firstGel).dy),
    );
    expect(
      tester.getTopLeft(aidStop).dy,
      lessThan(tester.getTopLeft(gelAtAid).dy),
    );
    expect(find.byKey(const Key('bar.target')), findsNothing);
    expect(find.text('sipping bottle'), findsNothing);
    handle.dispose();
  });

  testWidgets('keeps drink windows in a dedicated strip above solid actions', (
    tester,
  ) async {
    await sizeCanvas(tester);
    await tester.pumpWidget(
      wrap(FakePlanStorage()..loaded = PlannerState.andaluciaStage3Example()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Drinks & refills'), findsOneWidget);
    expect(find.textContaining('325 mL/hr (52 g carbs/hr)'), findsWidgets);
    expect(
      find.text('Aid 1 · 01:30 · Refill SiS Beta Fuel Drink'),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.text('Drinks & refills')).dy,
      lessThan(tester.getTopLeft(find.text('Fueling timeline')).dy),
    );
  });

  testWidgets('shows pickup at 01:23 before its 01:30 sip window', (
    tester,
  ) async {
    await sizeCanvas(tester);
    final seed = PlannerState.seed();
    final fake = FakePlanStorage()
      ..loaded = seed.copyWith(
        raceConfig: seed.raceConfig.copyWith(
          duration: const Duration(minutes: 105),
          selectedProducts: const [
            ProductSelection(productId: 'sis-beta-fuel-drink', quantity: 1),
          ],
          aidStations: const [
            AidStation(timeMinutes: 83, refill: ['sis-beta-fuel-drink']),
          ],
        ),
      );
    await tester.pumpWidget(wrap(fake));
    await tester.pumpAndSettle();
    expect(
      find.text('Aid 1 · 01:23 · Refill SiS Beta Fuel Drink'),
      findsOneWidget,
    );
    expect(find.textContaining('01:30–01:45'), findsOneWidget);
    expect(find.textContaining('01:23–01:45'), findsNothing);
  });

  testWidgets(
    'keeps a scheduled drink pickup even when it has no bottle window',
    (tester) async {
      await sizeCanvas(tester);
      final seed = PlannerState.seed();
      final fake = FakePlanStorage()
        ..loaded = seed.copyWith(
          raceConfig: seed.raceConfig.copyWith(
            duration: const Duration(hours: 1),
            targetCarbsGPerHr: 30,
            selectedProducts: const [],
            aidStations: const [
              AidStation(timeMinutes: 60, refill: ['sis-beta-fuel-drink']),
            ],
          ),
        );
      await tester.pumpWidget(wrap(fake));
      await tester.pumpAndSettle();
      expect(find.text('Drinks & refills'), findsOneWidget);
      expect(
        find.text('Aid 1 · 01:00 · Refill SiS Beta Fuel Drink'),
        findsOneWidget,
      );
      expect(find.textContaining('mL/hr'), findsNothing);
    },
  );

  testWidgets(
    'a solids-only plan omits the drink strip and keeps half portions',
    (tester) async {
      await sizeCanvas(tester);
      final seed = PlannerState.seed();
      final fake = FakePlanStorage()
        ..loaded = seed.copyWith(
          raceConfig: seed.raceConfig.copyWith(
            duration: const Duration(hours: 1),
            targetCarbsGPerHr: 30,
            selectedProducts: const [
              ProductSelection(productId: 'precision-pf30-gel', quantity: 3),
            ],
            aidStations: const [],
          ),
        );
      await tester.pumpWidget(wrap(fake));
      await tester.pumpAndSettle();
      expect(find.text('Drinks & refills'), findsNothing);
      expect(find.text('Fueling timeline'), findsOneWidget);
      expect(find.text('Take ½ × Precision Fuel PF 30 Gel'), findsWidgets);
    },
  );

  testWidgets('shows a loading indicator while planner state is loading', (
    tester,
  ) async {
    await sizeCanvas(tester);
    final fake = FakePlanStorage()..loadGate = Completer<void>();
    await tester.pumpWidget(wrap(fake));
    await tester.pump(); // one frame, build() in flight
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    fake.loadGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('loading indicator has Semantics liveRegion + label', (
    tester,
  ) async {
    await sizeCanvas(tester);
    final fake = FakePlanStorage()..loadGate = Completer<void>();
    await tester.pumpWidget(wrap(fake));
    await tester.pump();
    final handle = tester.ensureSemantics();
    final data = tester
        .getSemantics(find.byType(CircularProgressIndicator))
        .getSemanticsData();
    expect(data.label, contains('Loading'));
    expect(
      data.flagsCollection.isLiveRegion,
      isTrue,
      reason: 'Loading indicator should announce dynamically',
    );
    fake.loadGate!.complete();
    await tester.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('empty race name renders "Untitled race"', (tester) async {
    await sizeCanvas(tester);
    final emptyNameSeed = PlannerState.seed();
    final fake = FakePlanStorage()
      ..loaded = emptyNameSeed.copyWith(
        raceConfig: emptyNameSeed.raceConfig.copyWith(name: ''),
      );
    await tester.pumpWidget(wrap(fake));
    await tester.pumpAndSettle();
    expect(find.text('Untitled race'), findsOneWidget);
  });

  testWidgets('long race name truncates with ellipsis at 2 lines', (
    tester,
  ) async {
    await sizeCanvas(tester);
    final seed = PlannerState.seed();
    final longName = 'A' * 200;
    final fake = FakePlanStorage()
      ..loaded = seed.copyWith(
        raceConfig: seed.raceConfig.copyWith(name: longName),
      );
    await tester.pumpWidget(wrap(fake));
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.text(longName));
    expect(text.maxLines, 2);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('race name has Semantics header flag', (tester) async {
    await sizeCanvas(tester);
    final fake = FakePlanStorage()
      ..loaded = PlannerState.andaluciaStage3Example();
    await tester.pumpWidget(wrap(fake));
    await tester.pumpAndSettle();
    final handle = tester.ensureSemantics();
    final data = tester
        .getSemantics(find.text('Andalucía Bike Race — Stage 3'))
        .getSemanticsData();
    expect(data.flagsCollection.isHeader, isTrue);
    handle.dispose();
  });

  testWidgets('Glu:Fru ratio rendering matches glucose/fructose direction', (
    tester,
  ) async {
    await sizeCanvas(tester);
    final fake = FakePlanStorage()
      ..loaded = PlannerState.andaluciaStage3Example();
    await tester.pumpWidget(wrap(fake));
    await tester.pumpAndSettle();
    // The Andalucía example produces more glucose than fructose, so the
    // glucose/fructose ratio is > 1. The StatCard's Semantics label is
    // the source of truth for the displayed value (RichText doesn't match
    // find.text reliably).
    final handle = tester.ensureSemantics();
    final cards = tester.widgetList(find.byType(StatCard));
    final gluFruLabel = cards
        .map(
          (w) => tester.getSemantics(find.byWidget(w)).getSemanticsData().label,
        )
        .firstWhere((l) => l.startsWith('Glu : Fru'));
    final match = RegExp(r'(\d+\.\d+):1').firstMatch(gluFruLabel);
    expect(match, isNotNull, reason: 'expected "X.YZ:1" in $gluFruLabel');
    final printed = double.parse(match!.group(1)!);
    expect(printed, greaterThan(1.0));
    handle.dispose();
  });

  testWidgets('timed actions render with the engine’s default interval', (
    tester,
  ) async {
    await sizeCanvas(tester);
    final seed = PlannerState.andaluciaStage3Example();
    final fake = FakePlanStorage()
      ..loaded = seed.copyWith(
        raceConfig: RaceConfig.fromJson({
          ...seed.raceConfig.toJson(),
          'intervalMinutes': null,
        }),
      );
    await tester.pumpWidget(wrap(fake));
    await tester.pumpAndSettle();
    expect(find.text('Bottle 1 · 00:00–01:00'), findsOneWidget);
    expect(find.text('Sip SiS Beta Fuel Drink'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders without overflow at 200% text scale', (tester) async {
    await tester.binding.setSurfaceSize(const Size(2400, 3200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fake = FakePlanStorage()
      ..loaded = PlannerState.andaluciaStage3Example();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
        child: ProviderScope(
          overrides: [planStorageProvider.overrideWithValue(fake)],
          child: const MaterialApp(home: Scaffold(body: PlanCanvas())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // F1c-RESPONSIVE: the stat grid collapses to Wrap below 880px so the
    // 200% text-scale surface doesn't overflow. 2400×3200 with 2× scale
    // exercises the wide branch — pin that contract.
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'stat grid collapses to wrap layout below 880px without overflow',
    (tester) async {
      // Pump at a narrow viewport so _StatsGrid takes the Wrap branch.
      // The six cards must all remain findable and no horizontal overflow
      // can occur (RenderFlex overflow throws an Exception during paint).
      await tester.binding.setSurfaceSize(const Size(600, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final fake = FakePlanStorage()
        ..loaded = PlannerState.andaluciaStage3Example();
      await tester.pumpWidget(wrap(fake));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Avg carbs / hr'), findsOneWidget);
      expect(find.text('Total carbs'), findsOneWidget);
      expect(find.text('Glu : Fru'), findsOneWidget);
      expect(find.text('Caffeine'), findsOneWidget);
      expect(find.text('Fluid w/ fuel'), findsOneWidget);
      expect(find.text('Items'), findsOneWidget);

      // F1c-WRAP-SHAPE: the 2-up Wrap composes exactly one Wrap with six
      // SizedBox children sized to (innerWidth - space4) / 2. Pin the
      // shape so a regression to GridView or three-column Row shows here.
      expect(statGridWrap, findsOneWidget);
      final wrapWidget = tester.widget<Wrap>(statGridWrap);
      final sizedBoxes = wrapWidget.children.whereType<SizedBox>().toList();
      expect(sizedBoxes.length, 6);
      // Each SizedBox width = (innerWidth - 16) / 2 and all are equal.
      // Probe the LayoutBuilder's effective inner width via the first card
      // and assert the others are within 1px (rounding).
      final firstWidth = sizedBoxes.first.width!;
      expect(firstWidth, greaterThan(0));
      for (final box in sizedBoxes) {
        expect(box.width, closeTo(firstWidth, 1.0));
      }
    },
  );

  testWidgets('stat grid uses Row layout at exactly 880px inner width', (
    tester,
  ) async {
    // Boundary check: 880px is the wrap-below threshold INSIDE _StatsGrid's
    // LayoutBuilder. The canvas applies 28+28 horizontal padding, so a
    // 936px surface yields exactly 880px inner. At >= 880px inner the grid
    // uses IntrinsicHeight + Row, NOT Wrap.
    await tester.binding.setSurfaceSize(const Size(936, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fake = FakePlanStorage()
      ..loaded = PlannerState.andaluciaStage3Example();
    await tester.pumpWidget(wrap(fake));
    await tester.pumpAndSettle();
    expect(find.byType(IntrinsicHeight), findsOneWidget);
    expect(statGridWrap, findsNothing);
  });

  testWidgets('stat grid uses Wrap layout at 879px inner width', (
    tester,
  ) async {
    // Boundary check: 879px inner (935px surface) is just below the
    // threshold; Wrap branch.
    await tester.binding.setSurfaceSize(const Size(935, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fake = FakePlanStorage()
      ..loaded = PlannerState.andaluciaStage3Example();
    await tester.pumpWidget(wrap(fake));
    await tester.pumpAndSettle();
    expect(statGridWrap, findsOneWidget);
    expect(find.byType(IntrinsicHeight), findsNothing);
  });

  testWidgets('empty plan renders empty-state CTA and hides stat grid', (
    tester,
  ) async {
    await sizeCanvas(tester);
    // A zero-duration race produces no fuel events or sip windows.
    // This is the path the empty-state CTA catches (the user
    // cleared duration or hasn't set one yet).
    final seed = PlannerState.andaluciaStage3Example();
    final fake = FakePlanStorage()
      ..loaded = seed.copyWith(
        raceConfig: seed.raceConfig.copyWith(duration: Duration.zero),
      );
    await tester.pumpWidget(wrap(fake));
    await tester.pumpAndSettle();
    // Empty-state CTA copy is visible.
    expect(find.text('No plan yet.'), findsOneWidget);
    expect(
      find.text(
        'Set a duration and add at least one product in Setup to compute '
        'your plan.',
      ),
      findsOneWidget,
    );
    // The empty-state explanatory copy is the entire affordance — no button
    // that destroys in-progress work. F1c review HIGH#1.
    expect(find.byType(FilledButton), findsNothing);
    // The stat grid is replaced, not stacked above — labels must not appear.
    expect(find.text('Avg carbs / hr'), findsNothing);
    expect(find.text('Total carbs'), findsNothing);
    expect(find.text('Rolling carbs / hr'), findsNothing);
    // Race-name header at the top of _Body stays visible.
    expect(find.text('Andalucía Bike Race — Stage 3'), findsOneWidget);
  });

  testWidgets(
    'PlanStorageException → "Saved plan unreadable — see recovery options."',
    (tester) async {
      await sizeCanvas(tester);
      final fake = FakePlanStorage()
        ..loadError = const PlanStorageException('corrupt blob');
      final messages = await captureDebugOutput(() async {
        await tester.pumpWidget(wrap(fake));
        await tester.pumpAndSettle();
      });
      // F1b: storage-layer failures get the "Saved plan unreadable" copy
      // and signpost the banner (layout-agnostic copy — banner may be
      // above or beside the canvas depending on viewport). Raw error text
      // must not leak into UI.
      expect(
        find.text('Saved plan unreadable — see recovery options.'),
        findsOneWidget,
      );
      expect(find.textContaining('corrupt blob'), findsNothing);
      expect(messages.join('\n'), contains('PlanStorage.load failed:'));
      expect(messages.join('\n'), contains('PlanCanvas error:'));
    },
  );

  testWidgets(
    'non-storage error → "Couldn\'t compute plan — see recovery options."',
    (tester) async {
      await sizeCanvas(tester);
      final fake = FakePlanStorage()..loadError = StateError('boom');
      final messages = await captureDebugOutput(() async {
        await tester.pumpWidget(wrap(fake));
        await tester.pumpAndSettle();
      });
      // F1b: anything other than PlanStorageException reads as an engine
      // failure — the canvas surfaces the generic compute-failed copy.
      expect(
        find.text("Couldn't compute plan — see recovery options."),
        findsOneWidget,
      );
      expect(find.textContaining('boom'), findsNothing);
      expect(
        messages.join('\n'),
        contains('PlanStorage.load failed: Bad state: boom'),
      );
      expect(
        messages.join('\n'),
        contains('PlanCanvas error: Bad state: boom'),
      );
    },
  );
}
