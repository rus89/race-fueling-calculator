// ABOUTME: Round-trip + corrupt-blob + schema-validation tests for PlanStorageLocal.
// ABOUTME: Uses SharedPreferences in-memory mock (setMockInitialValues).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:race_fueling_app/data/plan_storage.dart';
import 'package:race_fueling_app/data/plan_storage_local.dart';
import 'package:race_fueling_app/domain/planner_state.dart';
import 'package:race_fueling_app/presentation/providers/planner_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Map<String, dynamic>> _andaluciaFixture() async =>
    jsonDecode(
          await File(
            '../../scripts/fixtures/andalucia-stage-3.json',
          ).readAsString(),
        )
        as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('returns null when no value stored (empty drive)', () async {
    final storage = PlanStorageLocal();
    expect(await storage.load(), isNull);
  });

  test('round-trips PlannerState through save/load', () async {
    final storage = PlanStorageLocal();
    final original = PlannerState.seed();
    await storage.save(original);
    final loaded = await storage.load();
    expect(loaded, isNotNull);
    expect(loaded!.toJson(), equals(original.toJson()));
  });

  test(
    'the app example matches the checked-in browser smoke fixture',
    () async {
      final fixture = PlannerState.fromJson(await _andaluciaFixture());
      expect(PlannerState.andaluciaStage3Example().toJson(), fixture.toJson());
    },
  );

  test(
    'app startup preserves the older saved Andalucía kit and marker',
    () async {
      final saved = await _andaluciaFixture()
        ..['isSeedFallback'] = true;
      final raw = jsonEncode(saved);
      const workingPlanKey = 'bonk_v1.working_plan';
      SharedPreferences.setMockInitialValues({workingPlanKey: raw});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final state = await container.read(plannerNotifierProvider.future);
      expect(state.toJson(), PlannerState.fromJson(saved).toJson());
      expect(state.raceConfig.selectedProducts, hasLength(5));
      expect(state.isSeedFallback, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(workingPlanKey), raw);
    },
  );

  test('app startup preserves a returning user’s edited kit', () async {
    final saved = await _andaluciaFixture();
    final race = saved['raceConfig'] as Map<String, dynamic>;
    race
      ..['name'] = 'My race'
      ..['selectedProducts'] = [
        {'productId': 'precision-pf30-gel', 'quantity': 3},
        {'productId': 'clif-bloks', 'quantity': 2},
      ];
    final raw = jsonEncode(saved);
    const workingPlanKey = 'bonk_v1.working_plan';
    SharedPreferences.setMockInitialValues({workingPlanKey: raw});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final state = await container.read(plannerNotifierProvider.future);
    expect(state.toJson(), PlannerState.fromJson(saved).toJson());
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(workingPlanKey), raw);
  });

  test('clear() removes the saved state', () async {
    final storage = PlanStorageLocal();
    await storage.save(PlannerState.seed());
    await storage.clear();
    expect(await storage.load(), isNull);
  });

  test(
    'throws PlanStorageException when stored value is not valid JSON',
    () async {
      SharedPreferences.setMockInitialValues({
        'bonk_v1.working_plan': 'not-json',
      });
      final storage = PlanStorageLocal();
      await expectLater(
        storage.load(),
        throwsA(
          isA<PlanStorageException>()
              .having((e) => e.rawBytes, 'rawBytes', 'not-json')
              .having((e) => e.cause, 'cause', isA<FormatException>()),
        ),
      );
    },
  );

  test('throws PlanStorageException when stored JSON is not a Map', () async {
    SharedPreferences.setMockInitialValues({'bonk_v1.working_plan': '[1,2,3]'});
    final storage = PlanStorageLocal();
    await expectLater(
      storage.load(),
      throwsA(
        isA<PlanStorageException>().having(
          (e) => e.rawBytes,
          'rawBytes',
          '[1,2,3]',
        ),
      ),
    );
  });

  test(
    'throws PlanStorageException when raceConfig is the wrong shape',
    () async {
      // raceConfig is a string — fromJson will fail with TypeError.
      final blob = jsonEncode({
        'raceConfig': 'not-a-map',
        'athleteProfile': PlannerState.seed().athleteProfile.toJson(),
      });
      SharedPreferences.setMockInitialValues({'bonk_v1.working_plan': blob});
      final storage = PlanStorageLocal();
      await expectLater(
        storage.load(),
        throwsA(
          isA<PlanStorageException>().having(
            (e) => e.rawBytes,
            'rawBytes',
            blob,
          ),
        ),
      );
    },
  );

  test(
    'throws PlanStorageException when stored Map is missing required keys',
    () async {
      SharedPreferences.setMockInitialValues({'bonk_v1.working_plan': '{}'});
      final storage = PlanStorageLocal();
      await expectLater(storage.load(), throwsA(isA<PlanStorageException>()));
    },
  );

  test(
    'throws PlanStorageException when raceConfig schema_version is missing',
    () async {
      final cfg = Map<String, dynamic>.from(
        PlannerState.seed().raceConfig.toJson(),
      )..remove('schema_version');
      final blob = jsonEncode({
        'raceConfig': cfg,
        'athleteProfile': PlannerState.seed().athleteProfile.toJson(),
      });
      SharedPreferences.setMockInitialValues({'bonk_v1.working_plan': blob});
      final storage = PlanStorageLocal();
      await expectLater(
        storage.load(),
        throwsA(
          isA<PlanStorageException>().having(
            (e) => e.rawBytes,
            'rawBytes',
            blob,
          ),
        ),
      );
    },
  );

  test(
    'throws PlanStorageException when raceConfig schema_version is from the future',
    () async {
      final cfg = Map<String, dynamic>.from(
        PlannerState.seed().raceConfig.toJson(),
      );
      cfg['schema_version'] = 99;
      final blob = jsonEncode({
        'raceConfig': cfg,
        'athleteProfile': PlannerState.seed().athleteProfile.toJson(),
      });
      SharedPreferences.setMockInitialValues({'bonk_v1.working_plan': blob});
      final storage = PlanStorageLocal();
      await expectLater(
        storage.load(),
        throwsA(
          isA<PlanStorageException>().having(
            (e) => e.rawBytes,
            'rawBytes',
            blob,
          ),
        ),
      );
    },
  );

  test(
    'throws PlanStorageException when raceConfig schema_version is the wrong type',
    () async {
      final cfg = Map<String, dynamic>.from(
        PlannerState.seed().raceConfig.toJson(),
      );
      cfg['schema_version'] = 'two';
      final blob = jsonEncode({
        'raceConfig': cfg,
        'athleteProfile': PlannerState.seed().athleteProfile.toJson(),
      });
      SharedPreferences.setMockInitialValues({'bonk_v1.working_plan': blob});
      final storage = PlanStorageLocal();
      await expectLater(storage.load(), throwsA(isA<PlanStorageException>()));
    },
  );

  group('save() corrupted-bytes backup', () {
    const backupKey = 'bonk_v1.working_plan.bak';

    test('backs up unparseable bytes on the first overwrite', () async {
      SharedPreferences.setMockInitialValues({
        'bonk_v1.working_plan': 'not-json',
      });
      await PlanStorageLocal().save(PlannerState.seed());
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(backupKey), 'not-json');
    });

    test('does not overwrite an existing backup', () async {
      SharedPreferences.setMockInitialValues({
        'bonk_v1.working_plan': 'still-not-json',
        backupKey: 'original-corrupt-bytes',
      });
      await PlanStorageLocal().save(PlannerState.seed());
      final prefs = await SharedPreferences.getInstance();
      // Backup was preserved — never overwritten.
      expect(prefs.getString(backupKey), 'original-corrupt-bytes');
    });

    test('does not back up when there is no prior key', () async {
      SharedPreferences.setMockInitialValues({});
      await PlanStorageLocal().save(PlannerState.seed());
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(backupKey), isNull);
    });

    test('does not back up when prior bytes parse cleanly', () async {
      // A normal in-place save (the prior blob was a valid plan).
      final prior = jsonEncode(PlannerState.seed().toJson());
      SharedPreferences.setMockInitialValues({'bonk_v1.working_plan': prior});
      await PlanStorageLocal().save(PlannerState.seed());
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(backupKey), isNull);
    });
  });

  test('migrates a v1-shaped raceConfig blob through load', () async {
    // Hand-rolled v1 blob — no `discipline`, `selectedProducts` carrying the
    // dropped `isAidStationOnly` flag, `aidStations` without `refill`.
    // Duration is stored as integer minutes (durationFromJson contract).
    final v1RaceConfig = <String, dynamic>{
      'name': 'Legacy Race',
      'duration': 270,
      'timelineMode': 'time_based',
      'intervalMinutes': 15,
      'targetCarbsGPerHr': 80.0,
      'strategy': 'steady',
      'selectedProducts': [
        {
          'productId': 'sis-beta-fuel-drink',
          'quantity': 2,
          'isAidStationOnly': true,
        },
      ],
      'aidStations': [
        {'timeMinutes': 90},
      ],
      'schema_version': 1,
    };
    final v1Profile = <String, dynamic>{
      'gutToleranceGPerHr': 75.0,
      'unitSystem': 'metric',
      'bodyWeightKg': 72.0,
      'schema_version': 1,
    };
    final blob = jsonEncode({
      'raceConfig': v1RaceConfig,
      'athleteProfile': v1Profile,
    });
    SharedPreferences.setMockInitialValues({'bonk_v1.working_plan': blob});

    final loaded = await PlanStorageLocal().load();
    expect(loaded, isNotNull);
    expect(loaded!.raceConfig.schemaVersion, 2);
    // The migrator does not inject a discipline; v1 blobs lacked the field
    // so the loaded RaceConfig has discipline == null.
    expect(loaded.raceConfig.discipline, isNull);
    expect(loaded.raceConfig.aidStations.first.refill, const <String>[]);
    expect(
      loaded.raceConfig.selectedProducts.first.productId,
      'sis-beta-fuel-drink',
    );
    expect(loaded.raceConfig.selectedProducts.first.quantity, 2);
  });
}
