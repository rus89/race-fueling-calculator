// ABOUTME: Tests for the PlanCommand — create, list, show, delete, products,
// ABOUTME: and generate subcommands covering flag validation and persistence.
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:race_fueling_cli/src/cli/exit_codes.dart';
import 'package:race_fueling_cli/src/cli/runner.dart';
import 'package:race_fueling_cli/src/commands/plan_command.dart';
import 'package:race_fueling_cli/src/storage/file_storage_adapter.dart';
import 'package:race_fueling_core/core.dart';
import 'package:test/test.dart';

import '../support/capture.dart';

void main() {
  late Directory tempDir;
  late FileStorageAdapter storage;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('race_fueling_plan_test_');
    storage = FileStorageAdapter(baseDir: tempDir.path);
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  CommandRunner<void> buildRunner({
    bool isTty = false,
    String? Function()? readLine,
  }) {
    return CommandRunner<void>(
      'fuel',
      'test',
    )..addCommand(PlanCommand(storage, isTty: () => isTty, readLine: readLine));
  }

  Future<void> seedProfile({double? weightKg = 70.0}) async {
    await storage.saveProfile(
      AthleteProfile(
        gutToleranceGPerHr: 85.0,
        unitSystem: UnitSystem.metric,
        bodyWeightKg: weightKg,
      ),
    );
  }

  group('plan create', () {
    test('persists a plan with the expected slug and defaults', () async {
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h30m',
          '--target',
          '75',
        ]);
      });

      expect(code, kExitSuccess);
      expect(captured.stderr, isEmpty);
      expect(captured.stdout, contains('Plan "foo" created.'));
      expect(captured.stdout, contains('fuel plan products add'));

      final loaded = await storage.loadPlan('foo');
      expect(loaded, isNotNull);
      expect(loaded!.name, 'Foo');
      expect(loaded.duration, const Duration(hours: 3, minutes: 30));
      expect(loaded.targetCarbsGPerHr, 75.0);
      expect(loaded.strategy, Strategy.steady);
      expect(loaded.timelineMode, TimelineMode.timeBased);
      expect(loaded.selectedProducts, isEmpty);
    });

    test('rejects unparseable --duration with kExitUsage', () async {
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          'banana',
          '--target',
          '75',
        ]);
      });

      expect(code, kExitUsage);
      expect(captured.stderr, contains('--duration'));
      expect(await storage.listPlans(), isEmpty);
    });

    test('rejects --target 0 with kExitUsage and mentions --target', () async {
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h',
          '--target',
          '0',
        ]);
      });

      expect(code, kExitUsage);
      expect(captured.stderr, contains('--target'));
      expect(captured.stderr, contains('positive'));
      expect(await storage.listPlans(), isEmpty);
    });

    test('rejects --interval 0 in time mode with kExitUsage', () async {
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h',
          '--target',
          '75',
          '--interval',
          '0',
        ]);
      });

      expect(code, kExitUsage);
      expect(captured.stderr, contains('--interval'));
      expect(captured.stderr, contains('positive'));
    });

    test('rejects --distance 0 in distance mode with kExitUsage', () async {
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h',
          '--target',
          '75',
          '--mode',
          'distance',
          '--distance',
          '0',
          '--interval-km',
          '10',
        ]);
      });

      expect(code, kExitUsage);
      expect(captured.stderr, contains('--distance'));
      expect(captured.stderr, contains('positive'));
    });

    test('rejects --interval-km 0 in distance mode with kExitUsage', () async {
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h',
          '--target',
          '75',
          '--mode',
          'distance',
          '--distance',
          '100',
          '--interval-km',
          '0',
        ]);
      });

      expect(code, kExitUsage);
      expect(captured.stderr, contains('--interval-km'));
      expect(captured.stderr, contains('positive'));
    });

    test(
      'rejects unknown --strategy with UsageException listing valid values',
      () async {
        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '3h',
            '--target',
            '75',
            '--strategy',
            'zzz',
          ]);
        });

        expect(code, kExitUsage);
        expect(captured.stderr, contains('--strategy must be one of'));
        expect(captured.stderr, contains('steady'));
        expect(captured.stderr, contains('front-load'));
        expect(captured.stderr, contains('back-load'));
      },
    );

    test(
      'rejects --strategy custom with CLI-unsupported UsageException',
      () async {
        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '3h',
            '--target',
            '75',
            '--strategy',
            'custom',
          ]);
        });

        expect(code, kExitUsage);
        expect(captured.stderr, contains('custom'));
        expect(captured.stderr, contains('steady'));
      },
    );

    test(
      'rejects unknown --mode with UsageException listing valid modes',
      () async {
        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '3h',
            '--target',
            '75',
            '--mode',
            'zzz',
          ]);
        });

        expect(code, kExitUsage);
        expect(captured.stderr, contains('--mode must be one of'));
        expect(captured.stderr, contains('time'));
        expect(captured.stderr, contains('distance'));
      },
    );

    test(
      'slug collision without --force rejects; with --force overwrites',
      () async {
        // First create succeeds.
        await captureOutput(() async {
          await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '3h',
            '--target',
            '75',
          ]);
        });
        expect(await storage.listPlans(), contains('foo'));

        // Second create without --force must reject.
        late final int secondCode;
        final secondCapture = await captureOutput(() async {
          secondCode = await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '4h',
            '--target',
            '80',
          ]);
        });

        expect(secondCode, kExitUsage);
        expect(secondCapture.stderr, contains('already exists'));
        expect(secondCapture.stderr, contains('--force'));

        final afterReject = await storage.loadPlan('foo');
        expect(afterReject!.duration, const Duration(hours: 3));
        expect(afterReject.targetCarbsGPerHr, 75.0);

        // Third create with --force overwrites.
        late final int thirdCode;
        final thirdCapture = await captureOutput(() async {
          thirdCode = await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '4h',
            '--target',
            '80',
            '--force',
          ]);
        });

        expect(thirdCode, kExitSuccess);
        expect(thirdCapture.stderr, isEmpty);

        final afterForce = await storage.loadPlan('foo');
        expect(afterForce!.duration, const Duration(hours: 4));
        expect(afterForce.targetCarbsGPerHr, 80.0);
      },
    );

    test(
      'missing --name with no TTY exits kExitNoInput naming --name',
      () async {
        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'create',
            '--duration',
            '3h',
            '--target',
            '75',
          ]);
        });

        expect(code, kExitNoInput);
        expect(captured.stderr, contains('--name'));
        expect(await storage.listPlans(), isEmpty);
      },
    );

    test('with all required flags on a TTY takes the non-interactive path '
        'and does not prompt', () async {
      // readLine would return null immediately on read, so if the command
      // attempted to prompt we would see kExitNoInput. Success here proves
      // no prompt was issued.
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(isTty: true, readLine: () => null), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h',
          '--target',
          '75',
        ]);
      });

      expect(code, kExitSuccess);
      expect(captured.stderr, isEmpty);
      expect(await storage.listPlans(), contains('foo'));
    });

    test('missing --name on a TTY prompts and succeeds when a name is piped '
        'on stdin', () async {
      final responses = <String?>['Foo'];
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(
          buildRunner(
            isTty: true,
            readLine: () => responses.isEmpty ? null : responses.removeAt(0),
          ),
          ['plan', 'create', '--duration', '3h', '--target', '75'],
        );
      });

      expect(code, kExitSuccess);
      expect(captured.stdout, contains('Plan "foo" created.'));
      final loaded = await storage.loadPlan('foo');
      expect(loaded, isNotNull);
      expect(loaded!.name, 'Foo');
    });

    group('environmental flag help text', () {
      String? helpFor(String flag) {
        final plan = PlanCommand(storage);
        final create = plan.subcommands['create']!;
        return create.argParser.options[flag]?.help;
      }

      test('--temp help presents -20 to 50 as typical, not enforced', () {
        final help = helpFor('temp');
        expect(help, isNotNull);
        expect(help, contains('optional'));
        expect(help, contains('typical'));
        expect(help, contains('-20 to 50'));
      });

      test('--humidity help presents 0 to 100 as typical, not enforced', () {
        final help = helpFor('humidity');
        expect(help, isNotNull);
        expect(help, contains('optional'));
        expect(help, contains('typical'));
        expect(help, contains('0 to 100'));
      });

      test('--altitude help presents 0 to 6000 as typical, not enforced', () {
        final help = helpFor('altitude');
        expect(help, isNotNull);
        expect(help, contains('optional'));
        expect(help, contains('typical'));
        expect(help, contains('0 to 6000'));
      });
    });
  });

  group('plan list', () {
    test('prints saved plan names one per line on stdout', () async {
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Alpha',
          '--duration',
          '3h',
          '--target',
          '75',
        ]);
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Beta',
          '--duration',
          '4h',
          '--target',
          '70',
        ]);
      });

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), ['plan', 'list']);
      });

      expect(code, kExitSuccess);
      expect(captured.stderr, isEmpty);
      expect(captured.stdout, contains('alpha'));
      expect(captured.stdout, contains('beta'));
    });

    test('with no saved plans leaves stdout empty and prints the hint to '
        'stderr', () async {
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), ['plan', 'list']);
      });

      expect(code, kExitSuccess);
      expect(captured.stdout, isEmpty);
      expect(captured.stderr, contains('No saved plans'));
    });
  });

  group('plan show', () {
    test('prints all config fields for an existing plan', () async {
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h30m',
          '--target',
          '75',
        ]);
      });

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), ['plan', 'show', 'foo']);
      });

      expect(code, kExitSuccess);
      expect(captured.stderr, isEmpty);
      expect(captured.stdout, contains('Foo'));
      expect(captured.stdout, contains('3h30m'));
      expect(captured.stdout, contains('75'));
      expect(captured.stdout, contains('steady'));
    });

    test('missing plan exits kExitUsage with "Plan not found"', () async {
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), ['plan', 'show', 'nonexistent']);
      });

      expect(code, kExitUsage);
      expect(captured.stderr, contains('Plan not found'));
    });

    test(
      'rejects path-traversal plan name with kExitUsage and no crash',
      () async {
        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'show',
            '../etc/passwd',
          ]);
        });

        expect(code, kExitUsage);
        expect(captured.stderr, contains('plan name'));
        expect(captured.stderr, isNot(contains('Internal error')));
      },
    );
  });

  group('plan delete', () {
    test('without --yes and no TTY exits kExitNoInput', () async {
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h',
          '--target',
          '75',
        ]);
      });

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), ['plan', 'delete', 'foo']);
      });

      expect(code, kExitNoInput);
      expect(captured.stderr, contains('TTY'));
      expect(await storage.listPlans(), contains('foo'));
    });

    test('with --yes deletes and prints confirmation', () async {
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h',
          '--target',
          '75',
        ]);
      });

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), ['plan', 'delete', 'foo', '--yes']);
      });

      expect(code, kExitSuccess);
      expect(captured.stderr, isEmpty);
      expect(captured.stdout, contains('Deleted plan "foo".'));
      expect(await storage.listPlans(), isEmpty);
    });

    test('not-found exits kExitUsage', () async {
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'delete',
          'nonexistent',
          '--yes',
        ]);
      });

      expect(code, kExitUsage);
      expect(captured.stderr, contains('Plan not found'));
    });
  });

  group('plan products add', () {
    test('missing plan exits kExitUsage with "Plan not found"', () async {
      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'products',
          'add',
          'Maurten Gel 100',
          '--plan',
          'nonexistent',
          '--quantity',
          '5',
        ]);
      });

      expect(code, kExitUsage);
      expect(captured.stderr, contains('Plan not found'));
    });

    test(
      'ambiguous product query lists candidates and exits kExitUsage',
      () async {
        await captureOutput(() async {
          await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '3h',
            '--target',
            '75',
          ]);
        });

        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'products',
            'add',
            'Gel',
            '--plan',
            'foo',
            '--quantity',
            '5',
          ]);
        });

        expect(code, kExitUsage);
        expect(captured.stderr, contains('Did you mean one of:'));
        expect(captured.stderr, contains('Maurten Gel 100'));
        expect(
          captured.stderr,
          contains('Re-run with the exact name in quotes.'),
        );
        expect(captured.stdout, isEmpty);
      },
    );

    test('adding the same product twice merges quantities into a single row '
        'and reports the total', () async {
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h',
          '--target',
          '75',
        ]);
        await runFuel(buildRunner(), [
          'plan',
          'products',
          'add',
          'Maurten Gel 100',
          '--plan',
          'foo',
          '--quantity',
          '5',
        ]);
      });

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'products',
          'add',
          'Maurten Gel 100',
          '--plan',
          'foo',
          '--quantity',
          '3',
        ]);
      });

      expect(code, kExitSuccess);
      expect(captured.stderr, isEmpty);
      expect(captured.stdout, contains('Updated'));
      expect(captured.stdout, contains('Maurten Gel 100'));
      expect(captured.stdout, contains('8'));

      final loaded = await storage.loadPlan('foo');
      expect(loaded!.selectedProducts, hasLength(1));
      expect(loaded.selectedProducts.first.productId, 'maurten-gel-100');
      expect(loaded.selectedProducts.first.quantity, 8);
    });

    test('adding two different products keeps both rows and uses "Added" '
        'wording for each', () async {
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h',
          '--target',
          '75',
        ]);
      });

      final first = await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'products',
          'add',
          'Maurten Gel 100',
          '--plan',
          'foo',
          '--quantity',
          '5',
        ]);
      });
      final second = await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'products',
          'add',
          'Maurten Drink Mix 320',
          '--plan',
          'foo',
          '--quantity',
          '2',
        ]);
      });

      expect(first.stdout, contains('Added'));
      expect(second.stdout, contains('Added'));

      final loaded = await storage.loadPlan('foo');
      expect(loaded!.selectedProducts, hasLength(2));
    });

    test(
      'persists a ProductSelection with the built-in id and quantity',
      () async {
        await captureOutput(() async {
          await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '3h',
            '--target',
            '75',
          ]);
        });

        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'products',
            'add',
            'Maurten Gel 100',
            '--plan',
            'foo',
            '--quantity',
            '5',
          ]);
        });

        expect(code, kExitSuccess);
        expect(captured.stderr, isEmpty);
        expect(
          captured.stdout,
          contains('Added Maurten Gel 100 x5 to plan "foo".'),
        );

        final loaded = await storage.loadPlan('foo');
        expect(loaded!.selectedProducts, hasLength(1));
        expect(loaded.selectedProducts.first.productId, 'maurten-gel-100');
        expect(loaded.selectedProducts.first.quantity, 5);
      },
    );

    test(
      'rejects non-numeric --quantity with kExitUsage naming the flag',
      () async {
        await captureOutput(() async {
          await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '3h',
            '--target',
            '75',
          ]);
        });

        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'products',
            'add',
            'Maurten Gel 100',
            '--plan',
            'foo',
            '--quantity',
            'abc',
          ]);
        });

        expect(code, kExitUsage);
        expect(captured.stderr, contains('--quantity'));
      },
    );

    test('rejects --quantity 0 with kExitUsage', () async {
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h',
          '--target',
          '75',
        ]);
      });

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'products',
          'add',
          'Maurten Gel 100',
          '--plan',
          'foo',
          '--quantity',
          '0',
        ]);
      });

      expect(code, kExitUsage);
      expect(captured.stderr, contains('positive'));
    });

    test('rejects --quantity -1 with kExitUsage', () async {
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '3h',
          '--target',
          '75',
        ]);
      });

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'products',
          'add',
          'Maurten Gel 100',
          '--plan',
          'foo',
          '--quantity',
          '-1',
        ]);
      });

      expect(code, kExitUsage);
      expect(captured.stderr, contains('positive'));
    });
  });

  group('plan products list', () {
    test(
      'on empty plan leaves stdout empty and prints the hint to stderr',
      () async {
        await captureOutput(() async {
          await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '3h',
            '--target',
            '75',
          ]);
        });

        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'products',
            'list',
            '--plan',
            'foo',
          ]);
        });

        expect(code, kExitSuccess);
        expect(captured.stdout, isEmpty);
        expect(captured.stderr, contains('No products in plan'));
      },
    );

    test(
      'on populated plan prints each entry with name and quantity',
      () async {
        await captureOutput(() async {
          await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '3h',
            '--target',
            '75',
          ]);
          await runFuel(buildRunner(), [
            'plan',
            'products',
            'add',
            'Maurten Gel 100',
            '--plan',
            'foo',
            '--quantity',
            '5',
          ]);
        });

        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'products',
            'list',
            '--plan',
            'foo',
          ]);
        });

        expect(code, kExitSuccess);
        expect(captured.stdout, contains('Maurten Gel 100'));
        expect(captured.stdout, contains('5'));
      },
    );
  });

  group('plan generate', () {
    test(
      'a truly empty kit reports usage before reading a corrupt library',
      () async {
        await storage.savePlan(
          'empty-corrupt-library',
          const RaceConfig(
            name: 'Empty corrupt library',
            duration: Duration(hours: 2),
            timelineMode: TimelineMode.timeBased,
            intervalMinutes: 15,
            targetCarbsGPerHr: 60,
            strategy: Strategy.steady,
            selectedProducts: [],
          ),
        );
        await File('${tempDir.path}/products.json').writeAsString('{broken');

        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'generate',
            '--plan',
            'empty-corrupt-library',
            '--no-color',
          ]);
        });

        expect(code, kExitUsage);
        expect(captured.stdout, isEmpty);
        expect(captured.stderr, contains('fuel plan products add'));
      },
    );

    test('an empty starting kit generates from a scheduled refill', () async {
      await storage.saveProfile(
        const AthleteProfile(
          gutToleranceGPerHr: 75,
          unitSystem: UnitSystem.metric,
          bodyWeightKg: 72,
        ),
      );
      await storage.savePlan(
        'pickup',
        const RaceConfig(
          name: 'Pickup',
          duration: Duration(hours: 2),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 15,
          targetCarbsGPerHr: 60,
          strategy: Strategy.steady,
          selectedProducts: [],
          aidStations: [
            AidStation(timeMinutes: 15, refill: ['sis-beta-fuel-drink']),
          ],
        ),
      );

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'generate',
          '--plan',
          'pickup',
          '--no-color',
        ]);
      });

      expect(code, kExitSuccess);
      expect(captured.stderr, isEmpty);
      expect(
        captured.stdout,
        contains('00:15 (+15min) · Aid 1 · SiS Beta Fuel Drink'),
      );
      expect(captured.stdout, contains('00:15–01:15'));
      expect(captured.stdout, contains('Total carbs:      39g'));
    });

    for (final station in const [
      AidStation(timeMinutes: 15, refill: ['unknown-product']),
      AidStation(timeMinutes: 135, refill: ['sis-beta-fuel-drink']),
      AidStation(distanceKm: 10, refill: ['sis-beta-fuel-drink']),
    ]) {
      test(
        'an unusable refill keeps the empty-kit usage error: $station',
        () async {
          await storage.savePlan(
            'unusable',
            RaceConfig(
              name: 'Unusable',
              duration: const Duration(hours: 2),
              timelineMode: TimelineMode.timeBased,
              intervalMinutes: 15,
              targetCarbsGPerHr: 60,
              strategy: Strategy.steady,
              selectedProducts: const [],
              aidStations: [station],
            ),
          );
          late final int code;
          final captured = await captureOutput(() async {
            code = await runFuel(buildRunner(), [
              'plan',
              'generate',
              '--plan',
              'unusable',
              '--no-color',
            ]);
          });

          expect(code, kExitUsage);
          expect(captured.stdout, isEmpty);
          expect(captured.stderr, contains('fuel plan products add'));
        },
      );
    }

    for (final hasStartingKit in [false, true]) {
      test('a scheduled caffeinated refill warns when weight is missing '
          '(starting kit: $hasStartingKit)', () async {
        await seedProfile(weightKg: null);
        await storage.saveUserProducts([
          Product(
            id: 'custom-caf',
            name: 'Custom caffeine gel',
            type: ProductType.gel,
            carbsPerServing: 25,
            caffeineMg: 100,
          ),
        ]);
        await storage.savePlan(
          'caffeine-pickup',
          RaceConfig(
            name: 'Caffeine pickup',
            duration: const Duration(hours: 2),
            timelineMode: TimelineMode.timeBased,
            intervalMinutes: 15,
            targetCarbsGPerHr: 60,
            strategy: Strategy.steady,
            selectedProducts: [
              if (hasStartingKit)
                const ProductSelection(
                  productId: 'maurten-gel-100',
                  quantity: 4,
                ),
            ],
            aidStations: const [
              AidStation(timeMinutes: 15, refill: ['custom-caf']),
            ],
          ),
        );

        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'generate',
            '--plan',
            'caffeine-pickup',
            '--no-color',
          ]);
        });

        expect(code, kExitSuccess);
        expect(captured.stdout, contains('Custom caffeine gel'));
        expect(captured.stderr, contains('caffeine safety checks'));
        expect(captured.stderr, contains('bodyWeightKg'));
      });
    }

    test('on a plan with no selected products exits kExitUsage with an '
        'actionable message and no stdout output', () async {
      await seedProfile();
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Empty',
          '--duration',
          '2h',
          '--target',
          '75',
        ]);
      });

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'generate',
          '--plan',
          'empty',
        ]);
      });

      expect(code, kExitUsage);
      expect(captured.stdout, isEmpty);
      expect(captured.stderr, contains('empty'));
      expect(captured.stderr, contains('fuel plan products add'));
    });

    test(
      'emits plan text to stdout with a seeded profile and products',
      () async {
        await seedProfile();
        await captureOutput(() async {
          await runFuel(buildRunner(), [
            'plan',
            'create',
            '--name',
            'Foo',
            '--duration',
            '2h',
            '--target',
            '75',
            '--interval',
            '30',
          ]);
          await runFuel(buildRunner(), [
            'plan',
            'products',
            'add',
            'Maurten Gel 100',
            '--plan',
            'foo',
            '--quantity',
            '10',
          ]);
        });

        late final int code;
        final captured = await captureOutput(() async {
          code = await runFuel(buildRunner(), [
            'plan',
            'generate',
            '--plan',
            'foo',
          ]);
        });

        expect(code, kExitSuccess);
        expect(captured.stdout, isNotEmpty);
        // Plan text should reference the product at some time point.
        expect(captured.stdout, contains('Maurten Gel 100'));
      },
    );

    test('emits caffeine advisory to stderr when bodyWeightKg is null and a '
        'selected product has caffeine', () async {
      await seedProfile(weightKg: null);
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '2h',
          '--target',
          '75',
          '--interval',
          '30',
        ]);
        await runFuel(buildRunner(), [
          'plan',
          'products',
          'add',
          'Maurten Gel 100 CAF 100',
          '--plan',
          'foo',
          '--quantity',
          '5',
        ]);
      });

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'generate',
          '--plan',
          'foo',
        ]);
      });

      expect(code, kExitSuccess);
      expect(captured.stderr, contains('caffeine'));
      expect(captured.stderr, contains('bodyWeightKg'));
      // Plan still generates to stdout.
      expect(captured.stdout, isNotEmpty);
    });

    test('invocation text names the positional for plan show/delete and '
        'plan products add', () {
      // `args` prints usage via Zone.print so we can't capture it through
      // IOOverrides. Reach into the commands directly to verify the
      // documented invocation includes the positional.
      final runner = buildRunner();
      final plan = runner.commands['plan'];
      if (plan == null) {
        fail('Expected plan command to be registered.');
      }
      final show = plan.subcommands['show'];
      final del = plan.subcommands['delete'];
      final products = plan.subcommands['products'];
      if (show == null || del == null || products == null) {
        fail('Expected show/delete/products subcommands on plan.');
      }
      final add = products.subcommands['add'];
      if (add == null) fail('Expected add subcommand on plan products.');
      expect(show.invocation, contains('<plan-name>'));
      expect(del.invocation, contains('<plan-name>'));
      expect(add.invocation, contains('<product>'));
    });

    test('does not emit caffeine advisory when bodyWeightKg is null and no '
        'selected product has caffeine', () async {
      await seedProfile(weightKg: null);
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '2h',
          '--target',
          '75',
          '--interval',
          '30',
        ]);
        // Maurten Gel 100 (non-caffeinated) rather than the CAF 100 variant.
        await runFuel(buildRunner(), [
          'plan',
          'products',
          'add',
          'Maurten Gel 100',
          '--plan',
          'foo',
          '--quantity',
          '5',
        ]);
      });

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'generate',
          '--plan',
          'foo',
        ]);
      });

      expect(code, kExitSuccess);
      expect(captured.stderr, isNot(contains('caffeine')));
      expect(captured.stdout, isNotEmpty);
    });

    test('refill names use the current product library even when unused', () async {
      await seedProfile();
      await storage.saveUserProducts([
        Product(
          id: 'custom-gel',
          name: 'My race gel',
          type: ProductType.gel,
          carbsPerServing: 25,
        ),
        builtInProducts
            .singleWhere((p) => p.id == 'sis-beta-fuel-drink')
            .copyWith(name: 'My bottle mix', isBuiltIn: false),
      ]);
      await storage.savePlan(
        'refill-names',
        const RaceConfig(
          name: 'Refill names',
          duration: Duration(hours: 1),
          timelineMode: TimelineMode.timeBased,
          intervalMinutes: 15,
          targetCarbsGPerHr: 80,
          strategy: Strategy.steady,
          selectedProducts: [
            ProductSelection(productId: 'sis-beta-fuel-drink', quantity: 1),
          ],
          aidStations: [
            AidStation(
              timeMinutes: 53,
              refill: ['custom-gel', 'sis-beta-fuel-drink', 'missing-id'],
            ),
          ],
        ),
      );
      final captured = await captureOutput(() async {
        final code = await runFuel(buildRunner(), [
          'plan',
          'generate',
          '--plan',
          'refill-names',
          '--no-color',
        ]);
        expect(code, kExitSuccess);
      });
      expect(captured.stdout, contains('REFILLS'));
      expect(
        captured.stdout,
        contains(
          '00:53 (+53min) · Aid 1 · My race gel, My bottle mix · Unavailable: missing-id',
        ),
      );
      expect(captured.stdout, contains('Product missing from library'));
      expect(
        captured.stdout,
        contains(
          'Aid 1 at 00:53 cannot supply product ID "missing-id" because it is missing from the library.',
        ),
      );
    });

    test('plan generate emits the new summary block', () async {
      await seedProfile();
      await captureOutput(() async {
        await runFuel(buildRunner(), [
          'plan',
          'create',
          '--name',
          'Foo',
          '--duration',
          '2h',
          '--target',
          '75',
          '--interval',
          '30',
        ]);
        await runFuel(buildRunner(), [
          'plan',
          'products',
          'add',
          'Maurten Gel 100',
          '--plan',
          'foo',
          '--quantity',
          '10',
        ]);
      });

      late final int code;
      final captured = await captureOutput(() async {
        code = await runFuel(buildRunner(), [
          'plan',
          'generate',
          '--plan',
          'foo',
        ]);
      });

      expect(code, kExitSuccess);
      expect(captured.stdout, contains('=== SUMMARY ==='));
      expect(captured.stdout.contains('\x1B'), isFalse);
    });
  });
}
