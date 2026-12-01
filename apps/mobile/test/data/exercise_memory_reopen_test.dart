import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:perennia/data/local/app_database.dart';
import 'package:perennia/data/local/uuid_v7.dart';
import 'package:perennia/data/repositories/training_repositories.dart';
import 'package:perennia/domain/training/plan_logging.dart';
import 'package:perennia/domain/training/training_dimensions.dart';

import '../support/kill_point_snapshot_interceptor.dart';

/// Kill-and-reopen for Exercise Memory (docs/designs/exercise-memory.md,
/// CUJ 14), following the standing scenario
/// (`test/data/plan_tree_reopen_test.dart`).
///
/// Memory is resolved once, when Planned Sets are created, and stored in
/// them, so a reopen re-derives nothing: the Planned Sets and the Set the
/// form fills must be exactly what they were before the kill. A process
/// kill can't be staged inside one test process, so the kill is taken as
/// what it leaves on disk: the interceptor copies the database file and its
/// journal just before each commit of the action, and once more after it.
/// A copy taken before a commit must hold the state before the action; the
/// copy after it, the whole action.
void main() {
  final warnAboutMultipleDatabases =
      driftRuntimeOptions.dontWarnAboutMultipleDatabases;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  tearDownAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases =
        warnAboutMultipleDatabases;
  });

  group('Exercise Memory across a kill and reopen (CUJ 14)', () {
    late Directory directory;
    late File file;
    final ids = UuidV7Generator();

    setUp(() async {
      directory = await Directory.systemTemp.createTemp(
        'prn_exercise_memory_reopen_',
      );
      file = File('${directory.path}/memory.sqlite');
    });

    tearDown(() async {
      if (directory.existsSync()) {
        await directory.delete(recursive: true);
      }
    });

    test(
        'after materialize and after a Log set that carried a load, the '
        'Planned Sets and the form are as they were before the kill', () async {
      // Push A, its Bench Press planned 3 x 8, last performed on Monday as
      // 80 kg x 8, 80 kg x 8 and 75 kg x 8.
      final seedDatabase = AppDatabase.openFile(file);
      final seed = TrainingRepositories(seedDatabase);
      final fixture = await _seedPushA(seed);
      await seedDatabase.close();

      // 1. Materialize Push A today.
      var killPoints = _KillPointInterceptor(file, directory, 'materialize');
      var database =
          AppDatabase(NativeDatabase(file).interceptWith(killPoints));
      var repositories = TrainingRepositories(database);
      final before = await _state(database, null, fixture.benchId);
      killPoints.arm();
      final workoutId = (await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: fixture.templateId),
        now: DateTime(2026, 11, 9, 7),
      ))
          .workoutId;
      killPoints.disarm();
      final materialized = await _state(database, workoutId, fixture.benchId);
      await database.close();
      killPoints.snapshot('materialize-committed');

      expect(materialized.sets.map((set) => set.values), <LoggedSet>[
        _loadReps('80', '8'),
        _loadReps('80', '8'),
        _loadReps('75', '8'),
      ]);
      expect(materialized.formValues, _loadReps('80', '8'));
      await _expectEachKillPoint(
        killPoints,
        committedKey: 'materialize-committed',
        workoutId: workoutId,
        exerciseId: fixture.benchId,
        before: before,
        after: materialized,
      );

      // 2. Set 1 logged at 82.5 kg: set 2 takes it, set 3 keeps 75 kg.
      killPoints = _KillPointInterceptor(file, directory, 'log-set');
      database = AppDatabase(NativeDatabase(file).interceptWith(killPoints));
      repositories = TrainingRepositories(database);
      killPoints.arm();
      final result = await repositories.sets.logSet(
        LogSetRequest(
          workoutId: workoutId,
          exerciseId: fixture.benchId,
          currentSetId: materialized.sets.first.id,
          values: _loadReps('82.5', '8'),
          restChanged: false,
        ),
        batchId: ids.generate(timestamp: DateTime.now()),
      );
      killPoints.disarm();
      final logged = await _state(database, workoutId, fixture.benchId);
      await database.close();
      killPoints.snapshot('log-set-committed');

      expect(result.carriedCount, 1);
      expect(logged.sets.map((set) => set.values), <LoggedSet>[
        _loadReps('82.5', '8'),
        _loadReps('82.5', '8'),
        _loadReps('75', '8'),
      ]);
      expect(logged.sets.map((set) => set.isCompleted), [true, false, false]);
      expect(logged.formValues, _loadReps('82.5', '8'));
      await _expectEachKillPoint(
        killPoints,
        committedKey: 'log-set-committed',
        workoutId: workoutId,
        exerciseId: fixture.benchId,
        before: materialized,
        after: logged,
      );
    });
  });
}

