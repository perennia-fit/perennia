import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:perennia/data/local/app_database.dart';
import 'package:perennia/data/repositories/training_repositories.dart';
import 'package:perennia/domain/training/exercise_memory.dart';
import 'package:perennia/domain/training/training_dimensions.dart';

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

  group('TemplateMaterializeRepository', () {
    late AppDatabase database;
    late TrainingRepositories repositories;

    setUp(() {
      database = AppDatabase.inMemory();
      repositories = TrainingRepositories(database);
    });

    tearDown(() async {
      await database.close();
    });

    Future<String> createExercise({
      required String name,
      Iterable<DimensionId> dimensions = const <DimensionId>[
        DimensionId.load,
        DimensionId.reps,
      ],
      TrainingUnit defaultLoadUnit = TrainingUnit.kilogram,
    }) {
      return repositories.exercises.create(
        ExerciseDraft(
          name: name,
          type: ExerciseType(dimensions),
          defaultLoadUnit: defaultLoadUnit,
        ),
      );
    }

    /// Writes a load straight onto a stored Prescription row, as Undo, an
    /// archive restore or a pending sync entry can; the write rule refuses
    /// one through `WorkoutTemplateRepository.addPrescription`.
    Future<void> storeTemplateLoad(String prescriptionId, String load) {
      return (database.update(database.prescriptions)
            ..where((row) => row.id.equals(prescriptionId)))
          .write(
        PrescriptionsCompanion(
          loadValue: Value<double?>(double.parse(load)),
          loadUnit: const Value<String?>('kilogram'),
          loadEntered: Value<String?>(load),
        ),
      );
    }

    test(
        'materializing a bare Template creates one Workout whose Sets exactly '
        'reflect fixed Prescriptions (repeat unrolled, stored load ignored) '
        'and exactly one Template Link with no Routine', () async {
      final exerciseId = await createExercise(name: 'Bench Press');
      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Push A', notes: 'Barbell day'),
      );
      final templateExerciseId = await repositories.workoutTemplates
          .addExercise(templateId, exerciseId);
      final prescriptionId =
          await repositories.workoutTemplates.addPrescription(
        templateExerciseId,
        PrescriptionDraft(
          mode: PrescriptionMode.fixed,
          values: LoggedSet.fromValues(const <SetDimensionValue>[
            SetDimensionValue(
              dimension: DimensionId.reps,
              entered: '5',
              unit: TrainingUnit.repetition,
            ),
          ]),
          repeat: 3,
          restAfter: const Duration(seconds: 120),
        ),
      );
      // The write rule refuses a load, so an old stored one (Undo, an
      // archive restore, a pending sync entry) is written straight to the row.
      await storeTemplateLoad(prescriptionId, '100');

      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 12, 8),
        batchId: 'materialize-1',
      );

      final workoutExercises = await repositories.workoutExercises
          .listActiveForWorkout(result.workoutId);
      expect(workoutExercises, hasLength(1));
      expect(workoutExercises.single.exerciseId, exerciseId);

      final sets = await repositories.sets.listActiveForWorkout(
        result.workoutId,
      );
      expect(sets, hasLength(3));
      for (final set in sets) {
        // A Template never supplies a load: never performed, so none.
        expect(set.values.load, isNull);
        expect(set.values.reps?.entered, '5');
        expect(set.plannedRestAfter, const Duration(seconds: 120));
      }

      final link = await repositories.templateMaterialize.getByWorkoutId(
        result.workoutId,
      );
      expect(link, isNotNull);
      expect(link!.id, result.templateLinkId);
      expect(link.workoutTemplateId, templateId);
      expect(link.routineId, isNull);
      expect(link.slot, isNull);

      // Notes are plan guidance and are never copied into the Workout.
      final workout = await repositories.workoutSessions.getById(
        result.workoutId,
      );
      expect(workout?.comment, isNull);

      // One Activity Log batch for the whole materialize.
      final batchEntries = (await repositories.activityLog.listEntries())
          .where((entry) => entry.batchId == 'materialize-1')
          .toList(growable: false);
      expect(batchEntries, isNotEmpty);
      expect(
        batchEntries.every((entry) => entry.batchId == 'materialize-1'),
        isTrue,
      );
    });

    test(
        'copy-previous Prescriptions resolve from the exercise\'s last '
        'performed values at materialize time', () async {
      final exerciseId = await createExercise(name: 'Back Squat');
      final earlierWorkoutId = await repositories.workoutSessions.create(
        WorkoutSessionDraft(
          startedAt: DateTime(2026, 7, 1, 9),
          timezone: 'UTC',
        ),
      );
      await repositories.sets.create(
        LoggedSetDraft(
          workoutId: earlierWorkoutId,
          exerciseId: exerciseId,
          position: 0,
          values: LoggedSet.fromValues(const <SetDimensionValue>[
            SetDimensionValue(
              dimension: DimensionId.load,
              entered: '140',
              unit: TrainingUnit.kilogram,
            ),
            SetDimensionValue(
              dimension: DimensionId.reps,
              entered: '3',
              unit: TrainingUnit.repetition,
            ),
          ]),
          performedAt: DateTime(2026, 7, 1, 9, 10),
          isCompleted: true,
        ),
      );
      final laterWorkoutId = await repositories.workoutSessions.create(
        WorkoutSessionDraft(
          startedAt: DateTime(2026, 7, 8, 9),
          timezone: 'UTC',
        ),
      );
      await repositories.sets.create(
        LoggedSetDraft(
          workoutId: laterWorkoutId,
          exerciseId: exerciseId,
          position: 0,
          values: LoggedSet.fromValues(const <SetDimensionValue>[
            SetDimensionValue(
              dimension: DimensionId.load,
              entered: '150',
              unit: TrainingUnit.kilogram,
            ),
            SetDimensionValue(
              dimension: DimensionId.reps,
              entered: '2',
              unit: TrainingUnit.repetition,
            ),
          ]),
          performedAt: DateTime(2026, 7, 8, 9, 10),
          isCompleted: true,
        ),
      );

      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Strength'),
      );
      final templateExerciseId = await repositories.workoutTemplates
          .addExercise(templateId, exerciseId);
      await repositories.workoutTemplates.addPrescription(
        templateExerciseId,
        PrescriptionDraft(
          mode: PrescriptionMode.copyPrevious,
          values: LoggedSet.completion(),
          repeat: 2,
          restAfter: const Duration(seconds: 180),
        ),
      );

      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 15, 8),
      );

      final sets = await repositories.sets.listActiveForWorkout(
        result.workoutId,
      );
      expect(sets, hasLength(2));
      for (final set in sets) {
        expect(set.values.load?.entered, '150');
        expect(set.values.reps?.entered, '2');
        expect(set.plannedRestAfter, const Duration(seconds: 180));
      }
    });

    test(
        'copy-previous Prescriptions have an absent load and placeholder '
        'reps when the exercise was never performed', () async {
      final exerciseId = await createExercise(
        name: 'Cable Row',
        defaultLoadUnit: TrainingUnit.pound,
      );
      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Pull'),
      );
      final templateExerciseId = await repositories.workoutTemplates
          .addExercise(templateId, exerciseId);
      await repositories.workoutTemplates.addPrescription(
        templateExerciseId,
        PrescriptionDraft(
          mode: PrescriptionMode.copyPrevious,
          values: LoggedSet.completion(),
          repeat: 1,
        ),
      );

      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 12, 8),
      );

      final sets = await repositories.sets.listActiveForWorkout(
        result.workoutId,
      );
      expect(sets, hasLength(1));
      expect(sets.single.values.load, isNull);
      expect(sets.single.values.reps?.entered, '0');
    });

    group('Exercise Memory', () {
      LoggedSet loadReps(String load, String reps) {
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

      /// A past Workout of [exerciseId] with [performed] completed Sets,
      /// linked to [templateId] when given.
      Future<String> pastWorkout({
        required String exerciseId,
        required DateTime startedAt,
        required List<LoggedSet> performed,
        String? templateId,
      }) async {
        final workoutId = await repositories.workoutSessions.create(
          WorkoutSessionDraft(startedAt: startedAt, timezone: 'UTC'),
        );
        for (var index = 0; index < performed.length; index += 1) {
          await repositories.sets.create(
            LoggedSetDraft(
              workoutId: workoutId,
              exerciseId: exerciseId,
              position: index,
              values: performed[index],
              performedAt: startedAt.add(Duration(minutes: index + 1)),
              isCompleted: true,
            ),
          );
        }
        if (templateId != null) {
          await database.into(database.templateLinks).insert(
                TemplateLinksCompanion.insert(
                  id: 'link-$workoutId',
                  workoutId: workoutId,
                  workoutTemplateId: templateId,
                  updatedAt: startedAt,
                ),
              );
        }
        return workoutId;
      }

      /// Push A: Bench Press as one fixed Prescription of [count] x 8.
      ///
      /// The row carries an old stored [storedLoad], written straight to it
      /// because the write rule refuses a load; materialize ignores it
      /// (CUJ 13).
      Future<({String exerciseId, String templateId})> pushA({
        int count = 3,
        String storedLoad = '60',
        String? exerciseId,
      }) async {
        final benchId = exerciseId ?? await createExercise(name: 'Bench');
        final templateId = await repositories.workoutTemplates.create(
          const WorkoutTemplateDraft(name: 'Push A'),
        );
        final templateExerciseId = await repositories.workoutTemplates
            .addExercise(templateId, benchId);
        final prescriptionId =
            await repositories.workoutTemplates.addPrescription(
          templateExerciseId,
          PrescriptionDraft(
            mode: PrescriptionMode.fixed,
            values: LoggedSet.fromValues(const <SetDimensionValue>[
              SetDimensionValue(
                dimension: DimensionId.reps,
                entered: '8',
                unit: TrainingUnit.repetition,
              ),
            ]),
            repeat: count,
          ),
        );
        await storeTemplateLoad(prescriptionId, storedLoad);
        return (exerciseId: benchId, templateId: templateId);
      }

      Future<List<LoggedSetRecord>> materializeOn(
        String templateId,
        DateTime now,
      ) async {
        final result = await repositories.templateMaterialize.materialize(
          TemplateMaterializeRequest(workoutTemplateId: templateId),
          now: now,
        );
        return repositories.sets.listActiveForWorkout(result.workoutId);
      }

      List<(String?, String?)> loadsAndReps(List<LoggedSetRecord> sets) {
        return sets
            .map((set) => (set.values.load?.entered, set.values.reps?.entered))
            .toList(growable: false);
      }

      final monday = DateTime(2026, 11, 23, 17);
      final wednesday = DateTime(2026, 11, 25, 17);
      final today = DateTime(2026, 12, 1, 17);

      test(
          'CUJ 1: loads come from the same-Template Last Session by Set '
          'Ordinal, reps from the target', () async {
        final push = await pushA();
        await pastWorkout(
          exerciseId: push.exerciseId,
          startedAt: monday,
          templateId: push.templateId,
          performed: <LoggedSet>[
            loadReps('80', '8'),
            loadReps('80', '8'),
            loadReps('75', '7'),
          ],
        );

        final sets = await materializeOn(push.templateId, today);

        expect(loadsAndReps(sets), <(String?, String?)>[
          ('80', '8'),
          ('80', '8'),
          ('75', '8'),
        ]);
        expect(sets.every((set) => !set.isCompleted), isTrue);
        expect(
          sets.every((set) => set.values.load?.unit == TrainingUnit.kilogram),
          isTrue,
        );
      });

      test('CUJ 2: a newer Workout of another Template is ignored', () async {
        final push = await pushA();
        await pastWorkout(
          exerciseId: push.exerciseId,
          startedAt: monday,
          templateId: push.templateId,
          performed: <LoggedSet>[
            loadReps('80', '8'),
            loadReps('80', '8'),
            loadReps('75', '7'),
          ],
        );
        final pushB = await repositories.workoutTemplates.create(
          const WorkoutTemplateDraft(name: 'Push B'),
        );
        await pastWorkout(
          exerciseId: push.exerciseId,
          startedAt: wednesday,
          templateId: pushB,
          performed: <LoggedSet>[
            loadReps('90', '5'),
            loadReps('90', '5'),
            loadReps('90', '5'),
          ],
        );

        final sets = await materializeOn(push.templateId, today);

        expect(
          sets.map((set) => set.values.load?.entered),
          <String>['80', '80', '75'],
        );
      });

      test('CUJ 3: a fourth planned Set takes the last remembered load',
          () async {
        final push = await pushA(count: 4);
        await pastWorkout(
          exerciseId: push.exerciseId,
          startedAt: monday,
          templateId: push.templateId,
          performed: <LoggedSet>[
            loadReps('80', '8'),
            loadReps('80', '8'),
            loadReps('75', '7'),
          ],
        );

        final sets = await materializeOn(push.templateId, today);

        expect(
          sets.map((set) => set.values.load?.entered),
          <String>['80', '80', '75', '75'],
        );
      });

      test('CUJ 4: two planned Sets take the first two remembered loads',
          () async {
        final push = await pushA(count: 2);
        await pastWorkout(
          exerciseId: push.exerciseId,
          startedAt: monday,
          templateId: push.templateId,
          performed: <LoggedSet>[
            loadReps('80', '8'),
            loadReps('80', '8'),
            loadReps('75', '7'),
          ],
        );

        final sets = await materializeOn(push.templateId, today);

        expect(loadsAndReps(sets), <(String?, String?)>[
          ('80', '8'),
          ('80', '8'),
        ]);
      });

      test(
          'CUJ 5: never performed leaves the load absent and reps at the '
          'target', () async {
        final push = await pushA();

        final sets = await materializeOn(push.templateId, today);

        expect(loadsAndReps(sets), <(String?, String?)>[
          (null, '8'),
          (null, '8'),
          (null, '8'),
        ]);
      });

      test('the new Workout never remembers itself', () async {
        final push = await pushA();
        final first = await repositories.templateMaterialize.materialize(
          TemplateMaterializeRequest(workoutTemplateId: push.templateId),
          now: today,
        );
        // Complete the new Workout's Sets at the same instant: they are
        // neither earlier than a second materialize at that instant nor ever
        // memory for the Workout that holds them.
        final firstSets = await repositories.sets.listActiveForWorkout(
          first.workoutId,
        );
        for (final set in firstSets) {
          await (database.update(database.loggedSets)
                ..where((row) => row.id.equals(set.id)))
              .write(
            const LoggedSetsCompanion(
              isCompleted: Value<bool>(true),
              loadValue: Value<double?>(70),
              loadUnit: Value<String?>('kilogram'),
              loadEntered: Value<String?>('70'),
            ),
          );
        }

        final memory = await repositories.sets.rememberSetsFor(
          current: MemoryWorkoutRef(
            id: first.workoutId,
            startedAt: today.add(const Duration(days: 1)),
            workoutTemplateId: push.templateId,
          ),
          exerciseIds: <String>[push.exerciseId],
        );
        expect(memory[push.exerciseId]!.tier, MemoryTier.none);

        final again = await materializeOn(push.templateId, today);
        expect(again.every((set) => set.values.load == null), isTrue);
      });

      test(
          'rememberSetsFor reads past its first batch of Workouts: an older '
          'same-Template Workout behind many newer ones still wins, and the '
          'exercise tier skips newer Workouts with no qualifying Set',
          () async {
        final push = await pushA();
        final sameTemplate = await pastWorkout(
          exerciseId: push.exerciseId,
          startedAt: monday.subtract(const Duration(days: 60)),
          templateId: push.templateId,
          performed: <LoggedSet>[loadReps('70', '8')],
        );
        // More newer Workouts than one batch reads, none of Push A.
        for (var day = 1; day <= 12; day += 1) {
          await pastWorkout(
            exerciseId: push.exerciseId,
            startedAt: monday.subtract(Duration(days: 60 - day)),
            performed: <LoggedSet>[loadReps('90', '5')],
          );
        }
        final latestQualifying = await pastWorkout(
          exerciseId: push.exerciseId,
          startedAt: monday.subtract(const Duration(days: 40)),
          performed: <LoggedSet>[loadReps('95', '5')],
        );
        // Newer still, but logged without a load: they never qualify.
        for (var day = 1; day <= 12; day += 1) {
          await pastWorkout(
            exerciseId: push.exerciseId,
            startedAt: monday.subtract(Duration(days: 40 - day)),
            performed: <LoggedSet>[
              LoggedSet.fromValues(const <SetDimensionValue>[
                SetDimensionValue(
                  dimension: DimensionId.reps,
                  entered: '5',
                  unit: TrainingUnit.repetition,
                ),
              ]),
            ],
          );
        }

        final byTemplate = await repositories.sets.rememberSetsFor(
          current: MemoryWorkoutRef(
            id: null,
            startedAt: today,
            workoutTemplateId: push.templateId,
          ),
          exerciseIds: <String>[push.exerciseId],
        );
        expect(byTemplate[push.exerciseId]!.tier, MemoryTier.template);
        expect(byTemplate[push.exerciseId]!.sourceWorkoutId, sameTemplate);

        final byExercise = await repositories.sets.rememberSetsFor(
          current: MemoryWorkoutRef(
            id: null,
            startedAt: today,
            workoutTemplateId: null,
          ),
          exerciseIds: <String>[push.exerciseId],
        );
        expect(byExercise[push.exerciseId]!.tier, MemoryTier.exercise);
        expect(
          byExercise[push.exerciseId]!.sourceWorkoutId,
          latestQualifying,
        );
        expect(
          byExercise[push.exerciseId]!.sets.single.load?.entered,
          '95',
        );
      });

      test('CUJ 13: a stored Prescription load is ignored', () async {
        final benchId = await createExercise(name: 'Bench');
        final push = await pushA(storedLoad: '100', exerciseId: benchId);
        await pastWorkout(
          exerciseId: benchId,
          startedAt: monday,
          templateId: push.templateId,
          performed: <LoggedSet>[
            loadReps('80', '8'),
            loadReps('80', '8'),
            loadReps('75', '7'),
          ],
        );

        final sets = await materializeOn(push.templateId, today);

        expect(
          sets.map((set) => set.values.load?.entered),
          <String>['80', '80', '75'],
        );
      });

      /// Exports this database as a portable archive and restores it
      /// (merge-only) into a fresh database, the path a lifter takes to bring
      /// an old backup back. Returns the restored repositories after checking
      /// that the archive really carried the stored Prescription load back.
      Future<TrainingRepositories> restoreIntoFreshDatabase(
        String templateId,
        String storedLoad,
      ) async {
        final bytes =
            await repositories.portableArchives.exportPortableArchive();
        final restoredDatabase = AppDatabase.inMemory();
        addTearDown(restoredDatabase.close);
        final restored = TrainingRepositories(restoredDatabase);
        await restored.portableArchives.importPortableArchive(bytes);

        final restoredRow =
            await restoredDatabase.select(restoredDatabase.prescriptions).get();
        expect(restoredRow.single.loadEntered, storedLoad);
        expect(restoredRow.single.loadUnit, 'kilogram');
        return restored;
      }

      test(
          'CUJ 13: an archive restore that brings back a Prescription load '
          'leaves materialize on the Last Session loads', () async {
        final benchId = await createExercise(name: 'Bench');
        final push = await pushA(storedLoad: '100', exerciseId: benchId);
        await pastWorkout(
          exerciseId: benchId,
          startedAt: monday,
          templateId: push.templateId,
          performed: <LoggedSet>[
            loadReps('80', '8'),
            loadReps('80', '8'),
            loadReps('75', '7'),
          ],
        );
        final restored = await restoreIntoFreshDatabase(push.templateId, '100');

        final result = await restored.templateMaterialize.materialize(
          TemplateMaterializeRequest(workoutTemplateId: push.templateId),
          now: today,
        );
        final sets = await restored.sets.listActiveForWorkout(result.workoutId);

        expect(
          loadsAndReps(sets),
          <(String?, String?)>[('80', '8'), ('80', '8'), ('75', '8')],
        );
      });

      test(
          'CUJ 13: an archive restore that brings back a Prescription load '
          'leaves the load absent when the exercise has no history', () async {
        final push = await pushA(storedLoad: '100');
        final restored = await restoreIntoFreshDatabase(push.templateId, '100');

        final result = await restored.templateMaterialize.materialize(
          TemplateMaterializeRequest(workoutTemplateId: push.templateId),
          now: today,
        );
        final sets = await restored.sets.listActiveForWorkout(result.workoutId);

        expect(
          loadsAndReps(sets),
          <(String?, String?)>[(null, '8'), (null, '8'), (null, '8')],
        );
      });
    });

    test(
        'copy-previous Prescriptions never resolve from a not-yet-performed '
        'placeholder Set (e.g. left behind by an abandoned materialize) — '
        'only a genuinely completed Set counts as "last performed"', () async {
      final exerciseId = await createExercise(name: 'Front Squat');

      final completedWorkoutId = await repositories.workoutSessions.create(
        WorkoutSessionDraft(
          startedAt: DateTime(2026, 7, 1, 9),
          timezone: 'UTC',
        ),
      );
      await repositories.sets.create(
        LoggedSetDraft(
          workoutId: completedWorkoutId,
          exerciseId: exerciseId,
          position: 0,
          values: LoggedSet.fromValues(const <SetDimensionValue>[
            SetDimensionValue(
              dimension: DimensionId.load,
              entered: '100',
              unit: TrainingUnit.kilogram,
            ),
            SetDimensionValue(
              dimension: DimensionId.reps,
              entered: '5',
              unit: TrainingUnit.repetition,
            ),
          ]),
          performedAt: DateTime(2026, 7, 1, 9, 10),
          isCompleted: true,
        ),
      );

      // A later, but never-completed, placeholder Set for the same
      // exercise — e.g. left behind by an abandoned/unfinished materialize.
      // It must never be treated as "last performed".
      final abandonedWorkoutId = await repositories.workoutSessions.create(
        WorkoutSessionDraft(
          startedAt: DateTime(2026, 7, 8, 9),
          timezone: 'UTC',
        ),
      );
      await repositories.sets.create(
        LoggedSetDraft(
          workoutId: abandonedWorkoutId,
          exerciseId: exerciseId,
          position: 0,
          values: LoggedSet.fromValues(const <SetDimensionValue>[
            SetDimensionValue(
              dimension: DimensionId.load,
              entered: '999',
              unit: TrainingUnit.kilogram,
            ),
            SetDimensionValue(
              dimension: DimensionId.reps,
              entered: '99',
              unit: TrainingUnit.repetition,
            ),
          ]),
          performedAt: DateTime(2026, 7, 8, 9, 10),
          isCompleted: false,
        ),
      );

      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Legs'),
      );
      final templateExerciseId = await repositories.workoutTemplates
          .addExercise(templateId, exerciseId);
      await repositories.workoutTemplates.addPrescription(
        templateExerciseId,
        PrescriptionDraft(
          mode: PrescriptionMode.copyPrevious,
          values: LoggedSet.completion(),
          repeat: 1,
        ),
      );

      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 15, 8),
      );

      final sets = await repositories.sets.listActiveForWorkout(
        result.workoutId,
      );
      expect(sets, hasLength(1));
      expect(sets.single.values.load?.entered, '100');
      expect(sets.single.values.reps?.entered, '5');
    });

    test(
        'Template Groups and rounds materialize into the Workout\'s Exercise '
        'Groups', () async {
      final pullUpId = await createExercise(
        name: 'Pull-up',
        dimensions: const <DimensionId>[DimensionId.reps],
      );
      final pushUpId = await createExercise(
        name: 'Push-up',
        dimensions: const <DimensionId>[DimensionId.reps],
      );
      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Superset'),
      );
      final pullUpEntryId = await repositories.workoutTemplates.addExercise(
        templateId,
        pullUpId,
      );
      final pushUpEntryId = await repositories.workoutTemplates.addExercise(
        templateId,
        pushUpId,
      );
      await repositories.workoutTemplates.addPrescription(
        pullUpEntryId,
        PrescriptionDraft(
          mode: PrescriptionMode.fixed,
          values: LoggedSet.fromValues(const <SetDimensionValue>[
            SetDimensionValue(
              dimension: DimensionId.reps,
              entered: '8',
              unit: TrainingUnit.repetition,
            ),
          ]),
        ),
      );
      await repositories.workoutTemplates.addPrescription(
        pushUpEntryId,
        PrescriptionDraft(
          mode: PrescriptionMode.fixed,
          values: LoggedSet.fromValues(const <SetDimensionValue>[
            SetDimensionValue(
              dimension: DimensionId.reps,
              entered: '15',
              unit: TrainingUnit.repetition,
            ),
          ]),
        ),
      );
      await repositories.workoutTemplates.createTemplateGroup(
        templateId,
        TemplateGroupDraft(
          name: 'Push superset',
          colorHex: '#2F6FED',
          rounds: 3,
          orderedTemplateExerciseIds: <String>[pullUpEntryId, pushUpEntryId],
        ),
      );

      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 12, 8),
      );

      final groups = await repositories.exerciseGroups.listActiveForWorkout(
        result.workoutId,
      );
      expect(groups, hasLength(1));
      expect(groups.single.name, 'Push superset');
      expect(groups.single.colorHex, '#2F6FED');
      final workoutExercises = await repositories.workoutExercises
          .listActiveForWorkout(result.workoutId);
      final exerciseIdByWorkoutExerciseId = <String, String>{
        for (final exercise in workoutExercises)
          exercise.id: exercise.exerciseId,
      };
      expect(
        groups.single.workoutExerciseIds
            .map((id) => exerciseIdByWorkoutExerciseId[id]),
        <String>[pullUpId, pushUpId],
      );
    });

    test(
        'materializing via a Routine slot records the Routine and slot on '
        'the Template Link; renaming the Routine name later never touches '
        'the Workout', () async {
      final exerciseId = await createExercise(name: 'Overhead Press');
      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Push A'),
      );
      final entryId = await repositories.workoutTemplates.addExercise(
        templateId,
        exerciseId,
      );
      await repositories.workoutTemplates.addPrescription(
        entryId,
        PrescriptionDraft(
          mode: PrescriptionMode.fixed,
          values: LoggedSet.fromValues(const <SetDimensionValue>[
            SetDimensionValue(
              dimension: DimensionId.reps,
              entered: '5',
              unit: TrainingUnit.repetition,
            ),
          ]),
        ),
      );
      final routineId = await repositories.routinePlans.create(
        const RoutinePlanDraft(name: 'Hybrid week'),
      );
      await repositories.routinePlans.setCadence(
        routineId,
        const Cadence.rotating(3),
      );

      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(
          workoutTemplateId: templateId,
          routineId: routineId,
          slot: 2,
        ),
        now: DateTime(2026, 7, 12, 8),
      );

      final link = await repositories.templateMaterialize.getByWorkoutId(
        result.workoutId,
      );
      expect(link?.routineId, routineId);
      expect(link?.slot, 2);

      await repositories.routinePlans.updateRoutine(
        routineId,
        name: 'Renamed week',
      );
      final unchangedLink = await repositories.templateMaterialize
          .getByWorkoutId(result.workoutId);
      expect(unchangedLink?.id, link?.id);
      expect(unchangedLink?.routineId, routineId);
      expect(unchangedLink?.slot, 2);
    });

    test(
        'renaming or archiving the Template afterwards never alters the '
        'Workout or breaks the Template Link', () async {
      final exerciseId = await createExercise(name: 'Deadlift');
      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Pull A'),
      );
      final entryId = await repositories.workoutTemplates.addExercise(
        templateId,
        exerciseId,
      );
      await repositories.workoutTemplates.addPrescription(
        entryId,
        PrescriptionDraft(
          mode: PrescriptionMode.fixed,
          values: LoggedSet.fromValues(const <SetDimensionValue>[
            SetDimensionValue(
              dimension: DimensionId.reps,
              entered: '5',
              unit: TrainingUnit.repetition,
            ),
          ]),
        ),
      );

      final result = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 12, 8),
      );
      final setsBefore = await repositories.sets.listActiveForWorkout(
        result.workoutId,
      );

      await repositories.workoutTemplates.updateTemplate(
        templateId,
        name: 'Pull A renamed',
      );
      await repositories.workoutTemplates.archive(templateId);

      final link = await repositories.templateMaterialize.getByWorkoutId(
        result.workoutId,
      );
      expect(link, isNotNull);
      expect(link!.deletedAt, isNull);
      final setsAfter = await repositories.sets.listActiveForWorkout(
        result.workoutId,
      );
      expect(
        setsAfter.map((set) => set.values.load?.entered),
        setsBefore.map((set) => set.values.load?.entered),
      );
    });

    test('archived Templates cannot be materialized', () async {
      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Retired'),
      );
      await repositories.workoutTemplates.archive(templateId);

      expect(
        () => repositories.templateMaterialize.materialize(
          TemplateMaterializeRequest(workoutTemplateId: templateId),
        ),
        throwsA(isA<StateError>()),
      );
    });

    test(
        'a manually assembled Workout (not materialized) has no Template '
        'Link', () async {
      final workoutId = await repositories.workoutSessions.create(
        WorkoutSessionDraft(
            startedAt: DateTime(2026, 7, 12, 8), timezone: 'UTC'),
      );

      final link = await repositories.templateMaterialize.getByWorkoutId(
        workoutId,
      );
      expect(link, isNull);
    });

    test(
        'starting the same Template twice always begins a brand-new Workout '
        '(a Template is a plan for one session)', () async {
      final exerciseId = await createExercise(name: 'Kettlebell Swing');
      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Conditioning'),
      );
      final entryId = await repositories.workoutTemplates.addExercise(
        templateId,
        exerciseId,
      );
      await repositories.workoutTemplates.addPrescription(
        entryId,
        PrescriptionDraft(
          mode: PrescriptionMode.fixed,
          values: LoggedSet.fromValues(const <SetDimensionValue>[
            SetDimensionValue(
              dimension: DimensionId.reps,
              entered: '20',
              unit: TrainingUnit.repetition,
            ),
          ]),
        ),
      );

      final first = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 12, 8),
      );
      final second = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 12, 18),
      );

      expect(first.workoutId, isNot(second.workoutId));
      expect(first.templateLinkId, isNot(second.templateLinkId));
    });

    test(
        'watchByWorkoutIds emits the Template Links of exactly the Workouts '
        'asked for', () async {
      final templateId = await repositories.workoutTemplates.create(
        const WorkoutTemplateDraft(name: 'Upper B'),
      );
      final first = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 12, 8),
      );
      final second = await repositories.templateMaterialize.materialize(
        TemplateMaterializeRequest(workoutTemplateId: templateId),
        now: DateTime(2026, 7, 12, 18),
      );
      final unlinkedWorkoutId = await repositories.workoutSessions.create(
        WorkoutSessionDraft(
          startedAt: DateTime.utc(2026, 7, 12, 12),
          timezone: 'UTC',
        ),
      );

      final links = await repositories.templateMaterialize.watchByWorkoutIds(
          <String>{first.workoutId, unlinkedWorkoutId}).first;
      expect(links, hasLength(1));
      expect(links.single.id, first.templateLinkId);
      expect(links.single.workoutId, first.workoutId);
      expect(links.single.workoutTemplateId, templateId);
      expect(
        links.map((link) => link.workoutId),
        isNot(contains(second.workoutId)),
      );

      expect(
        await repositories.templateMaterialize
            .watchByWorkoutIds(const <String>{}).first,
        isEmpty,
      );
    });
  });
}