/// The exercise's Sets in [workoutId] (none when it is null) and the values
/// the Track form fills from its Current Set.
class _MemoryState {
  const _MemoryState(this.sets, this.formValues);

  final List<LoggedSetRecord> sets;
  final LoggedSet? formValues;

  List<Object?> get signature => <Object?>[
        for (final set in sets) ...<Object?>[
          set.id,
          set.position,
          set.values,
          set.isCompleted,
          set.plannedRestAfter,
        ],
        formValues,
      ];
}

Future<_MemoryState> _state(
  AppDatabase database,
  String? workoutId,
  String exerciseId,
) async {
  if (workoutId == null) {
    return const _MemoryState(<LoggedSetRecord>[], null);
  }
  final sets = (await TrainingRepositories(database)
          .sets
          .listActiveForWorkout(workoutId))
      .where((set) => set.exerciseId == exerciseId)
      .toList()
    ..sort(compareSetsInPlanOrder);
  return _MemoryState(sets, currentSetFor(sets)?.values);
}

Future<void> _expectEachKillPoint(
  _KillPointInterceptor killPoints, {
  required String committedKey,
  required String workoutId,
  required String exerciseId,
  required _MemoryState before,
  required _MemoryState after,
}) async {
  expect(killPoints.snapshots.keys, contains(committedKey));
  expect(
    killPoints.snapshots.keys.where((key) => key != committedKey),
    isNotEmpty,
    reason: 'the action commits at least once while armed',
  );
  for (final entry in killPoints.snapshots.entries) {
    final reopened = AppDatabase.openFile(entry.value);
    try {
      final workout = await (reopened.select(reopened.workoutSessions)
            ..where((row) => row.id.equals(workoutId)))
          .getSingleOrNull();
      final state = await _state(
        reopened,
        workout == null ? null : workoutId,
        exerciseId,
      );
      final expected = entry.key == committedKey ? after : before;
      expect(
        state.signature,
        expected.signature,
        reason: 'killed at ${entry.key}',
      );
    } finally {
      await reopened.close();
    }
  }
}

class _KillPointInterceptor extends KillPointSnapshotInterceptor {
  _KillPointInterceptor(super.file, super.directory, this._prefix);

  final String _prefix;
  var _armed = false;
  var _commits = 0;

  void arm() => _armed = true;

  void disarm() => _armed = false;

  @override
  Future<void> commitTransaction(TransactionExecutor inner) {
    if (_armed) {
      _commits += 1;
      snapshot('$_prefix-before-commit-$_commits');
    }
    return super.commitTransaction(inner);
  }
}

Future<({String templateId, String benchId})> _seedPushA(
  TrainingRepositories repositories,
) async {
  final benchId = await repositories.exercises.create(
    ExerciseDraft(
      name: 'Bench Press',
      type: ExerciseType(
        const <DimensionId>[DimensionId.load, DimensionId.reps],
      ),
    ),
  );
  final templateId = await repositories.workoutTemplates.create(
    const WorkoutTemplateDraft(name: 'Push A'),
  );
  final entryId =
      await repositories.workoutTemplates.addExercise(templateId, benchId);
  await repositories.workoutTemplates.addPrescription(
    entryId,
    PrescriptionDraft(
      mode: PrescriptionMode.fixed,
      values: LoggedSet.fromValues(const <SetDimensionValue>[
        SetDimensionValue(
          dimension: DimensionId.reps,
          entered: '8',
          unit: TrainingUnit.repetition,
        ),
      ]),
      repeat: 3,
    ),
  );

  final monday = (await repositories.templateMaterialize.materialize(
    TemplateMaterializeRequest(workoutTemplateId: templateId),
    now: DateTime(2026, 11, 2, 7),
  ))
      .workoutId;
  final mondaySets = await repositories.sets.listActiveForWorkout(monday);
  final loads = <String>['80', '80', '75'];
  for (var index = 0; index < mondaySets.length; index += 1) {
    await repositories.sets.updateValues(
      mondaySets[index].id,
      values: _loadReps(loads[index], '8'),
    );
    await repositories.sets.setCompleted(
      mondaySets[index].id,
      isCompleted: true,
    );
  }
  return (templateId: templateId, benchId: benchId);
}

LoggedSet _loadReps(String load, String reps) {
  return LoggedSet.fromValues(<SetDimensionValue>[
    SetDimensionValue(
      dimension: DimensionId.load,
      entered: load,
      unit: TrainingUnit.kilogram,
    ),
    SetDimensionValue(
      dimension: DimensionId.reps,
      entered: reps,
      unit: TrainingUnit.repetition,
    ),
  ]);
}
